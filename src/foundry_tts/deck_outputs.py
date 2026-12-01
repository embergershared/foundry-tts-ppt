"""foundry-tts deck status and deck clean: what earlier runs left in a deck's output folder.

Before it narrates a deck, the demo launcher asks deck status what is already there, and offers to
resume that run, to delete it and restart (deck clean), or to cancel. Only the files the deck
commands write count, and only those are deleted: the manifests, the slide audio and its SSML, and
the narrated copy and video in the folder. The sample (deck sample) is left: it isn't part of a
run, and the tuning window may be playing it. Any other file stays, and is named.
"""

import logging
import re
from dataclasses import dataclass, field
from pathlib import Path

from foundry_tts import deck_narrate, deck_synth
from foundry_tts.config import DeckSettings
from foundry_tts.errors import TtsError

log = logging.getLogger(__name__)

# deck status's "state".
NONE = "none"  # no file of a run
COMPLETE = "complete"  # a run that ended (manifest.json), none stopped since
STOPPED = "stopped"  # a run that didn't end: manifest.partial.json, or audio without a manifest

# slide-01.mp3, slide-01.ssml, slide-01.2.ssml: what deck synth writes per slide.
_SLIDE_FILE = re.compile(rf"^{re.escape(deck_synth.SLIDE_PREFIX)}\d+(?:\.\d+)?\.[A-Za-z0-9]+$")
_SSML = ".ssml"


@dataclass
class _Found:
    """The run files in a folder, and the manifests read from it."""

    narrated: list[Path] = field(default_factory=list)
    slide_files: list[Path] = field(default_factory=list)
    manifests: list[Path] = field(default_factory=list)
    manifest: dict | None = None
    partial: dict | None = None
    problems: list[str] = field(default_factory=list)

    @property
    def files(self) -> list[Path]:
        """Every run file, in the order clean deletes them: the narrated copy and video first
        (PowerPoint may hold them open), the manifest last."""
        return self.narrated + self.slide_files + self.manifests

    @property
    def audio(self) -> list[Path]:
        return [path for path in self.slide_files if path.suffix.lower() != _SSML]


def _read(path: Path, deck_path: Path, problems: list[str]) -> dict | None:
    """A manifest of this deck, or None (missing, unreadable, or another deck's: a problem)."""
    if not path.is_file():
        return None
    try:
        manifest = deck_synth.load_manifest(path)
    except TtsError as error:
        problems.append(str(error))
        return None
    if manifest.get("deck") != deck_path.name:
        problems.append(f"{path} is for {manifest.get('deck')}, not {deck_path.name}.")
        return None
    return manifest


def _scan(deck_path: Path, folder: Path, limits: DeckSettings) -> _Found:
    found = _Found()
    if not folder.is_dir():
        return found
    found.manifest = _read(folder / deck_synth.MANIFEST, deck_path, found.problems)
    found.partial = _read(folder / deck_synth.PARTIAL, deck_path, found.problems)
    # The default names, and those the manifest lists if they are in this folder (a --deck-out
    # elsewhere is never deleted). By resolved path: the default folder is often relative
    # (output/...), the manifest's paths are resolved, and both name the same file.
    defaults = [
        deck_narrate.narrated_path(deck_path, folder, None, limits),
        deck_narrate.video_path(deck_path, folder, limits),
    ]
    listed = [
        Path(path)
        for path in (found.manifest or {}).get(deck_synth.NARRATED_OUTPUTS, [])
        if Path(path).parent.resolve() == folder.resolve()
    ]
    candidates = {path.resolve() for path in defaults + listed}
    candidates.discard(deck_path.resolve())
    found.narrated = sorted(path for path in candidates if path.is_file())
    found.slide_files = sorted(
        path for path in folder.iterdir() if path.is_file() and _SLIDE_FILE.match(path.name)
    )
    found.manifests = [
        path
        for path in (folder / deck_synth.PARTIAL, folder / deck_synth.MANIFEST)
        if path.is_file()
    ]
    return found


def _state(found: _Found) -> str:
    if not found.files:
        return NONE
    names = {path.name for path in found.manifests}
    ended = deck_synth.MANIFEST in names and deck_synth.PARTIAL not in names
    return COMPLETE if ended else STOPPED


def _other_files(folder: Path, found: _Found) -> list[str]:
    """The files in the folder that no run wrote (the sample included): clean leaves them."""
    if not folder.is_dir():
        return []
    ours = {path.name for path in found.files}
    return sorted(path.name for path in folder.iterdir() if path.name not in ours)


def status(deck_path: Path, folder: Path, limits: DeckSettings) -> dict:
    """What earlier runs for this deck left in folder, for deck status's JSON."""
    found = _scan(deck_path, folder, limits)
    manifest = found.manifest or {}
    result = {
        "deck": deck_path.name,
        "folder": str(folder.resolve()),
        "state": _state(found),
        "slides": len(found.audio),
        "narrated": [str(path.resolve()) for path in found.narrated],
        "created": manifest.get("created"),
        "profile": manifest.get("profile"),
        "voice": manifest.get("voice"),
        "problems": found.problems,
        "other_files": _other_files(folder, found),
    }
    log.info(
        "Earlier output checked.",
        extra={key: result[key] for key in ("folder", "state", "slides", "narrated", "problems")},
    )
    return result


def clean(deck_path: Path, folder: Path, limits: DeckSettings) -> dict:
    """Deletes the files earlier runs for this deck wrote in folder, and the folder if it is then
    empty. Stops at the first file that can't be deleted (open in PowerPoint or a player)."""
    found = _scan(deck_path, folder, limits)
    deleted = []
    for path in found.files:
        try:
            path.unlink()
        except OSError as error:
            raise TtsError(
                f"{path} can't be deleted ({error.strerror}): close it in PowerPoint or the "
                f"player, then try again. {len(deleted)} files were deleted before it."
            ) from error
        deleted.append(str(path.resolve()))
    kept = _other_files(folder, found)
    removed_folder = folder.is_dir() and not kept
    if removed_folder:
        folder.rmdir()
    result = {
        "deck": deck_path.name,
        "folder": str(folder.resolve()),
        "deleted": deleted,
        "kept": kept,
        "folder_removed": removed_folder,
    }
    log.info(
        "Earlier output deleted." if deleted else "No earlier output to delete.",
        extra={
            "folder": result["folder"],
            "deleted": len(deleted),
            "kept": kept,
            "folder_removed": removed_folder,
        },
    )
    return result
