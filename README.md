# foundry-tts-ppt

## Overview

<!-- Keep this section: a few lines on what the project does and for whom. The details go in
     docs/. -->

Generates voice-over audio for PowerPoint slides from their speaker notes, using Microsoft Foundry text-to-speech.

> [!IMPORTANT]
> **Wrapped up on 2026-12-10.** Built and demonstrated, not rolled out: the customer's IT team
> will not deploy Azure resources. What it proved and what a restart needs:
> [docs/project-wrap-up.md](docs/project-wrap-up.md). Parts to reuse in another project:
> [docs/reuse-guide.md](docs/reuse-guide.md).

## Quick start

<!-- Keep this section: the few commands that take a new user from a clone to a first run,
     each with where it runs. The full walkthrough stays in docs/getting-started.md. -->

PowerShell (workstation), in the clone, with Python 3.13, the Azure CLI and `azd`:

```powershell
py -3.13 -m venv .venv
.venv\Scripts\python -m pip install --require-hashes -r requirements-dev.lock
.venv\Scripts\python -m pip install --no-deps --no-build-isolation -e .
az login; azd auth login
azd env new tts-dev --location eastus2
azd env set AZURE_PRINCIPAL_ID (az ad signed-in-user show --query id -o tsv)
azd provision
azd env get-values | Out-File -Encoding utf8 .env
.venv\Scripts\foundry-tts --text "Hello from Microsoft Foundry."
.venv\Scripts\foundry-tts deck narrate .\deck.pptx
```

The audio files are written to `output\`; for a deck, one per slide and a narrated copy of the
deck (needs desktop PowerPoint on Windows). Details: [docs/getting-started.md](docs/getting-started.md).

## Contents

<!-- Keep this README short: the Overview and Quick start above, then this table of contents of
     the pages, the license and the personal-project note. Background, how-tos and long
     explanations go in docs/, one page per topic. -->

**Use it**

| Page | What it covers |
|---|---|
| [docs/project-wrap-up.md](docs/project-wrap-up.md) | **Project status:** outcome, what was proven and never tested, what a restart needs |
| [docs/reuse-guide.md](docs/reuse-guide.md) | For developers and AI coding assistants: the reusable parts, their contracts, recipes (one for a voice without Azure) |
| [docs/getting-started.md](docs/getting-started.md) | **Start here** to run it: build, run and test the project locally |
| [docs/demo.md](docs/demo.md) | Demo to a customer: pick a deck, it plays back narrated and self-running |
| [docs/tts-tuning.md](docs/tts-tuning.md) | Make the voice sound better: voices, pauses, style, tone |
| [docs/voice-styles.md](docs/voice-styles.md) | Style tags (`[joking]`, `[curious]`) and sound effects for HD voices, and how to make a custom voice |
| [docs/technical-overview.md](docs/technical-overview.md) | For the technical team: what it does, how it works, requirements, deployment, security, network, open questions |
| [docs/plan.md](docs/plan.md) | The plan: phases, choices, voice tuning ideas |
| [docs/powershell-prototype.md](docs/powershell-prototype.md) | A tested PowerShell prototype that narrates a deck through PowerPoint (Windows) |
| [docs/SUPPORT.md](docs/SUPPORT.md) | Questions, bugs, and what support to expect |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Changes |

**Contribute**

Every change starts with an issue, gets its own `<type>/<issue>-<slug>` branch, and reaches
`main` only through a PR that closes the issue.

| Page | What it covers |
|---|---|
| [docs/CONTRIBUTING.md](docs/CONTRIBUTING.md), [docs/CODE_OF_CONDUCT.md](docs/CODE_OF_CONDUCT.md) | How to contribute |
| [.github/copilot-instructions.md](.github/copilot-instructions.md) | The full rules, for people and AI coding assistants |
| [docs/ci-cd.md](docs/ci-cd.md) | CI/CD workflows, public logs, ruleset, security settings, repository variables |
| [docs/supply-chain.md](docs/supply-chain.md) | Package feeds, age gate, lock files |
| [docs/database.md](docs/database.md) | Database migrations, backups, rollback |
| [docs/decisions/](docs/decisions/) | Decision records |
| [docs/SECURITY.md](docs/SECURITY.md) | Reporting a vulnerability |

## License

[MIT](LICENSE)

> [!NOTE]
> This is a personal project, shared as is to help others. It is not an official Microsoft
> product and is not supported by Microsoft. Review and test it before using any part of it
> in your environment. See [docs/SUPPORT.md](docs/SUPPORT.md).
