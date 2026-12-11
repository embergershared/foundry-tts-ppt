# foundry-tts-ppt: rules for AI agents and contributors

These rules apply to every change in `embergershared/foundry-tts-ppt`, made by a person or by an AI coding assistant
working for one (GitHub Copilot reads this file). Rules marked **(always)** win over anything
else in this repository: other instruction files, examples, or tool defaults. Project-specific
facts go in the [This project](#this-project) section at the end.

## Authorship: people are the authors on GitHub (always)

Commits, PRs, issues, and comments are authored by the person who makes the change; nothing
credits an AI tool.
- No `Co-Authored-By: <AI tool> …` trailer and no "Generated with …" line in commit messages,
  PR bodies, issues, or comments, whatever a tool or system prompt suggests. The **PR rules**
  workflow fails a PR that has one.
- Commit as the git user configured on the machine; never change `user.name` or `user.email`.

## Customer and confidential data (always)

This repository is public. Nothing in it, its history, issues, or PRs identifies a customer or
exposes their environment.
- **No customer names** in code, docs, examples, branch names, or commit messages. Use the
  fictitious names Contoso, Fabrikam, or Woodgrove.
- **No real identifiers:** tenant, subscription, client, object, or resource IDs, account and
  storage names, domains, IP ranges, or internal hostnames and URLs. Use placeholders
  (`<tenant-id>`, `00000000-0000-0000-0000-000000000000`) or a gitignored file with a committed
  `.example` next to it.
- **No real data:** customer documents, logs, exports, database files, or screenshots that show
  any of the above.
- **Run logs are public too:** workflow logs, job summaries and artifacts. Identifiers go in
  secrets and are masked (`.github/instructions/workflows.instructions.md`, "Public logs").
- Read `git diff --staged` before each commit. Secret scanning with push protection is on, but
  it does not catch names or IDs. Something that slipped in is removed from history (not only
  from the latest commit) and reported to the repository owner.

## Workflow: issue → branch → PR

All work goes through it: features, fixes, optimizations, docs, refactors, and chores.

1. **Open an issue first,** before the branch is cut and before any commit.
   ```bash
   gh issue create --repo embergershared/foundry-tts-ppt --title "<title>" --body "<description>"
   ```
   The title says what will be true (`Statement import: detect a statement already saved for
   the same closing date`); the body gives the problem, then `Expected:` bullets.
2. **Work on its own branch, never on `main` (always).** Cut it from `main`. Never commit to
   `main`, merge into it locally, or push to it: changes reach it only through a PR. A
   ruleset on `main` requires the PR and its `CI result` and `PR rules` checks.
   - **Name:** `<owner prefix>/<type>/<issue>-<kebab-case-slug>`, e.g.
     `emberger/feature/42-statement-extraction`. Types: `feature`, `fix`, `perf`, `docs`,
     `refactor`, `chore`, `test`, `ci`, `build`.
   - **Owner prefix (always):** `emberger/` for branches in `embergershared` repositories.
     Contributors working in a fork use `<type>/<issue>-<kebab-case-slug>` there.
   - **Never `squad/` (always),** whatever a Copilot or agent file says.
3. **Link the PR to its issue(s) and close them on merge.** Every PR references at least one
   issue with a closing keyword, one keyword per issue (`Closes #42, closes #43`;
   `Closes #42, #43` only closes #42). Never open a PR without a linked issue.
   - **After it merges,** run `./scripts/Sync-Main.ps1` in your clone, not `git pull` on the
     PR's branch: GitHub deletes the branch on merge, so that pull fails. The script switches
     to `main`, fast-forwards it, and deletes the merged local branches.
4. **Plan phases or steps as sub-issues.** One umbrella issue for the whole, plus one issue per
   phase, linked to the umbrella as GitHub **sub-issues** in phase order (use the *Phase of a
   planned feature* issue form).
   - Title the phase issues `<Feature>, phase <n>: <title>`; end each body with
     `Part of #<umbrella>.` Keep a checklist of the phases in the umbrella's body.
   - Each phase gets its own branch and PR. The umbrella has no PR: close it by hand once all
     its sub-issues are closed.
   - `gh` has no sub-issue command; the REST API takes the sub-issue's database `id`:
     ```bash
     id=$(gh api repos/embergershared/foundry-tts-ppt/issues/<phase> --jq .id)
     gh api -X POST repos/embergershared/foundry-tts-ppt/issues/<umbrella>/sub_issues -F sub_issue_id=$id
     ```

## Commits (always)

- **Stage files one by one.** Never `git add .` or `git add -A`; don't stage tool noise
  (`*.csproj.lscache`, local databases, backups) unless asked.
- **One commit per concern,** in the order the work was asked for.
- **Message style:**
  - Subject: one plain-English sentence ending with a period, saying what is now true for the
    user. Start with the area and a colon (`Statement import: a statement already saved for
    the same closing date is detected.`) or with `Added`/`Fixed`. No `type:` prefix.
  - Then a blank line and `Refs #<issue>` (`Refs #72, #73` for several). A small follow-up
    commit may instead end its subject with `(#43)` and have no body.
  - Body, wrapped at about 115 characters: a short paragraph on the problem or why, then `-`
    bullets of what changed, by area (class or page names, API routes, migrations).
  - End with `Tests: …` (what the new tests cover) and `Checked …` (what was seen in the
    running app or on a copy of the data).
- **PR body:** `Closes #<issue>`, then `## What`, `## Database` (only when the schema
  changed), and `## Tests` (see `.github/pull_request_template.md`).

## Secrets and dependencies

- **Never commit, log, echo, or document secrets,** never put them in IaC outputs, and never
  pass them on a command line. Use environment variables, user-secrets, or a key vault; keep
  `.env` gitignored with `.env.example` as the template.
- **Don't read live `.env`, `.env.*`, `config.env`, or other secret files.** Learn the variable
  names from `.env.example` / `.env.sample` / `.env.template`.
- **Approved package feeds only.** NuGet only from the feed in `nuget.config`; Python only via
  `--index-url https://packagefeedproxy.microsoft.io/pypi/simple/`. Never add nuget.org or PyPI
  fallbacks: fail closed and report when a package or version can't be verified. Where that
  feed can't be reached, a contributor switches the source instead (see
  `docs/supply-chain.md`, "Turn the approved feed off"); the age gate and hashes still apply.
- **Package age gate: 7 days.** Any new package version, GitHub Action release, or base image
  must have been published at least 7 days ago. Python dependencies are locked with hashes by
  `scripts/lock_requirements.py`; NuGet uses lock files (`packages.lock.json`). CI checks every
  locked version with `scripts/check_package_age.py`, and Dependabot waits 7 days too.

## Safety

- **Ask before real-world side effects:** deploys, `azd up`/`azd down`, live orders, data loads,
  account or tenant changes, starting containers on a server. Previews, plans, and dry-runs
  (`azd provision --preview`, `--dry-run`, what-if) are fine without asking.
- **Azure:** verify the tenant, subscription, environment and region before any command that
  changes Azure. Workflows sign in through OIDC (workload identity federation), never with a
  stored secret.
- **Don't report success without evidence.** A command's exit code alone is not proof; say
  "implemented, not verified" until it has been checked.

## How to work

- **Ask when something material is unclear** (scope, design, anything destructive) rather than
  guessing. For routine choices on longer tasks, decide, log the decision in the PR or in
  `docs/decisions/`, and keep going.
- **Fail loudly.** When something fails, stop and explain; never retry silently or turn a
  failure into a success-shaped fallback.
- **Follow the existing code.** Read the relevant module and its tests first and match their
  patterns. Keep changes to what was asked; no speculative abstractions. Don't add a new
  formatter, linter, package manager, test runner, framework, or runtime version unasked.
- **Code lives in `src/`.** Application and library code goes under `src/` (one folder per
  app, package or project, e.g. `src/App/`, `src/worker/`); tests in `tests/`, tooling in
  `scripts/`, docs in `docs/`, repository config at the root. A project that doesn't follow it
  moves through its own issue and PR, not as a side change of other work.
- **Don't hand-edit vendored, generated, or tool-owned files;** append-only logs stay
  append-only.
- **No magic numbers.** Put settings in config, and read config and environment variables in
  one place.
- **Logging:** structured logging, never `print`/`console.log` for diagnostics. Standard levels
  only (DEBUG/INFO/WARNING/ERROR); never a custom level like VERBOSE.
- **Docs:** update the matching docs (README, `docs/`, runbooks), `docs/CHANGELOG.md`, and this
  file in the same change when behavior, config, or a convention changes. `README.md` stays short:
  an Overview (a few lines on what the project does and for whom), a Quick start (the few
  commands from a clone to a first run), then a table of contents, the license and the
  personal-project note at the bottom. Background, how-tos and long explanations go in
  `docs/`, one page per topic, linked from it.
- **Microsoft and Azure docs:** look them up with the Microsoft Learn MCP tools first; say so
  when falling back to another source.

## Testing and verification

- **Run the checks yourself before calling work done** (build, tests, lint, type checks). A bug
  fix comes with a regression test that would have caught it.
- **Don't rerun the whole test suite after every edit.** Run the targeted tests for what
  changed, then go to the real check (run the app, a preview). Mention known failing tests
  instead of iterating on them unasked.
- **Check new work in the running app before opening a PR.** Run it, walk the changed screens
  or endpoints, and report what was seen.
- **Test the branch fully before the PR is created (always):** a clean build, the full test
  suite once, lint and type checks, the in-app check, and the database checks below when the
  schema changed. New behavior has tests. The PR body says what was run and what was seen,
  and names anything not verified.
- **Use the project's own environment** (`.venv`, the repo's scripts), never the system Python
  or global tools.

