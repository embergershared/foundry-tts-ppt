# Reuse guide: what to take from foundry-tts-ppt

For a developer or an AI coding assistant starting a related project (narration, PowerPoint
automation, Azure Speech, a Windows demo launcher) or picking this one up again. It maps the
reusable parts, the contracts they rely on, and recipes for likely next steps. The project's
state and history are in [project-wrap-up.md](project-wrap-up.md); its working rules (always
apply) are in [.github/copilot-instructions.md](../.github/copilot-instructions.md), whose
*This project* section is the detailed architecture.

## Overview

| Part | Files | Needs Azure? | Needs Windows + PowerPoint? | Reuse as |
|---|---|---|---|---|
| Speaker-notes cleanup | `notes.py` | No | No | Copy the module (standard library only) |
| Text markup and pronunciation list | `markup.py` | No | No | Copy (standard library only) |
| SSML builder with voice-family rules | `ssml.py`, `profiles.py` | No (builds text) | No | Copy both |
| Split long text, join MP3 parts | `speak.split`, `speak.join_mp3` | No | No | Copy the functions |
| Read a deck's notes, labeled or not | `deck.py`, `powerpoint.read_slides` | No | Labeled decks only | Copy `deck.py` + `powerpoint.py` |
| Embed audio, slide timings, MP4 export | `powerpoint.narrate` | No | Yes | Copy `powerpoint.py` |
| Resumable per-item runs (hash manifest) | `deck_synth.py` | No (the pattern) | No | Copy the pattern |
| Safe Windows output names (259 chars, trailing dots, `CON`) | `output_names.py` | No | No | Copy the module |
| Azure Speech and `gpt-4o-mini-tts` over REST, Entra only, retries | `engines.py` | Yes | No | Copy for any Azure Speech client |
| Voice catalog (list and filter voices) | `voices.py`, `engines.list_speech_voices` | Yes | No | Copy |
| Foundry resource, keys off, one role | `infra/`, `azure.yaml` | Yes | No | Start point for any Foundry/Speech Bicep |
| JSON-lines logging, exit codes | `logs.py`, `cli.main` | No | No | Copy |
| Windows Forms demo launcher | `scripts/DemoTuning.psm1`, `Start-Demo.ps1` | Sign-in check only | Yes | Copy the patterns, not the whole file |
| Launcher self-update to `main` | `scripts/DemoUpdate.psm1` | No | No (git) | Copy for any "always run current main" launcher |

## Findings

- **Most of the value doesn't depend on Azure.** Only `engines.py`, `voices.py`, `infra/` and the
  launcher's sign-in check talk to Azure. Everything else is local Python or PowerPoint COM.
