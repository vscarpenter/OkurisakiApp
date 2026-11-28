# Spec: MIT license and README

Vinny asked for both on Nov. 27, 2026: "Let's add a MIT license and create a README.md for folks visiting the repo." The kickoff planned the MIT license for when the repo went public, and it went public that evening. The Phase 4 spec and plan are in commit `9646912`.

## Goal

Give people who find the public GitHub repo what they need: what Okurisaki does, where to get it, how to turn it on, what it can't do, how to build it, and the terms for using the code.

## Inputs and outputs

- Inputs: the app's sources and UI strings, `docs/kickoff.md`, `docs/plan.md`, ADRs 0001 to 0003, `AGENTS.md`, `tasks/lessons.md`, and the live site's copy on okurisaki.com.
- Outputs: `LICENSE` and `README.md` at the repo root.

## Constraints

- Every fact in the README matches the code, the docs, or the site, and the claim ledger in `tasks/todo.md` names the source.
- The README names no price and doesn't call the app free, matching the site's rule that price is undecided.
- The kickoff asks the README to explain the name in one line and link okurisaki.com (`docs/kickoff.md:13-14`). Phase 4 of the kickoff lists what it covers: what the app does, installing, enabling the extension, troubleshooting, and known limits (`docs/kickoff.md:126`).
- ADR 0001 asks the README to list iCloud Drive and OneDrive as known limits and to document that requests aren't signed (`docs/adr/0001-architecture.md:115,117`).
- vinny-voice governs all prose.
- No build or install runs during this task. A build registers a second copy of the Finder extension beside Vinny's installed release (`tasks/lessons.md`).

## Edge cases

- A builder with the downloaded release installed: `scripts/install-dev.sh` replaces an app with the same bundle ID and leaves any other app at that path alone.
- A builder who sets `OKURISAKI_BUNDLE_ID`: the `pluginkit` check uses their bundle ID plus `.finder`.
- A builder without an Apple Development certificate can't sign the build, so the README lists one as a requirement.

## Out of scope

- A contributing guide, a changelog, and CI, which the kickoff's Phase 4 also lists. Vinny asked for two files.
- The name line and site link in the About window, which the kickoff asks for and the app doesn't have yet.
- Any code change.

## Acceptance criteria

1. `LICENSE` holds the standard MIT text with "Copyright (c) 2026 Vinny Carpenter".
2. `README.md` covers what the app does, the name, the download and its requirement, getting started with the extension, using it, privacy, troubleshooting, known limits, building from source, the project layout, releases, and the license, including Sparkle's.
3. Every factual claim in the README has a source in the claim ledger.
4. Every repo path and relative link in the README exists, and every URL returns 200.
5. The vinny-voice verification pass is clean.
6. A reviewer in a fresh context reads the README against its sources, and its findings are resolved.

## Verification plan

This is a documentation change, so it has checks instead of test stubs.

- Criterion 1: compare `LICENSE` with the MIT text.
- Criteria 2 and 3: the claim ledger in `tasks/todo.md`.
- Criterion 4: a script that resolves every relative link and backticked repo path, plus `curl` on each URL.
- Criterion 5: the vinny-voice greps for dashes, banned words, long sentences, passive voice, pivots, and slop.
- Criterion 6: the review record in `tasks/todo.md`.
- The kickoff's Phase 4 "done" test, a clean clone that builds by following the README, isn't run in this task, for the reason in Constraints.