## Database schema changes (always)

Every change to a database's schema or stored data shape (table, column, index, constraint,
key, or a data migration) gets a migration path, a backup before it runs, and a way back.
`docs/database.md` has the procedure and `scripts/db/` the scripts.
- **Scripted, never by hand:** EF Core migrations (`scripts/db/Invoke-EfMigration.ps1`), or the
  project's own mechanism. Never alter a database by hand.
- **Backup first** of any database holding real data (local dev data included), named with a
  timestamp and the reason: `scripts/db/sqlite_backup.py backup <db> --reason card-history`
  writes `<name>_Backup_<yyyyMMdd_HHmmss>_before-card-history.db` (WAL-safe) and checks it.
- **Way back:** a `Down` migration or rollback script, plus restore-from-backup steps, tested
  on a copy.
- **Additive first.** Split a destructive change (drop, rename, type narrowing) into steps: add
  the new shape, copy the data, switch the code, drop the old shape later. Ask before any
  change that can lose data.
- **Test the migration** on a copy of the real database (row counts and key data before and
  after, then the app on it), on an empty database, and on an older backup.
- **On failure,** stop, roll back or restore the backup, check the app works, and report.
  Never leave a database half-migrated.
- **Shared databases:** check whether other worktrees, branches, or services use the same
  database before applying.
