# foundry-tts-ppt: overview for the technical team

This page prepares a meeting with the technical team to validate the tool and agree how to
deploy it. It says what the tool does, how it works, what it needs, and what is left to decide.
The how-to pages it links to have the full details.

## Overview

| Topic | Summary |
|---|---|
| What it does | Turns each slide's **speaker notes** into a voice-over with Microsoft Foundry text to speech, and saves a **narrated copy** of the deck that plays by itself (optionally an MP4 video) |
| Where it runs | On a **Windows workstation**: a command-line tool (Python 3.13) and desktop PowerPoint. No server, web app, database or service to host |
| Azure footprint | One resource group: one **Foundry resource** (kind `AIServices`, S0), one project, one role assignment. **Recommended: Speech voices only**, so no model deployment (the template's optional `gpt-4o-mini-tts` deployment is used by one non-default voice profile only) |
| Identity | **Microsoft Entra ID only.** Keys are turned off on the resource; each user needs the *Cognitive Services User* role on it |
| Data sent to Azure | The **cleaned speaker notes text** only, as SSML to the Speech endpoint of the resource's region. The deck file, its slides and images never leave the workstation |
| Data kept | On the workstation only: slide audio, a manifest, the narrated copy, the video, logs. The tool stores nothing in Azure |
| Network | **Production: private networking.** A private endpoint for the Foundry resource, public network access off, workstations reaching it over the corporate network. The template's public access (open to all networks, Entra sign-in only) is **for development only**. See warning 1: Entra sign-in through a private endpoint must be proven first |
| Cost | Pay per use, no fixed cost. About **$0.46** for a 15-slide deck (19 minutes of audio) with an HD voice; reruns of unchanged slides cost nothing |
| Deployment | Bicep templates run with the Azure Developer CLI (`azd provision`), a few minutes. Removal: `azd down --purge`. They deploy the development setup; the private-networking part is still to build |
| Status | Personal open-source project (MIT), not a Microsoft product and not supported by Microsoft. Tested offline in CI and by hand on real labeled decks |

## Findings

- **Small and self-contained.** Everything runs on the user's PC; Azure only turns text into
  audio. There is nothing to host, patch or scale.
- **No secrets anywhere.** Keys are off on the resource (`disableLocalAuth: true`); the tool signs
  in with the user's Entra ID token. The `.env` file holds names and endpoints only.
- **Protected decks stay protected.** A deck with a Microsoft Purview sensitivity label is read
  and written by desktop PowerPoint with the user's own rights; the narrated copy keeps the same
  protection (checked on a real labeled deck). The source deck is never changed.
- **Little data leaves the PC.** Only the notes text is sent, slide by slide. Unchanged slides are
  not sent again on a rerun.
- **Speech voices do the work; the model isn't needed.** Every voice profile but one, the default
  (`andrew-hd`) and the demo's included, uses Azure Speech. Only `marin-presenter` calls the
  `gpt-4o-mini-tts` model, and only when a person picks it. Deploying without the model
  (warning 2) removes a deployment, its quota and its GlobalStandard processing, and changes
  nothing in the demo.
- **Cheap to try and to remove.** No fixed cost; one command deploys or removes everything.

## Warnings

These are the points to settle with the technical team before rollout.

| # | Topic | What to check or decide |
|---|---|---|
| 1 | **Private networking (required for production)** | The Foundry resource must be deployed with a private endpoint and public network access off. The template's public access is for development only. **Blocker to clear first:** Microsoft Learn ([Speech through a private endpoint](https://learn.microsoft.com/azure/ai-services/speech-service/speech-services-private-link)) says that with the text to speech REST API, a token in the `Authorization` header works only with **All networks** access, and otherwise returns `Forbidden` or `BadRequest`; it tells you to send a resource key instead. The tool signs in with Entra ID only and the resource has keys off. **Not tested with this tool:** a proof of concept on a private endpoint decides it. If Entra sign-in fails there, the options (turn keys on and keep them in Key Vault, or switch to the Speech SDK) change the security design and need their own decision. The URL change is ready (`FOUNDRY_SPEECH_ENDPOINT`, [section 5](#5-network)) |
| 2 | **Data residency: deploy Speech only** | The template deploys `gpt-4o-mini-tts` by default (`deployTtsModel = true`) as **GlobalStandard**: its requests may be processed in any geography where the model runs (data at rest stays in the resource's geography). The tool uses it only for the `marin-presenter` profile. **Recommendation:** deploy without it ([section 7](#7-deploy)); all requests then go to the Speech endpoint of the resource's region. If someone later wants the model, check first whether a Data Zone deployment exists for it |
| 3 | **Region** | `eastus2` is the default because it offers the HD and MAI voices and `gpt-4o-mini-tts` (checked 2026-11-10). With Speech only, the region just needs the chosen voices: Dragon HD voices also run in eastus, westus2, westeurope, swedencentral, southeastasia and centralindia (same date). Check the region before deploying |
| 4 | **Workstation** | Narrating a deck, and reading a labeled one, need **Windows and desktop PowerPoint** (automated through COM). The tool needs Python 3.13; the demo launcher needs PowerShell 7, an interactive desktop session and scripts allowed by the execution policy ([section 6](#demo-launcher-each-user-who-runs-it)) |
| 5 | **Roles for many users** | The templates give the role to **one** principal (the person who deploys, `User` or `ServicePrincipal`). For a team, assign *Cognitive Services User* to an Entra group on the resource (by hand or by a small template change) |
| 6 | **Package sources** | Python packages are pinned with hashes in lock files. The repository points pip at the maintainer's approved feed; the customer points it at their own feed or PyPI ([supply-chain.md](supply-chain.md#turn-the-approved-feed-off)). The same versions and hashes apply |
| 7 | **Demo launcher updates itself from GitHub** | `scripts/Start-Demo.ps1` fetches and fast-forwards `main` from GitHub before each run (needs `git` and access to github.com). For use inside the customer, run it with `-NoUpdate`, or from an internal fork or a pinned release |
| 8 | **Local files hold deck content** | `output\<deck>\` (audio, narrated copy, video) and the demo logs (`%LOCALAPPDATA%\foundry-tts-ppt\logs\`, they name the decks) stay on the PC. Agree where outputs go and how long they are kept (`foundry-tts deck clean` deletes a deck's outputs) |
| 9 | **Videos are not protected** | An MP4 export does not carry the deck's sensitivity label: anyone with the file can watch it. The tool warns when it exports a video of an encrypted deck |
| 10 | **Preview voices** | MAI-Voice voices are in preview and have no published price; HD (Dragon) voices are generally available at $22 per million characters (eastus2 list price, 2026-11-17) |
| 11 | **Support** | No Microsoft support. The customer owns its copy (fork), its updates and its operation |

## Details

| Section | What it covers |
|---|---|
| [1. What it does](#1-what-it-does) | The user's view: commands and results |
| [2. How it works](#2-how-it-works) | Architecture, components, the steps of a run |
| [3. Data handling](#3-data-handling) | What goes where, and what is kept |
| [4. Security and identity](#4-security-and-identity) | Entra ID, role, keys, sensitivity labels |
| [5. Network](#5-network) | Endpoints the workstation calls |
| [6. Requirements](#6-requirements) | Workstation, Azure, permissions |
| [7. Deploy](#7-deploy) | Azure resources, workstation install, removal |
| [8. Run and operate](#8-run-and-operate) | Logs, costs, updates, troubleshooting |
| [9. Implementation options](#9-implementation-options) | Ways to fit it to the customer's rules |
| [10. Questions for the technical team](#10-questions-for-the-technical-team) | Checklist for the meeting |
| [11. Suggested agenda](#11-suggested-agenda) | A one-hour meeting plan |

Other pages: [getting-started.md](getting-started.md) (setup, every option, costs),
[demo.md](demo.md) (the demo launcher), [tts-tuning.md](tts-tuning.md) (voices and
pronunciation), [voice-styles.md](voice-styles.md) (styles, custom voices),
[decisions/](decisions/) (why PowerPoint is automated), [supply-chain.md](supply-chain.md).

---

## 1. What it does

A presenter already writes speaker notes. The tool reads them, cleans the presenter cues, has a
Foundry voice say them, and puts each slide's audio in a copy of the deck.

| Command | Result |
|---|---|
| `foundry-tts --text "…"` (or `--file`, a pipe) | One audio file (MP3) from text |
| `foundry-tts deck sample deck.pptx` | One slide spoken, to try a voice |
| `foundry-tts deck synth deck.pptx` | One audio file per slide with notes, and `manifest.json` |
| `foundry-tts deck narrate deck.pptx` | The above, then `<deck>.narrated.pptx` with the audio embedded |
| `… deck narrate --auto-advance` | Each slide moves on when its narration ends: a self-running deck |
| `… deck narrate --video` | Also an MP4 export of the narrated deck |
| `foundry-tts deck status` / `deck clean` | What earlier runs left, and deleting it (no Azure call) |
| `scripts/Start-Demo.ps1` | A Windows window to pick the deck and voice, narrate, and start the Slide Show |

In the narrated copy, each slide's audio is embedded (not linked), placed just off the slide,
hidden during the show, and starts by itself when the slide appears. The original deck is opened
read-only and never changed.

Notes are cleaned before they are spoken: `(Click)` becomes a short pause, emoji and quotes are
dropped, bullets become separate sentences, `10–15` is read "10 to 15". Slides without notes, and
hidden slides, are skipped. A pronunciation list fixes acronyms and product names.

## 2. How it works

```mermaid
flowchart LR
    subgraph PC["User's Windows workstation"]
        deck["Deck (.pptx)<br/>labeled or not"]
        tool["foundry-tts<br/>(Python 3.13 CLI)"]
        ppt["Desktop PowerPoint<br/>(COM automation)"]
        out["Output folder<br/>slide audio, manifest,<br/>narrated copy, MP4"]
        cli["Azure CLI sign-in<br/>(az login)"]
    end
    subgraph Azure["Customer's Azure subscription"]
        entra["Microsoft Entra ID"]
        foundry["Foundry resource (AIServices, S0)<br/>keys off"]
        speech["Azure Speech voices<br/>(HD, MAI-Voice)"]
        model["gpt-4o-mini-tts deployment<br/>(optional, not recommended)"]
    end
    deck -->|read notes| ppt
    deck -->|read notes, unlabeled decks| tool
    ppt <--> tool
    cli --> tool
    tool -->|token| entra
    tool -->|notes text over HTTPS| foundry
    foundry --- speech
    foundry -.- model
    foundry -->|audio| tool
    tool --> out
    ppt -->|embed audio, save copy, export video| out
```

### The steps of a run

1. **Read the deck.** An ordinary `.pptx` is read with `python-pptx`. An encrypted file (a
   sensitivity label or a password) is detected from its first bytes and read through desktop
   PowerPoint, read-only and without a window
   ([decision 0001](decisions/0001-read-labeled-decks-through-powerpoint.md)).
2. **Check everything first:** notes, markup, voice settings, output paths. Nothing is sent to
   Azure until the whole deck is valid.
3. **Make the audio, slide by slide.** The notes become SSML for a Speech voice (or a JSON request
   for the `gpt-4o-mini-tts` model, `marin-presenter` profile only). Long notes are split between paragraphs and the parts joined. A request
   that times out or gets HTTP 429/5xx is retried (2 times, waiting 5 s then 10 s).
4. **Skip what hasn't changed.** Each slide's entry in `manifest.json` has a hash of exactly what
   was sent; a rerun reuses the audio of unchanged slides with no Azure call. A run that stops
   resumes where it stopped.
5. **Embed the audio** in a copy of the deck through PowerPoint, set the slide timings
   (`--auto-advance`) and export the video (`--video`)
   ([decision 0002](decisions/0002-narrate-decks-through-powerpoint.md)).

### Components

| Part | What it is |
|---|---|
| `src/foundry_tts/` | The Python tool (`foundry-tts` command). Dependencies: `azure-identity`, `httpx`, `mutagen`, `python-dotenv`, `python-pptx`, `pywin32` (Windows) |
| `foundry-tts.toml` | Settings: voice profiles, pronunciation list, audio format, pauses, timings, retries, output folder |
| `.env` | The deployed resource's names and endpoints (no secrets), written from `azd` |
| `infra/` + `azure.yaml` | Bicep templates for the Azure resources, run with `azd` |
| `scripts/Start-Demo.ps1` | The demo launcher (PowerShell 7, Windows Forms) |
| `src/powershell-prototype/` | An earlier PowerShell prototype, kept as reference |

### Two voice engines

| Engine | Voices | Tuned with | Needs |
|---|---|---|---|
| `speech` (Azure Speech REST API) | HD voices (`en-US-Andrew:DragonHDLatestNeural`, the default), MAI-Voice (preview), standard neural voices | SSML: rate, pitch, style, pauses, pronunciation | Nothing to deploy: part of the Foundry resource. **Used by the default and by 6 of the 7 profiles** |
| `openai` (`/openai/v1/audio/speech`) | `gpt-4o-mini-tts` voices (`marin`, `cedar`, …) | Plain-English `instructions` on tone and pace | The model deployment. **Used only by `marin-presenter`**, when picked |

A voice **profile** in `foundry-tts.toml` picks the engine, voice and settings. Users can save
their own profiles from the demo window; its voice picker lists Speech voices only.

Without the model deployment, the `speech` profiles work as before; picking `marin-presenter`
stops before any Azure call with "FOUNDRY_TTS_DEPLOYMENT is not set; the openai engine needs
it". Remove that profile from the customer's `foundry-tts.toml` so nobody picks it.

## 3. Data handling

| Data | Where it goes | Kept where, how long |
|---|---|---|
| The deck file | Nowhere: read on the PC | Unchanged, where the user keeps it |
| Speaker notes text (cleaned) | Sent over HTTPS to the Speech endpoint of the resource's region, one request per slide (or a few for long notes) | Not stored by the tool in Azure. See the service's own data policies |
| Slide audio (MP3) | Returned by Azure | `output\<deck>\slide-NN.mp3`, until deleted |
| `manifest.json` | Local | Next to the audio: slide numbers, lengths, hashes, profile, voice |
| Narrated copy (`.pptx`) | Local | `output\<deck>\`; keeps the source deck's label |
| Video (MP4) | Local | `output\<deck>\`; **not** protected by the label |
| Logs | Console (JSON lines on stderr); the demo also writes `%LOCALAPPDATA%\foundry-tts-ppt\logs\demo-<date>.log` | On the PC; they name the decks and slides. The tool doesn't log the notes text it sends |
| Demo choices | `%LOCALAPPDATA%\foundry-tts-ppt\tuning.json` | On the PC |

The repository is public and never holds customer decks, notes or audio; `output\` is
gitignored.

## 4. Security and identity

| Topic | How it is done |
|---|---|
| Sign-in | `DefaultAzureCredential` from `azure-identity`: on a workstation, the user's `az login`. It also accepts the other sign-ins of that chain (Azure PowerShell, `azd`, managed identity, environment variables) |
| Token | Scope `https://cognitiveservices.azure.com/.default`. Speech gets `Bearer aad#<resource ID>#<token>` (the model endpoint, if deployed, a plain bearer token) |
| Keys | Turned off on the resource (`disableLocalAuth: true`). There is no key to store, rotate or leak |
| Authorization | Built-in role **Cognitive Services User** on the Foundry resource: it calls the resource's APIs and reads its settings, but cannot change or delete it |
| Resource identity | System-assigned managed identity on the resource and the project (not used by the tool today) |
| Custom subdomain | Required for Entra ID sign-in; set by the template (`fdy-tts-<token>`) |
| Sensitivity labels | Read and saved by PowerPoint with the user's rights. The tool never handles keys or decrypts files itself. A copy that comes out unencrypted is logged as a warning |
| Secrets in the repo | None. Secret scanning with push protection is on; CI checks dependency ages and hashes |
| Errors | Fail loudly: an Azure refusal stops the run with the HTTP status and message, and writes no file |

## 5. Network

All calls go out from the workstation over HTTPS (port 443). Nothing calls in.

| Setup | Foundry resource | How the workstation reaches it |
|---|---|---|
| **Development** (the template today) | Public network access, open to all networks; Entra sign-in only, keys off | Over the internet, to the regional Speech endpoint |
| **Production** (required) | Private endpoint in the customer's virtual network, public network access **Disabled** | Over the corporate network (VPN or ExpressRoute) to the private endpoint, with the private DNS zones of a Foundry resource resolvable from the PCs: `privatelink.cognitiveservices.azure.com` (the one the tool uses), `privatelink.openai.azure.com` and `privatelink.services.ai.azure.com` ([private endpoint DNS values](https://learn.microsoft.com/azure/private-link/private-endpoint-dns#commercial)) |

In production the tool calls the resource's own domain instead of the regional one. Set it in
`.env`; the voice list URL is derived from it:

```
FOUNDRY_SPEECH_ENDPOINT=https://<foundry-resource>.cognitiveservices.azure.com/tts/cognitiveservices/v1
```

This needs the Entra sign-in proof of concept of warning 1. The Foundry portal's playground (used
to try voices) also has to reach the resource, so it works only from the corporate network.

| Endpoint | Used for |
|---|---|
| `login.microsoftonline.com` | Entra ID tokens (through the Azure CLI) |
| `<region>.tts.speech.microsoft.com` | Development: speech synthesis and the voice list (regional endpoint) |
| `<foundry-resource>.cognitiveservices.azure.com` | Production: the same calls, through the private endpoint (`FOUNDRY_SPEECH_ENDPOINT`) |
| `<resource>.openai.azure.com` | Not called with Speech only. Only for the `gpt-4o-mini-tts` model (`marin-presenter`) |
| `management.azure.com` | Only when deploying with `azd` |
| Package feed (PyPI or internal) | Installing the tool |
| `github.com` | Cloning; the demo launcher's self-update (avoidable, see warning 7) |

A proxy that blocks the Bicep download breaks `azd provision`: point `azd` at the Bicep that comes
with the Azure CLI (`$env:AZD_BICEP_TOOL_PATH = "$HOME\.azure\bin\bicep.exe"`).

## 6. Requirements

### Workstation (each user)

| Need | Why |
|---|---|
| Windows 10/11 | PowerPoint automation (COM) |
| Desktop PowerPoint (Microsoft 365 apps) | Reading labeled decks, embedding audio, slide timings, MP4 export. `deck synth` alone works without it |
| Python 3.13 (`py` launcher) | The tool, installed in a virtual environment (`.venv`) |
| Azure CLI | Sign-in (`az login`) |
| PowerShell 7 | The demo launcher only (next table) |
| Rights to open the labeled decks | PowerPoint opens them as the user |
| Speakers or meeting audio | Playback |

### Demo launcher (each user who runs it)

`scripts/Start-Demo.ps1` opens Windows Forms windows: the tuning window, the voice picker, the
question about an earlier run's output, and the progress window. They need:

| Need | Why |
|---|---|
| **PowerShell 7** (`pwsh`) | The scripts declare `#Requires -Version 7.0`; the desktop shortcut starts `pwsh` |
| **STA mode** (pwsh's default) | Windows Forms needs it; each window stops with a clear message if pwsh was started with `-MTA` |
| `System.Windows.Forms`, `System.Drawing`, `Microsoft.VisualBasic` | Draw the windows; they come with PowerShell 7 on Windows, nothing extra to install |
| An **interactive desktop session** | The windows are modal forms: not as a service, a scheduled task without a desktop, or over plain SSH |
| `winmm.dll` (Windows' built-in MCI) and an audio output | Plays the voice sample; if that fails, the file opens in Windows' default audio app |
| Font `Segoe UI Symbol` | The step marks (○ ▶ ✓ ✗) of the progress window; standard on Windows 10/11 |
| Any display scaling | Sizes follow the display's DPI. The sample is played without WPF on purpose: WPF breaks the layout on scaled displays |
| Desktop PowerPoint registered in `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\powerpnt.exe` | Starts the Slide Show (`POWERPNT.EXE /S`) and **Open in PowerPoint**; Microsoft 365 installs register it there |
| Azure CLI (`az`) on the PATH, signed in | Before the window opens, the launcher checks that `az account get-access-token` gives a Cognitive Services token |
| The tool in `.venv\Scripts\foundry-tts.exe` | Otherwise the launcher stops and points to the setup guide |
| `git` and access to github.com | The self-update before each run; not needed with `-NoUpdate` (warning 7) |
| Default apps for `.mp4` and `.mp3`, and File Explorer | The **Play the video**, sample fallback and **Show in folder** buttons |
| Write access to `%LOCALAPPDATA%\foundry-tts-ppt\` | The last choices (`tuning.json`) and the daily logs |
| An execution policy that allows the scripts | A file from a ZIP download is blocked until `Unblock-File` is run; a policy set by the organization is the technical team's to change |

No admin rights, installer, or extra .NET or WPF runtime are needed. With `-SkipTuning` the
launcher shows only a file picker, which still needs Windows Forms and STA mode.

### Azure

| Need | Detail |
|---|---|
| A subscription | Where the resource group is created |
| A region with the voices | `eastus2` by default (HD and MAI-Voice voices) |
| Quota | None with Speech only (no deployment). With the model: `gpt-4o-mini-tts` GlobalStandard, capacity 1 (thousand tokens per minute) |
| Resource providers | `Microsoft.CognitiveServices` registered (and `Microsoft.Network` for the private endpoint) |
| Production network | A virtual network and subnet for the private endpoint, the private DNS zones linked to it (or forwarded from the customer's DNS), and a route from the users' PCs (VPN or ExpressRoute) |

### Permissions

| Who | Role | Scope |
|---|---|---|
| The person who deploys | Owner, or Contributor + User Access Administrator (the template creates a role assignment) | Subscription (it creates the resource group) |
| Each user | Cognitive Services User | The Foundry resource |
| Deployer tools | Azure CLI and Azure Developer CLI (`azd`) | Deployer's workstation |

## 7. Deploy

### What gets created

| Resource | Settings |
|---|---|
| Resource group `rg-<environment>` | Tag `azd-env-name` |
| Foundry resource `fdy-tts-<token>` (`Microsoft.CognitiveServices/accounts`, kind `AIServices`, S0) | Custom subdomain, keys off, system-assigned identity, public network access (**development only**) |
| Foundry project `proj-tts` | — |
| Model deployment `gpt-4o-mini-tts` (version 2025-12-15, GlobalStandard, capacity 1) | Created by default; **leave it out** (`deployTtsModel = false`, below) |
| Role assignment | *Cognitive Services User* for `AZURE_PRINCIPAL_ID`, on the resource |

Template parameters the technical team may change: `location`, `principalId` / `principalType`,
`deployTtsModel`, `ttsDeploymentSku`, `ttsDeploymentCapacity`
([infra/main.bicep](../infra/main.bicep)). Outputs are names and endpoints only.

**For production, the templates still need** a private endpoint on the Foundry resource (in the
customer's subnet), its private DNS zone records, and `publicNetworkAccess: 'Disabled'`. These
are not in the repository yet; build them after the proof of concept of warning 1, or let the
technical team deploy the resource into their own landing zone and use it as an existing resource
(below). The steps below deploy the development setup.

### Steps

**Speech only (recommended).** `infra/main.parameters.json` doesn't pass `deployTtsModel`, so the
template's default (`true`) applies. In the customer's copy, add it to the `parameters` object of
that file:

```json
"deployTtsModel": {
  "value": false
}
```

`azd provision --preview` then lists no model deployment, and the `FOUNDRY_TTS_DEPLOYMENT`
output is empty (only the `openai` engine needs it).

PowerShell (workstation), in the clone, signed in to the target tenant:

```powershell
Set-Location '<clone>'
az login
azd auth login
azd env new tts-prod --subscription '<subscription-id>' --location eastus2
azd env set AZURE_PRINCIPAL_ID (az ad signed-in-user show --query id -o tsv)
azd provision --preview     # shows what would be created; changes nothing
azd provision               # creates the resources
azd env get-values | Out-File -Encoding utf8 .env
```

Then give the role to the users (a group is easiest):

```powershell
$foundryId = azd env get-value FOUNDRY_RESOURCE_ID
az role assignment create --assignee-object-id '<group-object-id>' --assignee-principal-type Group `
  --role 'Cognitive Services User' --scope $foundryId
```

A new role assignment can take a few minutes to apply.

**Existing resource instead.** The tool works with any Foundry (AIServices) resource that has a
custom subdomain: copy `.env.example` to `.env`, fill in its resource ID and region (the OpenAI
endpoint and deployment name only if the model is used), and give users the role.

### Install on a user's workstation

PowerShell (workstation), in the clone (or an internal copy of it):

```powershell
Set-Location '<clone>'
py -3.13 -m venv .venv
.venv\Scripts\python -m pip install --require-hashes -r requirements.lock
.venv\Scripts\python -m pip install --no-deps --no-build-isolation -e .
Copy-Item '<shared location>\.env' .env       # names and endpoints from the deployment
az login
.venv\Scripts\foundry-tts --text "Hello from Microsoft Foundry."
```

The last line is the smoke test: it writes an MP3 in `output\`. Then narrate a test deck:
`.venv\Scripts\foundry-tts deck narrate .\deck.pptx --auto-advance`. The demo shortcut is in
[demo.md](demo.md#the-day-before).

### Remove

```powershell
azd down --purge
```

This deletes the resource group and purges the Foundry resource (no way back). On the PCs, delete
the clone and `%LOCALAPPDATA%\foundry-tts-ppt\`.

## 8. Run and operate

| Topic | How |
|---|---|
| Logs | One JSON line per step on stderr (`time`, `level`, `logger`, `message`, fields); `--verbose` for DEBUG. The demo keeps a daily log file in `%LOCALAPPDATA%\foundry-tts-ppt\logs\` |
| Exit codes | 0 success, 1 a known error (Azure refusal, bad setting, file problem) with its reason, 2 a wrong command line, 3 an unexpected error with its traceback in the log |
| Monitoring in Azure | The Foundry resource's metrics and cost in the portal; diagnostic settings can be added by the technical team |
| Cost | Speech: per character sent (notes plus about 14% markup), $22 per million for HD voices (eastus2 list, 2026-11-17). About $0.025 per 1,000 characters of notes; reruns pay only for changed slides. Details in [getting-started.md](getting-started.md#what-it-costs) |
| Throttling | HTTP 429 and 5xx are retried; a run that still fails resumes where it stopped |
| Updates | Pull the repository (or the internal fork), reinstall from the lock file. Dependencies are pinned with hashes and at least 7 days old |
| Voices and pronunciation | Profiles and the pronunciation list in `foundry-tts.toml`, shared by committing it to the customer's copy |
| Troubleshooting | [demo.md](demo.md#if-something-goes-wrong): sign-in expired, 401/403 (role or tenant), throttling, locked files, execution policy |

## 9. Implementation options

| Option | When | Change needed |
|---|---|---|
| **Speech voices only (recommended)** | Always, unless someone needs the `gpt-4o-mini-tts` voices | `deployTtsModel = false` in `infra/main.parameters.json`; remove the `marin-presenter` profile. Role per user or group |
| **Template as is** (with the model) | Someone wants to compare the `gpt-4o-mini-tts` voices | None; accept GlobalStandard processing (warning 2) |
| **Data Zone model deployment** | The model is wanted, with processing inside a data zone | Change `ttsDeploymentSku` if a Data Zone SKU is offered for `gpt-4o-mini-tts` in the region (not checked) |
| **Private networking (required for production)** | Always, beyond development | A proof of concept of Entra sign-in on the private Speech endpoint (warning 1), then template changes (private endpoint, DNS, public access off) or the customer's landing zone, and `FOUNDRY_SPEECH_ENDPOINT` in `.env`. Not done yet |
| **EU or other region** | Data residency or latency | `location`; check voice and model availability first |
| **Internal fork and feed** | No access to GitHub or PyPI from user PCs | Mirror the repository; set pip to the internal feed; run the demo with `-NoUpdate` |
| **Custom brand voice** | A voice of a real person | Limited-access approval and the talent's recorded consent ([voice-styles.md](voice-styles.md#2-custom-voices)) |

## 10. Questions for the technical team

- [ ] Which tenant, subscription and region? Is `eastus2` acceptable, or must the data stay in
      another geography?
- [ ] Private networking for production: which virtual network and subnet, which DNS (Azure private
      DNS zones or the customer's own), and how do users' PCs reach it (VPN, ExpressRoute)? Do we
      deploy into an existing landing zone?
- [ ] May we run the proof of concept of Entra sign-in through a private endpoint, and if it
      fails, is a resource key kept in Key Vault acceptable?
- [ ] Is a public, Entra-only development resource acceptable until then, and for how long?
- [ ] Do we agree to deploy Speech voices only (no `gpt-4o-mini-tts` model, no GlobalStandard
      processing)?
- [ ] Who deploys (Owner, or Contributor + User Access Administrator), and which Entra group gets
      the *Cognitive Services User* role?
- [ ] Do the target PCs have desktop PowerPoint, and may Python 3.13, the Azure CLI and
      PowerShell 7 be installed? What execution policy applies to scripts?
- [ ] Which package feed must pip use? May the PCs reach github.com, or do we use an internal fork?
- [ ] Where may narrated copies, videos and logs be kept, and for how long? Are MP4 exports of
      labeled decks allowed?
- [ ] Any policy on AI-generated voices (disclosure to the audience, preview voices)?
- [ ] Who owns the tool after handover: updates, voice profiles, support?
- [ ] Budget owner and any cost alert on the resource group?

## 11. Suggested agenda

| Time | Topic |
|---|---|
| 10 min | Demo: a deck narrated and played back ([demo.md](demo.md)) |
| 10 min | How it works and what data goes where (sections 2 and 3) |
| 15 min | Security, identity and network (sections 4 and 5, warnings 1 and 2) |
| 15 min | Requirements and deployment choices (sections 6, 7 and 9) |
| 10 min | Questions (section 10), owners and next steps: pilot scope, dates |
