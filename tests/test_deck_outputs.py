"""deck status and deck clean: what earlier runs left in a deck's output folder (issue #46)."""

import json
from dataclasses import replace
from datetime import datetime
from pathlib import Path

import httpx
import pytest
from conftest import CONFIG, FAKE_AUDIO, fake_token
from decks import make_deck

from foundry_tts import cli
from foundry_tts.errors import TtsError

NOW = datetime(2026, 11, 11, 15, 0, 0)
TALK = [("A", "One.", False), ("B", "Two.", False), ("C", "Three.", False)]


@pytest.fixture
def local(settings, tmp_path):
    return replace(settings, output_folder=tmp_path / "output")


@pytest.fixture
def talk(tmp_path):
    return make_deck(tmp_path / "talk.pptx", TALK)


@pytest.fixture
def folder(tmp_path):
    return tmp_path / "output" / "talk"


class RefusingTransport(httpx.MockTransport):
    """Answers with audio, but refuses (HTTP 400, never retried) the request that says `refuse`."""

    def __init__(self, refuse: str | None = None):
        self.requests: list[httpx.Request] = []

        def handler(request: httpx.Request) -> httpx.Response:
            self.requests.append(request)
            if refuse and refuse in request.content.decode():
                return httpx.Response(400, text="refused")
            return httpx.Response(200, content=FAKE_AUDIO)

        super().__init__(handler)


def synth(deck_path, settings, transport=None):
    args = cli.build_deck_parser().parse_args(["synth", str(deck_path)])
    with httpx.Client(transport=transport or RefusingTransport()) as client:
        return cli.run_deck(args, settings, client=client, get_token=fake_token, now=NOW)


def output(command, deck_path, settings, *extra):
    args = cli.build_deck_parser().parse_args([command, str(deck_path), *extra])
    return cli.run_deck_output(args, settings)


def test_a_deck_never_run_has_no_output(local, talk, folder):
    result = output("status", talk, local)

    assert result["state"] == "none"
    assert result["folder"] == str(folder.resolve())
    assert (result["slides"], result["narrated"], result["problems"]) == (0, [], [])
    assert not folder.exists()  # asking creates nothing


def test_a_run_that_ended_is_complete(local, talk, folder):
    synth(talk, local)
    (folder / "talk.narrated.pptx").write_bytes(b"pptx")
    (folder / "sample.mp3").write_bytes(FAKE_AUDIO)

    result = output("status", talk, local)

    assert result["state"] == "complete"
    assert result["slides"] == 3
    assert result["narrated"] == [str((folder / "talk.narrated.pptx").resolve())]
    assert (result["created"], result["profile"], result["voice"]) == (
        "2026-11-11T15:00:00",
        "andrew-hd",
        "en-US-Andrew:DragonHDLatestNeural",
    )
    assert result["other_files"] == ["sample.mp3"]  # a sample isn't a run's


def test_a_run_that_stopped_is_stopped(local, talk, folder):
    with pytest.raises(TtsError, match="Slide 3"):
        synth(talk, local, RefusingTransport(refuse="Three."))

    result = output("status", talk, local)

    assert (result["state"], result["slides"]) == ("stopped", 2)
    assert result["created"] is None  # no manifest yet


def test_slide_audio_without_a_manifest_is_a_stopped_run(local, talk, folder):
    """A run stopped before manifest.partial.json existed left only its audio."""
    folder.mkdir(parents=True)
    (folder / "slide-01.mp3").write_bytes(FAKE_AUDIO)
    (folder / "slide-01.ssml").write_text("<speak/>", encoding="utf-8")

    result = output("status", talk, local)

    assert (result["state"], result["slides"]) == ("stopped", 1)


def test_another_deck_s_manifest_is_a_problem(local, talk, folder, tmp_path):
    synth(talk, local)
    renamed = tmp_path / "talk-v2.pptx"
    talk.rename(renamed)

    result = output("status", renamed, local, "--out", str(folder))

    assert result["state"] == "complete"
    assert result["problems"] == [
        f"{folder / 'manifest.json'} is for talk.pptx, not talk-v2.pptx."
    ]