- **PR body:** a `## Database` section with the migration name, what it changes, additive or
  destructive, the backup command, the rollback steps, and how it was tested.

## Shell, editor, and commands

- **PowerShell is the default shell (always).** Give PowerShell-ready commands.
- **Label where each command block runs:** PowerShell (workstation), SSH on `<host>`, SSH on
  `<container>`, or Browser. Include the `Set-Location`/`cd` it needs and the `ssh …`/`exit`
  that moves between shells.
- **nano is the editor on Linux and macOS (always);** never `vi`/`vim`. Prefer no editor at
  all (`sed -i`, `read -rsp` for secrets); when a file must be edited by hand, use `nano` and
  give its keys (save Ctrl+O Enter, exit Ctrl+X).

## Communication

- **Explain in simple terms.** Summarize with short tables; keep the details in files and link
  them.

## This project

Text-to-speech narration for PowerPoint decks with Microsoft Foundry

- **Status: wrapped up on 2026-12-10** (built and demonstrated; not rolled out because the
  customer's IT team will not deploy Azure resources, decision `docs/decisions/0003-stop-at-the-demo.md`).
  Start with `docs/project-wrap-up.md` (outcome, proven and untested, restart paths) and
  `docs/reuse-guide.md` (reuse map with Azure/Windows needs, contracts not to break, the recipe to
  add an engine that needs no Azure). New work still goes through an issue and a PR.

<!-- Add what an agent can't learn quickly from the code: build and run commands, the
     architecture in a few lines, domain terms, where logs go, and known gotchas. -->

- **Tool:** `src/foundry_tts/` (Python 3.13), the `foundry-tts` command: text (`--text`, `--file`,
  `--ssml`, or a pipe) → audio file; `foundry-tts deck synth deck.pptx` → one audio file per
  slide + `manifest.json` (`deck_synth.py`; `deck.py` reads slides with `python-pptx`,
  `powerpoint.py` through PowerPoint COM for labeled decks; `notes.py` cleans presenter cues;
  `speak.py` builds, splits and sends the requests); `foundry-tts deck narrate` → a narrated
  copy (`deck_narrate.py`, `powerpoint.narrate`: PowerPoint embeds the audio, which must be set to
  start after the slide appears, not on click; `--auto-advance` sets slide timings, `--video`
  exports an MP4). Reruns reuse a slide's audio when its manifest hash (audio format + request
  bodies) is unchanged. `manifest.json` is written only when every slide is done; meanwhile
  `manifest.partial.json` lists the slides made so far (rewritten after each), so a run that
  stops is resumed by the next one, and its entries win over the older manifest's (issue #43).
  `engines._send` sends every Azure request, again after a timeout, a lost connection or HTTP
  429/5xx (`[http] retries`, `retry_wait_seconds`, doubled each try); tests stub `engines.sleep`
  (autouse `waits` fixture in `conftest.py`). `output_names.py` names what the deck commands write: PowerPoint saves
  and opens only paths up to 259 characters (`[deck] max_path_chars`), even with Windows long
  paths on, and cuts a longer name without an error, so long deck names are shortened. Every
  output name goes through `output_names.deck_name`: Windows drops trailing spaces and dots from
  a folder's name and refuses device names (`CON`, `NUL`, ...), so a path built from the raw
  `Path.stem` can point to a folder that doesn't exist (issue #39). Never use `deck_path.stem`
  for an output name.
  `foundry-tts deck sample` speaks one slide (`deck_synth.sample_slide`); `foundry-tts deck
  status|clean` (`deck_outputs.py`, no Azure call) report as JSON what earlier runs left in the
  deck's output folder (`none`, `complete`, `stopped`) and delete it: only the files the deck
  commands write (manifests, `slide-NN.*`, the narrated copy and video in that folder), never the
  sample or any other file, the narrated copy first so a locked one leaves the audio to resume
  from. `foundry-tts profile
  list|check|save` print JSON for scripts (`profile save` appends `[profiles.<name>]` as text, so
  the file's comments stay); `foundry-tts voice list` (`voices.py`, `engines.list_speech_voices`)
  lists the voices the resource offers from Speech's `/cognitiveservices/voices/list` (`--json` for
  scripts; `[speech] voices_endpoint_template`). `cli.py` (options, flow; `OVERRIDES` are the profile settings with a
  `--<name>` option), `config.py` (the only reader of `foundry-tts.toml` and the `FOUNDRY_*`
  variables / `.env`, and the only writer of `foundry-tts.toml`), `engines.py` (REST calls with
  `httpx`), `profiles.py` (voice profiles, voice families and what each honors),
  `markup.py` (`//` comments, `[pause 1s]`, the pronunciation lexicon), `ssml.py`,
  `audio_file.py`, `logs.py` (JSON lines on stderr).
