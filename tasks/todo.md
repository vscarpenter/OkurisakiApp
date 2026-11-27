Tier: non-trivial. Phase 1 creates the project structure, both targets, and the handoff contract every later phase builds on.

# Phase 1: prove the platform

Spec: `tasks/spec.md`. Commits wait for Vinny's checkpoint approval.

- [x] Install the Engineering Playbook from kit `ae5302a` and verify it
- [x] Write `tasks/spec.md` and this plan
- [x] Scaffold `.gitignore`, `Config/`, and `project.yml`
- [x] OkurisakiKit: request format, inbox, handoff URL, and App Group, test-first
- [x] Host app: handle `okurisaki://` URLs, read and delete requests, log paths
- [x] Finder Sync extension: menu, volume registration, probes, handoff
- [x] Generate, build, and test with `xcodebuild` (build exit 0; `xcodebuild test` and `swift test` both 12 of 12; strict lint clean; both bundles signed Apple Development with hardened runtime; `codesign --verify --deep --strict` OK)
- [x] Install to /Applications and register with `pluginkit` (Vinny approved the script; it needed one fix, see `tasks/lessons.md`)
- [x] Independent review of the Phase 1 diff, plus one re-review of the fixes (see Review)
- [x] Restart Finder: not needed. Finder picked up every relaunched extension on its own. Vinny restarted it once, at 16:41:46
- [x] Manual right-click checks with Vinny, plus my disk image and forged-request checks (every result is in the ADR)
- [x] Write `docs/adr/0001-architecture.md`
- [x] Final verification: `scripts/install-dev.sh` (build with no warnings, sole registration), `swift test` and `xcodebuild test` 20 of 20, strict lint clean
- [x] Final read-only review of the changes made after the re-review, and of the ADR's claims, plus one re-review of the B1 fix (closed)
- [x] Checkpoint report. Vinny approved it, and Phase 1 is committed on `build/v1` in five commits

## Red/green evidence

All runs use `swift test --package-path Packages/OkurisakiKit`.

| Unit | Red | Green |
|---|---|---|
| `SendRequest` round trip | `cannot find 'SendRequest' in scope` | 1 test passed |
| `SendRequest` version check | Version 2 decoded with no error (synthesized `Codable`) | 2 tests passed, custom `init(from:)` |
| `RequestInbox` write, take, notFound | `cannot find type 'RequestInbox' in scope` | 5 tests passed |
| `HandoffURL` build and parse | `cannot find 'HandoffURL' in scope` | 9 tests passed |
| `HandoffURL` path guard | With the guard removed, only `okurisaki://send/extra?…` failed | Guard restored, 9 tests passed |
| `AppGroup` identifier checks | `cannot find 'AppGroup' in scope` | 12 tests in 4 suites passed |

First attempt at red failed for the wrong reason (SwiftPM refuses an empty target), so each unit starts from an empty source file.

## Assumptions

- `dev.vinny.okurisaki` is the host's full bundle ID. The extension is `dev.vinny.okurisaki.finder`, and the App Group is the Team ID followed by `.dev.vinny.okurisaki`.
- Phase 1 uses AppKit for the windowless host. SwiftUI arrives with the settings window in Phase 2.

## Resuming From Here

Phase 1 is approved and committed on `build/v1` (Nov. 26, 2026). At the checkpoint Vinny accepted the ADR and approved the AGENTS.md gotcha change. He also accepted forged requests for version 1 with no request signing.

- Done: all Phase 1 code, the manual checks, the ADR, every review, and the verification before the commits. Implementation notes are distilled into `tasks/lessons.md` and the ADR.
- Next: Phase 2, destinations and settings, once Vinny says go. Before Phase 3, run the two untested forged-request cases in the ADR's Open items.
- Carried into Phase 2:
  - The install script's launch-and-quit step changes once the host shows a first-launch window (final review N4).
  - Menu titles need a private log marking once they're destination names (first review N5).
  - Recheck the sidebar icon with the extension off and Finder restarted.
- Blockers: none. The ledger `tasks/implementation-notes.md` is distilled but still on disk, because my command sandbox denies `rm`. It stays out of the commits until Vinny deletes it.
- Needs decision: none.

## Review

Independent read-only review of the Phase 1 diff, Nov. 26, 2026: 1 BLOCKING, 5 SHOULD-FIX, 7 NIT.

