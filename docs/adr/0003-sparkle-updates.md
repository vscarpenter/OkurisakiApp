# ADR 0003: Version 1 updates itself with Sparkle

- Status: accepted. Vinny published Okurisaki 1.0.0 with Sparkle updates on Nov. 27, 2026.
- Date: Nov. 27, 2026
- Tested on: macOS 27.2.1, Xcode 27.2, Swift 6.4.2, Sparkle 2.10.1

## Context

The kickoff made two promises for version 1: no automatic updates, and no network calls. On Nov. 27, 2026, Vinny chose to ship version 1 as a Developer ID download from okurisaki.com and asked for Sparkle before shipping, so the people who download version 1 can get fixes without finding the site again. He chose Sparkle's default prompt and approved creating the signing key.

A Mac App Store edition stays out of reach, as ADR 0001 records, so the download is the only channel.

## Decision

- The host app links Sparkle 2.10.1 through Swift Package Manager, pinned in `project.yml` to the tag's commit, because `Package.resolved` lives in the generated project, which git ignores. The Finder extension doesn't link it and still makes no network calls.
- The feed is `https://okurisaki.com/appcast.xml`. Sparkle verifies each update with an EdDSA key. Its private half lives in Vinny's login keychain under the account `okurisaki`, separate from any other app's key, and the public half is `SUPublicEDKey` in Info.plist.
- `SUEnableAutomaticChecks` stays unset, so Sparkle asks on the second launch whether to check automatically. Until the person answers yes, the app contacts the network only when they choose "Check for Updates…". System profiling stays off.
- The app runs in the background, and Sparkle would open a scheduled update's window behind other apps, or take focus right after a launch, which here usually comes from a Send To click in Finder. The updater uses Sparkle's gentle reminders instead: unless Sparkle would show the window right away with the app in front, it posts a notification, and clicking it brings the update window forward. With notifications off, the window opens directly, because it's the only way left to learn about the update.
- Settings has two switches, for automatic checks and for Sparkle's "Automatically download and install updates", which Sparkle also offers in its second-launch question and its update window. The download switch works only while checks are on.
- The updater and the notification delegate live outside the services that need the App Group container, so updates and their notice still work if the container is unavailable.
- `scripts/release.sh` builds each release. It notarizes and staples the app, puts it in a DMG, signs the DMG with the same certificate (by fingerprint, since the keychain holds four with the same name), notarizes and staples the DMG, and adds a signed entry to the site's `appcast.xml`. It refuses to run without a notary profile, with uncommitted sources, release notes, or scripts, without release notes, when the DMG already exists, when the build number isn't higher than the appcast's highest, or for a test build (`ALLOW_DIRTY=1`) with no `SITE_DIR`. It builds the new appcast in a staging copy and changes the site only in its last step, so a failed run leaves the site as it was. It uploads nothing.
- Each release is a DMG with an Applications link, used for both the first download and Sparkle's updates. Delta updates are off.

## Consequences

- The privacy page and PRODUCT.md change: the app now contacts okurisaki.com for update checks once the person allows it, and for updates they install or let Sparkle download on its own. The site keeps no log of either, because CloudFront and S3 logging stay off.
- Losing the private key strands every installed copy. They'd keep running but could never update, and each person would need to download a new version by hand. Vinny backs the key up with `generate_keys --account okurisaki -x <file>` and stores the file somewhere safe.
- Every release needs a higher `CURRENT_PROJECT_VERSION`, because Sparkle compares build numbers, not the version people see.
- The release depends on two things outside the repo: the notary profile and the EdDSA key. Both live in Vinny's keychain, and neither enters git.

## Results

On Nov. 27, 2026, `scripts/release.sh` built 1.0.0 (build 2) and a throwaway 1.0.1 (build 3) into a scratch site served from `127.0.0.1:8765`. All four notarizations came back Accepted. 1.0.0 was installed from its DMG, with `SUFeedURL`, `SUEnableAutomaticChecks`, `SUAutomaticallyUpdate`, and an old `SULastCheckTime` set in its defaults.

| Check | Result |
|---|---|
| Sparkle checks the feed after launch | At 15:40:47, about 0.1 seconds after launch, it fetched the appcast, then the 1.0.1 DMG. With `SUAutomaticallyUpdate` set, it showed no window and called none of the app's update code |
| What the request carries | `User-Agent: Okurisaki/1.0.0 Sparkle/2.10.1`, plus `Host`, `Accept`, `Accept-Encoding`, `Accept-Language`, and `Connection`. No query string and no other headers |
| The installer verifies and waits | Sparkle's `Autoupdate` checked the signatures, then waited with the update ready while the app ran |
| The update installs on quit | 2 seconds after the app quit, `/Applications/Okurisaki.app` was 1.0.1 (3). `codesign --verify --deep --strict`, `spctl`, and `stapler validate` passed |
| The extension follows | `pluginkit -m` listed one registration, `dev.vinny.okurisaki.finder(1.0.1)`, enabled, from `/Applications`. Finder started a new extension process at 15:41:23, mapping the new binary, and it logged "Watching 3 folders" with no restart of Finder. The full listing (`-A -D`) also held two stray 0.1.0 Debug copies, both unregistered at 16:11 |

A second run at 16:11 checked the notice path, after the review fixes. A Debug build of 1.0.0 (build 2) was launched in the background with `SUEnableAutomaticChecks` on, automatic downloads off, and no last-check time, so Sparkle checked at launch. It fetched the appcast at 16:11:32. The notification center created and showed one notification, `dev.vinny.okurisaki.update`, at 16:11:33. No window opened, and nothing downloaded.

Vinny confirms the Send To menu after an update, clicking the notice, and the in-app update window, in the pre-publish checks. Sparkle's test-only warnings about an HTTP feed and a feed URL in defaults appeared as expected, and the test's `SU` defaults were deleted afterward.
