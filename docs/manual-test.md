# Manual test checklist

These checks cover what unit tests can't: Finder's menu, real notifications, and the privacy prompts macOS shows. Unit tests in temporary folders cover the copy engine's cases, and `tasks/todo.md` records each run's results.

Every copy in this checklist lands in `build/manual-test`, inside the repo, never in a real folder of yours.

## Before you start

1. Install the build: `scripts/install-dev.sh`.
2. Make the test items: `bash scripts/make-test-fixtures.sh`.
3. In Okurisaki's settings, remove any destination that points at a real folder. From here on, Send To really copies.
4. Add these destinations from `build/manual-test`: `Inbox`, `Archive`, `Read Only`, and `Sources/Project/Inner`.
5. Turn on notifications for Okurisaki in System Settings › Notifications, if they're off.

The items to send are in `build/manual-test/Sources`. "Send X to Y" means: right-click X in Finder, choose Send To, then choose Y.

## Copying

| # | Do this | Expect |
|---|---|---|
| 1 | Send `report.pdf` to Inbox | "Copied 1 item to Inbox." `Inbox/report.pdf` exists, and the original is still in Sources |
| 2 | Click that notification | A Finder window opens on Inbox |
| 3 | Send `report.pdf` to Inbox again | `report 2.pdf` appears, and the first copy is unchanged |
| 4 | In Inbox, send `report.pdf` to Inbox | `report 3.pdf` appears. A source already in the destination is a collision |
| 5 | Select `report.pdf` and `locked.txt`, then send both to Inbox | "Copied 1 of 2 items to Inbox." The body says you don't have permission to read "locked.txt" |
| 6 | Send `Project` to Inner | "Couldn't copy 1 item to Inner." The body says it can't go into a folder inside itself |
| 7 | Send `report.pdf` to Read Only | "Couldn't copy 1 item to Read Only." The body says you don't have permission to add items |
| 8 | Select `link to report`, `broken link`, and `Sample.app`, then send them to Inbox | All three copy. In Inbox, both links show Finder's alias arrow, and `Sample.app` is one package |
| 9 | Select `🎉 party.txt`, `naïve résumé.txt`, and the long `LLL….txt`, then send them to Inbox | All three copy with the same names |
| 10 | Send the long `LLL….txt` to Inbox again | The copy's name ends in " 2.txt", with the base trimmed so it fits |
| 11 | Open `Many`, select all 1,000 items, and send them to Archive | "Copied 1,000 items to Archive" within a few seconds, and Archive holds all 1,000 |

## The app quit and relaunched

| # | Do this | Expect |
|---|---|---|
| 12 | Quit Okurisaki (⌘Q in its settings window), then send `report.pdf` to Inbox | Okurisaki launches with no window, the file copies, and the notification appears |
| 13 | Quit Okurisaki again, then click an Okurisaki notification in Notification Center | Okurisaki launches with no window, and Finder opens on that destination |
| 14 | Quit Okurisaki, rename `build/manual-test/Inbox` to `Inbox 2` in Finder, then right-click a file *before reopening anything* | Inbox is still enabled in Send To. Rename the folder back to `Inbox` afterward |

## Privacy prompts

Make a throwaway file in each folder first, such as `okurisaki-test.txt` on the Desktop. Delete the three files when you're done.

| # | Do this | Expect |
|---|---|---|
| 15 | Send the Desktop file to Inbox | The first time, macOS asks whether Okurisaki can open your Desktop folder, using Okurisaki's explanation. Choose Allow, and the file copies |
| 16 | Do the same from Documents, then from Downloads | The same prompt for each folder, unless Okurisaki already has access. Each file copies after Allow |
| 17 | Optional: run `tccutil reset SystemPolicyDesktopFolder dev.vinny.okurisaki`, send the Desktop file again, and choose Don't Allow | "Couldn't copy 1 item to Inbox." The body points at Privacy & Security › Files & Folders. Turn Desktop back on there afterward |

## Notifications off

| # | Do this | Expect |
|---|---|---|
| 18 | Turn off Okurisaki's notifications in System Settings, then open Okurisaki's settings | A note says notifications are off and how to turn them on |
| 19 | With notifications still off, send `report.pdf` to Inbox | No banner appears, and the file still copies. Turn notifications back on afterward |

## Optional

| # | Do this | Expect |
|---|---|---|
| 20 | If Desktop and Documents sync with iCloud and "Optimize Mac Storage" is on, send a file that shows the cloud icon | "Couldn't copy 1 item." The body says it isn't downloaded |
| 21 | Right-click a file inside your OneDrive folder | Note whether Send To appears. The README's known limits depend on it |
| 22 | If you have a USB drive, make an empty `Okurisaki Test` folder on it, add that folder as a destination, and send `report.pdf` to it twice | macOS may ask whether Okurisaki can use files on a removable volume. After Allow, the folder holds `report.pdf` and `report 2.pdf`. Remove the destination and the folder afterward |
| 23 | Send `Shared` to Inbox, then copy `Shared` into Archive with Finder (⌘C, then ⌘V in Archive). Try to move each copy to the Trash | Note whether Finder lets you trash each one. `Shared` denies deleting, like Documents, and Okurisaki's copy keeps that. Finder's copy should behave the same |

## Cleaning up

Remove the test destinations in settings, then delete `build/manual-test`. Clear its ACLs and make `Read Only` writable first, with `chmod -R -N build/manual-test && chmod 755 "build/manual-test/Read Only"`.
