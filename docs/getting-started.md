# Getting started

From a clone to a first audio file: set up Python, deploy the Foundry resource, then turn text
into speech. Everything runs in **PowerShell (workstation)**, in the repository folder.

## 1. Prerequisites

| Tool | Why | Check |
|---|---|---|
| Python 3.13 (`py` launcher) | The tool | `py -3.13 --version` |
| Azure CLI | Sign-in (`az login`); the tool uses its token | `az version` |
| Azure Developer CLI (`azd`) | Deploys `infra/` | `azd version` |
| An Azure subscription where you can create resources **and role assignments** (Owner, or Contributor + User Access Administrator) | The deployment gives you the *Cognitive Services User* role | — |

## 2. Python environment

```powershell
Set-Location '<clone>'
py -3.13 -m venv .venv
.venv\Scripts\python -m pip install --require-hashes -r requirements-dev.lock
.venv\Scripts\python -m pip install --no-deps --no-build-isolation -e .
```

The last line installs the `foundry-tts` command into `.venv` (the code stays in `src/`, so edits
take effect at once). Packages come only from the approved feed and are locked with hashes:
see [supply-chain.md](supply-chain.md).

## 3. Deploy the Foundry resource

`infra/main.bicep` creates, in resource group `rg-<environment>`:

| Resource | Settings |
|---|---|
| Foundry resource (`Microsoft.CognitiveServices/accounts`, kind `AIServices`, S0) | Custom subdomain, **keys off** (Microsoft Entra ID only), public network access |
| Foundry project `proj-tts` | — |
| Model deployment `gpt-4o-mini-tts` (version 2025-12-15, GlobalStandard, capacity 1) | Only for openai profiles (`marin-presenter`) |
| Role *Cognitive Services User* for you, on the Foundry resource | Lets the tool call Speech and the model |

Azure Speech voices (HD, MAI-Voice) need no deployment. Use **eastus2**: it has the Dragon HD
and MAI-Voice voices and `gpt-4o-mini-tts` (swedencentral has no `gpt-4o-mini-tts`).

```powershell
az login
azd auth login
azd env new tts-dev --subscription (az account show --query id -o tsv) --location eastus2
azd env set AZURE_PRINCIPAL_ID (az ad signed-in-user show --query id -o tsv)
azd provision --preview     # what would be created; changes nothing
azd provision               # creates the resources (costs: pay per use)
```

Check the subscription that `azd env new` shows before `azd provision`.

- `AZURE_PRINCIPAL_ID` is the user who gets the role. Without it, no role is assigned and the tool
  gets HTTP 401/403.
- If `azd` fails with "Downloading Bicep" (a proxy blocks the download), point it at the Bicep
  that comes with the Azure CLI: `$env:AZD_BICEP_TOOL_PATH = "$HOME\.azure\bin\bicep.exe"`
  (run `az bicep install` first if the file is missing).
- A new role assignment can take a few minutes to apply.

Then write the outputs (names and endpoints, no secrets) to `.env`, which the tool reads:

```powershell
azd env get-values | Out-File -Encoding utf8 .env
```

To use an existing Foundry resource instead, copy `.env.example` to `.env` and fill in its values
(you need the *Cognitive Services User* role on it).

## 4. Make an audio file

```powershell
.venv\Scripts\foundry-tts --text "Welcome to the quarterly review."
.venv\Scripts\foundry-tts --file .\notes.txt --out .\intro.mp3
Get-Content .\notes.txt | .venv\Scripts\foundry-tts --profile marin-presenter
```

