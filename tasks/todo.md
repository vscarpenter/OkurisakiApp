Tier: non-trivial. Phase 2 adds a persisted file format, new public package API, two windows, and changes in both targets.

# Phase 2: destinations and settings

Spec: `tasks/spec.md`. Vinny approved Phase 2 up front on Nov. 26, 2026, including the checkpoint commits on `build/v1`. Pushing still needs his approval. The Phase 1 plan and review record are in commit `c5ac024`.

- [x] Write `tasks/spec.md` and this plan
- [x] Dashboard for Phase 2
- [x] OkurisakiKit: `Destination` and `DestinationStore`, test-first
- [x] OkurisakiKit: `RequestValidator`, test-first
- [x] Extension: menu from the store, missing destinations disabled, bookmark probe, private titles, probes removed
- [x] Host: destinations model, settings window, main menu, activation policy
- [x] Host: first-launch guide and launch behavior
- [x] Host: validate requests against the store; `okurisaki://settings` opens settings
- [x] `scripts/install-dev.sh`: no window on its launch, explicit destination. AGENTS.md commands marked verified
- [x] Generate, build, test, lint, and install (build with no warnings; `xcodebuild test` and `swift test` 39 of 39; lint clean; sole registration; extension pid 10745 from /Applications; the install's launch opened no window)
- [x] Manual checks with Vinny (below)
- [x] Independent review, fixes, and one re-review of any BLOCKING fix
- [x] Re-checks with Vinny on the final build (below)
- [x] ADR and lessons
- [x] Final verification: 58 tests in 9 suites under `swift test` and `xcodebuild test`, strict lint clean, no source newer than the installed build, and a sole registration from /Applications
- [x] Checkpoint report and commits

## Manual checks

Test destinations live under `build/manual-test/` in the repo.

| Check | Criterion | Result |
|---|---|---|
| The guide appears on first launch, shows the extension state, and updates after a trip to System Settings | 7 | Pass, Vinny reports. Done set `FirstLaunchGuideFinished`. The logs can't confirm the live update: Finder's extension, pid 10745, built menus at 22:15:35 and 22:19:36, so it never relaunched. The other extension processes started near the host's open panels |
| Add with the button and by dragging; adding a listed folder selects its row | 3 | Pass, Vinny reports. The store gained posts, Inbox, Archive, and Photos; an open panel closed at 22:19:02 |
| Rename in place, then right-click in Finder: the new label shows with no Finder restart | 3, 4 | Pass. "files" became "STATIC FILES" in the store, and Finder was never restarted |
| Reorder by dragging and from the keyboard; the Finder menu follows | 3, 4 | Pass, Vinny reports |
| Remove with the button and the Delete key | 3 | Pass, Vinny reports. Archive left the store, and its folder stayed on disk |
| A missing destination is flagged in settings and disabled in Finder | 3, 5 | Pass. At 22:20:10 the bookmark resolved into the Trash and the menu had 1 disabled item. Vinny's screenshot shows Photos grayed out, so the disabled state survives Finder's copy |
| "Edit Destinations…" brings settings to the front | 6 | Pass, Vinny reports. At 22:15:38 the host got the URL and called `SetFrontProcess` |
| A click logs a validated request with the destination's label | 8 | Pass. 22:15:30 and 22:19:40, each valid with label, path, and source logged |
| A destination renamed while the host is quit: is it enabled in Finder? | 9 | Yes. At 22:19:36 the extension resolved the bookmark for Photos, renamed to Photos 2, and kept it enabled. The host's stored path was still the old one until 22:19:40, so the extension did it alone. The host was running then, not quit, but the menu never asks the host. The Nov. 27 re-check didn't isolate the quit case (below) |

Re-checks on the final build, Nov. 27, with the host from /Applications and extension pid 64657:

| Re-check | Result |
|---|---|
| Rename without Return, then Cmd-W, then right-click | Pass. The store saved Archive as "NEW NAME" at 00:37:42, and a Send To click at 00:38:01 went to "NEW NAME" |
| Backspace a name to empty, then click another row | Pass, Vinny reports. No saved name is blank or one letter |
| The cursor stays put mid-name, and a trailing space survives until the next letter | Pass, Vinny reports |
| Rename a folder with the host quit, then right-click | A nearby case passed, not the one asked for. The host quit at 00:38:14. Vinny's right-clicks at 00:40:02 and 00:40:11 came before the rename, since neither menu checked a second bookmark. The host relaunched at 00:41:54 with Inbox renamed, and its launch refresh updated the path. The 00:42:15 menu kept Inbox enabled. Inbox was renamed back at 00:43:14, and the host followed at 00:43:24. The extension working alone with the host quit is still unobserved |

Also seen on Nov. 27: `Photos 2` was back in `build/manual-test` by 00:43:22, and the 00:43:32 menu had no disabled items. A click at 00:38:01 named a file inside the OneDrive folder, though `AGENTS.md` says Finder Sync menus never appear there. How the click reached that file is unknown. Requests went to STATIC FILES and BLOG POSTS, which point at Vinny's real folders. Nothing was copied, because Phase 2 only validates.

Also seen: `open` on the running app with no window brought settings back (22:18:25, reopen event, then foreground). A Security "should not be called on the main thread" performance warning appeared twice (22:13:41 and 22:18:13). `tccd` shows the host's requests just before each were for `kTCCServiceAccessibility` (22:13:40, 22:13:41, 22:18:12, and 22:18:13), which Okurisaki never asks for. They come from AppKit's text input starting up (`IMKClient` chosen at 22:18:13.168) when a text field gets focus. The UI didn't hang. Files don't copy yet, by design: Phase 2 validates and logs each request, and the copy engine is Phase 3.

## Red/green evidence

All runs use `swift test --package-path Packages/OkurisakiKit`.

| Unit | Red | Green |
|---|---|---|
| `DestinationStore` editing and file | `cannot find type 'DestinationStore' in scope` | 31 tests in 5 suites passed |
| `RequestValidator` rules 3 to 5 | `cannot find 'RequestValidator' in scope` | 37 tests in 6 suites passed |
| `Destination.isInTrash` | `type 'Destination' has no member 'isInTrash'` | 39 tests in 7 suites passed |
| Review fixes: move before a moved item, file rules, version 0, relative source | 48 tests, 8 issues: both move expectations, all 4 file-rule cases, and both relative-source expectations | 55 tests in 8 suites passed (with the library) |
| `DestinationLibrary` | `cannot find 'DestinationLibrary' in scope` | 55 tests in 8 suites passed |
| Re-review: a folder with a blank name | 56 tests, 1 issue: `Caught error: .unreadable` | 58 tests in 9 suites passed |
| Re-review: `LabelDraft` | `cannot find 'LabelDraft' in scope` | 58 tests in 9 suites passed |

The version 1 format tests passed on their first run, since they pin existing behavior. Renaming the bookmark key in `Destination` for one run failed exactly those two tests, while `saveThenLoadRoundTrips` still passed. The source was restored byte for byte.

## Assumptions

- Labels needn't be unique, because Phase 1 showed `tag` survives Finder's copy of the menu.
- A folder counts as already listed when its standardized path, with symbolic links resolved, matches.
- The guide's "Done" flag lives in the host's own defaults, not the App Group, because only the host reads it.

## Resuming From Here

- Done: Phase 2 is built, installed, reviewed, and committed on `build/v1`. Nothing is pushed. All 9 manual checks pass, and so do three of the four re-checks. The fourth passed a nearby case instead (see Re-checks). Final verification: 58 tests in 9 suites under both test commands, strict lint clean, the installed build matching the source, and a sole registration.
- Next: Vinny reads the Phase 2 closing report, and Phase 3, the copy engine, starts when he says so. Before Phase 3 copies anything, remove the STATIC FILES and BLOG POSTS destinations, because they point at real folders.
- Open: the quit-host check (quit the host, rename a destination's folder, then right-click before reopening the host). The OneDrive click at 00:38:01. The sidebar icon recheck, which needs a Finder restart.
- Blockers: none. The ledger `tasks/implementation-notes.md` is still on disk, uncommitted, until Vinny decides what to do with it.

## Review

Reviewer: a read-only agent given the kickoff request, `tasks/spec.md`, `docs/plan.md`, the ADR, and `AGENTS.md`. Verdict: needs changes, with no BLOCKING findings.

Should-fix findings, all fixed:
1. A rename typed without Return was probably lost on close or quit. The row now saves as it's typed and shows the stored name when editing ends. Vinny's re-check passed on Nov. 27.
2. A failed Start Fresh showed nothing. The notice now shows the failure, and the file loads again either way.
3. `move` before one of the moved items sent them to the end. The anchor is now found first, test-first.
4. The no-overwrite rule had no test. It moved into the kit as `DestinationLibrary`, with 7 tests.
5. Host error logs printed paths publicly. The host now uses `Logger.failure`, like the extension: domain and code public, description private.
6. No test pinned the version 1 format. Two do now, and a one-run mutation showed they catch a renamed key.

Nits fixed: the guide logs picker failures. Requests pass validation before bookmarks refresh. `add` follows folder links, keeps `/private`, and skips packages. Relative sources count as missing. Load rejects duplicate IDs, relative paths, blank labels, and version 0. Boundary, list-order, and custom-label tests are in. The empty-state overlay lets drops through. A 29-word sentence is split. The main menu installs in `applicationWillFinishLaunching`, so a URL launch has it.

Nits declined or answered:
- The main-thread warning traces to AppKit's text input checking `kTCCServiceAccessibility`, not to Okurisaki code (see Manual checks).
- The guide's Add Folder with an unreadable file: no file exists at first launch, and settings explains the problem. Declined.
- Criterion 7's evidence is corrected and rests on Vinny's report.
- Criterion 9 with the host quit: the 22:19:36 result shows the extension doesn't need the host. The Nov. 27 re-check didn't isolate that case, so it stays an open item in the ADR.
- `AGENTS.md`: the Commands update falls under Vinny's Phase 2 approval. It gets its own commit, so it's easy to drop.
- No manual rows for a corrupt or newer file: the library's tests cover the logic. The notice itself isn't checked by hand, to avoid touching Vinny's live file.

Re-review of the fix diff, by the same reviewer. Verdict: needs changes.
- BLOCKING: clearing a name with Backspace saved each shorter name, so "Inbox" ended as "I". Fixed test-first with `LabelDraft`: the row captures the name when the field gains focus, and a blank field saves that name back. Its one re-review accepted it (below).
- Should-fix: a folder whose name is only spaces got a blank label, and the next load rejected the whole file. `add` now falls back to the path. Fixed test-first.
- Should-fix: this section claimed two re-checks that hadn't happened. Both read as pending until Vinny ran them on Nov. 27.
- Nits fixed: `add` returns only IDs that exist after a failed save. A 29-word test comment is split. The main-thread note cites only the Accessibility requests the log still holds.
- Not done: Escape doesn't cancel a rename. It didn't before this phase's row rewrite either, and the spec doesn't ask for it.

Re-review of the BLOCKING fix: accepted, with no new blocker.
- Should-fix: the row's wiring had no runtime evidence, and no extension was running. The install ran again (sole registration, extension pid 64657 from /Applications), and Vinny's re-checks now include Backspace to empty, which passed.
- Nits fixed: Return starts a fresh rename from the saved name, and closing a window ends editing. Two long comment sentences are split.
- Declined: a second place to capture the name, in `onChange(of: draft)`. Focus always arrives before the first keystroke, the reviewer agrees, and a second capture point could hold a stale name.
