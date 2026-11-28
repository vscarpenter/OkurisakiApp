Tier: non-trivial. The task adds two files, and the README runs well past 20 lines.

# MIT license and README

Spec: `tasks/spec.md`. Vinny asked for both on Nov. 27, 2026, after the repo went public. The Phase 4 plan, review record, and pre-publish gate are in commit `9646912`.

- [x] Spec
- [x] `LICENSE`: standard MIT text, "Copyright (c) 2026 Vinny Carpenter"
- [x] `README.md`, with every claim checked against its source (ledger below)
- [x] Link and path check: every relative link and backticked repo path exists, and every URL returned 200 on Nov. 27, 2026
- [x] vinny-voice verification pass
- [x] Fresh-context review of the README against its sources, and fixes
- [x] Commit on `build/v1`. Pushing waits for Vinny's go-ahead

## Claim ledger

| README claim | Source |
|---|---|
| Okurisaki adds Send To to Finder's right-click menu | `App/Onboarding/FirstLaunchGuide.swift:48` |
| Choosing a destination copies every selected item into that folder | `docs/kickoff.md:30`, `FinderExtension/SendToMenu.swift` |
| The name is 送り先, "the place you send something to," said oh-koo-ree-sah-kee | `docs/kickoff.md:11-12` |
| Download from okurisaki.com; macOS 27 or later | `project.yml:10`, okurisaki.com ("Okurisaki needs macOS 27 or later") |
| Disk image signed with Developer ID and notarized; updates with Sparkle | `scripts/release.sh:2-4`, `docs/adr/0003-sparkle-updates.md` |
| The setup window has three steps: Finder extension, notifications, a folder | `App/Onboarding/FirstLaunchGuide.swift:48,81,102,112` |
| System Settings lists Okurisaki under General › Login Items & Extensions › File Providers, and Open System Settings opens it | `docs/adr/0001-architecture.md:58,112`, `App/Onboarding/FirstLaunchGuide.swift:84-88` |
| Originals stay unchanged, and a copy never replaces an existing file | `docs/releases/1.0.0.md`, okurisaki.com/privacy.html ("What it touches") |
| A taken name gets a number, such as `photo 2.jpg` | `docs/releases/1.0.0.md` |
| One notification per batch says what was and wasn't copied; a click opens the destination in Finder | `docs/releases/1.0.0.md`, `App/Notifications/ResultNotifier.swift:72` |
| Edit Destinations… ends the Send To menu and opens settings | `FinderExtension/SendToMenu.swift:6,35` |
| Settings adds folders with Add Folder… or by dragging, renames, reorders, and removes | `App/Settings/SettingsView.swift:66,101-120`, `App/Settings/DestinationRow.swift:29` |
| A missing destination is dimmed in Send To and marked Missing in settings | `App/Settings/DestinationRow.swift:40-43`, `docs/adr/0001-architecture.md:110` |
| The app keeps running after its windows close; opening it again shows settings | `App/AppDelegate.swift:54-66`, `App/WindowCoordinator.swift:36-42` |
| It asks about automatic checks the second time it opens; Check for Updates… is in its menu and settings | okurisaki.com/privacy.html ("Update checks"), `App/Settings/UpdatesBar.swift:29`, `App/MainMenu.swift:23` |
| No account, no telemetry; the only network traffic is Sparkle from okurisaki.com, after consent; profiling off; the extension makes no calls | `AGENTS.md` (Project, kickoff rules), okurisaki.com/privacy.html |
| The privacy page explains how to remove everything | okurisaki.com/privacy.html ("Removing everything") |
| Notifications turn on in System Settings › Notifications | `App/Onboarding/FirstLaunchGuide.swift:98`, `App/Settings/SettingsView.swift:90` |
| A device management profile can block the extension while Settings shows it on | `docs/plan.md:35` (confirmed from Apple's docs, untestable on this Mac) |
| Send To never appears in iCloud Drive or OneDrive; other cloud folders are untested | `docs/adr/0001-architecture.md:49,115`, okurisaki.com |
| Okurisaki copies and doesn't move | `docs/kickoff.md:30` ("Version 1 copies only") |
| No progress window; slow USB and network drives untested | `docs/adr/0002-copy-engine.md:51` |
| Quitting during a copy ends it, and so does Install and Relaunch | Phase 4 review, N17 (`git show 9646912:tasks/todo.md`, line 99) |
| A crash or power loss can leave a hidden `.okurisaki-copy-` item that Finder hides and Okurisaki never removes | `docs/adr/0002-copy-engine.md:52` |
| No Mac App Store version, because a sandboxed extension can't read the selection | `docs/adr/0001-architecture.md:109` |
| Requests aren't signed; same-team apps could write one; outside apps needed Full Disk Access in testing; requests over 10 minutes old or naming an unknown destination are rejected | `docs/adr/0001-architecture.md:117` |
| Build needs macOS 27, Xcode 27.2, XcodeGen 2.49.0 (installed with Homebrew), and an Apple Development certificate; Swift 6 with complete concurrency checking | `AGENTS.md` (Stack), `Config/Base.xcconfig:17-18`, `docs/plan.md:394`; `xcodegen --version` and `xcodebuild -version` on this Mac |
| `DEVELOPMENT_TEAM` goes in the gitignored `Config/Local.xcconfig` | `Config/Local.xcconfig.example`, `.gitignore` |
| The App Group comes from the Team ID and bundle ID, with no provisioning profiles | `Config/Base.xcconfig:6`, `docs/plan.md:131,391` |
| `xcodegen generate` writes the gitignored project; rerun after adding or removing a file | `AGENTS.md` (Commands), `.gitignore` |
| `install-dev.sh` builds Debug, installs to /Applications, registers the extension, replaces only the same bundle ID, and takes `--restart-finder` | `scripts/install-dev.sh:2-9,28-51` |
| A plain build registers a second extension copy; check and remove strays with `pluginkit` | `AGENTS.md` (Commands, Gotchas), `tasks/lessons.md` |
| The test and lint commands, and the test action doesn't build the app | `AGENTS.md` (Commands) |
| Package libraries `OkurisakiKit` and `CopyEngine` | `Packages/OkurisakiKit/Package.swift:16,18` |
| `release.sh` notarizes and staples the app and DMG, writes a signed feed entry, and needs the notarization profile and signing key | `scripts/release.sh:2-18` |
| Sparkle has its own MIT-style license | Sparkle's `LICENSE` in `build/DerivedData/SourcePackages/checkouts/Sparkle`, and github.com/sparkle-project/Sparkle/blob/2.x/LICENSE |

Not verified: a clean clone building by following the README. Running it would register a second Finder extension beside Vinny's installed 1.0.0.

## Review

A reviewer in a fresh context got the request, the kickoff, the spec, and the sources, not a summary. It found nothing BLOCKING, and `LICENSE`, the links, the UI strings, and the private-data check came back clean. All six IMPORTANT findings were checked against the sources and fixed:

- OneDrive: "never appears" rested on an open item (ADR 0001, manual check 21). The README now says Send To didn't appear there in testing, and gives the cause only for iCloud Drive.
- A quit, an Install and Relaunch, a logout, or a restart mid-copy also leaves the hidden `.okurisaki-copy-` item and posts no notification. The app has no quit handling, and the engine removes the item only when a copy fails. ADR 0002 line 52 has the same gap and is left for a later change.
- The test action note sent readers toward a plain `xcodebuild build`. It now says the test action doesn't compile the app and that `scripts/install-dev.sh` is the build.
- The folder-access prompt is in Getting started, matching the setup window's words, and Troubleshooting points at Privacy & Security › Files & Folders.
- The forged-request entry states what was tested and what wasn't, and what a forged request can do.
- Builders with the downloaded release installed move it to the Trash first, since macOS can block a script from changing an app another developer signed. This is the reviewer's inference, not an observed failure.

NITs fixed: the setup step's title, "the second time Okurisaki launches", the App Store reason, a Focus as another cause of a missing notification, "built with" versions instead of exact requirements, the Sparkle license link pinned to 2.10.1, and a managed-Mac pointer. Declined: the claim that an accepted update replaces a source build, which the reviewer read in Sparkle's code but didn't run. Open for Vinny: whether the README should say how to report a bug.

## Assumptions

- "Copyright (c) 2026 Vinny Carpenter" matches the git author and the kickoff's ownership.
- The README stays silent on whether outside contributions are welcome, since the contributing guide is out of scope.
- The README names no price, matching the site's rule.

## Resuming From Here

- Done: `LICENSE`, `README.md`, the spec, the claim ledger, the review and its fixes, committed on `build/v1`.
- Next: push `build/v1` and merge into `main` when Vinny says so. Manual check 21 (a Send To click in OneDrive) would settle the README's OneDrive line.
- Blockers: none.
- Needs decision: relaunching during a copy (N17), the forged-request cases (dashboard Q14), the Phase 1 ledger, `tasks/implementation-notes.md` (Q15), the rest of the open-source items, which are now a contributing guide, a changelog, and CI (Q16), and whether `deploy.sh` may depend on Node (Q21).
- The kickoff also asks for the name line and site link in the About window, which the app doesn't have yet.
- Housekeeping for Vinny: the Phase 3 reviewer's scratch builds, about 200 MB, are still in the system temp folder as `review-build` and `review-probe-build`, and the session scratchpad holds scratch files.
