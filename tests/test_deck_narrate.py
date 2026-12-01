import json
import logging
from contextlib import contextmanager
from dataclasses import replace
from datetime import datetime
from pathlib import Path

import pytest
from conftest import CONFIG, fake_token
from decks import make_deck
from fake_powerpoint import FakePresentation

from foundry_tts import cli, deck, deck_narrate, powerpoint
from foundry_tts.errors import TtsError
from foundry_tts.output_names import NARRATED_SUFFIX, path_chars
from foundry_tts.powerpoint import MSO_FALSE, MSO_TRUE, Narration

NOW = datetime(2026, 11, 12, 9, 0, 0)
SHAPE = "foundry-tts narration"


def audio(tmp_path: Path, name: str) -> Path:
    path = tmp_path / name
    path.write_bytes(b"audio")
    return path


def place(presentation, narrations):
    return powerpoint.place_narrations(
        presentation, narrations, shape_name=SHAPE, margin_points=20
    )


# ---- place_narrations, on a fake PowerPoint ----


def test_audio_is_embedded_off_the_slide_playing_on_entry_and_hidden(tmp_path):
    one, three = audio(tmp_path, "slide-01.mp3"), audio(tmp_path, "slide-03.mp3")
    presentation = FakePresentation(3, {str(one.resolve()): 12_340, str(three.resolve()): 5_000})

    placed = place(presentation, [Narration(1, one), Narration(3, three)])

    assert placed == [powerpoint.Placed(1, 12.34, 0), powerpoint.Placed(3, 5.0, 0)]
    (shape,) = presentation.slide(1).Shapes.items
    assert shape.media_path == str(one.resolve())
    assert (shape.link_to_file, shape.save_with_document) == (MSO_FALSE, MSO_TRUE)
    assert (shape.Left, shape.Top) == (960.0 + 20, 0)  # just right of the slide
    assert shape.Name == SHAPE
    assert shape.Tags.Item(powerpoint.TAG_NAME) == powerpoint.TAG_NARRATION
    play = shape.AnimationSettings.PlaySettings
    assert (play.PlayOnEntry, play.HideWhileNotPlaying) == (MSO_TRUE, MSO_TRUE)
    assert presentation.slide(2).Shapes.items == []


def test_narration_starts_on_its_own_before_the_slides_click_animations(tmp_path):
    one = audio(tmp_path, "slide-01.mp3")
    presentation = FakePresentation(1, {str(one.resolve()): 1_000})
    slide = presentation.slide(1)
    title = slide.Shapes.add("Title")
    slide.TimeLine.MainSequence.add(title, effect_type=10)  # a click animation of the slide's own

    place(presentation, [Narration(1, one)])

    first, second = slide.TimeLine.MainSequence.items
    assert first.Shape.Name == SHAPE and first.EffectType == powerpoint.MSO_ANIM_EFFECT_MEDIA_PLAY
    assert first.Timing.TriggerType == powerpoint.MSO_ANIM_TRIGGER_AFTER_PREVIOUS
    assert first.Timing.TriggerDelayTime == 0
    assert second.Shape is title and second.Timing.TriggerType == 1  # untouched


def test_a_missing_play_effect_is_refused(tmp_path, monkeypatch):
    one = audio(tmp_path, "slide-01.mp3")
    presentation = FakePresentation(1, {str(one.resolve()): 1_000})
    shapes = presentation.slide(1).Shapes
    add = shapes.AddMediaObject2

    def add_without_effect(*args):
        shape = add(*args)
        shape.AnimationSettings.PlaySettings.adds_effect = False
        return shape

    monkeypatch.setattr(shapes, "AddMediaObject2", add_without_effect)
    with pytest.raises(TtsError, match="no play effect"):
        place(presentation, [Narration(1, one)])


