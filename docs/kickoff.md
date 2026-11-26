# Kickoff: Okurisaki, a Finder "Send To" app for macOS

Save this file as `docs/kickoff.md` in an empty repo folder, then give Claude Code this line:

> Read `docs/kickoff.md` and execute it. Start with Phase 0 and stop at the checkpoint.

## Context

I fill in every bracket before running. A blank bracket is a question for me, never a guess.

- App name: Okurisaki. It is the Japanese word 送り先, which means "the place you send something to." It joins 送り (okuri, sending) and 先 (saki, destination).
- Pronunciation: oh-koo-ree-sah-kee. Use `Okurisaki` for the targets, the module, and the repo, and `okurisaki` for the URL scheme.
- Explain the name in one line in the README and in the About window. The Finder menu label stays "Send To".
- Website: okurisaki.com. I registered it on Nov. 26, 2026, for the app's landing page. Link to it from the README and the About window.
- Bundle ID prefix: [BUNDLE_PREFIX, for example com.okurisaki or dev.vinny]
- Apple Developer Team ID: [TEAM_ID]. Keep it out of git. Read it from a gitignored `Local.xcconfig`.
- Minimum macOS: [VERSION]. Default to the major version this Mac runs, since that is the only one I can test.
- Repo: new and local. It becomes a public GitHub repo under an MIT license when I say so.
- Distribution: direct download, signed with Developer ID and notarized. No Mac App Store build in v1.

## Your role

You are a senior macOS engineer who has shipped Finder Sync extensions and has debugged sandbox and extension-registration failures. You verify platform behavior on the machine in front of you before you build on it.

## What I want

I copy files to the same handful of folders many times a day. I want to select one or more files or folders in Finder, right-click, choose Send To, and pick a destination from a list I maintain.

1. The context menu shows a "Send To" submenu with my saved destinations, in my order.
2. Choosing a destination copies every selected item into that folder. Version 1 copies only.
3. The submenu ends with "Edit Destinations…", which opens the settings window.
4. In settings I can add a folder with a picker or by dragging it from Finder. I can also rename its label, reorder the list, and remove entries.
5. A copy never overwrites. On a name collision, keep both and follow Finder's naming, such as "report 2.pdf".
6. When a copy finishes or fails, I get one notification with the item count and the destination. Clicking it reveals the destination in Finder.
7. A destination that is missing, such as an unmounted drive, appears disabled in the menu and flagged in settings.
8. First launch walks me through enabling the extension and shows whether it is enabled.

## What I already know

I collected these from Apple's documentation, Apple's developer forums, and open-source Finder Sync projects on Nov. 26, 2026. Treat each one as a claim to verify in Phase 0. Use Apple's current documentation, context7 if it is connected, and a quick experiment where the docs are silent.

1. `FIFinderSync` is the supported way to add a dynamic submenu to Finder's context menu, and projects ship it on macOS 27. Apple steers sync apps to File Provider, so expect thin documentation.
2. A Finder Sync extension must be sandboxed. The host app can run without the sandbox.
3. Nobody has confirmed that a sandboxed extension can read the files `selectedItemURLs()` returns. Developers on Apple's forums report permission errors.
4. Finder displays copies of the extension's menu items. Historically only the title, image, and action survived, and actions had to be methods on the `FIFinderSync` subclass. Check whether `tag` survives, because the design maps a clicked item back to a destination.
5. `selectedItemURLs()` returns valid values only inside `menu(for:)` and the menu actions it creates.
6. Setting `directoryURLs` to the root folder makes the menu appear across the disk. Check external volumes, iCloud Drive, and other File Provider folders, where the menu reportedly goes missing.
7. Users enable the extension in System Settings under Login Items & Extensions. The section label has changed between releases, so read it from this Mac. `FIFinderSyncController.showExtensionManagementInterface()` opens the pane, and `isExtensionEnabled` reports the state.
8. Extension registration is unreliable on a development Mac. Run the app from /Applications, inspect `pluginkit -m -p com.apple.FinderSync`, and restart Finder after changes.
9. An MDM profile can block the extension while Settings still shows it as enabled.
10. Developers report that `NSMenuItem.separator()` renders as a blank row in Finder Sync menus.
11. My recollection, unverified: a sandboxed process cannot post a distributed notification that carries a `userInfo` payload.

## Proposed architecture

This is a starting point. Phase 0 confirms it or replaces it with something better, with reasons.

