# Tune the voice

How to make the narration sound better: find a voice (`foundry-tts voice list`) and try it by ear
in the Foundry playground, keep what
works as a **profile** in `foundry-tts.toml`, fix how words are said with the **pronunciation
list**, and shape the text with a little **markup**.

## 1. Find a voice

Every Azure Speech voice the resource offers can be used, not only the ones in the shipped
profiles: put its name in a profile's `voice`, or pass it with `--voice`. `voice list` asks the
resource for them (over a thousand; an Azure call, free) and prints one per line: the name to use,
gender, family, status (`GA` or `Preview`) and the styles it knows (what `style` / `--style` take):

```powershell
.venv\Scripts\foundry-tts voice list --language en-US
.venv\Scripts\foundry-tts voice list --language en-US --family MAI-Voice --search narrator
.venv\Scripts\foundry-tts --text "Welcome to Contoso." --voice en-US-Grant:MAI-Voice-2.1 --style narrator
```

| Option | Keeps the voices… |
|---|---|
| `--language` | of a locale (`en-US`) or a language (`en`: every `en-*` locale) |
| `--gender` | `female`, `male` or `neutral` |
| `--family` | of a family: `"Dragon HD"`, `"Dragon HD Omni"`, `MAI-Voice` or `standard` (case ignored) |
| `--search` | with that text in their name, styles, personalities or scenarios (`Grant`, `narrator`) |
| `--json` | (not a filter) every detail as JSON, for scripts |

The demo's tuning window shows the same list behind **Pick…** ([demo.md](demo.md)). Preview
voices run only in some regions; the list is the one of your resource's region, so what it shows
runs there.

## 2. Try voices in the playground