def test_a_rerun_replaces_earlier_narration_and_keeps_other_media(tmp_path):
    new = audio(tmp_path, "slide-01.mp3")
    presentation = FakePresentation(2, {str(new.resolve()): 1_000})
    slide_1, slide_2 = presentation.slide(1), presentation.slide(2)
    slide_1.Shapes.add(SHAPE)  # found by name
    renamed = slide_1.Shapes.add("Audio the user renamed")  # found by tag
    renamed.Tags.Add(powerpoint.TAG_NAME, powerpoint.TAG_NARRATION)
    music = slide_1.Shapes.add("Background music")
    slide_2.Shapes.add(SHAPE)  # slide 2 has no audio any more

    placed = place(presentation, [Narration(1, new)])

    assert placed == [powerpoint.Placed(1, 1.0, 2)]
    assert [s.Name for s in slide_1.Shapes.items] == ["Background music", SHAPE]
    assert slide_1.Shapes.items[0] is music
    assert slide_2.Shapes.items == []


def test_audio_for_a_slide_the_deck_lacks_is_refused(tmp_path):
    with pytest.raises(
        TtsError, match=r"The deck has 2 slides; there is audio for slide\(s\) \[5\]"
    ):
        place(FakePresentation(2), [Narration(5, audio(tmp_path, "slide-05.mp3"))])


def test_audio_powerpoint_cant_measure_is_refused(tmp_path):
    with pytest.raises(TtsError, match="no length"):
        place(FakePresentation(1), [Narration(1, audio(tmp_path, "slide-01.mp3"))])


# ---- deck narrate, with PowerPoint replaced ----


@pytest.fixture
def local(settings, tmp_path):
    return replace(settings, output_folder=tmp_path / "output")


@pytest.fixture
def contoso(tmp_path):
    return make_deck(tmp_path / "contoso.pptx")


@pytest.fixture
def fake_narrate(monkeypatch):
    """Records the calls to powerpoint.narrate and writes a stand-in narrated deck."""
    calls = []

    def narrate(path, narrations, out_path, *, shape_name, margin_points, advance, video):
        calls.append(
            {
                "path": path,
                "narrations": narrations,
                "out": out_path,
                "shape": shape_name,
                "advance": advance,
                "video": video,
            }
        )
        out_path.write_bytes(b"PK\x03\x04narrated")
        if video is not None:
            video.path.write_bytes(b"mp4")
        placed = [powerpoint.Placed(n.slide, 1.5, 0) for n in narrations]
        timings = {n.slide: 2.5 for n in narrations} if advance else {}
        return powerpoint.Narrated(placed, timings)

    monkeypatch.setattr(powerpoint, "narrate", narrate)
    return calls


def run(argv, settings, client):
    args = cli.build_deck_parser().parse_args(argv)
    return cli.run_deck(args, settings, client=client, get_token=fake_token, now=NOW)


def test_narrate_makes_the_audio_then_the_narrated_copy(
    local, client, transport, contoso, fake_narrate, tmp_path
):
    out = run(["narrate", str(contoso)], local, client)

    folder = tmp_path / "output" / "contoso"
    assert out == folder / "contoso.narrated.pptx"
    assert len(transport.requests) == 2  # slides 1 and 4 have notes
    (call,) = fake_narrate
    assert call["path"] == contoso
    assert call["shape"] == SHAPE
    assert call["narrations"] == [
        Narration(1, folder / "slide-01.mp3"),
        Narration(4, folder / "slide-04.mp3"),
    ]


def test_narrate_a_deck_whose_name_ends_with_a_space(
    local, client, transport, fake_narrate, tmp_path
):
    """Issue #39: the audio went to 'output/<name >/', which Windows made as 'output/<name>/'."""
    spaced = make_deck(tmp_path / "Contoso review .pptx")
    out = run(["narrate", str(spaced), "--auto-advance"], local, client)

    folder = tmp_path / "output" / "Contoso review"
    assert out == folder / "Contoso review.narrated.pptx"
    assert out.exists()
    (call,) = fake_narrate
    assert [n.audio for n in call["narrations"]] == [
        folder / "slide-01.mp3",
        folder / "slide-04.mp3",
    ]
    assert all(n.audio.exists() for n in call["narrations"])
    # A rerun finds the same folder and its audio: no new Azure call.
    transport.requests.clear()
    assert run(["synth", str(spaced)], local, client) == folder / "manifest.json"
    assert transport.requests == []