- Three targets. The host app runs without the sandbox and owns settings, the copy engine, and notifications. The Finder Sync extension is sandboxed and thin: it builds the menu, captures the selection, and hands off. A shared Swift package holds the models, the destination store, and the request format.
- The host runs as a background agent. It shows a Dock icon only while the settings window is open.
- Both targets share an App Group container. The host writes `destinations.json` and the extension reads it. Each destination stores an ID, a label, a path, and bookmark data so a renamed folder still resolves. Verify the App Group identifier format macOS expects.
- Handoff: the extension writes a request file to the container with a UUID, the source paths, and the destination ID. It then opens `<scheme>://send?request=<uuid>`, which launches or wakes the host. Paths stay out of the URL, so URL length never caps the selection.
- Any process can call a URL scheme. The host treats every request as untrusted. The destination ID must exist in its own store, and the sources must exist. The host deletes the request file after reading it.
- Weigh XPC and a distributed notification against the URL scheme in Phase 0 and recommend one.

## Rules of engagement

- Work only inside this repo. The exceptions are installing the built app to /Applications, running `pluginkit`, and restarting Finder for tests.
- Ask before the first `killall Finder` in a session. It closes my open windows.
- Run `git init`, but commit only after I approve a checkpoint. Use `main` for the first commit and `build/v1` for everything after it.
- Never push, create the GitHub repo, tag, or publish a release without my explicit approval.
- Run file-operation tests only in temporary directories. Never test copies against my real folders.
- Add no third-party dependency without asking.
- Version 1 makes no network calls and collects no telemetry.
- Generate the Xcode project from a checked-in spec such as XcodeGen's `project.yml`, or propose a better option. Don't hand-edit `.xcodeproj` files.
- Build and test from the command line with `xcodebuild`, so every checkpoint is reproducible.
- If anything is ambiguous, especially scope, ask. Don't guess.

## Standards

Follow the Engineering Playbook for coding standards and repo setup. Apply vinny-voice to every sentence you write, including the README, comments, commit messages, UI copy, and notification text. Use Swift 6 language mode with strict concurrency. Use SwiftUI for settings and AppKit where SwiftUI falls short.

## Phases

Each phase ends at a checkpoint. Stop there, give me the closing report, and wait for approval.

### Phase 0: read, verify, and plan

Write no app code. Check the installed toolchain with `xcodebuild -version` and `sw_vers`. Verify the 11 claims above and mark each one confirmed, corrected, or unconfirmed, with the source. Then write `docs/plan.md` with the architecture, the handoff choice and why, the file layout, the test plan, and your open questions for me.

Done means I can read `docs/plan.md` and approve or redirect it.

### Phase 1: prove the platform

Build the smallest host app and extension that answer the risky questions. Use the real project structure so the work carries forward.

- The "Send To" submenu appears with two hardcoded items when I right-click files anywhere on the disk.
- Choosing an item delivers the selected paths to the host, including when the host is not running.
- Record whether `tag` survives, where the menu fails to appear, and whether the sandboxed extension can read a selected file. That last answer decides whether an App Store edition is possible later.

Write the findings to `docs/adr/0001-architecture.md`. Done means I right-click a file on my Desktop, choose an item, and the host logs the paths.

### Phase 2: destinations and settings

Build the destination store, the settings window, the menu driven by the store, "Edit Destinations…", and the first-launch guide for enabling the extension.

Done means the store's unit tests pass, and a change in settings shows up in the Finder menu. If Finder needs a restart to pick up changes, say so and propose a fix.

### Phase 3: the copy engine

Build the copy engine off the main actor, plus notifications and error reporting. Cover each case below with a unit test that runs in a temporary directory.

- A name collision in the destination
- A source that already lives in the destination folder
- A destination inside one of the selected folders
- A destination that is missing or unmounted
- A permission failure, including macOS privacy prompts for Desktop, Documents, and Downloads
- A batch where some items fail. Copy the rest and report both counts.
- Symbolic links, app bundles and other packages, and iCloud files that are not downloaded
- A selection of 1,000 items
- File names with emoji, accents, and very long names

Done means all tests pass and I complete a manual checklist you write in `docs/manual-test.md`.

### Phase 4: ready for open source

Write the README with what the app does, how to install it, how to enable the extension, troubleshooting, and known limits. Add the MIT license, a contributing guide, and a changelog. Add `Local.xcconfig.example` to document signing setup. Add scripts that build, sign, notarize, and package a release. Add a GitHub Actions workflow that builds and runs tests on pull requests, with no signing secrets.

Done means a clean clone builds by following the README. Stop before publishing anything.

## Non-goals for version 1

- Moving files instead of copying them
- A Mac App Store edition
- The okurisaki.com landing page. It gets its own project.
- A Finder toolbar button or keyboard shortcuts
- A one-off "Choose Folder…" picker
- Rules, automation, or file renaming
- Syncing destinations between Macs
- Remote or cloud destinations
- Automatic updates and a Homebrew cask
- Localization
- A progress window. Propose one in Phase 0 only if large copies need it.

## Closing report

At every checkpoint, report what changed, what you verified and how, what you could not verify, the open questions, and what comes next.
