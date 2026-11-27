# Phase 4 spec: release version 1 with Sparkle

Approved by Vinny on Nov. 27, 2026, with the three changes marked "after review" confirmed later that day: ship version 1 as a Developer ID download from okurisaki.com, add Sparkle before shipping, use Sparkle's default update prompt, and create the update signing key. This reverses two kickoff items: automatic updates were a version 1 non-goal, and version 1 made no network calls. ADR 0003 records the change. The kickoff's open-source items (license, contributing guide, changelog, `Local.xcconfig.example`, GitHub Actions, README) are out of this spec.

## Goal

A notarized DMG of Okurisaki 1.0.0 that updates itself through Sparkle from `https://okurisaki.com/appcast.xml`, a release script that produces it, and a site ready to go live. Nothing is uploaded until Vinny approves publishing.

## Inputs and outputs

- Inputs: the committed tree, `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `Config/Base.xcconfig`, the gitignored `Config/Local.xcconfig`, a notarytool keychain profile named by `NOTARY_PROFILE`, the EdDSA key in the keychain under the account `okurisaki`, and release notes at `docs/releases/<version>.md`.
- Outputs of `scripts/release.sh`: a stapled `Okurisaki-<version>.dmg` holding a stapled app, copied to the site's `downloads/`, and the site's `appcast.xml` with a signed entry for it. The site defaults to `../okurisaki.com`, and `SITE_DIR` overrides it. The script builds the new appcast in a staging copy and changes the site only in its last step.

## Constraints

- Sparkle 2.10.1, pinned to the tag's commit, linked by the host app only. The Finder extension makes no network calls.
- `SUFeedURL` is `https://okurisaki.com/appcast.xml`, and `SUPublicEDKey` holds the public key. `SUEnableAutomaticChecks` stays unset, so Sparkle asks on the second launch. System profiling stays off.
- A scheduled update found while the app isn't in front arrives as a notification, including one found right after a launch from Finder. Clicking it brings Sparkle's window forward. When Sparkle would show its window right away with the app in front, it does. (Changed after review: Sparkle's own rule would also show the window in the first seconds after any launch.)
- Settings has a switch for automatic checks, a switch for Sparkle's "Automatically download and install updates" that works only while checks are on, and a "Check for Updates…" button. The app menu has "Check for Updates…", dimmed while Sparkle is checking. (The download switch was added after review, because Sparkle offers that choice and the privacy page says where to change it.)
- The app and the DMG are both notarized and stapled. The DMG is signed with the same Developer ID certificate as the app, named by its fingerprint because the keychain holds four with the same name.
- Each release's build number is higher than every build in the appcast.
- No push, tag, upload, or deploy without Vinny's approval.

## Edge cases

| Case | Behavior |
|---|---|
| Notifications are off or denied | The update window opens instead of the notice |
| The App Group container is unavailable | Updates and their notice still work, because the updater and the notification delegate live outside the services that need the container |
| Build number not above the appcast's highest | `release.sh` stops before building |
| A DMG for this version already exists in `downloads/` | `release.sh` stops before building |
| Uncommitted changes in the sources, release notes, or scripts | `release.sh` stops, unless `ALLOW_DIRTY=1` for a local test build |
| `ALLOW_DIRTY=1` without `SITE_DIR` | `release.sh` stops before building, so a test build can't reach the real site |
| The appcast has no build numbers | `release.sh` treats the highest as 0 instead of stopping silently |
| `Config/Local.xcconfig` overrides the version | `release.sh` stops before notarizing |
| A step fails after the build, including `generate_appcast` | The site is left as it was, and the script says it stopped |
| No release notes for the version | `release.sh` stops before building |
| Notarization returns anything but Accepted | `release.sh` prints Apple's log and stops, whatever notarytool's exit code |
| Sparkle replaces the app while Finder's extension runs | The Send To menu keeps working after the update |

## Out of scope

Delta updates, update channels, a Homebrew cask, a Mac App Store edition, the kickoff's open-source items, and uploading anything.

## Acceptance criteria and verification

1. The host links Sparkle 2.10.1 and the extension doesn't. Check: the built app's `Contents/Frameworks` and the extension's linked libraries (`otool -L`).
2. Info.plist carries the feed and key. Check: `plutil -p` on the release build.
3. A scheduled update in the background posts one notice. Clicking it opens Sparkle's window. Check: a local notice test with a scheduled check, then Vinny clicking.
4. Settings and the menu offer the check, and both switches follow Sparkle's settings. Check: Vinny, in the pre-publish checks.
5. `release.sh` refuses each bad input in the edge-case table. Check: one red run per refusal, recorded in `tasks/todo.md`.
6. `release.sh` produces a DMG that Gatekeeper accepts, holding a stapled app. Check: `spctl -a -t open --context context:primary-signature` on the DMG, `spctl -a -t exec` and `stapler validate` on the app inside.
7. Sparkle updates an installed 1.0.0 to a test 1.0.1 from a local feed, verifying the EdDSA signature, and the Send To menu works afterward. Check: the local update test, with Vinny confirming the menu.
8. The site's download, appcast, privacy text, and deploy passes are ready but not deployed. Check: the site's tests and a deploy dry run.
9. The Phase 3 naming check and manual checklist pass on the 1.0.0 release build before publishing. Check: Vinny, against `docs/manual-test.md`.

## Test stubs

There's no app test target (the scheme explains why), and the Sparkle code is wiring with no logic of its own. Criteria 3, 4, and 7 are verified end to end. `release.sh` gets one red run per refusal and one green run. The review fixes get `scripts/test-release.sh`, which stops the real script at the build step with a stub `xcodegen`, and runs `notarize`, `stage_appcast`, and `copy_to_site` alone against stubs. Its cases ran red against the script as reviewed and green after the fix.