def test_skip_synth_reuses_the_manifest_without_azure(
    local, client, transport, contoso, fake_narrate, tmp_path
):
    run(["synth", str(contoso)], local, client)
    transport.requests.clear()
    deck_out = tmp_path / "share" / "contoso narrated.pptx"
    out = run(
        ["narrate", str(contoso), "--skip-synth", "--deck-out", str(deck_out)], local, client
    )
    assert out == deck_out and deck_out.exists()
    assert transport.requests == []


@pytest.mark.parametrize(
    ("prepare", "argv", "message"),
    [
        (None, ["--skip-synth"], "No manifest"),
        ("wrong-deck", ["--skip-synth"], "is for other.pptx, not contoso.pptx"),
        ("missing-audio", ["--skip-synth"], "slide-04.mp3 is missing"),
        ("old-version", ["--skip-synth"], "manifest version 0"),
        ("existing-out", [], "already exists"),
    ],
)
def test_narrate_problems_stop_before_powerpoint(
    local, client, contoso, fake_narrate, tmp_path, prepare, argv, message
):
    folder = tmp_path / "output" / "contoso"
    if prepare is not None:
        run(["synth", str(contoso)], local, client)
        manifest_path = folder / "manifest.json"
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        if prepare == "wrong-deck":
            manifest["deck"] = "other.pptx"
        elif prepare == "missing-audio":
            (folder / "slide-04.mp3").unlink()
        elif prepare == "old-version":
            manifest["version"] = 0
        elif prepare == "existing-out":
            (folder / "contoso.narrated.pptx").write_bytes(b"old")
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
    with pytest.raises(TtsError, match=message):
        run(["narrate", str(contoso), *argv], local, client)
    assert fake_narrate == []


@pytest.mark.parametrize(
    ("deck_out", "message"),
    [("contoso.pptx", "can't replace the source deck"), ("copy.ppt", r"must end with \.pptx")],
)
def test_narrated_copy_path_is_checked(local, client, contoso, fake_narrate, deck_out, message):
    with pytest.raises(TtsError, match=message):
        run(["narrate", str(contoso), "--deck-out", str(contoso.parent / deck_out)], local, client)


def test_overwrite_replaces_an_earlier_narrated_copy(
    local, client, contoso, fake_narrate, tmp_path
):
    run(["narrate", str(contoso)], local, client)
    out = run(["narrate", str(contoso), "--overwrite"], local, client)
    assert out.read_bytes() == b"PK\x03\x04narrated"
    assert len(fake_narrate) == 2


def test_an_encrypted_source_with_an_unencrypted_copy_is_flagged(
    local, client, contoso, fake_narrate, monkeypatch, caplog
):
    run(["synth", str(contoso)], local, client)
    real_kind = deck.file_kind
    # The source looks encrypted; the stand-in narrated copy is a plain ZIP.
    monkeypatch.setattr(
        deck_narrate.deck,
        "file_kind",
        lambda path: deck.OLE if path == contoso else real_kind(path),
    )
    with caplog.at_level(logging.WARNING):
        run(["narrate", str(contoso), "--skip-synth"], local, client)
    assert "check its label in PowerPoint" in caplog.text


LONG = "Northwind review - final with transitions"
LONG_CUT = "Northwind review - final with"


