# Okurisaki

Okurisaki adds Send To to Finder's right-click menu on the Mac. Select files or folders, right-click, choose Send To, and pick one of the folders you've saved. Okurisaki copies every selected item into that folder.

The name is the Japanese word 送り先, "the place you send something to." Say it oh-koo-ree-sah-kee.

## Download

Get Okurisaki from [okurisaki.com](https://okurisaki.com). It needs macOS 27 or later. The download is a disk image signed with a Developer ID and notarized by Apple. The app updates itself with [Sparkle](https://sparkle-project.org).

## Getting started

1. Open the disk image and drag Okurisaki to your Applications folder.
2. Open Okurisaki. Its setup window has three steps.
   - Turn on the Finder extension. System Settings lists Okurisaki under General › Login Items & Extensions › File Providers. The setup window's Open System Settings button opens that list, and you switch Okurisaki on there.
   - Allow notifications, so you hear when a copy finishes or fails.
   - Add a destination, a folder to send things to.
3. Right-click a file in Finder and choose Send To.

The first time you send something from Desktop, Documents, or Downloads, macOS asks whether Okurisaki can open that folder. Choose Allow, so the copy can go ahead.

## Using it

Each Send To copies the selected items into the folder you pick, and the originals stay where they are, unchanged. A copy never replaces a file that's already there. When a name is taken, the copy gets a number, such as `photo 2.jpg`. When the batch finishes, one notification says what was copied and what wasn't, and clicking it opens the destination in Finder.

Choose Edit Destinations… at the bottom of the Send To menu to open settings. There you can add folders with Add Folder… or by dragging them in from Finder, rename a destination, change the order, and remove destinations. If a destination's folder goes missing, such as on a drive that isn't connected, Send To shows it dimmed and settings marks it Missing.

Okurisaki keeps running in the background after you close its windows, so the next Send To doesn't wait for it to launch. Open it again from Applications to get back to settings. The second time Okurisaki launches, it asks whether to check for updates automatically. You can also choose Check for Updates… from its menu or in settings.

## Privacy

Okurisaki has no account and collects no telemetry. Its only network traffic is Sparkle's update check and download from okurisaki.com, and it checks on its own only after you say yes. Sparkle's optional profile of your Mac stays off, and the Finder extension makes no network calls. Your destination list stays on your Mac. The [privacy page](https://okurisaki.com/privacy.html) has the details, including how to remove everything Okurisaki stores.

## Troubleshooting

If Send To doesn't appear, check that Okurisaki is switched on under System Settings › General › Login Items & Extensions › File Providers. If it is, check whether the file sits in iCloud Drive or OneDrive, where Send To didn't appear in testing (see Known limits). A device management profile can also block the extension while System Settings still shows it switched on, so on a managed Mac, ask whoever manages it. As a last step, restart Finder by running `killall Finder` in Terminal, which closes your open Finder windows.

If copies from Desktop, Documents, or Downloads fail, you may have chosen Don't Allow when macOS asked about that folder. Allow Okurisaki in System Settings › Privacy & Security › Files & Folders.

If a destination is dimmed, Okurisaki can't find its folder. Connect the drive it lives on, or remove the destination and add the folder again.

If no notification arrives after a copy, check that notifications for Okurisaki are on in System Settings › Notifications, and that a Focus isn't holding them.

## Known limits

- Send To didn't appear in iCloud Drive or OneDrive folders in testing. In iCloud Drive, Finder builds its right-click menu without asking Okurisaki's extension. Other cloud folders, such as Google Drive and Dropbox, haven't been tested.
- Okurisaki copies. It doesn't move files.
- There's no progress window, and copies to slow USB and network drives haven't been tested.
- Quitting Okurisaki during a copy ends that copy, and so do choosing Install and Relaunch for an update, logging out, and restarting. A copy that ends early this way, or in a crash or power loss, posts no notification. A hidden `.okurisaki-copy-` item can also stay in the destination. Finder hides it, and Okurisaki doesn't remove it.
- There's no Mac App Store version. The App Store requires the whole app to be sandboxed, and a sandboxed app can't read the files you select in Finder.
- The Finder extension hands each Send To to the app as a request, and version 1 doesn't sign those requests. Another app signed by the same developer team could write one. In testing, apps with Full Disk Access could write one, and the one app tried without it, Script Editor, was refused. Third-party apps without Full Disk Access haven't been tested. A forged request can only copy files into a folder already in your destination list, and it never replaces a file. The app also rejects a request that's more than 10 minutes old.

[`docs/adr/0002-copy-engine.md`](docs/adr/0002-copy-engine.md) lists more of the copy engine's edge cases, such as locked folders and exFAT drives.

## Building from source

You need macOS 27, Xcode, XcodeGen, and an Apple Development signing certificate for your team. Version 1 was built with Xcode 27.2 and XcodeGen 2.49.0. The code is Swift 6, with complete concurrency checking.

```sh
brew install xcodegen
cp Config/Local.xcconfig.example Config/Local.xcconfig
```

Set `DEVELOPMENT_TEAM` in `Config/Local.xcconfig` to your Team ID. Git ignores that file, so your Team ID stays out of the repo. The App Group identifier comes from your Team ID and the bundle ID, so the build needs no provisioning profiles.

```sh
xcodegen generate
scripts/install-dev.sh
```

`xcodegen generate` writes `Okurisaki.xcodeproj` from `project.yml`. Run it again after you add or remove a source file. Git ignores the generated project. `scripts/install-dev.sh` builds a Debug copy, installs it as `/Applications/Okurisaki.app`, and registers its Finder extension. It replaces an earlier development copy with the same bundle ID, and it stops with a message if another app is at that path. If you have the downloaded release installed, move it to the Trash first, because macOS can block a script from changing an app signed by another developer. Add `--restart-finder` to restart Finder afterward, which closes its windows.

Install with that script rather than a plain `xcodebuild build`. Finder loads extensions reliably only from an installed app, and a plain build registers a second copy of the extension from the build folder. If Send To disappears after a build, `pluginkit -m -A -D -v -i dev.vinny.okurisaki.finder` should list one path, and `pluginkit -r <path>` removes any other. Use your own bundle ID plus `.finder` if you set `OKURISAKI_BUNDLE_ID`.

Run the tests and the linter with these commands. The Xcode test action runs the package's tests without compiling the app, so a passing run doesn't prove the app builds. `scripts/install-dev.sh` is the build.

```sh
swift test --package-path Packages/OkurisakiKit
xcodebuild -project Okurisaki.xcodeproj -scheme Okurisaki -derivedDataPath build/DerivedData -destination 'platform=macOS' test
xcrun swift-format lint --strict --recursive App FinderExtension Packages
```

[`docs/manual-test.md`](docs/manual-test.md) holds the checks only a person can run in Finder.

## Project layout

- `App/` is the host app. It shows the setup window and settings, copies files, posts notifications, and checks for updates. It isn't sandboxed.
- `FinderExtension/` is the sandboxed Finder Sync extension. It builds the Send To menu and hands each request to the app.
- `Packages/OkurisakiKit/` is a Swift package with two libraries. `OkurisakiKit` holds the destination store and the request format, and `CopyEngine` does the copying.
- `Config/` holds the shared build settings and the example for your local signing settings.
- `scripts/` holds the development install, the release build, and their helpers.
- `docs/` holds the architecture plan, the decision records in `docs/adr/`, the manual test checklist, and the release notes.
- `tasks/` holds the spec, plan, and lessons for the current work, and `AGENTS.md` holds the rules coding agents follow in this repo.

## Releases

`scripts/release.sh` builds a release. It notarizes and staples the app and its disk image, then writes a signed entry into the update feed. It needs the maintainer's notarization profile and Sparkle signing key, so only the maintainer runs it.

## License

Okurisaki is available under the [MIT license](LICENSE). It includes [Sparkle](https://github.com/sparkle-project/Sparkle), which has its own MIT-style [license](https://github.com/sparkle-project/Sparkle/blob/2.10.1/LICENSE).
