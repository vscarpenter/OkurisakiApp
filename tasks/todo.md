Tier: non-trivial. Phase 0 sets the architecture, the handoff contract, and the repo layout for every later phase.

# Phase 0: read, verify, and plan

Source: `docs/kickoff.md`. Output: `docs/plan.md`. Phase 0 writes no app code and makes no commits.

- [x] Check the toolchain with `sw_vers` and `xcodebuild -version`
- [x] Read the Engineering Playbook (`~/Projects/EngineeringPlaybook`) for standards and repo setup
- [x] Verify claims against the macOS 27.2 SDK header, shipping extensions, and System Settings strings on this Mac
- [x] Run sandbox probes in the session scratchpad: distributed notification with `userInfo`, and file metadata access
- [x] Research Finder Sync behavior on Apple's forums and in open-source projects
- [x] Research sandbox IPC, App Group identifiers, and the URL scheme handoff
- [x] Finish `docs/plan.md` and run the vinny-voice verification pass
- [x] Check all 14 forum citations, plus the GitHub sources and Apple's notification docs
- [x] Deliver the closing report and stop at the checkpoint

## Assumptions

- Minimum macOS is 27.0, per the kickoff's default.
- `.dashboard/` stays out of commits.
- Plan questions 3 to 8 use the defaults stated in `docs/plan.md`. Vinny approved the plan on Nov. 26, 2026, without changing them.

## Review

Verification for this documentation task: every claim cites a local check, an SDK file, or a source I checked. All 14 forum links returned the cited text or a paraphrase that holds. Five citations were corrected after that check. The voice pass is clean: no dashes in prose, no banned words, and long sentences are either split or verbatim quotes.

## Resuming From Here

Done: everything checked above. `docs/plan.md` holds the claim verdicts, architecture, handoff choice, layout, test plan, and open questions. The sandbox probe source is in the session scratchpad under `probe/` for reuse in Phase 1.

Approved: Vinny approved `docs/plan.md` at the Phase 0 checkpoint on Nov. 26, 2026.

Next: commit Phase 0 to `main`, create `build/v1`, then present the Engineering Playbook merge plan for approval before writing it. Phase 1 starts after that.

Blockers: Phase 1 signing needs the bundle ID prefix and the Team ID (plan questions 1 and 2).