def test_a_long_deck_name_gets_a_narrated_copy_powerpoint_can_save(
    local, client, fake_narrate, tmp_path
):
    """Issue #25: output/<deck>/<deck>.narrated.pptx was one character over PowerPoint's limit."""
    long_deck = make_deck(tmp_path / f"{LONG}.pptx")
    folder = tmp_path / "output" / LONG
    limit = path_chars(folder) + 1 + len(LONG) + len(NARRATED_SUFFIX) - 1
    limited = replace(local, deck=replace(local.deck, max_path_chars=limit))

    out = run(["narrate", str(long_deck), "--video"], limited, client)

    # The folder keeps the deck's name (a rerun finds its audio); the copy's name is cut.
    assert out == folder / f"{LONG_CUT}{NARRATED_SUFFIX}"
    assert path_chars(out) <= limit
    (call,) = fake_narrate
    assert call["out"] == out
    assert call["video"].path == folder / f"{LONG}.narrated.mp4"  # one character shorter: fits


@pytest.mark.parametrize(
    ("option", "message"),
    [
        ("--out", "too long for PowerPoint"),
        ("--deck-out", "choose a shorter --deck-out"),
        ("--video-out", "choose a shorter --video-out"),
    ],
)
def test_output_paths_powerpoint_cant_use_are_refused_before_azure(
    local, client, transport, contoso, fake_narrate, tmp_path, option, message
):
    limited = replace(local, deck=replace(local.deck, max_path_chars=path_chars(tmp_path) + 60))
    too_long = str(tmp_path / ("x" * 57))
    argv = ["narrate", str(contoso), "--out", str(tmp_path / "o")]
    argv += {
        "--out": ["--out", too_long],
        "--deck-out": ["--deck-out", f"{too_long}.pptx"],
        "--video-out": ["--video-out", f"{too_long}.mp4"],
    }[option]
    with pytest.raises(TtsError, match=message):
        run(argv, limited, client)
    assert transport.requests == []
    assert fake_narrate == []


@pytest.fixture
def fake_app(monkeypatch):
    """powerpoint.narrate on a fake presentation, without COM."""
    presentation = FakePresentation(1, video_statuses=(3,))

    @contextmanager
    def app(path):
        yield object(), RuntimeError

    @contextmanager
    def open_read_only(app, path, com_error):
        yield presentation

    monkeypatch.setattr(powerpoint, "_powerpoint", app)
    monkeypatch.setattr(powerpoint, "_open_read_only", open_read_only)
    return presentation


def test_powerpoint_narrate_saves_the_copy_where_it_was_told(tmp_path, fake_app):
    out = tmp_path / "copy.pptx"
    powerpoint.narrate(tmp_path / "d.pptx", [], out, shape_name=SHAPE, margin_points=20)
    assert fake_app.saved_as == [(str(out.resolve()), powerpoint.PP_SAVE_AS_PPTX)]
    assert out.is_file()


def test_a_copy_powerpoint_saved_under_a_cut_name_is_reported(tmp_path, fake_app):
    """Issue #25: SaveAs returned without an error, but the copy was saved as .narrated.ppt."""
    out = tmp_path / "deck.narrated.pptx"
    fake_app.max_path_chars = path_chars(out) - 1
    with pytest.raises(TtsError, match=r"reported the narrated copy saved, but .* isn't there"):
        powerpoint.narrate(tmp_path / "d.pptx", [], out, shape_name=SHAPE, margin_points=20)
    assert (tmp_path / "deck.narrated.ppt").is_file()


def test_a_video_powerpoint_didnt_write_is_reported(tmp_path, fake_app):
    with pytest.raises(TtsError, match=r"reported the video saved, but .*deck\.mp4 isn't there"):
        powerpoint.narrate(
            tmp_path / "d.pptx", [], tmp_path / "copy.pptx", shape_name=SHAPE, margin_points=20,
            advance=powerpoint.Advance(gap_seconds=1, silent_slide_seconds=5),
            video=video(tmp_path),
        )  # fmt: skip