Foundry portal → **Text to speech** ([aka.ms/foundry-text-to-speech](https://aka.ms/foundry-text-to-speech))
→ **Open in playground**. Paste a real paragraph of your notes and compare voices.

| Playground | Voice name in a profile (or `--voice`) |
|---|---|
| Voice **Ava**, Model **Dragon HD Latest** | `en-US-Ava:DragonHDLatestNeural` |
| Voice **Ava**, Model **Dragon HD Omni** | `en-US-Ava:DragonHDOmniLatestNeural` |
| Voice **Harper**, Model **MAI-Voice-2.1** (preview) | `en-US-Harper:MAI-Voice-2.1` |
| A standard voice | `en-US-AvaMultilingualNeural` |

The playground's **Call service** tab shows the SSML it sends. Save it to a file and use it as is:

```powershell
.venv\Scripts\foundry-tts --ssml .\tuned.xml --out .\tuned.mp3
```

## 3. Profiles

A profile is a named set of voice settings in `foundry-tts.toml`. `--list-profiles` shows them
(`*` marks the default, set in `[defaults] profile`):

```powershell
.venv\Scripts\foundry-tts --list-profiles
.venv\Scripts\foundry-tts --file .\notes.txt --profile harper-narrator
```

| Profile (shipped) | Engine | Voice and settings |
|---|---|---|
| `andrew-hd` (default) | speech | Andrew, Dragon HD: a male voice, same price and markup support as Ava |
| `ava-hd` | speech | Ava, Dragon HD: a female voice |
| `ava-hd-steady` | speech | Ava, Dragon HD, `temperature = 0.6`, `rate = "-5%"` |
| `harper-narrator` | speech | Harper, MAI-Voice-2.1, `style = "narrator"` |
| `marin-presenter` | openai | `marin`, presenter `instructions` |
| `HarperVoice` | speech | Harper, MAI-Voice-2-Flash (saved from the demo's tuning window) |
| `Cal_1st_choice` | speech | Brian, Dragon HD Omni, `style = "Cheerful"` (saved from the demo's tuning window) |
| `2026-12-01_Deck_settings` | speech | Brian, Dragon HD Omni, `style = "Cheerful"`, `rate = "0.96"` (saved from the demo's tuning window) |

Add your own:

```toml
[profiles.andrew-calm]
engine = "speech"
voice = "en-US-Andrew:DragonHDOmniLatestNeural"
style = "calm"
temperature = 0.7
```

| Setting | Engine | What it does |
|---|---|---|
| `engine` | both | `speech` (Azure Speech voices) or `openai` (the `gpt-4o-mini-tts` deployment) |
| `voice` | both | Speech voice name, or an openai voice: alloy, ash, ballad, coral, echo, sage, shimmer, verse, marin, cedar |
| `language` | speech | SSML language (default `[speech] language`) |
| `style` | speech | `<mstts:express-as style>`. MAI Harper, Grant, Sage: `narrator`, `educational`, `audiobook`; HD voices: `calm`, `confident`, `excited`, … ([voice-styles.md](voice-styles.md#styles)). The names a voice knows aren't checked |
| `rate`, `pitch` | speech | `<prosody>`. Rate: a multiplier `"1.2"` (0.5 to 2, `1` is normal, as in the Foundry playground), `"-5%"`, `"slow"`. Pitch: `"+2st"`, `"-10Hz"`, `"+10%"`, `"low"` |
| `volume` | speech | `<prosody volume>`: an absolute `"80"` (0 to 100; 100, the loudest, is normal), a relative `"-10"` or `"+5%"`, or `"soft"`, `"loud"`, … |
| `temperature` | speech, HD voices only | 0 to 1; lower is steadier from slide to slide (default 1.0 for Dragon HD) |
| `instructions` | openai | Plain-English direction of tone, pace and emotion |

Each setting has an option that overrides the profile for one run: `--voice`, `--language`,
`--style`, `--rate`, `--pitch`, `--volume`, `--temperature`, `--instructions`. A value that starts
with `-` needs the `=` form (`--rate=-5%`, `--volume=-10`). A profile, or an override, that sets
something its engine or voice doesn't support (temperature on a MAI-Voice voice, `style` on the
openai engine, a rate like `slower` or `3`, a volume of `120`) is refused before anything is sent
to Azure.

To tune by ear on a real deck, use the demo's tuning window ([demo.md](demo.md#the-tuning-window)):
it changes these settings in boxes, with sliders for rate, pitch and volume like the playground's
Tuning panel, speaks one slide with them (`foundry-tts deck sample`), and saves the result as a
new profile (`foundry-tts profile save <name>`).

### Compare profiles

Repeat `--profile`: the same text goes to each, one file each, named after the profile.

```powershell
.venv\Scripts\foundry-tts --file .\notes.txt --profile ava-hd --profile harper-narrator --profile marin-presenter --out .\compare
```

## 4. Pronunciation list

The `[lexicon]` table of `foundry-tts.toml` says how to read a word or an acronym. It applies to
every profile: speech voices get `<sub alias="…">`, the openai engine gets the replacement text.
Matches are whole words and case-sensitive (`AKS` matches, `MAKS` and `aks` don't).

```toml
[lexicon]
AKS = "A K S"
SaaS = "sass"
"Q&A" = "Q and A"
```

For a deck's own words, keep a separate file with a `[lexicon]` table and add it with
`--lexicon .\deck-words.toml`; its entries win over the settings file's.

## 5. Markup in the text

| Write | Effect |
|---|---|
| `// note to self` (a whole line) | Not spoken |
| `[pause 1s]`, `[pause 750ms]`, `[pause 1.5s]` | A pause (at most 20 s); the openai engine gets "..." instead |
| A new paragraph (new line) | A pause of `[speech] paragraph_break_ms` (400 ms) |
| `[excited] Great news!`, `[laughter]` | Left as is: HD voices read a style or sound effect in brackets as a tag (full list: [voice-styles.md](voice-styles.md)) |

Stress (`*word*`) isn't offered: Azure's `<emphasis>` works on three standard voices only, none of
the HD or MAI voices.

Speaker notes read from a deck (`foundry-tts deck synth`) are also cleaned of presenter cues:
`(Click)` becomes a pause, emoji, bullets and quotes are dropped, `10–15` is read "10 to 15". See
[getting-started.md](getting-started.md#5-narrate-a-decks-speaker-notes).

## 6. What each voice family honors

The docs and the service disagree, so this was measured on 2026-11-11 (eastus2) by comparing
audio lengths: an 8 s `<break>`, a `<sub>` with a long alias, `<prosody rate="-40%">`.

| Family | Pauses (`<break>`) | Pronunciation (`<sub>`) | Rate (`<prosody>`) | Volume (`<prosody>`) | Temperature |
|---|---|---|---|---|---|
| Dragon HD | Yes | Yes | Yes (docs say no) | Yes | Yes |
| Dragon HD Omni | Yes (docs say no) | Yes | Yes (docs say no) | Not measured | Yes |
| MAI-Voice | **Ignored**: the tool sends none and warns about `[pause]` | Yes | Yes | Yes | Refused |
| Standard | Yes | Yes | Yes | Yes | Refused |

Volume and the rate multiplier were measured on 2026-11-23 with WAV output of the same sentence:
`volume="20"` made the audio 19 to 23% as loud (RMS) and `rate="1.5"` made it 55 to 66% as long,
in every family measured.

Styles were accepted by all families; whether they change the delivery is for your ear.
Listen to the result: the service may change, and these checks only measured length.

## 7. Other levers

| Lever | How | Starting point for slides |
|---|---|---|
| Steadiness | `temperature` on an HD profile | 0.5–0.7 |
| Pronunciation (HD) | In hand-written SSML: `parameters="enhancePronunciation=true"` on `<voice>`, `<say-as interpret-as="characters">`, `<phoneme>` (Dragon HD, not Omni) | Acronyms and product names |
| Language | `language` or `--language fr-FR` with a voice of that language; `<lang xml:lang>` in hand-written SSML | Decks that mix languages |
| Audio format | `[speech] output_format` (e.g. `audio-48khz-192kbitrate-mono-mp3`), `[openai] response_format` | 24 kHz mono MP3; 48 kHz for video |
| Text | Write notes for the ear: full sentences, symbols spelled out ("percent", "and"), numbers as they should be said | — |

`--save-ssml` writes the SSML the tool sent next to the audio, as a starting point for a
hand-written file.
