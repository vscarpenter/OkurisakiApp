Tier: non-trivial. Phase 3 adds a package library, file operations that must never overwrite, notifications, and changes to the host's launch path.

# Phase 3: the copy engine

Spec: `tasks/spec.md`. Vinny approved Phase 3 end to end on Nov. 27, 2026, including the checkpoint commits on `build/v1`. Pushing still needs his approval. The Phase 2 plan and review record are in commit `f096ef7`.

- [x] Write `tasks/spec.md` and this plan
- [x] Dashboard for Phase 3
- [ ] Finder naming check with Vinny, in `build/manual-test/naming`. Moved to Phase 4's pre-publish gate
- [x] `CopyEngine` library and test target in the package
- [ ] `CopyNamer`, test-first (done), then adjusted to Finder's rules (waits on the naming check)
- [x] `CopyEngine`: copy, collisions, destination problems, item failures, links, packages, placeholders, volume, and names, test-first
- [x] `CopySummary`, test-first
- [x] `RequestInbox.sweep` and the validator's broken-link fix, test-first
- [x] Timing: a same-volume clone and 5 GB into a temporary disk image
- [x] exFAT, FAT32, and HFS+ in temporary disk images. This found and fixed a race that let two batches replace each other's copies on exFAT and FAT32
- [x] Host: copy each validated request, notify, reveal on click, sweep at launch, no window on a notification launch
- [x] Host: settings note when notifications are off, the guide's privacy line, and Info.plist usage text
- [x] Generate, build, test, lint, and install
- [x] `docs/manual-test.md` and `scripts/make-test-fixtures.sh`. The auto-mode classifier blocked my run of the script, so Vinny runs it as the checklist's second step. He ran it on Nov. 27 at 08:44 Central, and every item came out right: the 255-byte name, `locked.txt` at `000`, `Read Only` at `555`, 1,000 files in `Many`, and the deny-delete ACL on `Shared`
- [x] ADR and lessons
- [x] Independent review, fixes, and one re-review of any BLOCKING fix
- [ ] Manual checklist with Vinny. Moved to Phase 4's pre-publish gate, run on the 1.0.0 release build
- [x] Checkpoint report and commits

## Before manual tests

Vinny removes the STATIC FILES and BLOG POSTS destinations, because they point at real folders. Phase 3 copies for real, and the kickoff keeps copy tests out of his folders.

## Red/green evidence

All runs use `swift test --package-path Packages/OkurisakiKit`.

| Unit | Red | Green |
|---|---|---|
| `CopyNamer` | `cannot find 'CopyNamer' in scope` | 7 tests in 1 suite passed |
| `CopyEngine` | `cannot find type 'CopyEngine' in scope` | 29 tests in 2 suites passed |
| `CopySummary` | `cannot find type 'CopySummary' in scope` | 6 tests in 1 suite passed |
| `RequestInbox.sweep` | `value of type 'RequestInbox' has no member 'sweep'` | 18 inbox tests passed |
| Validator: a broken link counts as found | `Expectation failed: validated.sources == [link]` | 66 tests in 9 suites passed |
| A destination that disappears partway | `Expectation failed: report.failed == paths(Array(items[1...]))`, after a first red that was only the missing case | 40 tests in 5 suites passed |
| Locks, ACLs, and read-only folders (from the review) | 5 new tests in `CopyPermissionTests` failed: the rename refused locked and deny-delete items, read-only folders failed with `EACCES`, and a failed folder of locked files left 9 items. After lifting the protections, a locked folder still failed as `notPermitted`, because cloning applies the lock before filling the folder | With the non-cloning retry on `EACCES` or `EPERM`, 46 tests in 6 suites passed in 3 of 3 runs, and the volume suite passed |
| A destination problem's title gives the count | `destinationProblems` failed for each problem after the assertion change | 46 tests in 6 suites passed |
| exFAT and FAT32: two batches at once | `Expectation failed: copies.count == 2 * count`, on exFAT in 3 of 3 runs and on FAT32 in 1 of 3. HFS+ passed | With the placeholder claim, 3 tests passed on all three file systems in 5 of 5 runs |

`OtherVolumeTests` runs with `OKURISAKI_VOLUMES=1`. Its collision and exclusive-rename tests passed before the fix, because one batch alone was safe. They pin down behavior, so they aren't red/green evidence.

Timing, with `OKURISAKI_TIMING=1`: 5 GiB copied in 0.01 seconds on the same volume, a clone, and in 1.86 seconds into a sparse APFS disk image on the same SSD. The run took 8.7 seconds, mostly writing the source. Free space was 385 GiB before and after, and no image stayed mounted.

The engine suite passed 8 runs in a row, so the two-batch race test isn't flaky. A one-run mutation that swapped the exclusive rename for a plain `rename` failed 5 tests with 10 issues: the collision, the source already in the destination, the race, the normalization collision, and the long name. The source was restored byte for byte.

## Assumptions

- On Nov. 27, 2026, at 3:30 PM Central, Vinny approved Phase 3 without the naming check or the manual checklist. I read that as accepting Phase 3 as built. Both checks move to the gate before publishing version 1, against the 1.0.0 release build, because that build copies real people's files.
- "I approve the full build" covers Phase 3 through its checkpoint commits, not Phase 4.
- Batches may run at the same time. The exclusive rename keeps names safe, and queueing isn't in the spec.
- Clicking a notification opens the destination folder in Finder. It doesn't select the copied items, because the kickoff asks to reveal the destination.

## Resuming From Here