def test_main_narrate_reports_errors(tmp_path, monkeypatch, caplog):
    monkeypatch.chdir(tmp_path)
    with caplog.at_level(logging.ERROR):
        code = cli.main(
            ["deck", "narrate", str(tmp_path / "missing.pptx"), "--config", str(CONFIG)]
        )
    assert code == 1
    assert "Deck not found" in caplog.text


@pytest.mark.parametrize(
    ("command", "made"), [("synth", "manifest.json"), ("narrate", "deck.narrated.pptx")]
)
def test_main_writes_only_the_result_path_on_stdout(tmp_path, monkeypatch, capsys, command, made):
    monkeypatch.chdir(tmp_path)
    monkeypatch.setattr(cli.engines, "azure_token_provider", lambda: fake_token)
    monkeypatch.setattr(cli, "run_deck", lambda args, settings, **kwargs: Path("output", made))

    code = cli.main(["deck", command, str(tmp_path / "deck.pptx"), "--config", str(CONFIG)])

    assert code == 0
    # Absolute, alone on stdout: scripts/Start-Demo.ps1 opens it.
    assert capsys.readouterr().out == f"{tmp_path / 'output' / made}\n"


# ---- phase 5: timings, video, reruns ----


def test_timings_follow_the_narration_plus_a_gap(tmp_path):
    one = audio(tmp_path, "slide-01.mp3")
    presentation = FakePresentation(3, {str(one.resolve()): 12_340})
    placed = place(presentation, [Narration(1, one)])

    timings = powerpoint.set_timings(
        presentation, placed, powerpoint.Advance(gap_seconds=1, silent_slide_seconds=5)
    )

    assert timings == {1: 13.34, 2: 5, 3: 5}
    for number, seconds in timings.items():
        transition = presentation.slide(number).SlideShowTransition
        assert (transition.AdvanceOnTime, transition.AdvanceTime) == (MSO_TRUE, seconds)
        assert transition.AdvanceOnClick == MSO_TRUE  # a click still works
    assert presentation.SlideShowSettings.AdvanceMode == powerpoint.PP_SLIDE_SHOW_USE_SLIDE_TIMINGS


def video(tmp_path, timeout=60):
    return powerpoint.Video(
        path=tmp_path / "deck.mp4",
        default_slide_seconds=5,
        vertical_resolution=1080,
        frames_per_second=30,
        quality=85,
        timeout_seconds=timeout,
        poll_seconds=5,
    )


class Clock:
    def __init__(self):
        self.now = 0.0
        self.sleeps = []

    def sleep(self, seconds):
        self.sleeps.append(seconds)
        self.now += seconds

    def __call__(self):
        return self.now


def test_video_export_waits_until_powerpoint_is_done(tmp_path, caplog):
    presentation = FakePresentation(1, video_statuses=(2, 1, 1, 3))  # queued, in progress, done
    clock = Clock()
    with caplog.at_level(logging.INFO):
        powerpoint.export_video(presentation, video(tmp_path), sleep=clock.sleep, clock=clock)
    # The demo's progress window starts its video step on this message (issue #45).
    assert any(r.getMessage().startswith("Exporting the video") for r in caplog.records)
    ((path, timings, default, height, fps, quality),) = presentation.video_calls
    assert (path, timings, default, height, fps, quality) == (
        str((tmp_path / "deck.mp4").resolve()),
        True,
        5,
        1080,
        30,
        85,
    )
    assert clock.sleeps == [5, 5, 5]


@pytest.mark.parametrize(
    ("statuses", "timeout", "message"),
    [((1, 4), 60, "could not export the video"), ((1,), 12, "did not finish within 12 s")],
)
def test_video_export_failures(tmp_path, statuses, timeout, message):
    presentation = FakePresentation(1, video_statuses=statuses)
    clock = Clock()
    with pytest.raises(TtsError, match=message):
        powerpoint.export_video(
            presentation, video(tmp_path, timeout), sleep=clock.sleep, clock=clock
        )


