# 0003: Stop the project at the demo

- **Date:** 2026-12-10
- **Status:** accepted
- **Issue:** #61

## Context

The tool was built and shown to the customer: their business team liked the narrated,
self-running decks. Every voice comes from a Microsoft Foundry resource in Azure, and the
customer's IT team will not deploy Azure resources. The production design (private endpoint,
public access off) was also still to be proven
([technical-overview.md](../technical-overview.md), warning 1).

## Options

| Option | For | Against |
|---|---|---|
| A. Stop and wrap up | Nothing to deploy against the IT decision; the work stays reusable | No rollout for the business team |
| B. Add an engine that runs without Azure | Removes the blocker; only the text-to-speech step changes | Not asked for; local voices sound worse than the HD voices that were liked; needs its own evaluation and the customer's agreement |
| C. Host the voices elsewhere (another tenant or provider) | Keeps the HD voices | The customer's data would leave for a service its IT has not approved |

## Decision

Option A, by the owner. The project is wrapped up with a summary for people
([project-wrap-up.md](../project-wrap-up.md)) and a reuse guide for developers and AI coding
assistants ([reuse-guide.md](../reuse-guide.md)). Option B stays documented as a recipe there.

## Consequences

- No new features; `main` is the reference. The repository stays public, MIT.
- The development Azure environment was removed and its Foundry resource purged (`azd down
  --purge`, 2026-12-10). The local outputs of the customer's decks are to be deleted
  ([project-wrap-up.md](../project-wrap-up.md#4-close-out-checklist)).
- A restart, for this customer or another, starts from the wrap-up page's *What a restart needs*.
