# Okurisaki plan

Status: Phase 0 output, written Nov. 26, 2026. It needs your approval before Phase 1 starts.

Okurisaki adds a "Send To" submenu to Finder's context menu. You pick a saved destination, and Okurisaki copies every selected item there. This plan records what I verified on this Mac and the architecture I recommend. It also covers the handoff from the extension to the host, the file layout, the test plan, and my questions for you.

## This Mac and its toolchain

| Item | Value | How I checked |
|---|---|---|
| macOS | 27.2.1 (build 26B131), Apple M4 Pro | `sw_vers`, `sysctl` |
| Xcode | 27.2 (build 27B52), macOS SDK 27.2 | `xcodebuild -version`, `xcrun --show-sdk-version` |
| Swift | 6.4.2 | `swift --version` |
| XcodeGen | 2.49.0, installed with Homebrew | `xcodegen --version` |
| swift-format | 6.4.4, ships with Xcode | `xcrun swift-format --version` |
| notarytool | 1.1.4, ships with Xcode | `xcrun notarytool --version` |
| Signing identities | Apple Development and Developer ID Application are in the keychain | `security find-identity`, with team IDs stripped from the output |
| MDM | Not enrolled | `profiles status -type enrollment` |
| External volumes | HUBDRIVE and MM-BACKUP are mounted | `ls /Volumes` |

The minimum macOS defaults to 27.0, the major version this Mac runs. Swift 6.4 is installed, so its features compile here, but nothing in this plan depends on them.

## Claim verification

| # | Claim, shortened | Verdict |
|---|---|---|
| 1 | `FIFinderSync` is the supported way to add a dynamic Finder submenu, and it ships on macOS 27 | Confirmed |
| 2 | The extension must be sandboxed; the host can run without it | Confirmed |
| 3 | Nobody has confirmed the sandboxed extension can read the selected files | Corrected: forum reports show it can't; Phase 1 retests on 27.2.1 |
| 4 | Finder copies menu items; check whether `tag` survives | Confirmed: `tag` survives, `representedObject` doesn't; Phase 1 retests |
| 5 | `selectedItemURLs()` is valid only in `menu(for:)` and its actions | Confirmed |
| 6 | `directoryURLs = ["/"]` covers the disk, but some locations miss the menu | Corrected: `/` misses external volumes, and iCloud Drive never gets the menu |
| 7 | Enable it in Login Items & Extensions; two APIs report and open the pane | Confirmed, with a correction: the row is probably "File Providers" |
| 8 | Registration is unreliable on a development Mac | Confirmed |
| 9 | MDM can block the extension while Settings shows it enabled | Confirmed from Apple's docs and a forum case; untestable here |
| 10 | `NSMenuItem.separator()` renders as a blank row | Confirmed before macOS 27; one unverified report says 27.0 fixed it |
| 11 | A sandboxed process can't post a distributed notification with `userInfo` | Confirmed, and it's stricter than you remembered |

### 1. FIFinderSync is supported and ships on macOS 27

Confirmed. `pluginkit -m -p com.apple.FinderSync` on this Mac lists five third-party Finder Sync extensions: Supercharge, Setapp, Gemini, OneDrive, and CleanMyMac. Supercharge registered its current build on Nov. 26, 2026, and Gemini on Nov. 25, 2026. The macOS 27.2 SDK header `FinderSync.framework/Headers/FinderSync.h` carries a 2014-2026 copyright and no deprecation markers, and Xcode 27.2 still ships a Finder Sync Extension template.