- **One seam for a new voice engine.** The engine is a field of a profile (`speech` or `openai`);
  `speak.py` branches on it in three places. A third engine is an addition, not a rewrite
  ([recipe](#recipe-a-voice-that-needs-no-azure)).
- **Azure settings are read only when an engine needs them** (`config.Settings.*` properties
  raise "`FOUNDRY_… is not set; the <engine> engine needs it`"), and the Entra credential is
  created but asks for a token only on the first request. A local engine won't trip on them.
- **The tests run offline** (fake PowerPoint, `httpx.MockTransport`, a fake token, synthetic
  Contoso decks from `tests/decks.py`), so they come along with any copied module.

## Warnings

| # | Trap | Why it matters |
|---|---|---|
| 1 | **Never commit a real deck, its notes, file name or audio** | The repository is public. Test decks are built by `tests/decks.py`; a real one is read only locally through `FOUNDRY_TTS_ACCEPTANCE_DECK` |
| 2 | **`python-pptx` can't open labeled (encrypted) decks** | `deck.file_kind` detects them from the first bytes and switches to PowerPoint COM. Don't "simplify" that away |
| 3 | **Embedded audio must start after the slide appears**, not on click | Otherwise a self-running deck stops on every slide (`powerpoint.narrate`) |
| 4 | **PowerPoint silently cuts paths over 259 characters** | Even with Windows long paths on. Every output name goes through `output_names.deck_name`; never `Path.stem` |
| 5 | **Speech REST with Entra uses `Bearer aad#<resource ID>#<token>`** | A plain bearer token is refused; a custom subdomain is required. Behind a private endpoint, Entra sign-in for the REST API is documented as unsupported (untested here) |
| 6 | **Never create a WPF `MediaPlayer` in the launcher** | It makes the PowerShell process DPI-aware and breaks Windows Forms layouts on scaled displays. Play audio with MCI (`winmm.dll`) |
| 7 | **The launcher reads stdout as data** | Deck commands write only a path; `deck status/clean`, `profile …` only JSON; logs go to stderr. Printing anything else to stdout breaks it |
| 8 | **The progress window keys on log messages** | Renaming "Deck read.", "Slide audio saved.", "Manifest saved." breaks it; a test guards them |
| 9 | **Figures date fast** | Prices (2026-11-17), region voice lists (2026-11-10), preview status of MAI-Voice: check again |

## Details

| Section | What it covers |
|---|---|
| [Reuse map](#reuse-map) | Each part: entry points, contract, tests |
| [Contracts not to break](#contracts-not-to-break) | Behaviors other parts or scripts depend on |
| [Recipe: a voice that needs no Azure](#recipe-a-voice-that-needs-no-azure) | Adding an engine |
| [Recipe: start a new project from these parts](#recipe-start-a-new-project-from-these-parts) | Lift and shift |
| [Recipe: resume this project on Azure](#recipe-resume-this-project-on-azure) | The production path |
| [Build and check](#build-and-check) | Commands |

---

## Reuse map

All paths are under `src/foundry_tts/` unless shown. Each module has its tests in
`tests/test_<module>.py`.

| Part | Entry points | Contract |
|---|---|---|
| Notes cleanup | `notes.clean(text, cue_pause_ms=…) -> Cleaned` | Drops emoji and quotes, turns `(Click)`-style cues into pauses, bullets into sentences, `10–15` into "10 to 15". Pure function |
| Markup | `markup.parse(text) -> list[Paragraph]`, `Lexicon`, `markup.to_plain_text` | `//` comment lines, `[pause 1s]` (max 20 s), whole-word pronunciation substitutions |
| SSML | `ssml.build_ssml(paragraphs, profile=…, language=…, paragraph_break_ms=…, lexicon=…)` | Emits only what the voice family honors (`profiles.honors_break`, temperature for Dragon HD only); attributes escaped |
| Profiles | `profiles.Profile`, `profiles.validate`, `profiles.voice_family` | A profile is engine + voice + settings; `validate` refuses settings the engine or family ignores |
| Requests | `speak.prepare(...) -> Requests`, `speak.send(...)`, `speak.split`, `speak.join_mp3` | Splits between paragraphs to the engine's limit; only MP3 parts can be joined (ID3 tags stripped) |
| Read a deck | `deck.read_slides(path, reader="auto") -> (slides, reader)`, `deck.file_kind` | `Slide` has number, hidden flag, notes. Encrypted → PowerPoint, read-only, no window |
| Narrate | `powerpoint.narrate(...)`, `place_narrations`, `set_timings`, `export_video` | Opens the source read-only, saves a copy, audio embedded and hidden, starts with the slide; checks the saved files exist where asked |
| Resumable runs | `deck_synth.synth_deck`, `load_manifest`, `write_manifest` | Per slide: hash of audio format + request bodies; unchanged → reuse, no call. `manifest.partial.json` after each slide; `manifest.json` only when all are done |
| Output names | `output_names.deck_name`, `check_fits`, `output_file` | Drops trailing spaces/dots, prefixes device names, shortens to `[deck] max_path_chars`; refuses before any Azure call |
| Earlier output | `deck_outputs.status`, `deck_outputs.clean` | JSON `none` / `complete` / `stopped`; deletes only files the tool writes |
| Azure calls | `engines.azure_token_provider`, `synthesize_speech`, `synthesize_openai_body`, `list_speech_voices`, `_send` | Every request through `_send`: retries timeouts, lost connections, 429 and 5xx (`[http] retries`, doubling wait). Tests stub `engines.sleep` |
| Settings | `config.load_settings`, `config.save_profile` | The only reader of `foundry-tts.toml` and `FOUNDRY_*` / `.env`, the only writer of the TOML (appends text, comments kept) |
| Logging | `logs.configure`, `logs.JsonFormatter` | One JSON line per event on stderr. Exit 0 ok, 1 `TtsError`, 2 usage, 3 unexpected (one ERROR line with traceback) |
| Launcher windows | `DemoTuning.psm1`: `Invoke-FoundryTts`, `Invoke-WindowAction`, `Show-VoicePicker`, `Show-NarrateProgressWindow`, `ConvertTo-SliderText` | Async stdout/stderr reads so windows repaint; sizes scaled by `DeviceDpi / 96`; a failing button lands in the status line and the log, never a crash. Tests: `tests/scripts/Test-DemoTuning.ps1` |
| Self-update | `DemoUpdate.psm1` | Fetch, switch to `main`, fast-forward; carries listed files (`$CarriedFiles`), stops on any other uncommitted change. Tests: `tests/scripts/Test-DemoUpdate.ps1` on scratch repositories |
| Infra | `infra/main.bicep`, `infra/foundry.bicep` | `AIServices` S0, `disableLocalAuth: true`, custom subdomain, *Cognitive Services User* for `AZURE_PRINCIPAL_ID`, `deployTtsModel` switch. Outputs are names and endpoints only |

## Contracts not to break

When changing this code (or a copy that keeps these behaviors):

- Nothing is sent to an engine until the whole deck is valid (notes, markup, profile, paths).
- The source deck is never written; outputs go to `output\<deck>\` named by `output_names`.
- stdout carries only the result (a path or JSON); logs go to stderr as JSON lines.
- Retries live in `engines._send` only; a failure that remains stops the run with the HTTP
  status and message and writes no file for that slide.
- `config.py` is the single place that reads settings and environment variables; no magic
  numbers elsewhere (limits live in `foundry-tts.toml`).
- No secrets anywhere: Entra ID only, keys off on the resource, `.env` holds names and endpoints.

## Recipe: a voice that needs no Azure

Not built and not tested; this is where it would go. Candidates to evaluate: the Windows
built-in voices (`System.Speech` / `Windows.Media.SpeechSynthesis`, offline, lower quality than
the HD voices people liked), a local neural model, or a speech service the customer already
runs. Check the license and the voice quality on a real deck before building.

1. `profiles.py`: add the engine name to `ENGINES`, and the settings it honors (extend
   `validate` so it refuses the others).
2. `config.py`: a settings section for it (`[<engine>]` in `foundry-tts.toml`: request size
   limit, output format), read in `load_settings`.
3. `engines.py` (or a new module): `synthesize_<engine>(body, settings, …) -> bytes`. A local
   engine needs no `get_token`; keep the signature of `speak.send` and ignore it.
4. `speak.py`: the three branches on `profile.engine` (`extension`, `prepare`, `send`). SSML
   from `ssml.build_ssml` works for SSML-capable engines; otherwise use `markup.to_plain_text`.
   Return MP3 if long notes must be split and joined.
5. `cli.py`: the token provider is created in three places (`engines.azure_token_provider()`);
   create it only for the Azure engines, so a local run never needs `az login`.
6. `scripts/Start-Demo.ps1` checks for an Azure token before opening the window; skip that
   check when the chosen profile's engine is local.
7. Tests: a profile test, a request test with the engine stubbed, a manifest-hash test (the
   format string must change the hash). Add a profile to `foundry-tts.toml`.

Everything from reading the deck to the self-running copy and the MP4 stays as it is.

## Recipe: start a new project from these parts

1. Start from [embergershared/repo-template](https://github.com/embergershared/repo-template)
   as this repository did (rules, CI, age gate, lock files).
2. Copy the modules from the [reuse map](#reuse-map) with their `tests/test_<module>.py`, plus
   `errors.py` (`TtsError`), `logs.py`, and `tests/decks.py` / `tests/fake_powerpoint.py` when
   decks are involved.
3. Rename the settings prefix (`FOUNDRY_`) and the TOML file in `config.py` only.
4. Keep the dependency set small: `python-pptx`, `pywin32` (Windows), `httpx`, `mutagen`,
   `python-dotenv`; `azure-identity` only for Azure engines. Lock with
   `scripts/lock_requirements.py`.

## Recipe: resume this project on Azure

Follow [technical-overview.md](technical-overview.md): the private-endpoint proof of concept
first (warning 1), Speech voices only (`deployTtsModel = false`), a group for the role, then
section 7. Re-check prices and the region's voices; remove the `marin-presenter` profile if the
model isn't deployed.

## Build and check

PowerShell (workstation), in the clone:

```powershell
py -3.13 -m venv .venv
.venv\Scripts\python -m pip install --require-hashes -r requirements-dev.lock
.venv\Scripts\python -m pip install --no-deps --no-build-isolation -e .
.venv\Scripts\python -m ruff check .
.venv\Scripts\python -m ruff format --check .
.venv\Scripts\python -m pytest -q
pwsh -NoProfile -File tests\scripts\Test-DemoTuning.ps1
pwsh -NoProfile -File tests\scripts\Test-DemoUpdate.ps1
```

`tests/test_powerpoint.py` runs against real PowerPoint only with
`$env:FOUNDRY_TTS_POWERPOINT_TESTS = "1"` (Windows with desktop PowerPoint).