def test_clean_deletes_the_run_and_keeps_other_files(local, talk, folder):
    synth(talk, local)
    (folder / "talk.narrated.pptx").write_bytes(b"pptx")
    (folder / "talk.narrated.mp4").write_bytes(b"mp4")
    (folder / "sample.mp3").write_bytes(FAKE_AUDIO)
    (folder / "notes.txt").write_text("mine", encoding="utf-8")

    result = output("clean", talk, local)

    assert sorted(Path(path).name for path in result["deleted"]) == [
        "manifest.json",
        "slide-01.mp3",
        "slide-02.mp3",
        "slide-03.mp3",
        "talk.narrated.mp4",
        "talk.narrated.pptx",
    ]
    assert (result["kept"], result["folder_removed"]) == (["notes.txt", "sample.mp3"], False)
    assert sorted(path.name for path in folder.iterdir()) == ["notes.txt", "sample.mp3"]
    assert talk.is_file()  # the deck is never touched
    assert output("status", talk, local)["state"] == "none"


def test_clean_then_synth_makes_every_slide_again(local, talk, folder):
    with pytest.raises(TtsError, match="Slide 2"):
        synth(talk, local, RefusingTransport(refuse="Two."))

    result = output("clean", talk, local)
    assert (result["folder_removed"], folder.exists()) == (True, False)

    transport = RefusingTransport()
    synth(talk, local, transport)
    assert len(transport.requests) == 3


def test_clean_with_nothing_to_delete(local, talk, folder):
    result = output("clean", talk, local)

    assert (result["deleted"], result["kept"], result["folder_removed"]) == ([], [], False)
    assert not folder.exists()


def test_clean_stops_on_a_file_that_is_open(local, talk, folder, monkeypatch):
    synth(talk, local)
    narrated = folder / "talk.narrated.pptx"
    narrated.write_bytes(b"pptx")
    unlink = Path.unlink

    def locked(self, *args, **kwargs):
        if self.name == narrated.name:
            raise PermissionError(13, "The process cannot access the file")
        return unlink(self, *args, **kwargs)

    monkeypatch.setattr(Path, "unlink", locked)
    with pytest.raises(TtsError, match="can't be deleted .*close it in PowerPoint"):
        output("clean", talk, local)
    # The narrated copy is tried first, so the audio is still there to resume from.
    assert (folder / "manifest.json").is_file()
    assert len(list(folder.glob("slide-*.mp3"))) == 3


def test_a_narrated_copy_outside_the_folder_is_never_deleted(local, talk, folder, tmp_path):
    synth(talk, local)
    elsewhere = tmp_path / "shared" / "talk.narrated.pptx"
    elsewhere.parent.mkdir()
    elsewhere.write_bytes(b"pptx")
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    manifest["narrated_outputs"] = [str(elsewhere.resolve())]
    (folder / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")

    output("clean", talk, local)

    assert elsewhere.is_file()


def test_the_narrated_copy_is_counted_once_with_a_relative_output_folder(
    local, talk, tmp_path, monkeypatch
):
    """The default output folder is relative (output/); deck narrate lists the copy resolved in
    the manifest. Both named the same file: status listed it twice and clean failed deleting it
    a second time."""
    monkeypatch.chdir(tmp_path)
    relative = replace(local, output_folder=Path("output"))
    synth(talk, relative)
    folder = tmp_path / "output" / "talk"
    narrated = folder / "talk.narrated.pptx"
    narrated.write_bytes(b"pptx")
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    manifest["narrated_outputs"] = [str(narrated.resolve())]
    (folder / "manifest.json").write_text(json.dumps(manifest), encoding="utf-8")

    assert output("status", talk, relative)["narrated"] == [str(narrated.resolve())]
    result = output("clean", talk, relative)
    assert (len(result["deleted"]), result["folder_removed"]) == (5, True)


@pytest.mark.parametrize("command", ["status", "clean"])
def test_main_prints_json_without_azure_settings(tmp_path, monkeypatch, capsys, talk, command):
    monkeypatch.chdir(tmp_path)  # no .env here
    out = tmp_path / "out"

    code = cli.main(["deck", command, str(talk), "--out", str(out), "--config", str(CONFIG)])

    assert code == 0
    captured = capsys.readouterr()
    result = json.loads(captured.out)
    assert result["folder"] == str(out.resolve())
    assert [json.loads(line)["level"] for line in captured.err.splitlines()] == ["INFO"]
