Tier: non-trivial. Phase 4 adds a third-party dependency, changes what the app sends over the network, adds a release script that signs and notarizes, and changes public pages.

# Phase 4: release version 1 with Sparkle

Spec: `tasks/spec.md`. ADR: `docs/adr/0003-sparkle-updates.md`. Vinny approved the plan on Nov. 27, 2026, at about 3:30 PM Central, with Sparkle's default update prompt and a new signing key. Publishing (uploading the DMG and appcast, deploying the site) waits for his explicit approval. The Phase 3 plan and review record are in commit `3eeb875`.

- [x] Phase 3 checkpoint commits, `f63fb0d` through `3eeb875`, after lint, both package suites, the build, and the Xcode test run passed
- [x] Dashboard for Phase 4
- [x] Sparkle 2.10.1 in `project.yml`, host only
- [x] EdDSA key in the login keychain under the account `okurisaki`; feed and public key in Info.plist
- [x] `Updater`: Sparkle's standard controller with gentle reminders as a notification, routed through `ResultNotifier`
- [x] "Check for Updates…" in the app menu, and `UpdatesBar` in settings
- [x] Version 1.0.0, build 2, and `docs/releases/1.0.0.md`
- [x] `scripts/release.sh` and its refusals (red runs below)
- [x] Spec and ADR 0003
- [x] Green run: 1.0.0 and a throwaway 1.0.1 into a scratch site. Four notarizations Accepted, and Gatekeeper accepted each DMG and app
- [x] Local update test: 1.0.0 to 1.0.1 from a local feed, and the request Sparkle sends. Results in ADR 0003
- [x] `LSApplicationCategoryType` set to Utilities, which clears the archive's only warning
- [x] Site go-live prep on the site repo's `release-1.0` branch, not deployed
- [x] Independent reviews of the app diff and the site branch, and fixes (Review below)
- [x] Notice test: a background check posts one notice and opens no window. Results in ADR 0003
- [x] Re-review of the app fixes: no BLOCKING or IMPORTANT findings left but I8. Its six NITs are fixed (R1 to R6), with R3 meaning the real 1.0.0 build is the rewritten script's first green run with real tools
- [ ] Re-review of the site's BLOCKING fixes
- [ ] Phase 4 checkpoint commits
- [x] Real 1.0.0 built with `release.sh` from commit `80c82d6`, into a scratch site while the site re-review ran, so it can be copied into the site checkout afterward. The first run stopped at `hdiutil create` with "Resource busy" and left the site untouched. The same call worked a minute later, so the cause was transient. The rerun at 16:36 passed: both notarizations Accepted, Gatekeeper and the tickets checked on the DMG and the app inside it, and a signed appcast entry. This is the rewritten script's first green run with real tools (R3). DMG SHA-256 `9f64ba082339ed2b271301e2ba61b4d7b29768265b5734b3aa2ab9471642909f`, in `build/release/1.0.0-20261127-163634/`
- [x] Copied the DMG and notes into the site's gitignored `downloads/`, and committed the appcast on `release-1.0` as `32787ef`
- [x] Pre-publish gate with Vinny (below), Nov. 27, 2026
- [x] Published by Vinny on Nov. 27, 2026, at 6:37 PM Central, from the site's `release-1.0` branch. The live DMG has the same SHA-256 as the build (`9f64ba08…`), Gatekeeper accepts it as Notarized Developer ID, and its ticket validates. The live `appcast.xml` is byte for byte the one in `32787ef`, and the live `index.html` and `privacy.html` match `release-1.0`. The release notes return 404, as intended
- [x] Live checks by Vinny on Nov. 27, 2026: he downloaded the DMG from okurisaki.com in Chrome, and the app opened past Gatekeeper's first-launch check. The installed copy carries Chrome's quarantine flag, so it took the real download path. "Check for Updates…" read the live feed at 6:56 PM and reported 1.0.0 up to date
- [x] GitHub: `main` and `build/v1` pushed to the public repo at Vinny's request, and PR #1 merged at 6:54 PM with merge commit `d73cdb1`, keeping all 30 commits

## Pre-publish gate

These need Vinny, because only he can click in Finder and in Sparkle's windows. Run them on the real 1.0.0 release build, installed from its DMG.

1. Remove the STATIC FILES and BLOG POSTS destinations first, because they point at real folders.
2. The Phase 3 naming check in `build/manual-test/naming`, then `docs/manual-test.md`.
3. Settings: both update switches (the download switch is dimmed while checks are off) and "Check for Updates…". The app menu's "Check for Updates…".
4. The in-app update from 1.0.0 to the test 1.0.1: the notice, the update window, and the Send To menu afterward. Recipe:
   - Start the test server on the scratch site from the update test: `python3 -I serve.py site requests.jsonl` in the session scratchpad's `update-test` folder. A reboot can clear that folder, and then the test builds need rebuilding.
   - `defaults write dev.vinny.okurisaki SUFeedURL -string http://127.0.0.1:8765/appcast.xml` and `defaults write dev.vinny.okurisaki SUEnableAutomaticChecks -bool YES`, with no `SULastCheckTime`, so Sparkle checks at launch.
   - Quit Okurisaki, then `open -g /Applications/Okurisaki.app --args -OkurisakiSkipLaunchWindow YES`, so no window brings the app forward first. The notice arrives within seconds. Click it and install 1.0.1.
   - Afterward, delete every `SU` key in `dev.vinny.okurisaki` and reinstall 1.0.0 from its DMG. The test 1.0.1 uses build 3, which the real 1.0.1 needs, so a Mac left on it wouldn't be offered the real one.
