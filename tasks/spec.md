# Phase 2 spec: destinations and settings

Source: `docs/kickoff.md` (Phase 2), the approved `docs/plan.md`, and `docs/adr/0001-architecture.md`. The Phase 1 spec is in git history.

## Goal

Replace Phase 1's two hardcoded destinations with real ones that Vinny manages in a settings window. The Finder menu reads them on every right-click, so a change in settings shows up with no Finder restart. A first-launch guide walks through enabling the extension.

The kickoff's definition of done: the store's unit tests pass, and a change in settings shows up in the Finder menu. If Finder needs a restart to pick up changes, say so and propose a fix.

## Inputs and outputs

- `destinations.json` in the App Group container, format version 1: `{ "version": 1, "destinations": [{ "id", "label", "path", "bookmark" }] }`. The host writes it atomically. The extension only reads it. Each ID is unique, each path is absolute, and no label is blank. A file that breaks one of those rules, or claims a version below 1, counts as unreadable.
- The settings window edits the list: add, rename, reorder, and remove. A rename saves as it's typed, so it survives closing the window or quitting without Return. Clearing the field saves the name from before the edit.
- The extension reads the file on every `menu(for:)` call. The submenu lists each destination in order, disables missing ones, then shows a separator and "Edit Destinations…". An empty list shows a disabled "No Destinations" item instead.
- A click writes a `SendRequest` for that destination's ID. The request format doesn't change.
- The host validates each request against the plan's rules 3 to 5 and logs the result with the destination's label. `HandoffURL` and `RequestInbox` already enforce rules 1 and 2. Phase 3 does the copying.
- `okurisaki://settings` opens the settings window in front.
- The first launch opens the guide window.

## Constraints

- Swift 6 language mode with complete concurrency checking. The package and the extension stay nonisolated, and the host keeps main-actor default isolation.
- The store's logic lives in `OkurisakiKit`, so `swift test` covers it in temporary folders.
- AppKit runs the host's lifecycle, and SwiftUI draws the windows through `NSHostingController`. AppKit delivers launch URLs before `applicationDidFinishLaunching(_:)`, and the host is a background agent, so the AppKit lifecycle stays.
- No new dependencies and no network calls.
- Labels and paths are personal data. Both targets log them redacted in Release builds, including menu titles (first review N5).
- Every settings and guide control works from the keyboard, including reordering.
- The host never overwrites a destinations file it couldn't read. The kit's `DestinationLibrary` enforces that, so `swift test` covers it (added after the review).
- Manual test destinations live under `build/manual-test/` in the repo, never in Vinny's real folders. Phase 2 copies nothing.
- No `killall Finder` without asking Vinny first.

## Edge cases

- No file yet: the list is empty.
- A file from a newer version, or a corrupt file: the host shows the problem and won't edit the list. Its "Start Fresh" button renames the old file, keeping it, and starts an empty list. The extension shows "No Destinations".
- Adding a folder that's already in the list selects the existing row instead of adding a duplicate.
- Dragging in a file instead of a folder adds nothing.
- Renaming a label to blank keeps the old label.
- A destination folder that doesn't exist is disabled in the menu and flagged in settings.
- A destination moved or renamed: the host resolves its bookmark on launch and when settings open, then updates the path.
- A destination moved to the Trash counts as missing, even though its bookmark still finds it.
- A destination moved while the host isn't running: the extension tries the bookmark itself. Whether a sandboxed extension can resolve it is a Phase 2 question.
- The list changes between the menu appearing and the click: the click maps to the destination in the menu the user saw.
- A request older than 10 minutes, dated more than a minute in the future, naming an unknown destination, or holding no sources is rejected. Missing sources don't reject the request. They're listed as failures.
- Launching: a "Send To" click shows no window. Opening the app from Finder, or reopening it while it runs, shows the guide until it's finished, then the settings window. The install script's launch shows no window (final review N4).

## Out of scope

