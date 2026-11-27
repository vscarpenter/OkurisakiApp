# ADR 0001: Okurisaki architecture

- Status: accepted. Vinny approved it at the Phase 1 checkpoint on Nov. 26, 2026.
- Date: Nov. 26, 2026
- Tested on: macOS 27.2.1 (26B131), Xcode 27.2, Swift 6.4.2, Apple M4 Pro

## Context

Okurisaki adds a "Send To" submenu to Finder's context menu. Phase 1 built the smallest host app and Finder Sync extension that could answer the risky questions in `docs/plan.md`, using the real project structure.

Every result below comes from the copy installed in /Applications, signed with the Apple Development identity. The evidence is the unified log of both processes and of `tccd`, macOS's privacy service, plus crash reports, `pluginkit`, and `codesign`. Times are log times, Central, on a 24-hour clock.

## Decision

Okurisaki has three parts.

1. `Okurisaki`, the host app. It's unsandboxed and signed with Developer ID for release. It receives requests, and from Phase 3 it does the copying. In Phase 1 it has no window and only logs.
2. `OkurisakiFinder`, a sandboxed Finder Sync extension. It builds the menu and hands the selection to the host. It never reads file contents.
3. `OkurisakiKit`, a local Swift package with the request format, the request inbox, the handoff URL, and the App Group lookup. Its unit tests run with `swift test`.

### Handoff

The extension writes `Requests/<UUID>.json` into the shared App Group container. Then it opens `okurisaki://send?request=<UUID>` with the host app, using `NSWorkspace.open(_:withApplicationAt:configuration:)` and the host's path, which is three levels above the extension bundle. macOS launches the host if it isn't running.

The host treats every request as untrusted. It accepts only a URL that rebuilds exactly from its parsed parts, and it builds the file name from the parsed UUID. It opens the inbox and the file without following symbolic links, accepts only a regular file of 16 MB or less, deletes the file before decoding it, and checks that the file holds the ID its name promises.

"Edit Destinations…" opens `okurisaki://settings`. In Phase 1 the host answers by opening the extension's page in System Settings.

### App Group

The group identifier is the Team ID followed by the host's bundle ID. macOS accepted that form on this Apple Development build with no provisioning profile. Phase 4 confirms it for the Developer ID build. The build writes the identifier into both Info.plists from `Config/Base.xcconfig`, so the Team ID stays in the gitignored `Config/Local.xcconfig`.

### Threading

Finder calls `menu(for:)` and the menu actions on an `NSXPCConnection` queue, not the main thread. So the extension is nonisolated throughout and assumes nothing about its thread. Volume watching is the one exception: it runs every update on the main queue, so updates never overlap. The host is main-actor by default.

### Menu

Menu items map to destinations by `tag`, because `tag` survives Finder's copy of the menu. The extension registers `/` plus the root of every mounted volume, and updates that set when a volume mounts, unmounts, or is renamed.

## Results