def test_a_video_needs_timings(tmp_path):
    with pytest.raises(TtsError, match="needs the slides to advance"):
        powerpoint.narrate(
            tmp_path / "d.pptx", [], tmp_path / "o.pptx", shape_name=SHAPE, margin_points=20,
            video=video(tmp_path),
        )  # fmt: skip


def test_auto_advance_and_video_options(local, client, contoso, fake_narrate, tmp_path):
    run(["narrate", str(contoso), "--auto-advance"], local, client)
    advance = fake_narrate[-1]["advance"]
    assert advance == powerpoint.Advance(gap_seconds=1, silent_slide_seconds=5)
    assert fake_narrate[-1]["video"] is None

    run(["narrate", str(contoso), "--video", "--skip-synth"], local, client)
    call = fake_narrate[-1]
    assert call["advance"] is not None  # turned on by --video
    assert call["video"].path == tmp_path / "output" / "contoso" / "contoso.narrated.mp4"
    assert (call["video"].vertical_resolution, call["video"].quality) == (1080, 85)


def test_narrate_logs_the_steps_the_demo_progress_window_follows(
    local, client, contoso, fake_narrate, caplog
):
    """Issue #45: scripts/DemoTuning.psm1 moves its progress window on these messages, fields."""
    steps = {"Deck read.", "Slide audio saved.", "Manifest saved.", "Narrated deck saved."}
    with caplog.at_level(logging.INFO):
        run(["narrate", str(contoso), "--video"], local, client)
    records = list(caplog.records)
    messages = [r.getMessage() for r in records]
    assert [m for m in messages if m in steps | {"Video exported."}] == [
        "Deck read.", "Slide audio saved.", "Slide audio saved.", "Manifest saved.",
        "Narrated deck saved.", "Video exported.",
    ]  # fmt: skip

    caplog.clear()
    with caplog.at_level(logging.INFO):
        run(["narrate", str(contoso), "--video"], local, client)  # a rerun reuses the audio
    reused = [r.getMessage() for r in caplog.records if r.getMessage().startswith("Slide audio")]
    assert reused == ["Slide audio reused: its requests are unchanged."] * 2

    fields = {r.getMessage(): r for r in records}
    assert (fields["Deck read."].slides, fields["Deck read."].to_say) == (5, 2)
    saved = fields["Narrated deck saved."]
    assert (saved.slides, saved.seconds) == (2, 3.0)
    assert saved.path.endswith("contoso.narrated.pptx")
    video = fields["Video exported."]  # the window's "Play the video" button opens its path
    assert (video.bytes, video.path.endswith("contoso.narrated.mp4")) == (3, True)


def test_a_rerun_replaces_its_own_copy_and_video_without_overwrite(
    local, client, transport, contoso, fake_narrate, tmp_path
):
    folder = tmp_path / "output" / "contoso"
    run(["narrate", str(contoso), "--video"], local, client)
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    assert manifest["narrated_outputs"] == sorted(
        str((folder / name).resolve())
        for name in ("contoso.narrated.mp4", "contoso.narrated.pptx")
    )
    requests = len(transport.requests)

    run(["narrate", str(contoso), "--video"], local, client)  # no --overwrite needed

    assert len(transport.requests) == requests  # nothing changed: all audio reused
    assert len(fake_narrate) == 2
    manifest = json.loads((folder / "manifest.json").read_text(encoding="utf-8"))
    assert len(manifest["narrated_outputs"]) == 2  # kept through deck synth's rerun


def test_a_video_of_an_encrypted_deck_is_flagged(
    local, client, contoso, fake_narrate, monkeypatch, caplog
):
    run(["synth", str(contoso)], local, client)
    real_kind = deck.file_kind
    monkeypatch.setattr(
        deck_narrate.deck,
        "file_kind",
        lambda path: deck.OLE if path == contoso else real_kind(path),
    )
    with caplog.at_level(logging.WARNING):
        run(["narrate", str(contoso), "--skip-synth", "--video"], local, client)
    assert "the MP4 video won't be" in caplog.text
