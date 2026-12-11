# Project wrap-up: where foundry-tts-ppt stopped, and what it leaves

Wrapped up on 2026-12-10. This page is for a person who picks the project up later: what it
became, what was proven, what was never tested, and what a restart would need. For the parts to
reuse in another project, see [reuse-guide.md](reuse-guide.md).

## Overview

| Topic | Where it stands |
|---|---|
| Goal | Turn a PowerPoint deck's speaker notes into a voice-over with Microsoft Foundry text to speech, and give back a narrated deck that plays by itself |
| Outcome | **Built and demonstrated; not rolled out.** The customer's business team liked the result. Their IT team will not deploy Azure resources, and the tool needs one (a Foundry resource for the voices), so the project stops here |
| What exists | A command-line tool (`foundry-tts`, Python 3.13), a Windows demo launcher (PowerShell 7 windows), Bicep templates run with `azd`, a PowerShell prototype, and the docs linked below |
| Proven | Labeled (encrypted) decks narrated with their protection kept, self-running decks, MP4 export, resumable runs, about **$0.46** for a 15-slide deck (19 minutes of audio) with an HD voice |
| Never tested | Entra ID sign-in through a **private endpoint** (the production network design), a Data Zone deployment of `gpt-4o-mini-tts`, any engine that runs without Azure |
| Quality | 337 offline Python tests (4 more opt-in, with real PowerPoint; CI on every PR), PowerShell tests for the demo scripts, ruff, a 7-day package age gate; every change went through an issue and a PR (30 issues closed) |
| Left in place | **Nothing in Azure:** the `tts-dev` environment was removed and its Foundry resource purged on 2026-12-10. Local outputs and demo logs are still on the development PC (see Warnings) |

## Findings

- **The idea works and people liked it.** A presenter's notes become a narrated, self-running
  deck in a few minutes, from a window that needs no command line. The voice can be tuned
  (voice, style, rate, pitch, volume, pronunciation) and saved as a profile.
