# Changelog

What changed for users of foundry-tts-ppt, newest first. Each merged PR adds its line under
**Unreleased** (with its issue number); a release moves them under a dated version.
Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## Unreleased

### Added
- The project is wrapped up: `docs/project-wrap-up.md` says what it became, what was proven and never tested, and what a restart needs; `docs/reuse-guide.md` maps the reusable parts for developers and AI coding assistants, with a recipe for a voice that needs no Azure; decision 0003 records why it stopped at the demo (#61).
- Profile `2026-12-01_Deck_settings` (Brian, Dragon HD Omni, Cheerful style, rate 0.96), saved from the demo's tuning window (#57).
- `docs/technical-overview.md`: an overview for the technical team, to validate and deploy the tool: what it does and how, data handling, security and network, requirements (demo launcher windows included), deployment, implementation options and a question checklist. It recommends Speech voices only and private networking for production (#55).
- Profiles `HarperVoice` (Harper, MAI-Voice-2-Flash) and `Cal_1st_choice` (Brian, Dragon HD Omni, Cheerful style), saved from the demo's tuning window (#53).
- Demo launcher: after **Narrate**, a progress window shows the steps of the run as they go (notes read, slide audio made or reused with a slide count, narration embedded, video exported, Slide Show started), with a progress bar, the elapsed time and the tool's latest log line. When the run is done, its buttons open the results (**Play the Slide Show**, **Open in PowerPoint**, **Play the video**, **Show in folder**), and it waits behind the Slide Show until it is closed; a failure marks its step and stays on screen with the reason and the log file. The windows keep repainting while the tool works, instead of turning "Not responding" (#45).
- Demo launcher: **Narrate** on a deck that already has output asks whether to **Resume** it (keep the audio, make only what is missing or changed), **Delete and restart**, or **Cancel**, and says what is there. `foundry-tts deck status` prints a deck's earlier output as JSON; `deck clean` deletes it (#46).
- Voice tuning: a `volume` setting (`--volume`, 0 to 100 or relative, `<prosody volume>`, honored by every speech family measured), `rate` as a multiplier (`1.2`, as in the Foundry playground), and sliders for rate, pitch and volume in the demo's tuning window (#31).
- Demo launcher: it always runs from an up-to-date `main`. It fetches, switches to `main` from any other branch and fast-forwards it; started from a worktree, or when the code changed, it runs the main clone's launcher. It stops rather than lose uncommitted work, warns when offline, and `-NoUpdate` skips it (#35).
- `foundry-tts voice list`: every Azure Speech voice the resource offers (over a thousand, MAI-Voice and Dragon HD included), with its gender, family, model, status and styles, filtered by `--language`, `--gender`, `--family` and `--search`; `--json` for scripts. The demo's tuning window gets a **Pick…** button next to Voice that searches and filters that list, and shows the styles of the chosen voice under Style (#30).
- `docs/voice-styles.md`: every style tag and sound effect for Dragon HD and Dragon HD Omni voices, presentation-friendly picks, and how to make a personal or professional custom voice (#32).
- Demo launcher: a tuning window opens first, with the last run's choices, to pick the deck, the voice profile and its settings, and the run options (auto-advance, MP4, Slide Show); it plays a one-slide sample, saves the settings as a new profile, and checks them before narrating. `-SkipTuning` keeps the file picker (#27).
- `foundry-tts`: `--style`, `--rate`, `--pitch` and `--temperature` override a profile for one run, as `--voice` does; `deck sample` speaks one slide to try a voice on a deck; `profile list|check|save` give the profiles as JSON and save a new one in `foundry-tts.toml` (#27).
- Profile `andrew-hd`: a male Dragon HD voice (Andrew) (#21).
- `scripts/Start-Demo.ps1`: pick a deck in a file picker and get it back ready to play, narrated and self-running, straight in Slide Show; `docs/demo.md` is the runbook for a customer demo (#21).
- `foundry-tts deck narrate --auto-advance`: the deck runs on its own, each slide moving on when its narration ends; `--video` also exports it to MP4 (#13).
- `foundry-tts deck narrate deck.pptx`: a copy of the deck with each slide's audio embedded, starting on its own in Slide Show; made through desktop PowerPoint, which keeps a sensitivity label's protection (#12).
- `foundry-tts deck synth deck.pptx`: one audio file per slide from its speaker notes, with presenter cues cleaned out, and a `manifest.json`; sensitivity-labeled decks are read through desktop PowerPoint (#11).
- Voice profiles in `foundry-tts.toml` (`--profile`, repeat it to compare), a pronunciation list (`[lexicon]`, `--lexicon`), and markup in the text: `//` comment lines and `[pause 1s]` (#10).
- `foundry-tts` command: text typed, from a file or piped in becomes an audio file made by Foundry text to speech, with Azure Speech voices or `gpt-4o-mini-tts`; `infra/` deploys the Foundry resource with `azd`; voice tuning guide (#9).
- The plan, and a PowerShell prototype that narrates a deck's speaker notes with Azure Speech through PowerPoint (#3).
- Repository created from [embergershared/repo-template](https://github.com/embergershared/repo-template).

### Changed
- `docs/technical-overview.md`: the "How it works" diagram titles the Azure box "Azure subscription" instead of "Customer's Azure subscription" (#59).
- Demo launcher and tuning window: the tool's logs show in the console as they come, one readable line each (errors red, warnings yellow), and go to a log file a day in `%LOCALAPPDATA%\foundry-tts-ppt\logs\`, with the launcher's own steps. A failure says where the details are, a button's failure stays in the window's status line, and the launcher ends with "The demo stopped: …" instead of a PowerShell error. `foundry-tts` logs an unexpected error as one JSON ERROR line with its traceback and exits 3, instead of a bare traceback. The narrated copy's path is read in UTF-8, so a deck named with a dash or an accent is found (#40).
- `foundry-tts`: the default profile is `andrew-hd` (a male voice) instead of `ava-hd`, for text, decks and the demo launcher; `--profile ava-hd` (or the demo's `-VoiceProfile ava-hd`) brings Ava back (#21).
- `foundry-tts deck synth` and `deck narrate`: they write the full path of what they made on stdout, for scripts; logs stay on stderr (#21).
- `foundry-tts deck synth` and `deck narrate`: a rerun only synthesizes the slides that changed and replaces the files it wrote before; `--overwrite` makes everything again (#13).
- `foundry-tts`: text longer than one request is split and the MP3 parts are joined, instead of being refused (#11).
- `foundry-tts`: profiles replace `--engine`; output files are named after the profile (#10).
- README: it opens with an Overview (what the project does) and a Quick start; the personal-project note is at the bottom (#5).
- Plan: it covers sensitivity-labeled decks, which `python-pptx` can't open, and the cleanups real speaker notes need before they are spoken (#15).
- Getting started: a "What it costs" section with what one run of a real 15-slide deck costs per profile, measured from the requests the tool builds (#23).

### Fixed
- Demo launcher: profiles saved with **Save as profile…** while the clone is on a work branch no longer stop the desktop shortcut. Their uncommitted changes to `foundry-tts.toml` go along to `main`; it still stops for any other uncommitted file, which it now names, and when `main`'s copy of `foundry-tts.toml` differs (#49).
- `deck synth`, `deck narrate`: a request that times out, can't connect, or gets HTTP 429 or 5xx is sent again (`[http] retries`, `retry_wait_seconds`), and a run that stops on a slide goes on from it when run again, keeping the slides already made, without `--overwrite` (`manifest.partial.json`) (#43).
- `foundry-tts deck sample`, `synth` and `narrate`: a deck whose file name ends with a space or a dot before `.pptx` no longer fails with `FileNotFoundError: [WinError 3]`. Windows drops those from a folder's name, so the output folder now drops them too, whatever the name's length; a reserved device name (`CON`, `NUL`, `COM1`, ...) gets a `_`. Tested with real-world names: dashes, accents, brackets, `&`, `#`, `%`, emoji (#39).
- Demo tuning window: on a display scaled to 150%, its labels and buttons were cut off once **Listen to a sample** was clicked. The sample was played with WPF, which switches a DPI-unaware PowerShell to DPI-aware; it now plays with Windows' MCI, which leaves the display mode alone (#29).
- `foundry-tts deck narrate`: a deck with a long file name no longer fails at the end with "Deck not found". PowerPoint can't save a path over 259 characters and had cut the copy's name to `.narrated.ppt`; long output names are now shortened to fit (`[deck] max_path_chars`, `min_name_chars`), paths that can't fit are refused before any Azure call, and the tool checks the copy and the video are where PowerPoint was told to save them (#25).