| Option | What it does |
|---|---|
| `--text`, `--file`, `--ssml`, or a pipe | The text to say (a file is read as UTF-8). `--ssml` sends a hand-written SSML file as is (speech profiles only) |
| `--profile <name>` | The voice profile from `foundry-tts.toml` (default `andrew-hd`, a male voice). Repeat it to compare profiles: one file each. `--list-profiles` lists them |
| `--voice`, `--language`, `--style`, `--rate`, `--pitch`, `--volume`, `--temperature`, `--instructions` | Override the profile for this run, checked by the same rules as a profile ([tts-tuning.md](tts-tuning.md)): `--instructions` for openai profiles, the others for speech ones, `--temperature` for HD voices only. `--rate` also takes a multiplier (`1.2`); `--volume` is 0 to 100 (100 is normal) or relative. A value that starts with `-` needs the `=` form: `--rate=-5%`, `--volume=-10` |
| `--lexicon <file>` | Adds a deck's own pronunciation list (a `[lexicon]` table) to the settings file's |
| `--out`, `--overwrite` | Where the audio goes (default: `output\<time>-<profile>.mp3`, gitignored; a folder when comparing profiles); existing files are kept unless `--overwrite` |
| `--save-ssml` | Also saves the SSML sent to Speech next to the audio, to reuse or tune it |
| `--verbose` | DEBUG logs |

Each step writes one JSON log line to the console; the last one gives the file path, size and
length. When Azure refuses a request, the tool stops with the HTTP status and Azure's message,
exits with code 1, and writes no file.

Text longer than one request takes (`[speech] max_chars_per_request`, 6,000 characters, about
6 minutes; 4,096 for openai profiles) is split between paragraphs, or sentences, and the MP3
parts are joined into one file.

To tune the voice, see [tts-tuning.md](tts-tuning.md).

## 5. Narrate a deck's speaker notes

```powershell
.venv\Scripts\foundry-tts deck synth .\deck.pptx
.venv\Scripts\foundry-tts deck synth .\deck.pptx --profile harper-narrator --out .\narration
```

This writes, in `output\<deck name>\`, one audio file per slide that has notes
(`slide-01.mp3`, `slide-04.mp3`, …) and a `manifest.json`. The deck itself is never changed.

| Slide | What happens |
|---|---|
| With notes | Its notes are cleaned (below), then said with the profile: `slide-NN.mp3` |
| Without notes, or only `//` comment lines | Skipped, listed in the manifest as `no notes` |
| Hidden | Skipped (`hidden`), unless `--include-hidden` |

Notes are written for a presenter, so they are cleaned before they are said; each cleanup is
logged with its slide:

| In the notes | Said as |
|---|---|
| `(Click)` | A pause of `[deck] cue_pause_ms` (500 ms) |
| An emoji | Nothing |
| A `- `, `• ` or `* ` bullet at the start of a line | The item, as its own paragraph (a short pause between items) |
| `“` `”` `"` quotes | Nothing |
| `10–15` (en or em dash between numbers) | "10 to 15" |
| `the end .` | "the end." |

The `//` comments, `[pause 1s]` and the pronunciation list of
[tts-tuning.md](tts-tuning.md) work in notes too.

