# Phase 3 spec: the copy engine

Source: `docs/kickoff.md` (Phase 3), the approved `docs/plan.md` (Copy engine, Notifications, Progress window, Treating requests as untrusted, and the Phase 3 test plan), and `docs/adr/0001-architecture.md`. The Phase 2 spec is in git history.

## Goal

Choosing a destination in Send To copies every selected item into that folder, off the main actor, and never overwrites anything. One notification reports the result, and clicking it shows the destination in Finder. A failure says what went wrong and what to do about it.

The kickoff's definition of done: all tests pass, and Vinny completes a manual checklist in `docs/manual-test.md`.

## Inputs and outputs

- Input: a request that passed validation, with its destination looked up in the store after the bookmark refresh, and the request's sources in Finder's order.
- A new package library, `CopyEngine`, holds `CopyEngine`, `CopyNamer`, `CopyReport`, and `CopySummary`. The host links it. The extension doesn't.
- `CopyEngine.copy(_:into:)` is `@concurrent`. It copies one item at a time, in order, and returns a `CopyReport`: each item copied and its new name, each item that failed and why, or the destination problem that stopped the batch.
- Each item is copied to a hidden temporary name in the destination, then takes its final name with an exclusive rename. A name in use moves on to the next Finder-style name. Nothing is ever overwritten, and a failed item leaves nothing behind.
- The host posts one notification per batch. Its title and body come from `CopySummary`, which the package tests. Clicking it shows the destination folder in Finder, or settings when the folder is missing.
- The host logs every report, with counts public and names personal.
- At launch, the host sweeps the request inbox. It removes anything that isn't a regular file, and request files older than 10 minutes, without following links.
- Settings shows a note when notifications are off. The first-launch guide warns about the privacy prompt. The host's Info.plist explains each folder access macOS may ask about.
- `docs/manual-test.md` holds the manual checklist.

## Constraints

- Swift 6 language mode with complete concurrency checking. The engine is a nonisolated struct with one `@concurrent` method. The host keeps main-actor default isolation.
- Copies go through `copyfile(3)` with `COPYFILE_CLONE`, so same-volume copies on APFS are clones. A selected symbolic link is copied as a link, never followed.
- No new dependencies and no network calls.
- Tests run only in temporary folders. The 5 GB timing test and the exFAT, FAT32, and HFS+ tests run only when an environment variable asks for them. Each makes its own temporary disk image and removes it when it's done.
- Labels and paths are personal data in both targets' logs.
- Notification text follows vinny-voice.
- Version 1 copies. It never moves or deletes a source.

## Edge cases

| Case | Behavior |
|---|---|
| Name collision | Keep both, with Finder's numbering, as checked on this Mac |
| Source already in the destination | A collision, so it gets the next name |
| Destination inside a selected folder, or the folder itself | That item fails ("can't be copied into a folder inside itself"). The rest copy |
| Destination missing, unmounted, or not a folder | The batch fails with one notification |
| Destination disappears partway, as when a drive is unplugged | The items already copied stay. That item and the rest fail as "disappeared," and the engine stops trying |
| Destination not writable, locked, or read-only | The batch fails with one notification that names the cause |
| Source unreadable (file permissions) | The item fails. The rest copy |
| Source blocked by macOS privacy (`EPERM`) | The item fails. Under Desktop, Documents, Downloads, iCloud Drive, or `/Volumes`, the message names Privacy & Security › Files & Folders |
| A folder fails partway | The partial copy is removed, so nothing is left behind, even when it holds locked items or read-only folders |
| A locked item, or a folder whose ACL denies deleting it | Copied, and the copy keeps its lock or ACL. The source keeps them too |
| A read-only or locked folder, or an item holding one | Copied without cloning, with its permissions and lock |
| Some items fail | The rest copy, and the notification reports both counts |
| Source missing or relative | The item fails as missing |
| Symbolic link, including a broken one | Copied as a link |
| App bundle or other package | Copied whole |
| A file that isn't downloaded (iCloud, other File Provider placeholders) | Skipped and reported, with "download it first." A folder that holds placeholders downloads them as it copies (a known limit) |
| Very long name | The base name is trimmed at a character boundary so the numbered name fits in 255 bytes |
| Names with emoji or accents | Copied unchanged. On APFS, a name in either normalization form collides with the other |
| 1,000 items | All copy, in order, in one batch |
| Two batches at once | Allowed. The exclusive rename keeps them from taking the same name |
| A destination on exFAT or FAT32 | Those can't rename exclusively, so an exclusive placeholder claims the name first. Two batches at once still never replace each other's copies |
| Notifications off | The copy still runs, results go to the log, and settings shows a note |

## Out of scope