The steering toward File Provider is real but aimed at sync apps. Kevin Elliott of Apple DTS wrote that "Finder Sync Extensions have not been deprecated and are fully supported on macOS 15.0." In the same thread, he wrote that "Cloud/File Sync applications should be moving over to the file provider" ([thread 756711](https://developer.apple.com/forums/thread/756711), September 2024). He has also said Finder Sync was "never designed to support... 'adding a menu everywhere in the Finder'" ([thread 766680](https://developer.apple.com/forums/thread/766680), October 2024). That's exactly what Okurisaki does, so it inherits the limits in claim 6.

### 2. The extension must be sandboxed, and the host need not be

Confirmed. Quinn wrote that "all app extensions must be sandboxed" ([thread 738407](https://developer.apple.com/forums/thread/738407), September 2023). macOS enforces it: a Finder Sync extension signed without entitlements stopped at launch with "plug-ins must be sandboxed" in the log ([thread 718589](https://developer.apple.com/forums/thread/718589), October 2022). Asked whether an unsandboxed app can contain sandboxed extensions, he answered, "That's a common approach used by directly distributed apps" ([thread 776568](https://developer.apple.com/forums/thread/776568), March 2025). Apple's App Sandbox page ties the host's sandbox only to the Mac App Store.

On this Mac, all four shipping extensions I inspected with `codesign -d --entitlements` carry `com.apple.security.app-sandbox`. Xcode's template sets `ENABLE_APP_SANDBOX = YES` and `ENABLE_USER_SELECTED_FILES = readonly` for the extension target.

### 3. Reading the selected files from the extension

Corrected: the evidence says it can't. A developer reported that reading a file from `selectedItemURLs()` failed with error 257, "you don't have permission to view it." Quinn of Apple DTS replied that he didn't know enough about Finder Sync extensions to say whether it should work ([thread 717098](https://developer.apple.com/forums/thread/717098), October 2022). Supercharge's extension on this Mac carries `com.apple.security.temporary-exception.files.absolute-path.read-write` for `/`. A developer adds that after the plain sandbox refuses access.

My sandboxed probe couldn't read a file under my home folder or list a folder there, but it could check that both existed. The reason is line 514 of `/System/Library/Sandbox/Profiles/application.sb`, an unconditional `(allow file-read-metadata)`. The probe could read a file under `/private/tmp`, so a Phase 1 test that uses a temporary folder would give a false "yes." Phase 1 tests a real Desktop file, read-only, because the 2022 reports predate macOS 27.

This matters less than it first appears. In this design the extension never reads file contents, because the unsandboxed host does the copying. The answer only decides whether a later App Store edition is possible.

### 4. Which menu item properties survive

Confirmed. Older SDK headers spelled it out: "Specific menu item properties are used: title, action, image, and enabled. Starting in 10.11: tag, state, and indentationLevel also work, and submenus are allowed." That comment sat in `FinderSync.h` through the macOS 12.3 SDK and was gone by 13.3. The macOS 27.2 header keeps only one line: "the extension's principal object provides a method for each menu item's assigned action." That confirms actions must be methods on the `FIFinderSync` subclass.

Current open-source code agrees. RClick, updated November 2026, sets `tag`, `image`, `submenu`, and `isEnabled`, then reads `sender.tag` in its actions. `representedObject` doesn't survive. A 2018 comment in Nextcloud's desktop client says macOS 10.13.3 "does not use/copy over the representedObject of a menu item," so it uses `tag`. Phase 1 still checks `tag` on 27.2.1, because the design depends on it.

### 5. When selectedItemURLs() is valid

Confirmed. The macOS 27.2 header says it "returns valid values only from the Finder Sync extension's `menuForMenuKind:` method or from one of the menu actions created in this method." The extension captures the selection inside the action and writes it out before returning.

### 6. Where the menu appears

Corrected, in three ways:

1. `/` doesn't reach volumes mounted under `/Volumes`. RClick's issue 150 reported "Doesn't work for external drives. Mounted dmg's" (September 2026). Its fix registers `/` plus every entry from `FileManager.mountedVolumeURLs` and updates the set when a volume mounts, unmounts, or is renamed.
2. iCloud Drive stopped showing other apps' Finder Sync menus in Sonoma. Quinn's answer is that Finder Sync extensions are exclusive, so the system's own claim on that folder wins ([thread 737283](https://developer.apple.com/forums/thread/737283), June 2024). The research turned up similar reports for File Provider folders under `~/Library/CloudStorage`, such as Dropbox and OneDrive, but I couldn't verify a source. Phase 1 tests the OneDrive folder on this Mac.
3. Finder skips Finder Sync menus in the Applications folder, and when two extensions claim the same folder, Finder "simply 'picks one'" ([thread 766680](https://developer.apple.com/forums/thread/766680), October 2024).

The third point is a live risk on this Mac, where four other Finder Sync extensions are enabled. If Supercharge also claims `/` and Finder picks it, "Send To" won't appear at all. Phase 1 has to show "Send To" next to Supercharge's items, and if it can't, the README needs a troubleshooting entry for it. Registering a volume's root also makes Finder show the host app's icon on that drive in the sidebar. RClick fixed that with `CFBundleSymbolName` in the host's Info.plist, and Phase 1 checks it.

Phase 1 tests the Desktop, the home folder, `/Applications`, both mounted external drives (right-click only, no copies), iCloud Drive, and the OneDrive folder. I expect iCloud Drive and OneDrive to fail, and the README will list them as known limits.

### 7. Enabling the extension in System Settings

Confirmed, with a correction to where the switch lives. On macOS 27.2.1 the pane's localized strings read "Login Items & Extensions," with an "Extensions" section that groups items by category. I read these from `LoginItems.appex` in `/System/Library/ExtensionKit/Extensions`. The header declares `FIFinderSyncController.isExtensionEnabled` and `showExtensionManagementInterface()`, both available since macOS 10.14. It notes that the host "can check whether the user has enabled the extension" when it becomes active again.

The label has moved more than once. macOS 15.0 and 15.1 had no Finder Sync switch at all, and `showExtensionManagementInterface()` didn't work. An Apple DTS engineer said 15.2 beta 2 restored it. Users then found it under Extensions, in the "File Providers" category it shares with File Provider extensions ([thread 756711](https://developer.apple.com/forums/thread/756711), page 2). A November 2025 report on macOS 26 found it in the same place. The "Finder" category in this Mac's strings is for Quick Actions.

Apple hasn't documented which row holds Finder Sync on macOS 27. Phase 1 opens the pane and records the row, and the first-launch guide names it. If the API ever opens the wrong pane, the fallback is `SMAppService.openSystemSettingsLoginItems()`.

FinderSync.framework on this Mac also contains an `IsExtensionEnabled` XPC service. Its alert reads "“%@” would like to start syncing," with Don't Allow and OK buttons. Phase 1 records whether Okurisaki triggers it.

### 8. Registration on a development Mac

Confirmed. Quinn wrote that PluginKit "relies on Launch Services, and it's very common for Launch Services to behave weirdly on your main development Mac" ([thread 819937](https://developer.apple.com/forums/thread/819937), March 2026). The usual culprit is a second copy of the extension in DerivedData. Open-source projects keep one copy in /Applications and find strays with `pluginkit -m -v -i <id>`. They remove strays with `pluginkit -r <path>`, enable the real one with `pluginkit -e use -i <id>`, and restart Finder. A crash in the extension's `init` can also look like a registration failure, so check crash reports first.

One unverified report, from the PasteAsFile project, says macOS 26 silently refuses an extension that isn't signed with an Apple-issued identity. So Phase 1 signs with your Apple Development identity rather than ad hoc, which is why the Team ID blocks Phase 1.

### 9. MDM blocking

Confirmed from Apple's documentation and a forum case, but untestable here, because this Mac isn't enrolled in MDM. The `com.apple.NSExtension` payload has `AllowedExtensions`, `DeniedExtensions`, and `DeniedExtensionPoints` keys. On macOS 26.1, a Microsoft Defender profile denied all public extension points. The log read "Denying plugIn ... due to MCX management," while Settings showed nothing wrong ([thread 806607](https://developer.apple.com/forums/thread/806607), November 2025). It goes in the README's troubleshooting section, with that log line as the thing to search for.

### 10. Separators in Finder Sync menus

Confirmed before macOS 27. A forum report says the separator renders as blank vertical space, an empty menu row. The only reply, from another developer, says it "seems to be fixed on macOS 27.0" ([thread 836136](https://developer.apple.com/forums/thread/836136), June to September 2026). Phase 1 renders one on 27.2.1 and records what Finder draws.

### 11. Distributed notifications from the sandbox

Confirmed by experiment and by Apple's reference, and the behavior is stricter than the claim. I built a sandboxed probe and an unsandboxed listener in a scratch folder. The probe posted one notification with a `userInfo` dictionary and one with only an `object` string. macOS refused the first entirely and logged "attempt to post distributed notification 'dev.okurisaki.probe' thwarted by sandboxing." The second arrived with its `object` string intact.

Apple's reference for `postNotificationName(_:object:userInfo:deliverImmediately:)` says the same thing: "Sandboxed apps can send notifications only if they do not contain a dictionary." So the payload isn't stripped. The whole notification is lost, and the sender only learns about it from a console message.

## Architecture

The proposed architecture holds up, with four adjustments. The extension registers each mounted volume as well as `/`, and it checks destination availability itself. It opens the handoff URL with the host app named explicitly, so no other app can intercept a request. The copy engine lives in the shared package so it can be tested without launching the app.

### Targets

| Target | Kind | Sandbox | Owns |
|---|---|---|---|
| `Okurisaki` | Host app, background agent | No; hardened runtime, Developer ID | Settings, first-launch guide, request handling, copy engine calls, notifications |
| `OkurisakiFinder` | Finder Sync extension | Yes | Menu, selection capture, request file, URL handoff |
| `OkurisakiKit` | Local Swift package, two library targets | Not applicable | `OkurisakiKit`: models, destination store, request format, validation. `CopyEngine`: copying, collision naming, reports |

The extension links only `OkurisakiKit`. The host links both. Putting the copy engine in the package means `swift test` runs every Phase 3 case in temporary folders, with no app launch and no signing.

The host sets `LSUIElement` so it has no Dock icon. It switches to the regular activation policy while the settings or first-launch window is open, then back to accessory when the window closes. It doesn't register as a login item in version 1, because the URL scheme launches it on demand. Its About window explains the name in one line and links to okurisaki.com.

### Shared state

Both targets join one App Group with a Team ID prefix: `$(DEVELOPMENT_TEAM).<bundle prefix>.Okurisaki`. On macOS this form needs no registration in the developer portal and no provisioning profile. It also avoids the prompt macOS 15 added for apps that claim a group they can't prove they own. Quinn's App Groups post covers both forms ([thread 721701](https://developer.apple.com/forums/thread/721701), revised August 2025).

The iOS-style `group.` form needs a Developer ID provisioning profile embedded in every target that claims it. That would make every contributor register App IDs before their first build. The cost of skipping profiles is that macOS marks the entitlements as unvalidated, which breaks the data protection keychain. Okurisaki doesn't use the keychain, so that doesn't matter yet. If Phase 1 shows macOS 27 prompts or refuses without a profile, I'll add profiles and tell you.

On this Mac, CleanMyMac and OneDrive use the Team ID form, and Supercharge uses the `group.` form with an embedded profile.

The host writes `destinations.json` to the group container. The extension reads it on every `menu(for:)` call, so a settings change shows up on the next right-click without restarting Finder. The file is small, so reading it per click costs nothing noticeable.

```json
{
  "version": 1,
  "destinations": [
    { "id": "6F1C0E4A-…", "label": "Inbox", "path": "/Users/me/Inbox", "bookmark": "<base64>" }
  ]
}
```

The host writes the file atomically, so the extension never reads half a file. The `version` field exists because this is persisted data. A future format change has to read version 1.

The host stores ordinary bookmark data. It doesn't need security-scoped bookmarks, because it isn't sandboxed. It resolves each bookmark on launch, when settings open, and before each copy, then updates `path` if the folder moved or was renamed.

### Missing destinations

The extension checks `FileManager.fileExists(atPath:)` for each destination while it builds the menu and disables the ones that are missing. The app sandbox profile allows metadata reads on every path (claim 3), and my sandboxed probe confirmed it could check paths under home. Phase 1 confirms the same holds inside a real Finder Sync extension. If it doesn't, the host keeps an `available` flag in the store and refreshes it when volumes mount or unmount. The settings window runs the same check and flags each missing destination.

One limit remains. A folder renamed while the host isn't running shows as missing until the host next resolves its bookmark. Phase 2 tests whether the extension can resolve the bookmark itself, which would remove the limit.

### Handoff: request file plus URL scheme

I recommend the proposed design: the extension writes a request file to the group container, then opens `okurisaki://send?request=<uuid>`. "Edit Destinations…" opens `okurisaki://settings` the same way.

| Option | Works from the sandbox | Launches the host | Cost |
|---|---|---|---|
| URL scheme with a request file | Yes, with no entitlement and no approval | Yes, through LaunchServices | Any process can send the URL, and any app can claim the scheme |
| XPC through a launchd agent | Yes, if the Mach service name starts with the App Group ID | Yes, launchd starts it on demand | A launch agent registered with `SMAppService`; macOS notifies the user, lists it under App Background Activity, and lets them switch it off |
| Distributed notification | Only with an `object` string | No | Lost when the host isn't running; the sandbox refuses any `userInfo` payload (claim 11) |

Developers have shipped the URL scheme from Finder Sync extensions ([thread 714774](https://developer.apple.com/forums/thread/714774)), and every shipping extension I inspected on this Mac imports `NSWorkspace`. Apple DTS has suggested XPC for Finder Sync since 2019, through a login item both sides can see ([thread 112628](https://developer.apple.com/forums/thread/112628)).

XPC's real advantages are authentication and a reply: the host could check the caller's code signature and acknowledge each request. They aren't worth the cost. The user would get a "Background Items Added" notification, and could later switch off the agent in Settings without realizing that breaks the menu. The URL scheme's weaknesses have cheaper fixes, covered next.

The extension doesn't rely on the scheme to find the host. It opens the URL with `NSWorkspace.open(_:withApplicationAt:configuration:)`, pointing at the app that contains it, two levels above the extension's own bundle. Another app that claims `okurisaki://` then never sees a request. Phase 1 confirms that call works from the sandbox. Anyone can still send the URL to the host, and the validation below covers that.

I found no documented URL length limit in LaunchServices. Ed Ford of Apple DTS wrote that opening a URL "isn't a general purpose data exchange API" ([thread 786666](https://developer.apple.com/forums/thread/786666), June 2025). The request file sidesteps the question.

The request file is JSON:

```json
{
  "version": 1,
  "id": "1D3E…",
  "createdAt": "2026-11-26T19:40:00Z",
  "destinationID": "6F1C0E4A-…",
  "sources": ["/Users/me/Desktop/report.pdf"]
}
```

Paths stay out of the URL, so a selection of 1,000 items never runs into a URL length limit.

### Treating requests as untrusted

The host validates each request before it copies anything:

1. The `request` value must parse as a UUID. That rules out path traversal, because the host builds the file path itself.
2. The file must exist in `Requests/` inside the App Group container. The host reads it, then deletes it.
3. The request must be younger than 10 minutes. The host deletes stale request files at launch and never runs them.
4. The destination ID must exist in the host's own store.
5. Every source must exist. Missing sources count as failures in the report; they don't stop the batch.

The worst a forged request can do is copy files the user already owns into a folder the user already chose, without overwriting anything. There's one subtler risk. Say a local process lacks privacy access to Documents, but the host has it. That process could forge a request asking the host to copy files from Documents into a destination the attacker can read. macOS shows a "would like to access data from other apps" prompt in some of these cases, which would block that path. I haven't confirmed that it covers a group container on macOS 27, so Phase 1 checks it with a plain unsandboxed tool. If the prompt doesn't fire, the extension can sign each request with a key both targets share. That needs the keychain, and with it provisioning profiles, so I'd leave it out of version 1 unless Phase 1 shows the gap is real.

### Where the menu appears

At launch, the extension sets `directoryURLs` to `/` plus every volume from `FileManager.mountedVolumeURLs`, skipping hidden volumes. It updates the set on `NSWorkspace` mount, unmount, and rename notifications. Finder won't show the menu in the Applications folder or iCloud Drive, and probably not in File Provider folders either. Phase 1 confirms the list, and the README states it.

### Menu

The extension returns a menu only for `FIMenuKindContextualMenuForItems`. It holds one item, "Send To," with a submenu:

1. Each destination, in your order. Missing destinations are disabled.
2. A separator, unless Phase 1 shows it renders as a blank row.
3. "Edit Destinations…"

With no destinations, the submenu shows a disabled "No Destinations" item above "Edit Destinations…".

Each destination item's action is one method on the `FIFinderSync` subclass. The extension keeps the list of destination IDs it used to build the menu and maps the clicked item back by `tag`. If Phase 1 shows `tag` doesn't survive, the fallback is the item's title, with labels kept unique in settings.

`FIFinderSync` isn't annotated for Swift concurrency, but building an `NSMenu` requires the main actor. The extension target keeps the default `nonisolated` isolation, and each override wraps its AppKit work in `MainActor.assumeIsolated`. That call traps loudly if Finder ever calls in off the main thread, and Phase 1 confirms it doesn't.

### Copy engine

The engine is a `nonisolated` struct with one `@concurrent` async method, so copying never blocks the main actor. It copies a batch's items one at a time. The copies are disk-bound, and parallel copies to one disk add complexity without adding speed.

Collision handling relies on the copy itself. `FileManager.copyItem` refuses to overwrite, so the engine tries "report.pdf," then "report 2.pdf," then "report 3.pdf" until one succeeds. There's no gap between checking a name and using it, so two batches can't race for the same name. Phase 3 matches Finder's exact naming for folders, names that already end in a number, and names with more than one dot.

| Case | Behavior |
|---|---|
| Name collision | Keep both, Finder-style numbering |
| Source already in the destination | Treated as a collision, so you get "report 2.pdf" |
| Destination inside a selected folder | That item fails with "can't copy a folder into itself"; the rest copy |
| Destination missing | The batch fails with one notification |
| Permission failure | The item fails, and the message names the macOS privacy setting to check |
| Some items fail | The rest copy, and the notification reports both counts |
| Symbolic link | Copied as a link, not followed |
| App bundle or other package | Copied whole |
| iCloud file not downloaded | Skipped and reported (open question 6) |
| Very long name | The base name is trimmed so the numbered copy fits the 255-byte limit |
| Failure partway through a folder | The engine removes the partial copy it created, as Finder does |

The host isn't sandboxed, but macOS privacy protection still applies. The first copy from Desktop, Documents, Downloads, or a removable volume triggers a system prompt for Okurisaki itself. The first-launch guide mentions this, so the prompt isn't a surprise.

On APFS, `FileManager.copyItem` should clone files on the same volume, which makes most copies close to instant. Phase 3 measures it. If it doesn't clone, the engine calls `copyfile(3)` with `COPYFILE_CLONE`.

### Notifications

The host requests notification permission during the first-launch guide. Each batch posts one notification, such as "Copied 3 items to Inbox" or "Copied 2 of 3 items to Inbox. 1 couldn't be copied." Clicking it reveals the destination in Finder. The host sets its notification delegate before launch finishes, so a click that relaunches the host still reaches it. If you turn notifications off, the settings window shows a note that results won't appear, and failures still go to the unified log.

### Progress window

I'm not proposing one. Same-volume copies on APFS clone almost instantly, and a menu-driven copy of a few files is the common case. Phase 3 times a 5 GB copy into a temporary disk image, which macOS treats as a second volume, so your real drives stay untouched. If that feels broken without feedback, I'll raise a progress window then.

### Settings window

The settings window is a SwiftUI list of destinations in menu order. You add a folder with the Add button, which opens a folder picker, or by dragging folders in from Finder. You rename a label in place, drag rows to reorder them, and remove a row with the Delete key or the Remove button. Adding a folder that's already in the list selects the existing row instead of making a duplicate. Every control works from the keyboard.

### First-launch guide

The first launch opens a window with three steps: enable the extension, allow notifications, and add a first destination. It shows the live `isExtensionEnabled` state, and its button calls `showExtensionManagementInterface()`. It rechecks the state whenever the app becomes active again.

### Logging and privacy

The host and extension log with `Logger`, one subsystem per target. Paths are personal data, so they stay redacted in the log by default. Version 1 makes no network calls and collects no telemetry, and neither target has a network entitlement.

## File layout

```text
OkurisakiApp/
├── project.yml                    XcodeGen spec, the source of truth for the project
├── Config/
│   ├── Base.xcconfig              shared settings; includes Local.xcconfig
│   ├── Local.xcconfig             gitignored: DEVELOPMENT_TEAM, BUNDLE_PREFIX
│   └── Local.xcconfig.example     documents the two values (Phase 4)
├── App/                           host target "Okurisaki"
│   ├── OkurisakiApp.swift
│   ├── AppDelegate.swift          URL handling, activation policy
│   ├── Requests/RequestHandler.swift
│   ├── Settings/                  SwiftUI settings window
│   ├── Onboarding/                first-launch guide
│   ├── Notifications/
│   ├── Info.plist                 LSUIElement, CFBundleURLTypes (okurisaki)
│   └── Okurisaki.entitlements     App Group only; no sandbox
├── FinderExtension/               extension target "OkurisakiFinder"
│   ├── FinderSync.swift
│   ├── Info.plist                 NSExtensionPointIdentifier com.apple.FinderSync
│   └── OkurisakiFinder.entitlements  sandbox and App Group
├── Packages/OkurisakiKit/
│   ├── Package.swift
│   ├── Sources/OkurisakiKit/      Destination, DestinationStore, SendRequest, RequestValidator, AppGroup
│   ├── Sources/CopyEngine/        CopyEngine, CollisionNamer, CopyReport
│   └── Tests/                     OkurisakiKitTests, CopyEngineTests (Swift Testing)
├── scripts/                       install-dev.sh now; build, sign, notarize, package in Phase 4
├── docs/                          kickoff.md, plan.md, adr/, manual-test.md
├── tasks/                         todo.md, lessons.md, spec.md (Engineering Playbook)
├── AGENTS.md, CLAUDE.md           Engineering Playbook core and Claude bridge
└── .github/workflows/ci.yml       Phase 4
```

I'd gitignore the generated `Okurisaki.xcodeproj`, so `project.yml` stays the only source and nobody hand-edits the project. That makes XcodeGen a build requirement for contributors and CI (open question 7).

## Build settings

Both targets use the Swift 6 language mode with complete concurrency checking and Approachable Concurrency. The host target sets default actor isolation to `MainActor`, which suits an app full of UI. The extension and the package keep `nonisolated`. The package is a library, and the extension subclasses a class with no concurrency annotations.

## Commands

| Task | Command |
|---|---|
| Generate the project | `xcodegen generate` |
| Build | `xcodebuild -project Okurisaki.xcodeproj -scheme Okurisaki -configuration Debug build` |
| Test everything | `xcodebuild -project Okurisaki.xcodeproj -scheme Okurisaki test` |
| Test the package fast | `swift test --package-path Packages/OkurisakiKit` |
| Lint | `xcrun swift-format lint --strict --recursive App FinderExtension Packages` |
| Install for manual tests | `scripts/install-dev.sh`: build, copy to /Applications, register with `pluginkit`, restart Finder |

`install-dev.sh` restarts Finder, so I'll ask before the first run in each session, as the kickoff requires.

## Test plan

Unit tests use Swift Testing, run in fresh temporary folders, and never touch your real folders. Anything that needs Finder, System Settings, or a privacy prompt goes in `docs/manual-test.md`.

### Phase 1: prove the platform

The host logs each request it receives. I record each result in `docs/adr/0001-architecture.md`.

| Check | Pass means |
|---|---|
| Menu on the Desktop and in the home folder | "Send To" shows two hardcoded items |
| Menu on HUBDRIVE and MM-BACKUP | Appears once the volumes are registered; right-click only, no copies |
| Menu after mounting and unmounting a disk image | Appears and disappears with the volume |
| Menu in iCloud Drive, OneDrive, and /Applications | Recorded; expected to fail, and listed as known limits |
| "Send To" next to Supercharge's items | Both extensions' items appear |
| Sidebar icon on registered volumes | No stray app icon, or `CFBundleSymbolName` fixes it |
| Choosing an item with the host running | The host logs every selected path |
| Choosing an item with the host quit | The host launches and logs every selected path |
| `NSWorkspace.open(_:withApplicationAt:configuration:)` from the extension | The URL reaches the containing host app |
| Team ID App Group with no profile | Both targets read and write the container with no prompt |
| An unsandboxed tool writes into the group container | macOS prompts, or the request-signing question comes back |
| `showExtensionManagementInterface()` | Opens the right pane; record the row that holds Finder Sync |
| `tag` on the clicked item | Recorded; picks between tag and title mapping |
| Separator | Recorded; keeps or drops the separator |
| Extension reads a selected Desktop file | Recorded, read-only; decides the App Store question |
| Extension checks a destination path exists | Recorded; decides where availability lives |
| Thread for `menu(for:)` and actions | Main thread, or the design changes |
| "Would like to start syncing" alert | Recorded either way |

### Phase 2: destinations and settings

Unit tests cover the store: add, rename, reorder, remove, a save and load round trip, an unknown future version, and a corrupt file. They cover the request validator: a malformed UUID, a missing file, an expired request, an unknown destination, missing sources, and a valid request. The manual check: rename a destination in settings, right-click in Finder, and see the new label without restarting Finder.

### Phase 3: the copy engine

Each kickoff case gets its own test in a temporary folder:

| Case | How the test sets it up |
|---|---|
| Name collision | Pre-create "report.pdf" and "report 2.pdf" in the destination |
| Source already in the destination | Copy a file into its own folder |
| Destination inside a selected folder | Select a folder and target its subfolder |
| Destination missing | Delete the destination before the copy |
| Permission failure | A source or destination with no read or write permission |
| Partial batch failure | Mix good sources with unreadable ones and check both counts |
| Symbolic link | A link to a file and a link to a folder |
| Package | A synthetic `.app` bundle and a `.rtfd` package |
| iCloud file not downloaded | An injected download-status check reports "not downloaded" |
| 1,000 items | Generated files, in the slower integration suite |
| Unicode and long names | Emoji, accents in both normalization forms, and a 255-byte name that collides |

Real privacy prompts and real iCloud placeholders can't run in a temporary folder, so they go in the manual checklist. Cross-volume copies, including the 5 GB timing run, target a temporary disk image.

### Phase 4: ready for open source

A clean clone in a temporary folder builds and passes tests by following only the README. CI runs the same build and tests on pull requests with no signing secrets.

## Engineering Playbook setup

At the start of Phase 1, I'll follow the playbook's `INSTALL.md` to add `AGENTS.md`, the playbook skill, and a `CLAUDE.md` bridge. I'll show you that merge before writing it. Each phase then gets `tasks/spec.md` and `tasks/todo.md`, and lessons go in `tasks/lessons.md`.

The kickoff and the playbook disagree in three places, and the kickoff wins each time. I'll record them in the Project section of `AGENTS.md`:

| Topic | Playbook | Kickoff, which wins |
|---|---|---|
| Branch name | `<type>/<short-description>` | `main` for the first commit, `build/v1` after it |
| Flow | Commit, push, open a PR | Commit after each approved checkpoint; never push without your approval |
| PR size | 400 lines or fewer | No PRs until the GitHub repo exists |

## Open questions

The first two block Phase 1. The rest have a default I'll use unless you say otherwise.

1. What bundle ID prefix should I use, for example `com.okurisaki` or `dev.vinny`?
2. Which Team ID should signing use? You can write it into the gitignored `Config/Local.xcconfig` yourself, or tell me and I'll create the file. Your keychain holds more than one Developer ID Application identity, so I won't pick one.
3. Minimum macOS: I'll use 27.0, per the kickoff's default.
4. App Group identifier: I'll use the Team ID form, `$(DEVELOPMENT_TEAM).<bundle prefix>.Okurisaki`, with no provisioning profiles, so any contributor can build with their own team.
5. Handoff: I'll use the URL scheme with a request file, as recommended above.
6. iCloud files that aren't downloaded: I'll skip them and report them as failures with a "download it first" message. The alternative is to download them first, which can stall a batch for minutes on a slow connection.
7. XcodeGen: I'll gitignore the generated project and list `brew install xcodegen` as a prerequisite for contributors and CI. It's a build tool, not a code dependency, but it's third-party, so I'm asking.
8. Partial copies: when a folder copy fails partway, I'll delete the partial copy Okurisaki created, as Finder does. It only ever deletes what that same copy created.

## What comes next

With your approval, I commit `docs/kickoff.md` and this plan to `main`, create `build/v1`, install the playbook, and start Phase 1.