Copying files, posting notifications, a progress window, sweeping expired request files, the README, and anything else the plan assigns to Phase 3 or 4.

## Acceptance criteria

1. The store's unit tests pass: add, duplicate add, rename, blank rename, reorder, remove, a save and load round trip, a missing file, an unknown future version, and a corrupt file. After the review, they also cover a move before one of the moved items, the version 1 layout, and files that break the format's rules. The library's tests cover no writes after a failed load, no write for a change that alters nothing, a failed save, and Start Fresh.
2. The validator's unit tests pass: expired, dated in the future, unknown destination, no sources, missing sources, and valid. After the review, they also cover a relative source and requests exactly at the age and clock skew limits.
3. In the settings window, Vinny can add a folder with the Add button and by dragging, rename it in place, reorder rows by dragging and from the keyboard, and remove rows with the Remove button and the Delete key. Adding a listed folder selects its row, and missing folders are flagged.
4. The Finder menu lists the store's destinations in order, and a rename in settings shows on the next right-click without restarting Finder.
5. A missing destination is disabled in the Finder menu. The ADR records whether the disabled state survives Finder's copy of the menu.
6. "Edit Destinations…" brings the settings window to the front.
7. The first-launch guide shows the live extension state and rechecks it when the app becomes active. Its button opens the File Providers sheet, it asks for notification permission, and it offers to add a first destination. "Done" stops it from showing again.
8. Choosing a destination sends a request that the host validates against the store and logs with the destination's label.
9. The ADR records whether the extension can resolve the bookmark of a destination moved while the host isn't running.
10. `xcodebuild build`, `xcodebuild test`, `swift test`, and strict lint pass, and `scripts/install-dev.sh` installs a sole registration.

## Test stubs

`DestinationStoreTests`:
- `addAppendsFolderWithItsNameAsLabel`
- `addOfListedFolderReturnsExistingIDAndAddsNothing`
- `renameTrimsWhitespace`
- `renameToBlankKeepsOldLabel`
- `moveReordersDestinations` (by ID, before another destination or to the end, the shape SwiftUI 27's `ReorderDifference` uses)
- `shiftMovesOneStepAndStopsAtTheEdges` (keyboard reordering)
- `removeDropsOnlyTheGivenIDs`
- `saveThenLoadRoundTrips`
- `loadOfMissingFileReturnsEmptyStore`
- `loadOfFutureVersionThrowsUnsupportedVersion`
- `loadOfCorruptFileThrowsUnreadable`
- Added after the review: `addUsesGivenLabel`, `moveKeepsListOrderOfMovedItems`, `moveBeforeAMovedItemLeavesItInPlace`, `loadReadsVersionOneFormat`, `saveWritesVersionOneFormat`, `loadOfInvalidFileThrowsUnreadable` (duplicate IDs, a relative path, a blank label, version 0), and `addOfBlankNamedFolderStillLoads`

`LabelDraftTests`, added after the re-review:
- `blankDraftStoresOriginalName`
- `clearingLetterByLetterKeepsOldName`

`DestinationLibraryTests`, added after the review:
- `updateSavesTheChange`
- `updateAfterFailedLoadWritesNothing`
- `updateWithNoChangeLeavesFileUntouched`
- `failedSaveKeepsStoreMatchingFile`
- `startFreshSetsTheOldFileAside`
- `startFreshAfterFileVanishedRecovers`
- `startFreshAfterGoodLoadDoesNothing`

`RequestValidatorTests`:
- `rejectsRequestOlderThanMaxAge`
- `rejectsRequestDatedInTheFuture`
- `rejectsUnknownDestination`
- `rejectsRequestWithNoSources`
- `listsMissingSourcesWithoutRejecting`
- `acceptsValidRequest`
- Added after the review: `acceptsRequestExactlyAtMaxAge`, `acceptsRequestExactlyAtClockSkew`, and `relativeSourceCountsAsMissing`

Manual checks for criteria 3 to 9 are listed in `tasks/todo.md`, with each result recorded there and in the ADR.
