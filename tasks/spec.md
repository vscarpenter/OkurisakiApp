# Phase 1 spec: prove the platform

Source: `docs/kickoff.md` (Phase 1) and the approved `docs/plan.md`.

## Goal

Build the smallest host app and Finder Sync extension, in the real project structure, that answer the platform questions `docs/plan.md` left open for Phase 1.

## Inputs and outputs

- Input: one or more items selected in Finder, and a click on one of two hardcoded "Send To" items.
- Extension output: a JSON request in `Requests/<uuid>.json` inside the App Group container, then `okurisaki://send?request=<uuid>` opened with the containing host app named explicitly.
- Extension log: the clicked item's `tag`, the thread, whether it could read the first selected file, and whether it could check that a path exists.
- Host output: one log entry per request with its ID and destination, one entry per source path, and the request file deleted.
- "Edit Destinations…" opens `okurisaki://settings`, and the host logs that it arrived. The settings window is Phase 2.

## Constraints

- Swift 6 language mode with complete concurrency checking. The host defaults to main-actor isolation; the extension and the package stay `nonisolated`.
- No third-party code. No network calls. The extension is sandboxed with the App Group as its only other entitlement.
- The host is unsandboxed, with the hardened runtime. Both targets sign with Apple Development for the team in the gitignored `Config/Local.xcconfig`.
- XcodeGen generates the project from `project.yml`. Nobody edits the `.xcodeproj`.
- Paths are logged publicly only in Debug builds, so Phase 1 can read them. Release builds keep them private.

## Edge cases

- The host isn't running when an item is chosen.
- The selection holds several items, including folders.
- The URL carries a value that isn't a UUID, or a different host. The host logs and ignores it.
- The request file is missing. The host logs and ignores it.
- Something other than a regular file sits at the request's path, such as a symbolic link, or the inbox folder itself is a link. The host rejects it and leaves it alone.
- A request file holds a different ID than its name, or is larger than 16 MB. The host rejects it.
- A volume mounts, unmounts, or is renamed while Finder is running.

## Out of scope

The destination store, the settings window, the copy engine, notifications, the first-launch guide, request expiry, destination validation, and the README.

## Acceptance criteria

1. `xcodegen generate`, then `xcodebuild build` for the `Okurisaki` scheme, succeed from the command line.
2. The package tests pass with `swift test` and through `xcodebuild test`.
3. With the app in /Applications and the extension enabled, right-clicking files on the Desktop shows "Send To" with two items.
4. Choosing an item while the host runs makes the host log every selected path.
5. Choosing an item while the host is quit launches the host, which logs every selected path.
6. `docs/adr/0001-architecture.md` records each Phase 1 check from `docs/plan.md`: menu locations, `tag`, the separator, file reads and metadata checks from the extension, the thread, the App Group prompt, the explicit-app URL open, the Settings row, the "start syncing" alert, and the sidebar icon.

## Test stubs

- `SendRequest` round-trips through JSON with every field intact.
- `SendRequest` decoding rejects a file whose `version` isn't 1.
- `RequestInbox.write` creates `<uuid>.json` in the inbox folder.
- `RequestInbox.take` returns the stored request and deletes its file.
- `RequestInbox.take` throws `notFound` when the file is missing.
- `RequestInbox.take` throws `idMismatch` when the file's ID differs from its name.
- `RequestInbox.take` throws `notARegularFile` for a symbolic link at the request's path, and leaves the link's target alone.
- `RequestInbox.take` throws `unsafeInbox` when the inbox folder is a symbolic link.
- `RequestInbox.take` throws `tooLarge` for a file over the size limit.
- `RequestInbox.take` deletes a file that fails to decode.
- `SendRequest.decode` reads a literal version 1 file in the format `docs/plan.md` shows.
- `HandoffURL.send(requestID:)` builds `okurisaki://send?request=<uuid>`.
- `HandoffURL.parse` returns `.send(id)` and `.settings` for valid URLs.
- `HandoffURL.parse` returns nil for another scheme, another host, a missing value, or a value such as `../x` that isn't a UUID.
- `HandoffURL.parse` returns nil for any URL that isn't exactly one it builds, such as one with a path, an extra query item, a fragment, user info, or a port.
- `AppGroup(identifier:)` keeps a valid identifier.
- `AppGroup(identifier:)` throws `missingIdentifier` for a missing or empty value, and `missingTeamID` when the value starts with a dot because `DEVELOPMENT_TEAM` was empty.
- Criteria 3 to 6 are manual and recorded in the ADR.