Moving files, cancelling a copy, and a progress window, unless the timing run shows one is needed. Also out: downloading placeholders on purpose, queueing batches, delaying quit while a copy runs, the README, and the release scripts (Phase 4).

## Changed assertions

- `CopySummaryTests.destinationProblems` expected the title "Couldn't copy to Inbox." The kickoff asks for the item count when a copy fails too, so it now expects "Couldn't copy 3 items to Inbox." The independent review caught this.

## Acceptance criteria

1. Each kickoff case has a unit test that runs in a temporary folder and passes: a name collision, a source already in the destination, a destination inside a selected folder, a missing destination, a permission failure, a partial batch, symbolic links, packages, a file that isn't downloaded, 1,000 items, and emoji, accented, and very long names.
2. `CopyNamer`'s tests follow Finder's naming as Vinny's Finder check on this Mac shows it.
3. `CopySummary`'s tests cover every title and every failure message.
4. The inbox sweep's tests cover expired files, fresh files, links, pipes, folders, oversized files, and a linked inbox.
5. The validator counts a broken symbolic link as found.
6. A Send To click copies the items and posts one notification, with the host running and with it quit. Clicking the notification shows the destination in Finder.
7. Vinny completes `docs/manual-test.md`, including the privacy prompts for Desktop, Documents, and Downloads.
8. The ADR records the clone and 5 GB timings, the progress-window decision, Finder's naming rules, and the known limits.
9. `xcodebuild build`, `xcodebuild test`, `swift test`, and strict lint pass, and `scripts/install-dev.sh` installs a sole registration.

## Test stubs

`CopyNamerTests`:
- `firstNameIsTheOriginal`
- `nextNameAddsANumberBeforeTheExtension`
- `onlyTheLastExtensionSplits`
- `dotFileHasNoExtension`
- `trailingNumberRule` (as Finder's check shows)
- `folderNameRule` (as Finder's check shows)
- `longNameTrimsToFit255Bytes`
- `trimKeepsWholeCharacters`
- `trimDropsTrailingSpaces`

`CopyEngineTests`:
- `copiesAFile`
- `nameCollisionKeepsBoth`
- `folderAndPackageCollisionsKeepBoth`
- `sourceAlreadyInDestinationGetsNextName`
- `twoBatchesNeverShareAName`
- `folderIntoItsOwnSubfolderFailsAndTheRestCopy`
- `folderIntoItselfFails`
- `missingDestinationFailsTheBatch`
- `destinationThatDisappearsFailsTheRest`
- `destinationThatIsAFileFailsTheBatch`
- `missingAndRelativeSourcesAreReported`
- `symbolicLinksCopyAsLinks`
- `packagesCopyWhole`
- `itemThatIsNotDownloadedIsSkipped`
- `thousandItemsAllCopy`
- `emojiAndAccentedNamesCopy`
- `accentedNamesCollideAcrossNormalizationForms`
- `longNameCollisionFits`
- `privacyHintCoversProtectedFolders`
- `errorsMapToFailures`
- `copiesFiveGigabytes` (timing, off unless `OKURISAKI_TIMING=1`)

`OtherVolumeTests`, off unless `OKURISAKI_VOLUMES=1`, each on exFAT, FAT32, and HFS+:
- `collisionKeepsBoth`
- `exclusiveRenameNeverReplaces`
- `twoBatchesNeverReplaceEachOther`

`CopyPermissionTests`, partly moved from `CopyEngineTests`:
- `unwritableDestinationFailsTheBatch`
- `lockedDestinationIsNotPermitted`
- `unreadableSourceFailsAndTheRestCopy`
- `folderWithUnreadableFileLeavesNothingBehind`
- `folderOfLockedFilesThatFailsLeavesNothingBehind`
- `lockedFileCopiesAndStaysLocked`
- `lockedFolderCopiesAndStaysLocked`
- `folderThatDeniesDeleteCopies`
- `readOnlyFoldersCopy`

`CopySummaryTests`:
- `allCopiedTitles`
- `partialBatchShowsBothCounts`
- `nothingCopied`
- `destinationProblems`
- `failureMessages`
- `folderNameDropsTrailingSlash`

`RequestInboxTests`, added:
- `sweepRemovesExpiredRequests`
- `sweepKeepsFreshRequests`
- `sweepRemovesLinksWithoutFollowingThem`
- `sweepRemovesPipesAndEmptyFolders`
- `sweepRemovesOversizedFiles`
- `sweepRefusesALinkedInbox`
- `sweepOfMissingInboxDoesNothing`

`RequestValidatorTests`, added:
- `brokenSymbolicLinkCountsAsFound`

Manual checks are in `docs/manual-test.md`, and their results go in `tasks/todo.md` and the ADR.