- **The blocker is the Azure dependency, not the tool.** Only one step needs Azure: turning text
  into audio. Reading decks, cleaning notes, embedding audio, timings and video all run on the
  PC through desktop PowerPoint. A text-to-speech engine that runs on the PC, or one the
  customer already has, would remove the blocker (not built, not tested; see
  [reuse-guide.md](reuse-guide.md#recipe-a-voice-that-needs-no-azure)).
- **Desktop PowerPoint was the right tool for labeled decks.** `python-pptx` can't open an
  encrypted deck; automating PowerPoint reads and writes it with the user's own rights, and
  the narrated copy keeps its label ([decision 0001](decisions/0001-read-labeled-decks-through-powerpoint.md),
  [decision 0002](decisions/0002-narrate-decks-through-powerpoint.md)).
- **Real notes need cleaning before a voice reads them.** Cues like `(Click)`, emoji, bullets
  and ranges (`10–15`) are handled by `notes.py`; product names and acronyms by the
  pronunciation list.
- **Speech voices did all the work.** The `gpt-4o-mini-tts` model is used by one profile out of
  eight; a deployment without it changes nothing in the demo and keeps all requests in the
  resource's region ([technical-overview.md](technical-overview.md), warning 2).
- **The cost was never the issue.** Pay per use, no fixed cost; reruns pay only for changed
  slides.

## Warnings

| # | Topic | What to know |
|---|---|---|
| 1 | **No Azure resources left** | The `tts-dev` environment was removed with `azd down --purge` on 2026-12-10 (resource group deleted, Foundry resource purged). Running the tool again needs a new deployment ([getting-started.md](getting-started.md)); the profiles, pronunciation list and code are unaffected |
| 2 | **Customer data on the development PC** | `output\` in the clone (gitignored: slide audio, narrated copies, videos) and `%LOCALAPPDATA%\foundry-tts-ppt\logs\` (they name the decks) come from the customer's decks. Delete them when the engagement closes; `foundry-tts deck clean <deck>` deletes one deck's outputs |
| 3 | **The private-network design is unproven** | Microsoft Learn says the Speech REST API accepts an Entra token only with *All networks* access. A production rollout behind a private endpoint may need keys (in Key Vault) or the Speech SDK. Prove it first ([technical-overview.md](technical-overview.md), warning 1) |
| 4 | **Prices and voices move** | Prices are eastus2 list prices of 2026-11-17; MAI-Voice voices were in preview without a published price. Check both again before quoting a restart |
| 5 | **No release was tagged** | Everything in [CHANGELOG.md](CHANGELOG.md) is under *Unreleased*; `main` is the reference. The last change before the wrap-up is PR #60 (a label in the technical overview's diagram) |
| 6 | **Windows only for decks** | Narration, labeled decks and the demo launcher need Windows and desktop PowerPoint. Only `foundry-tts --text` and `deck synth` on unlabeled decks run elsewhere |

## Details

| Section | What it covers |
|---|---|
| [1. Timeline](#1-timeline) | How the project went, phase by phase |
| [2. What was delivered](#2-what-was-delivered) | The tool, the launcher, the infra, the docs |
| [3. What a restart needs](#3-what-a-restart-needs) | Three ways to pick it up again |
| [4. Close-out checklist](#4-close-out-checklist) | What to tidy before the folder is archived |

Other pages: [reuse-guide.md](reuse-guide.md) (reuse map for developers and AI coding
assistants), [decision 0003](decisions/0003-stop-at-the-demo.md) (why the project stopped),
[technical-overview.md](technical-overview.md) (the page prepared for the customer's technical
team), [plan.md](plan.md) (the original plan), [getting-started.md](getting-started.md).

---

## 1. Timeline

| Date (2026) | Step | Issues |
|---|---|---|
| Nov 10 | Repository from `repo-template`; plan and a tested PowerShell prototype | #1, #3, #5, #6 |
| Nov 10–16 | Plan phases 1–5: text-to-speech tool, voice profiles, read a deck (labeled decks through PowerPoint), narrate a deck, hands-free deck and MP4 | #8–#13, #15 |
| Nov 16–24 | Customer demo launcher and runbook; measured costs; long file names | #21, #23, #25 |
| Nov 24 | Tuning window, voice list and picker, sliders and volume, style tags; DPI fix; always run from an up-to-date `main`; logs and clear failures; odd deck names | #27, #29–#32, #35, #39, #40 |
| Nov 30–Dec 1 | Retries and resume, progress window, earlier-output dialog, saved profiles | #43, #45–#47, #49, #53, #57 |
| Dec 1–2 | Overview for the customer's technical team | #55, #59 |
| Dec 10 | IT declines to deploy Azure resources; project wrapped up | #61 |

## 2. What was delivered

| Part | Where | What it does |
|---|---|---|
| `foundry-tts` tool | [`src/foundry_tts/`](../src/foundry_tts/) | Text → audio; deck → one audio per slide + `manifest.json`; deck → narrated copy, self-running, MP4; `deck sample/status/clean`; `profile list/check/save`; `voice list` |
| Settings | [`foundry-tts.toml`](../foundry-tts.toml) | Eight voice profiles, the pronunciation list, audio format, pauses, timings, retries, path limits |
| Demo launcher | [`scripts/Start-Demo.ps1`](../scripts/Start-Demo.ps1), [`DemoTuning.psm1`](../scripts/DemoTuning.psm1), [`DemoUpdate.psm1`](../scripts/DemoUpdate.psm1) | Tuning window (deck, voice, sliders, sample, save profile), progress window, opens the Slide Show |
| Azure | [`infra/`](../infra/), [`azure.yaml`](../azure.yaml) | One Foundry resource (keys off, Entra only), a project, an optional `gpt-4o-mini-tts` deployment, one role assignment |
| Prototype | [`src/powershell-prototype/`](../src/powershell-prototype/) | The first proof: notes to audio through PowerPoint COM, kept as reference |
| Tests | [`tests/`](../tests/) | Offline: synthetic Contoso decks, a fake PowerPoint, mocked HTTP |
| Docs | [`docs/`](./) | Getting started (with costs), demo runbook, voice tuning and styles, technical overview, decisions, CI and supply chain |

## 3. What a restart needs

| Path | When | What to do first |
|---|---|---|
| **The same customer, Azure allowed later** | IT changes its mind, or a team with its own Azure subscription takes it on | Run the private-endpoint proof of concept ([technical-overview.md](technical-overview.md), warning 1), then follow its section 7. Re-check prices and the region's voices |
| **The same customer, no Azure** | The narration is wanted, but text to speech must run on the PC or on a service the customer already has | Add an engine next to `speech` and `openai` ([reuse-guide.md](reuse-guide.md#recipe-a-voice-that-needs-no-azure)). Everything else stays. Check the voice quality against the HD voices people liked |
| **Another project** | Another deck, document or voice task | Take the parts listed in [reuse-guide.md](reuse-guide.md#reuse-map); most don't need Azure |

## 4. Close-out checklist

- [ ] PR #60 merged (or closed).
- [x] The `tts-dev` Azure environment removed: `azd down --purge` (done 2026-12-10).
- [ ] `output\` in the clone and `%LOCALAPPDATA%\foundry-tts-ppt\` deleted on the PCs that ran
      the demo.
- [ ] The desktop shortcut to the demo removed ([demo.md](demo.md#the-day-before)).
- [ ] Optional: a release tagged from `main` so the changelog has a version, and the GitHub
      repository archived (read-only, still forkable).