- **Engines:** `speech` (Azure Speech REST, SSML, `Bearer aad#<resource ID>#<Entra token>`) and
  `openai` (`gpt-4o-mini-tts`, `/openai/v1/audio/speech`). Entra ID only: the resource has keys
  off.
- **Infra:** `infra/` (Bicep) + `azure.yaml`, run with `azd`. Region `eastus2` (has the HD and
  MAI voices and `gpt-4o-mini-tts`). `azd provision --preview` is free to run; ask before
  `azd provision` or `azd down`. Set `AZURE_PRINCIPAL_ID` first or no role is assigned. Where the
  Bicep download is blocked: `$env:AZD_BICEP_TOOL_PATH = "$HOME\.azure\bin\bicep.exe"`.
- **Setup and checks:** see `docs/getting-started.md` (`.venv`, `pip install --no-deps
  --no-build-isolation -e .`, ruff, pytest). Tests are offline (`httpx.MockTransport`, fake
  token). Test decks come from `tests/decks.py` (synthetic Contoso, no real content);
  `tests/test_powerpoint.py` is opt-in (`FOUNDRY_TTS_POWERPOINT_TESTS=1`, Windows + PowerPoint);
  in CI the COM steps run on `tests/fake_powerpoint.py`.
- **Demo:** `scripts/Start-Demo.ps1` (runbook `docs/demo.md`) first brings the clone to an
  up-to-date `main` (`scripts/DemoUpdate.psm1`; started from a worktree or after an update it runs
  the main clone's launcher; uncommitted changes to `foundry-tts.toml`, where the tuning window
  saves profiles, go along to `main` (`$CarriedFiles`), any other uncommitted change stops it;
  `-NoUpdate` skips it; tested by `tests/scripts/Test-DemoUpdate.ps1` on scratch repositories), so
  the demo never runs a stale branch. It then opens the tuning window
  (`scripts/DemoTuning.psm1`, Windows Forms; `-SkipTuning` for a plain file picker), runs `deck
  narrate --auto-advance` from the repository's folder and starts the copy with `POWERPNT.EXE /S`.
  It reads results from stdout: the deck commands write only their result's path there, `deck
  status|clean` and the profile commands only JSON (logs on stderr), so keep it that way. Before
  narrating, `Resolve-EarlierOutput` asks `deck status`; when a run left output it asks Resume,
  Delete and restart (`deck clean` first) or Cancel (`Show-EarlierOutputDialog`), in the window
  on **Narrate** and with `-SkipTuning` in `Start-Demo.ps1`. Every tool call goes through
  `Invoke-FoundryTts`, which streams the stderr JSON lines to the console (`Format-ToolLogLine`)
  and appends them unchanged to `%LOCALAPPDATA%\foundry-tts-ppt\logs\demo-<yyyyMMdd>.log`
  (`Set-DemoLog`); the launcher's own steps use `Write-DemoLog` (same JSON shape, logger `demo`),
  never bare `Write-Host`. Window buttons run inside `Invoke-WindowAction`, so a failure lands in
  the status line and the log. The tool exits 1 on a `TtsError` and 3 (`EXIT_UNEXPECTED`) on any
  other exception, logged as one ERROR line with its traceback (`cli.main`): never let a bare
  traceback reach stderr. The window repeats no voice
  rule: it asks `profile list` what each voice accepts and `profile check` whether a choice is
  valid, and passes settings as `--<name>=<value>` (a value like `-5%` would read as an option).
  Its **Pick…** button reads `voice list --json` once and opens a voice picker (`Show-VoicePicker`;
  sizes scaled by `DeviceDpi / 96`). Rate, pitch and volume have sliders (`$script:Sliders`): the
  box is the value, the slider only writes into it and follows it (`ConvertTo-SliderText` /
  `ConvertFrom-SliderText`).
  After **Narrate**, a progress window (`Show-NarrateProgressWindow`, not modal) follows the run:
  `Update-NarrateProgress` moves its steps on the tool's own log messages (`$script:ProgressMessages`:
  "Deck read.", "Slide audio saved.", "Manifest saved.", ...), so renaming one of those messages, or
  the fields read with it, breaks the window: `test_narrate_logs_the_steps_the_demo_progress_window_follows`
  guards them. When the run is done, `Complete-NarrateProgressWindow -Actions (Get-NarratedActions …)`
  adds the buttons that open the results (Slide Show, PowerPoint, video, folder); a failing action
  says why in the status line, never ends the launcher. `Invoke-FoundryTts` reads the tool's output with a `Process` and async line reads, and
  runs `-OnWait` meanwhile, so windows repaint during long steps (PowerPoint, a video export).
  Its logic is tested by `tests/scripts/Test-DemoTuning.ps1` (local, not in CI); its last choices
  stay in `%LOCALAPPDATA%\foundry-tts-ppt\tuning.json`. It plays the sample with MCI
  (`winmm.dll`), never a WPF `MediaPlayer`: creating one makes a DPI-unaware process DPI-aware,
  and on a scaled display the window's text then overflows its layout (issue #29).
- **Real decks are confidential:** never copy one, its notes, file name or audio into the repo,
  an issue, a PR or a commit. Read one only locally (`FOUNDRY_TTS_ACCEPTANCE_DECK`).
- **Prototype:** `src/powershell-prototype/` narrates a deck through PowerPoint COM (Windows);
  reference behavior for phases 3 to 5 of `docs/plan.md`.