- Done: everything except Vinny's checks. That covers the package and host work, the other-volume tests, ADR 0002, the lessons, and the independent review with its re-review. All suites, the strict lint, the build, and the install pass. Nothing is committed yet.
- Next: Phase 4, the release with Sparkle. The Phase 3 checkpoint commits are on `build/v1`. The naming check and `docs/manual-test.md` run before publishing, on the 1.0.0 release build, and `CopyNamer` follows the naming results if they differ.
- On Nov. 27 at 08:48 Central, Vinny said all four steps were done. The fixture script had run, and the Finder menu listed three destinations. The other two checks hadn't run:
  - `naming/to` hadn't changed since I made it at 00:59.
  - The app's log showed three copies all day, all of one photo, `root.jpg`: one to a destination named Photos, then two to Inbox. The second Inbox copy launched the app and made `root 2.jpg`.
  - No checklist item was sent, Archive was empty, and the Archive, Read Only, and Inner destinations weren't in the menu. So nothing from the checklist is recorded as passing.
- Blockers: the naming check and the manual checklist, both Vinny's.
- Needs decision: the forged-request cases (dashboard Q14) and the Phase 1 ledger, `tasks/implementation-notes.md` (Q15).

## Side task: the app icon (Nov. 27, 2026)

Vinny asked whether `assets/Okurisaki-logo.png` could be the app icon. It can. `App/Assets.xcassets/AppIcon.appiconset` holds all 10 macOS sizes, drawn on Apple's 824-in-1024 continuous-corner grid with a soft shadow. XcodeGen's preset already sets `ASSETCATALOG_COMPILER_APPICON_NAME` to `AppIcon`, so `project.yml` is unchanged. The build ships `AppIcon.icns` and `Assets.car`, and `NSWorkspace.icon(forFile:)` shows the icon on macOS 27.2 with no gray tile.

- [x] Icon set, generate, build, and check the installed app's icon
- [x] Checkpoint commit, with the Phase 3 commits

The landing page lives in its own repo, `~/Projects/okurisaki.com`, and records its own state there.

## Review

A read-only reviewer reviewed the diff on Nov. 27, 2026. It had the kickoff, the spec, the plan, both ADRs, and `AGENTS.md`, not my summary. Its verdict was "needs changes," with no path that overwrites or deletes a user's file.

| Finding | Severity | Outcome |
|---|---|---|
| Locked items and folders whose ACL denies deleting fail to copy and leave a hidden copy behind | BLOCKING | Fixed. The engine lifts the lock and ACL for the rename and puts them back, and cleanup clears them first. Five new tests went red first |
| Read-only folders fail to copy when cloning | BLOCKING | Fixed. A folder that fails with `EACCES` or `EPERM` gets a second try without cloning |
| ADR 0001's forged-request cases didn't run before Phase 3 | IMPORTANT | Waiting on Vinny, as dashboard Q14. The default moves them to Phase 4's Developer ID test, and ADR 0002 records that |
| A destination problem's title drops the item count | IMPORTANT | Fixed. The spec records the changed assertion |
| No test forces a rename failure other than a taken name, and folder and package collisions run only on other volumes | IMPORTANT | Added an APFS folder and package collision test. Declined the forced rename failure, because nothing triggers one reliably without a test seam. The locked-folder cleanup test covers the hard cleanup path |
| A folder holding a named pipe fails with "(error 45)" | NIT | Recorded in ADR 0002 as a known limit |
| `errno` read inside a log call, and an unchecked placeholder removal | NIT | Fixed |
| `~/Library/CloudStorage` is missing from the privacy hint | NIT | Declined. I haven't verified which setting governs File Provider access, so the hint could point at the wrong place |
| The usage text says "from," but a destination there prompts too | NIT | Fixed to "to and from" |
| `CopyEngineTests.swift` is over 400 lines | NIT | Fixed. The permission tests moved to `CopyPermissionTests.swift` |
| Each batch blocks a shared thread | NIT | Recorded in ADR 0002 as a known limit |
| A launch with saved window state might show no window (unverified) | Risk | Fixed. The host checks `launchUserNotificationUserInfoKey`, which marks only a notification launch |

The re-review of the fixes found nothing BLOCKING. Both fixes held in its own probes, including a file with both a lock and a deny-delete ACL, and a destination with an inherited ACL. It raised:

| Finding | Severity | Outcome |
|---|---|---|
| A folder that fails with a real permission error gets the second, non-cloning pass, so a failing copy can take twice as long, and a nearly full disk can report "not enough space" | IMPORTANT | Recorded in ADR 0002. Avoiding it means walking every folder before copying, which slows the common case to speed up a failure |
| Two more `errno` reads inside log calls | NIT | Fixed. `restore` returns the first error |
| The spec lacked rows and stubs for locks, ACLs, and read-only folders | NIT | Fixed |
| A copy of a deny-delete folder keeps the ACL, so it can't go to the Trash | NIT | Recorded in ADR 0002, and check 23 compares it with Finder's copy |
| The ACL is lifted from every item that has one, not only after a failed rename | NIT | Declined. The restore puts it back, and lifting after a failure needs a second retry path in the claim loop |
| The locked-file tests don't check that the source stays locked | NIT | Fixed |
| Whether macOS 27 sets `launchUserNotificationUserInfoKey` for a click on this kind of notification | Unverified | Manual check 13 decides. If the key is missing, settings opens beside Finder, which is harmless |

The reviewer's scratch builds, about 200 MB, are in the system temp folder as `review-build` and `review-probe-build`. Its cleanup was denied, so they wait for Vinny.

Final verification on Nov. 27, 2026, at 01:49 Central: strict lint clean, `swift test` with 66 and 46 tests passing, `xcodebuild build` and `test` passing, and `scripts/install-dev.sh` leaving one registration, from /Applications.