| Check | Result | Evidence |
|---|---|---|
| Menu on the Desktop | Pass | `menu(for:)` and clicks on Desktop files at 16:47:14, 16:47:27, and 16:47:38 |
| Menu in the home folder | Pass | Vinny saw Send To in `~/Applications` and every other home folder he tried. A file in Downloads got the menu and a click at 16:41:10 |
| Menu on HUBDRIVE and MM-BACKUP | Pass | Vinny saw Send To on HUBDRIVE and in every other location he tried, right-click only. Finder asked for seven menus between 19:29:49 and 19:31:18 |
| Menu after mounting and unmounting a disk image | Pass | Send To appeared on a file in a temporary image (Vinny's screenshot; menu requests at 18:29:23 and 18:29:37). Mounting raised the watched set from 3 folders to 4 at 16:53:34, and unmounting dropped it to 3 at 18:30:27 |
| Menu in iCloud Drive and OneDrive | Never appears | Vinny reports no Send To on files in either folder. His screenshot of an iCloud Drive file shows Finder's download items and no Send To. At 19:32:16 Finder built a menu without asking the extension, then logged File Provider activity |
| Menu in /Applications | Pass | Send To appears on an app in /Applications (Vinny's screenshot). That corrects `docs/plan.md`, which expected Finder to skip extension menus there, based on an October 2024 forum thread |
| "Send To" next to another extension's items | Pass | Gemini's "Add to Gemini" sits right above "Send To" on a Desktop file (Vinny's screenshot; menu request at 19:23:12). Supercharge's extension is switched off on this Mac, so that pairing is untested |
| Sidebar icon on registered volumes | Probably none from Okurisaki | HUBDRIVE and MM-BACKUP show a generic app glyph in the sidebar. It stayed the same through three short periods with the extension switched off (relaunches at 19:44:35, 19:45:21, and 19:46:13), each under 30 seconds and with no Finder restart. A generic glyph is also what the plan predicted for a missing `CFBundleSymbolName`, so Phase 2 rechecks it with the extension off and Finder restarted |
| Choosing an item with the host running | Pass | Host pid 93346 logged every path for each click, from 1 item at 16:47:30 up to 27 items, 11 of them folders, at 16:52:18 |
| Choosing an item with the host quit | Pass | At 16:47:17 a click on `~/Desktop/Agentmail.txt` launched host pid 93346, which logged the path. A click at 16:41:14 on a file in Downloads did the same with pid 88571 |
| `NSWorkspace.open` from the extension | Pass | The host logged every request. The extension logged "Handed off to the host app" for every click except 16:41:14, when it was killed mid-click (see Findings) |
| Team ID App Group with no profile | Pass | The extension wrote each request into the container, and the host read and deleted it. No provisioning profile exists, and Vinny saw no prompt all day |
| An unsandboxed tool writes into the group container | Blocked for an app without Full Disk Access (one app tested) | At 21:35:19 a shell run from Script Editor, which has no Full Disk Access, failed to write a request. `tccd` checked `kTCCServiceSystemPolicyAppDataDetailed` for the Okurisaki group container. It logged "found app sharing this group container," then "does not allow prompting; recording denied." No prompt appeared, and the host got no request. Shells in Rex (18:30:42 and 21:29:43) and Terminal (21:32:45) did write requests, and the host took them. But `tccd` allowed Full Disk Access for both apps first |
| `showExtensionManagementInterface()` | Opens the right pane | System Settings opens General › Login Items & Extensions with the File Providers sheet showing. Okurisaki is listed and switched on, beside CleanMyMac, Gemini, OneDrive, and Setapp (Vinny's screenshot, 19:22:53). Every click logged "Extension enabled: true" |
| `tag` on the clicked item | Survives | Tag 1 came back as "Test Inbox" and tag 2 as "Test Archive", with titles intact |
| Separator | Draws a real line | Vinny's screenshot shows a thin rule between "Test Archive" and "Edit Destinations…", not an empty row |
| Extension reads a selected file | No | Error 257 (`NSCocoaErrorDomain`, no permission) on a Downloads file at 16:41:14 and on Desktop files at 16:47:17, 16:47:30, and 16:47:44 |
| Extension checks a destination path exists | Yes | Home, Desktop, and Documents exist; a missing volume doesn't; the first volume root under /Volumes exists |
| Folder sources | Trailing slash | Finder hands folders over as directory URLs, so each path ends in `/`, for example `~/Desktop/Photos/` |
| Thread for `menu(for:)` and actions | Not main | The XPC queue for `menu(for:)` and both actions; the main thread for `init` and volume updates |
| "Would like to start syncing" alert | Never appears | Vinny switched Okurisaki off and on in the File Providers sheet with no alert. The extension relaunched at 19:25:22 and 19:25:53, so the switch took effect |

All 11 read checks failed, on Desktop and Downloads files, in extension pids 83499, 92296, 18090, and 18387. Each of those pids logged "Running from /Applications: true". `codesign` on pid 92296 shows only three entitlements: `com.apple.security.app-sandbox`, `com.apple.security.application-groups` for the Team ID group, and `com.apple.security.get-task-allow`, which every Apple Development build carries. No temporary exception gave the extension extra file access. The build also has no `com.apple.security.files.user-selected.read-only` entitlement. The log can't tell whether the sandbox or macOS's privacy protection for Desktop and Downloads refused each read. Either way, a sandboxed process couldn't read the files Finder handed it.

## Findings outside the plan

### `@MainActor` actions crash in Finder Sync

The plan expected Finder to call the extension on the main thread. The first build marked the actions `@MainActor`, and both of Vinny's first clicks crashed (crash reports at 16:17:25 and 16:19:22). Swift's isolation check trapped in the action's `@objc` thunk before its first line ran. To the user, the click did nothing. The fix is the nonisolated extension described above, and every manual pass now ends with a look at `~/Library/Logs/DiagnosticReports`, including its `Retired` subfolder, where macOS moves older reports.

### LaunchServices registration drops the extension

Registering the host with LaunchServices drops its extension from `pluginkit`, a few seconds later. That happens on `lsregister -f`, and also on the host's first launch after an install if LaunchServices didn't know the app yet. At 16:41:14 the host's first launch did exactly that: launchd killed the extension with signal 9, which leaves no crash report, and its registration was gone.

`scripts/install-dev.sh` now registers the app first, waits three seconds, then adds and enables the extension. It launches and quits the host once, because that first launch restarts the extension, and it checks the registration twice. The drop hit a registration added by hand with `pluginkit -a`. A normal install registers the extension through LaunchServices instead, so I expect this to affect development only. Phase 4's release test confirms it.

### A fresh build runs from DerivedData for a moment

At 16:44:41 Finder launched the extension from DerivedData (pid 91420, "Running from /Applications: false"). The build had just registered that copy, and the installed copy wasn't registered at that moment. The install script removed it within seconds. A plain build carries no extra entitlements, but a result recorded in that window would describe the wrong copy. The provenance log line is the guard: a result counts only from a pid that logged "Running from /Applications: true".

### Finder didn't need a restart

Finder picked up every relaunched extension on its own, including pid 92296, which it asked for a menu at 16:47:14 without a restart. Vinny restarted Finder once, at 16:41:46, after the 16:41:14 click had already worked.

### Launch URLs arrive before launch finishes

When a click launches the host, AppKit delivers the URL before `applicationDidFinishLaunching(_:)`. The host's log shows the request first and "Okurisaki started" second. The host must not depend on setup in `applicationDidFinishLaunching(_:)` to handle a request.

## Phase 2 results

Vinny ran the Phase 2 checks on Nov. 26, 2026, against the same Mac and the Apple Development build.

| Check | Result | Evidence |
|---|---|---|
| A change in settings reaches the Finder menu | No Finder restart needed | The extension reads `destinations.json` on every right-click. Vinny renamed "files" to "STATIC FILES," and the next right-click showed the new name. Finder was never restarted |
| A disabled item survives Finder's copy of the menu | Survives | The submenu turns off `autoenablesItems`. Photos showed grayed out in Send To (Vinny's screenshot; the menu was built at 22:20:10 with 1 disabled item) |
| The extension resolves the host's bookmark | Yes | At 22:19:36 the sandboxed extension resolved the bookmark for Photos, which Vinny had renamed to Photos 2. It found the folder and kept the item enabled. The host's stored path stayed old until 22:19:40, so the extension did this alone |
| A bookmark that follows its folder into the Trash | Counts as missing | At 22:20:10 the bookmark resolved into the Trash, and the extension disabled the item |
| Opening the running app again | Shows a window | `open` on the running host, with its window closed, brought settings back at 22:18:25 |

The host makes an ordinary bookmark, not a security-scoped one, because it isn't sandboxed. The sandboxed extension can still resolve it. A resolved bookmark came back stale each time, and the extension can't refresh it, because only the host writes the store. The host refreshes bookmarks at launch, when settings open, when it becomes active, and before it validates a request. Phase 2 tested a rename with the host running in the background, not quit. A Nov. 27 re-check renamed Inbox with the host quit, but the host relaunched before the next right-click. Its launch refresh updated the path at 00:41:54, and the menu kept Inbox enabled. The menu never asks the host, so a quit host should behave the same, but no test has shown it yet.

## Consequences

- An App Store edition isn't possible with this design. The store requires a sandbox, and the sandboxed extension can't read the files Finder hands it. A sandboxed edition would need another way to gain access, such as an open panel, which is out of scope for version 1. Version 1 ships outside the store with Developer ID, as planned.
- Destination availability can live in the extension. The sandbox allows existence checks, so the menu can disable a destination whose volume isn't mounted.
- Phase 2 keeps mapping menu items to destinations by `tag`.
- The first-launch guide points to System Settings › General › Login Items & Extensions › File Providers, and its button calls `showExtensionManagementInterface()`, which opens that sheet directly.
- Phase 3's copy engine must treat a trailing slash as a folder, not as part of the name. `URL.lastPathComponent` already drops it.
- The request expiry sweep, planned for Phase 3, must also remove entries the inbox rejects, such as links, folders, pipes, and oversized files, without following links. `RequestInbox.take` leaves them in place.
- The README lists iCloud Drive and OneDrive as known limits. Other cloud folders under `~/Library/CloudStorage`, such as Google Drive and Dropbox, probably behave the same and are untested.
- Development installs go through `scripts/install-dev.sh`, never a bare `xcodebuild` and `pluginkit -a`.
- Version 1 accepts forged requests and doesn't sign them, and the README documents that. Vinny decided this at the Phase 1 checkpoint. Okurisaki's own extension writes requests by design, and so could any app signed by the same team. Outside the team, only apps with Full Disk Access wrote one in these tests. Such an app can already read and copy every file, so a forged request gains it nothing. The one app tested without Full Disk Access, Script Editor, was refused with no prompt. macOS recorded that denial, and I haven't checked whether System Settings offers a switch to reverse it. A process that can only open URLs gets nothing either, because request IDs are random and each request is deleted when the host takes it. Phase 2's validator adds two more limits from `docs/plan.md`. It rejects a request older than 10 minutes, and the request's destination must already be in the host's store. Signing would need provisioning profiles, and the plan left it out of version 1 unless Phase 1 showed a real gap.

## Open items

- Two forged-request cases are untested. One is a third-party app without Full Disk Access, since Script Editor is an Apple app with a private prompting entitlement. The other is a tool that claims Okurisaki's group under another signature. The plan's Shared state section says macOS 15 shows a prompt for that, which a user could click through. I'd run both before Phase 3 builds the copy engine on this decision. These results come from the Apple Development build on macOS 27.2.1, and Phase 4 repeats the test on the Developer ID build.
- The sidebar icon recheck from the Results table didn't run in Phase 2. It needs the extension switched off and Finder restarted, which closes Vinny's Finder windows.
- A rename with the host quit is still unobserved. The test is to quit the host, rename a destination's folder, then right-click before reopening the host. The extension should log a second bookmark check that finds the folder.
- On Nov. 27 at 00:38:01, a Send To click named a file inside the OneDrive folder. The Consequences above list OneDrive as a known limit, where Finder Sync menus never appear. How the click reached that file is unknown, so I'd check it before the README names the limit.