| Finding | Disposition |
|---|---|
| B1: `xcodebuild test` re-signs the app with test-host entitlements (read exception for `/`) and registers it | Fixed. The scheme no longer builds the app for the test action; the extension logs whether it runs from /Applications; the install script fails unless the installed copy is the only one registered. The copy under manual test was checked first: pid 74075 from /Applications, sandbox and App Group only, sole registration. Re-review: closed. |
| S1: no code path for `showExtensionManagementInterface` or `isExtensionEnabled` | Fixed. "Edit Destinations…" logs the enabled state and opens the pane. The "start syncing" alert gets a manual off and on toggle. |
| S2: `take` follows symbolic links, trusts a mismatched ID, has no size cap | Fixed test-first: `openat` with `O_NOFOLLOW`, regular files only, 16 MB cap, ID check. Red showed all four accepted and the linked inbox deleting a file elsewhere. |
| S3: no test for delete-on-decode-failure or a literal v1 file | Fixed with two characterization tests. They passed on first run, as expected. |
| S4: install doesn't stop a running extension | Fixed: `pkill -x OkurisakiFinder`. |
| S5: script not executable | Fixed. Vinny ran `chmod +x`; the mode is now `-rwxr-xr-x`. |
| N1: parser accepts extra query items, fragments, user info, ports | Fixed test-first with a round-trip guard, which replaced the path check. |
| N2: trailing slash on folder sources | Confirmed by the 16:52 clicks: folders arrive as `~/Desktop/Photos/`. Recorded in the ADR for the Phase 3 copy engine; Phase 1 only logs. |
| N3: `containerUnavailable` can't fire on macOS | Doc comment corrected. |
| N4: an action's thread check traps before it logs | Accepted. Crash reports get checked after the manual pass. |
| N5: title logged public; host redacts whole error in Release | Deferred to Phase 2, when labels become user data. |
| N6: volume count overcounts; no external-volume path check | Fixed both. |
| N7: relative paths and timing in the script | Covered by the B1 registration check. |

Re-review of the B1 fix, the nonisolated extension, and the S2 and N1 fixes: B1 closed, S2 and N1 closed (re-probed with forged inputs), and no defect found in the threading change, which is still unexercised until a click on the new build. Seven NITs:
- Fixed: the first `WatchedFolders` update now runs on the main queue; stale threading comment; the read is capped at the limit plus one byte; `errno` is captured inside the closure; two characterization tests (replay, folder at the request path). The package now passes 20 of 20.
- Skipped: logging the entitlement itself. The ADR quotes `codesign` output for the exact pid instead.
- Recorded in `tasks/lessons.md`: `xcodebuild test` no longer compiles the app, so run `build` before each commit.

Final review of the changes after the re-review and of the ADR's claims: 1 BLOCKING, 2 SHOULD-FIX, 7 NIT.
- B1, valid: the ADR said no prompt fired for a forged write, so the gap was real. But `tccd` allowed a Full Disk Access check for the shell at 18:30:42.109, through Rex, so the test couldn't prompt. My log query cut off the line. Fixed: retests from Rex and Terminal were inconclusive too, because both have Full Disk Access. A retest from Script Editor, which doesn't, was refused by macOS with no prompt at 21:35:19, and the ADR now says so. Re-review: closed, with all times and pids confirmed in the log. Its follow-ups, all fixed:
  - S1: the ADR now excludes Okurisaki's own team and says one app was tested.
  - S2: the ADR names two untested cases (a third-party app, and a tool claiming the group under another signature) to run before Phase 3, and states the two limits from the plan's validator.
  - S3: the lessons now quote the persisted `AUTHREQ_ATTRIBUTION` and `AUTHREQ_RESULT` lines. The reviewer found 0 `AttributionChain` lines because macOS had already dropped those Info-level lines, which I confirmed. Script Editor's lesson now warns that it's an Apple app.
  - N1 to N4: long sentences split, the "found app sharing" quote made exact, `tccd` added to the ADR's evidence list, and the recorded denial noted.
- S1, fixed: 11 folders, not 12; the 16:41:14 click logged no "Handed off" line.
- S2, fixed: the OneDrive row now cites Vinny's report.
- N1, fixed: the folder-open error comes from the captured `openError`. 20 of 20, lint clean.
- N2, declined: the provenance line, not a process count, is the guard, and a count could fail before Finder relaunches the extension.
- N3, declined for now: the fixed waits fail safe. A poll waits for a real spurious failure.
- N4, deferred to Phase 2: launching and quitting the host in `scripts/install-dev.sh` must change once the host shows first-launch UI.
- N5 and N6, fixed: the sidebar result is softened with a Phase 2 recheck, and the read result states its scope.
- N7, fixed in `tasks/lessons.md` and the ADR: crash reports move to `Retired`. The AGENTS.md gotcha "Finder Sync menus never appear in /Applications" now contradicts the ADR. Changing AGENTS.md needs Vinny's OK.