| Option | What it does |
|---|---|
| `--profile`, the overrides (`--voice` … `--instructions`), `--lexicon` | As for text, one profile |
| `--out <folder>` | Where the audio and the manifest go (default `output\<deck name>\`) |
| `--include-hidden` | Also narrate hidden slides |
| `--reader auto\|python-pptx\|powerpoint` | How the deck is read (below) |
| `--overwrite` | Make every slide's audio again, and replace files the tool didn't write |
| `--save-ssml` | As for text (`slide-NN.ssml`) |

**Labeled decks.** A deck protected by a Microsoft Purview sensitivity label (or a password) is
encrypted, which `python-pptx` can't open. The tool sees it from the file's first bytes and reads
it through **desktop PowerPoint** instead (Windows only): read-only, without a window, nothing
saved, and PowerPoint is quit afterwards if the tool started it. PowerPoint opens it with your
own rights, so you must be allowed to open it. `--reader powerpoint` forces this for any deck;
on another OS a labeled deck stops with a message saying why.

Everything is checked before the first Azure call (notes, markup, existing files). A request
that times out, can't connect, or gets HTTP 429 or 5xx is sent again: `[http] retries` times (2),
waiting `[http] retry_wait_seconds` (5 s) and then twice as long each time, each retry logged as a
WARNING. If a slide still fails, the run stops and names it.

**A run that stops goes on where it stopped.** The audio made so far is kept, and
`manifest.partial.json` lists it; `manifest.json` is written only when every slide is done, so
`--skip-synth` never embeds half a run. Run the same command again, without `--overwrite`: the
slides already made are reused, as in a rerun below, and the run goes on from the slide that
failed. When it ends, `manifest.json` replaces `manifest.partial.json`.

`manifest.json` lists, for each slide said: its number, file, length in seconds, size, number of
requests, the cleanups, and a `hash`, the sha256 of the audio format and exactly what was sent to
Azure. The hash changes when the notes, the profile, the lexicon or a setting that changes a
request change. Skipped slides are listed with their reason.

**Reruns only redo what changed.** Run it again into the same folder (no `--overwrite`): a slide
whose hash is the same as in the manifest keeps its audio, with no Azure call; a slide whose notes
changed is synthesized again; the audio of a slide that has no notes any more is removed. Files
the tool didn't write are never replaced without `--overwrite`, which makes all the audio again.

**See or delete what earlier runs left.** `deck status` prints, as JSON, the deck's output folder
and its `state`: `none`, `complete` (a run that ended) or `stopped` (a run that didn't end, which
the next run resumes), with the number of slides made, the narrated copy and video found, and the
manifest's date, profile and voice. `deck clean` deletes what the deck commands wrote there (the
manifests, the slide audio and SSML, the narrated copy and video) and the folder if it is then
empty, so the next run makes every slide again; other files, the sample included, are kept and
named, and a narrated copy saved elsewhere with `--deck-out` is never deleted. A file open in
PowerPoint stops it with a message (the narrated copy is deleted first, so the audio is still
there to resume from). Both take `--out` and make no Azure call:

```powershell
.venv\Scripts\foundry-tts deck status .\deck.pptx
.venv\Scripts\foundry-tts deck clean .\deck.pptx
```

**Try a voice on one slide first.** `deck sample` speaks one slide, cleaned as `deck synth` would,
to `output\<deck name>\sample.mp3` (replaced each time; `deck synth` ignores it). It takes the
same `--profile`, overrides, `--lexicon`, `--out` and `--reader` options; by default it speaks the
first slide `deck synth` would narrate, or `--slide <n>` (even a hidden one):

```powershell
.venv\Scripts\foundry-tts deck sample .\deck.pptx --profile ava-hd --rate=-5% --style narrator
```

**Profiles for scripts.** `foundry-tts profile list` prints the profiles as JSON: each one's
engine, voice, voice family, settings, and the settings its voice accepts (`applies`).
`profile check` (with `--profile` and the overrides) prints the profile as a run would use it, or
exits with code 1 and the reason. `profile save <name>` (same options) adds it to
`foundry-tts.toml` as `[profiles.<name>]`, above the pronunciation list, keeping the file's
comments; a name already used is refused. None of them calls Azure. The demo's tuning window
([demo.md](demo.md)) is built on them.

## 6. Put the narration in the deck

```powershell
.venv\Scripts\foundry-tts deck narrate .\deck.pptx
.venv\Scripts\foundry-tts deck narrate .\deck.pptx --skip-synth    # reuse the audio already made
```

`deck narrate` does what `deck synth` does, then saves a copy of the deck,
`output\<deck name>\<deck name>.narrated.pptx`, with each slide's audio embedded. **It needs
desktop PowerPoint on Windows**, which does the embedding
([decision 0002](decisions/0002-narrate-decks-through-powerpoint.md)). The source deck is opened
read-only and never changed.

In the narrated copy, each slide with notes has one audio shape:

- embedded in the file (not linked), so the deck can be shared on its own;
- placed just right of the slide (`[deck] off_slide_margin_points`), so it never covers the
  content, and hidden during the show;
- set to **start by itself** as the slide shows, before the slide's own click animations.

| Option | What it does |
|---|---|
| The `deck synth` options | Make the audio first (same defaults) |
| `--skip-synth` | Embed the audio and `manifest.json` already in the out folder; no Azure call |
| `--deck-out <file>.pptx` | Where the narrated copy goes |
| `--auto-advance` | Each slide moves on by itself: a narrated slide `[deck] advance_gap_seconds` (1 s) after its audio ends, a slide without narration after `[deck] silent_slide_seconds` (5 s). The deck runs start to end without a click (a click still works) |
| `--video`, `--video-out <file>.mp4` | Also export the narrated copy to MP4 (`<deck name>.narrated.mp4`), with PowerPoint's video export (`[video]` settings: 1080p, 30 fps). Turns `--auto-advance` on |
| `--overwrite` | Make all the audio again and replace any existing file |

Both deck commands write one line on standard output: the full path of what they made
(`manifest.json` for `deck synth`, the narrated copy for `deck narrate`), so a script can use it.
The logs go to standard error.

**For a demo,** `scripts/Start-Demo.ps1` does it in one go: pick a deck, and its narrated,
self-running copy starts in Slide Show. See [demo.md](demo.md).

Running it again reuses the unchanged slides' audio (see reruns above) and replaces the narrated
copy and video it wrote before (they are listed in the manifest), without `--overwrite`. In the
copy, the audio the tool put in (shapes named `[deck] audio_shape_name`, or carrying its tag) is
replaced and other media are left alone; a slide that has no notes any more loses its narration.

A deck with a **long file name** gets shorter output names. PowerPoint saves and opens a file
only if its full path is at most 259 characters (`[deck] max_path_chars`), even with Windows long
paths turned on, and the deck's name is in the default path twice. So the narrated copy's and the
video's names are cut, at a word where it can, until they fit, and the run logs "The deck's name
is long: shortened…" with the new path. The folder `output\<deck name>\` keeps the full name
unless it leaves no room for a copy of `[deck] min_name_chars` (20); the same deck always gets
the same names, so reruns still reuse its audio. A `--deck-out`, `--video-out` or `--out` path
that can't fit is refused before any Azure call.

A deck with a **sensitivity label** stays encrypted: PowerPoint saves the copy with the same
protection (checked on a real labeled deck). If a copy of an encrypted deck comes out
unencrypted, the tool logs a warning; check its label before sharing it.

A **video** is not protected by the deck's label: anyone with the MP4 can watch it. The tool
warns when it exports a video of an encrypted deck.

Open the copy and start the Slide Show to listen: each slide's narration plays on its own. Without
`--auto-advance` you click to go to the next slide; with it, the deck runs on its own, for
example as a kiosk or a self-running presentation (`Slide Show > Set Up Slide Show > Browsed at
a kiosk` also loops it).

## 7. Run the checks

```powershell
.venv\Scripts\python -m ruff check .
.venv\Scripts\python -m ruff format --check .
.venv\Scripts\python -m pytest -q
```

The tests run offline: Azure and the sign-in are replaced by stubs. CI runs the same checks.
Decks are made by the tests (`tests/decks.py`: a Contoso deck with the quirks of real notes).

Two opt-in checks need desktop PowerPoint on Windows and are skipped otherwise (and in CI):

```powershell
$env:FOUNDRY_TTS_POWERPOINT_TESTS = "1"                # read and narrate the test deck in PowerPoint
$env:FOUNDRY_TTS_ACCEPTANCE_DECK = "<path to a real deck>"  # optional: also read a real deck
.venv\Scripts\python -m pytest -q tests/test_powerpoint.py
```

Keep a real deck outside the repository; the check prints nothing from its notes. The narration
check embeds generated tones (no Azure), then reads the saved package: one audio part per
narrated slide, set to start by itself, and a rerun that replaces it.

## Settings

| Where | What |
|---|---|
| `foundry-tts.toml` | Voices, language, audio format, pause length, tone instructions, longest request, `(Click)` pause, the narration shape's name and place, request timeout and retries, output folder |
| `.env` (from `.env.example`, gitignored) | The deployed resource: `FOUNDRY_RESOURCE_ID`, `FOUNDRY_REGION`, `FOUNDRY_OPENAI_ENDPOINT`, `FOUNDRY_TTS_DEPLOYMENT`, optional `FOUNDRY_SPEECH_ENDPOINT` |

Variables already set in the environment win over `.env`.

## What it costs

The Foundry resource has no fixed cost: you pay for what is synthesized. PowerPoint, the MP4
export and the files stay on your PC and cost nothing in Azure.

- **Azure Speech** (`speech` profiles) is billed per character of each request: the text, its
  spaces and punctuation, and the SSML markup the tool adds (pauses, rate), everything except
  the `<speak>` and `<voice>` tags
  ([billable characters](https://learn.microsoft.com/azure/ai-services/speech-service/text-to-speech#pricing-note)).
  That's about 14% more than the cleaned notes for the default profile. The voice's name sits
  in the `<voice>` tag, so it isn't billed: Andrew and Ava cost the same.
- **`gpt-4o-mini-tts`** (`openai` profiles) is billed per token: the text and the
  `instructions` in, the audio out. The audio is nearly all of it.
- The deployed resource is S0: there is no free monthly allowance (that's the Free tier only).

One run of a real 15-slide deck (18,442 characters of cleaned notes, 15 requests, 19 minutes of
audio), counted from the exact requests the tool builds, at the list prices of the
[Azure Retail Prices API](https://prices.azure.com/api/retail/prices) for eastus2 in USD on
2026-11-17:

| Profile | Voice | Billed | Price | One run |
|---|---|---|---|---|
| `andrew-hd` (default) or `ava-hd` | Dragon HD (Andrew, male; Ava, female) | 20,951 characters | $22 per 1M characters | **$0.46** |
| `ava-hd-steady` | Dragon HD | 21,401 characters | $22 per 1M characters | **$0.47** |
| (none yet) | A standard neural voice | about 21,000 characters | $15 per 1M characters | about $0.31 |
| `marin-presenter` | `gpt-4o-mini-tts`, Global | about 5,000 text tokens in, 19 minutes of audio out | $0.60 per 1M text tokens, $12 per 1M audio tokens | about $0.29 (estimate) |
| `harper-narrator` | MAI-Voice-2.1 | 19,121 characters | not published | unknown |

- **Reruns** pay only for the slides whose requests changed: an unchanged deck costs $0, one
  edited slide about $0.03 (the average slide of that deck, with a Dragon HD voice).
- **Per minute** of narration: about $0.024 with Dragon HD. Ten such decks cost about $4.60, a
  hundred about $46.
- **Estimated and unknown:** `gpt-4o-mini-tts` bills audio in tokens, so its line uses OpenAI's
  published estimate of about $0.015 per minute and the Dragon HD run's length. MAI-Voice is
  listed on the [Azure Speech pricing](https://azure.microsoft.com/pricing/details/cognitive-services/speech-services/)
  page without a price and has no meter in the price API: check the
  [pricing calculator](https://azure.microsoft.com/pricing/calculator/) before using it at scale.
- **Your own deck:** count its speaker notes' characters, add about 14% for the markup, and
  multiply by the voice's price (with a Dragon HD voice, about $0.025 per 1,000 characters of
  notes).
- These are list prices: an enterprise agreement may lower them, and prices change.

## Remove the resources

```powershell
azd down --purge
```

This deletes the resource group and purges the Foundry resource (no way back). It costs nothing
while unused (see [What it costs](#what-it-costs)), but remove it when you are done.