5. With notifications for Okurisaki turned off in System Settings, the same recipe opens the update window directly, and it takes focus (dashboard question on whether that's acceptable).
6. Back up the signing key: `generate_keys --account okurisaki -x <file>`, stored somewhere safe.

Gate results so far, on the real 1.0.0 (build 2), installed from its DMG on Nov. 27, 2026:

- Step 4: passed, apart from Send To. At 16:48:35 a background check posted the notice and opened no window. Vinny clicked it, Sparkle downloaded 1.0.1 at 16:50:07 and relaunched at 16:50:10, and About said 1.0.1. The updated app passed `codesign`, `spctl`, and `stapler`, `pluginkit` listed one registration at 1.0.1, and Finder started the new extension without a restart. Send To after an update isn't confirmed yet.
- Step 5: passed. With notifications off, the 17:08:28 check posted no notice and opened Sparkle's Software Update window by itself. The front app stayed Vinny's terminal, so the window didn't take focus, and I2 closes as kept. Vinny saw the dialog appear.
- Afterward, every test `SU` key was deleted and the test server stopped. Vinny reinstalled 1.0.0 from its DMG before step 5, so the test 1.0.1 isn't left installed.
- Steps 1 to 3 and 6: Vinny reported them complete at about 5:15 PM. A Send To on 1.0.0 at 17:13:32 logged "Copied 1 of 1 items". His settings came out with automatic checks on and automatic downloads off. The key export ran at 17:14:32 and exited 0, and the file isn't in the repo.
- Send To right after a Sparkle update wasn't run as its own click. What shows the extension survived the update: `pluginkit` listed one registration at 1.0.1, Finder started the new binary at 16:50:10, and Send To worked after the DMG reinstall.

## Red/green evidence

`release.sh` refusals, each run with `sh scripts/release.sh` on Nov. 27, 2026. Each exited 1 before building anything.

| Input | Message |
|---|---|
| No `NOTARY_PROFILE` | "set NOTARY_PROFILE to a notarytool keychain profile" |
| Uncommitted sources | "the sources have uncommitted changes. Commit them, or set ALLOW_DIRTY=1 for a test build" |
| No site checkout | "there's no site checkout at … Set SITE_DIR" |
| The DMG already exists | "Okurisaki-1.0.0.dmg is already in …/downloads" |
| Build 2 against an appcast at build 2 | "build 2 isn't above build 2 in appcast.xml. Raise CURRENT_PROJECT_VERSION" |
| No release notes | "there are no release notes at docs/releases/1.0.0.md" |

The review fixes. Red ran from a scratch harness against the script as reviewed. Green is `sh scripts/test-release.sh`, the same cases as a committed test that checks each result: 9 passed. It runs the real script with a stub `xcodegen` that stops it at the build step, and runs single functions against stubs.

| Case | Red | Green |
|---|---|---|
| `ALLOW_DIRTY=1` with no `SITE_DIR` | Passed preflight and reached the build, aimed at the real site | "ALLOW_DIRTY=1 needs SITE_DIR set to a scratch site, so a test build can't reach the real one" |
| An appcast with no `sparkle:version` | Exited with no message | Treats the highest as 0 and goes on to the build |
| A relative `SITE_DIR` | "there's no site checkout at missing-site", resolved against the repo | Names the caller's folder in full |
| notarytool exits 1 on Invalid | Printed "notarizing" and exited with no log and no message | Prints Apple's log, then "notarization of Okurisaki-app.zip returned Invalid (submission abc-123)" |
| `generate_appcast` fails | The DMG was already in the site, so a rerun was refused (by reading) | Exit 1, and the site still holds only its old DMG and feed |
| `generate_appcast` works | n/a | The site gets the new DMG, its notes, and the new feed |

A real Invalid notarization wasn't produced on purpose. It would add a rejected submission to the team's notary history, and the stub covers both of notarytool's possible exit codes.

The Sparkle code is wiring with no logic of its own, and there's no app test target, so criteria 3, 4, and 7 are verified end to end.

## Review

Reviewers in fresh contexts got the request and the spec, not a summary. Neither found a BLOCKING issue in the app. The site review found two.

App findings:

- I1, the update notice dead-ends without the App Group container: fixed. `ResultNotifier` lives outside `Services`, and settings is wired in once the windows exist.
- I2, with notifications denied, the update window takes focus: kept, because the spec says the window opens instead. Gate step 5 checks it, and the dashboard asks Vinny.
- I3, a failed appcast step strands the DMG, and some failures exit silently: fixed. The appcast is built in a staging copy, the build-number grep can't end the script, `stapler` prints its errors, and an exit trap says the script stopped and whether the site changed.
- I4, a dirty test build could land in the real site: fixed. `ALLOW_DIRTY=1` needs `SITE_DIR`.
- I5, no red run for a rejected notarization, and `set -e` could skip the log: fixed. The status decides, whatever notarytool's exit code, with a stub red/green run.
- I6, no runtime evidence for the notice, and a wrong timing row: fixed. The ADR row is corrected, the notice test ran, and gate step 4 has a recipe that works.
- I7, two stray extension registrations: fixed. Both unregistered with `pluginkit -r`.
- I8, `AGENTS.md` still said version 1 makes no network calls: fixed. Vinny asked for the update on Nov. 27, 2026, and `AGENTS.md` now describes the Sparkle check and the release commands.
- Fixed NITs: N1 (a notice unless the app is in front), N2 (switches write only on a click), N3 (values move to the main thread), N4 (the menu item dims while Sparkle is busy), N7 (usage line), N8 (verifies the app inside the DMG), N9 (dirty check covers notes and scripts), N10 (`printf`), N11 (relative `SITE_DIR`), N12 (checks the built version), N13 (pins Sparkle's commit), N16 (no profile name in the repo).
- N6 is settled by N1: after a notice click, the app is in front, so Sparkle shows the window itself if its launch check finds the update.
- Declined: N5, because Sparkle's window works without the Dock icon, which is how it always looks for this background app. N14, because dev builds ask before checking, and the notice test used one. N17, because "Install and Relaunch" during a copy ends it the same way Quit does, which is Phase 3 behavior. The dashboard asks Vinny about it.
- N15 is in gate step 4.

Site findings, fixed on `release-1.0` in `c2fe427`, `6709d2a`, `30102ff`, and `4b2c2a7`: both BLOCKING privacy claims (automatic downloads, and the folders to remove), all five IMPORTANT deploy and test gaps, and every NIT. `deploy.sh` now needs Node, because the release check moved into `tests/release.mjs`.

The site re-review of those fixes confirmed every earlier finding fixed and found two new IMPORTANT gaps: the deploy gate failed open when the release check printed nothing, and the check had no tests. Both are fixed in `7e90f88`. `release.mjs` now prints the site's state first, and `deploy.sh` refuses a missing or unclear state, a live site with no disk images, a missing page, or failing site tests. `tests/release.test.mjs` adds 15 fixture cases. NITs fixed in `5ae017f` and `e5babd6`: each Sparkle checkbox is quoted with its own label, the site no longer calls the settings checkboxes switches, the home page drops "Your files and your list stay on your Mac", the origin tests compare exact origins, and the masthead download stays on the brand's row from 360 px. Left as is: deltas and size-only DMG identity (the release has neither problem), the 320 px nav wrap, and nothing stopping a deploy from `main` (Vinny merges first). A fresh adversary did the first re-review, then fixes and this check came from the main session: 36 site tests pass with no skips, and `node tests/release.mjs` prints `live` and `Okurisaki-1.0.0.dmg`. The harness denied a run of `deploy.sh` against a fake `aws`, so the refusal paths rest on the site agent's `bash -x --dryrun` traces and a read of the diff.

## Assumptions

- Phase 4 covers the release. The kickoff's open-source items (license, contributing guide, changelog, `Local.xcconfig.example`, GitHub Actions, README) wait for a later step. Dashboard Q16 holds this default.
- Vinny's approval of Phase 3 accepted it as built. Its naming check and manual checklist moved to the pre-publish gate.
- The release notarizes with a notarytool profile already stored for Vinny's team. Its name stays out of the repo.
- `scripts/release.sh` isn't executable, because the harness refused `chmod +x`. It runs as `sh scripts/release.sh`.
- The review fixes changed the spec in three places: the download switch, a notice unless the app is in front and Sparkle would show the window right away, and the `release.sh` staging and test-build rules. Vinny confirmed all three on Nov. 27, 2026 (dashboard Q20).

## Resuming From Here

- Done: everything checked above, committed on `build/v1`, pushed, and merged into `main` through PR #1. The site's `release-1.0` branch holds the go-live pages, the fixes, and the 1.0.0 feed (`32787ef`), with the real DMG in its gitignored `downloads/`.
- Next: Phase 4 is complete. Nothing is in progress. The next phase starts from `build/v1`, which matches `main` apart from this handoff commit.
- Installed now: the released 1.0.0 from the live site, with automatic checks on and automatic downloads off.
- Blockers: none. The app repo matches GitHub except for this handoff commit, which isn't pushed. The site repo has no remote, and its `main` matches `release-1.0`.
- Needs decision: relaunching during a copy (N17), the forged-request cases (dashboard Q14), the Phase 1 ledger, `tasks/implementation-notes.md` (Q15), the open-source items such as a license and README (Q16), and whether `deploy.sh` may depend on Node (Q21). I2 closed with the gate's step 5, I8 with the `AGENTS.md` update, and Q20 when Vinny kept all three spec changes.
- The Phase 3 reviewer's scratch builds, about 200 MB, are still in the system temp folder as `review-build` and `review-probe-build`, waiting for Vinny.
