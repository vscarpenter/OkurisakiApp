# ADR 0002: The copy engine claims names instead of retrying a copy

- Status: proposed. It's accepted when Vinny approves the Phase 3 checkpoint.
- Date: Nov. 27, 2026
- Tested on: macOS 27.2.1 (26B131), Xcode 27.2, Swift 6.4.2, Apple M4 Pro

## Context

The kickoff says a copy never overwrites, and a name collision keeps both with Finder's naming. `docs/plan.md` relied on the copy itself. `FileManager.copyItem` refuses to overwrite, so the engine would try "report.pdf," then "report 2.pdf," until one worked.

That plan has a gap in its cleanup. When a folder copy fails partway, the engine removes what it created. A failed `copyItem` doesn't say whether it created anything at the target, though. Cleanup would have to guess from the error, and a wrong guess removes a file that was already there.

## Decision

Each item is copied under a hidden name that belongs to that copy alone. Then it claims its final name in one step.

1. `copyfile(3)` copies the item to `.okurisaki-copy-<UUID>` in the destination. The flags are `COPYFILE_ALL`, `COPYFILE_RECURSIVE`, `COPYFILE_CLONE`, `COPYFILE_NOFOLLOW`, and `COPYFILE_EXCL`, so a same-volume copy on APFS is a clone and a link stays a link.
2. `renamex_np` with `RENAME_EXCL` moves the finished copy to the first free name `CopyNamer` offers. The rename fails if the name is taken, so the engine tries the next name, up to 10,000 times.
3. A copy takes its source's lock and ACL, and both can block the rename. A locked item can't be renamed, and neither can a folder whose ACL denies deleting it, like Desktop, Documents, and Downloads. The engine lifts them from the hidden copy and puts them back on the final name.
4. If anything fails, the engine removes only the hidden copy. Nothing else can have that name, so cleanup can't touch a file that was already there. Cleanup clears locks, ACLs, and read-only folders inside the hidden copy first, without following links.
5. exFAT and FAT32 don't support `RENAME_EXCL`. There, an exclusive create claims the name first: `open` with `O_EXCL` for a file or link, and `mkdir` for a folder. A plain `rename` then replaces only that empty placeholder.

Cloning gives each new folder its final permissions and lock before filling it. So a read-only or locked folder, or an item holding one, fails to copy with `EACCES` or `EPERM`. A folder that fails that way gets a second try without cloning, which sets permissions and locks afterward.

Before copying anything, the engine checks the destination. It must exist, be a folder, and accept a probe file, which is removed right away. That one check sees file permissions, locks, read-only volumes, and macOS privacy. A failed check fails the batch with one cause instead of repeating it for every item. If the destination disappears partway, as when a drive is unplugged, that item and the rest fail as "disappeared," and the engine stops trying.

A selected folder that holds the destination fails as "into itself." The engine compares device and inode numbers of each selected folder with those of the destination and every folder above it. Comparing paths would miss links, firmlinks, and differences in case.

Batches may run at the same time. The exclusive claim keeps two batches from taking one name, so they don't need a queue.

Version 1 has no progress window, as the plan proposed. The timings below back that up for internal drives.

## Results

| Check | Result | Evidence |
|---|---|---|
| 5 GiB on the same volume | 0.01 seconds, a clone | `TimingTests`, run with `OKURISAKI_TIMING=1` on Nov. 27, 2026 |
| 5 GiB into a sparse APFS disk image | 1.86 seconds | The same run. The image sits on the internal SSD, so a USB drive will be slower |
| `RENAME_EXCL` on other file systems | HFS+ supports it. exFAT and FAT32 fail with `ENOTSUP` (45) | `OtherVolumeTests`, run with `OKURISAKI_VOLUMES=1` |
| Two batches of 200 same-named files at once, checking the name before a plain rename | exFAT lost copies in 3 of 3 runs, and FAT32 in 1 of 3 | The fallback before the placeholder claim |
| The same two batches, with the placeholder claim | 400 copies on each file system, in 5 of 5 runs | `twoBatchesNeverReplaceEachOther` |
| A plain `rename` in place of the exclusive one | 5 tests failed with 10 issues | A one-run mutation, with the source restored afterward |
| A locked file, a locked folder, and a folder whose ACL denies deleting it | Failed before the fix, and a hidden copy stayed behind. Now each copies and keeps its lock or ACL | `CopyPermissionTests`. The independent review found it |
| A read-only folder, and one inside another folder | Failed before the fix with `EACCES`. Now both copy with their permissions | The same suite |
| A folder of 10 locked files and one unreadable file | Left 9 items before the fix. Now nothing stays | The same suite |

Foundation writes file names in decomposed form (NFD), and POSIX `open` keeps the form it's given. `FileManager` wrote "café" as `cafe` plus U+0301, while `open` wrote the composed "é." APFS treats the two as one name, so they collide, and a test covers that. `CopyNamer` counts bytes in decomposed form, so a trimmed name fits the 255-byte limit in either form.

## Consequences

- Copies to slow USB and network drives are untested. If one feels broken without feedback, a progress window comes back as a question after Phase 3.
- A hidden `.okurisaki-copy-` item sits in the destination while a copy runs. If the host crashes or the Mac loses power mid-copy, the item stays. Finder hides it, and version 1 never removes it.
- On exFAT and FAT32, an empty placeholder shows under the final name for a moment before the copy replaces it.
- A read-only or locked folder copies without cloning, so its files take full space on the same volume.
- A folder that fails with a permission error gets that second, non-cloning pass before it's reported. A failing copy to another volume can take twice as long. On the same volume, the second pass needs the folder's full size free, so a nearly full disk can report "not enough space" instead of the permission problem.
- A copy of a folder whose ACL denies deleting it keeps that ACL, so the copy can't go to the Trash until the ACL comes off. Check 23 in `docs/manual-test.md` compares that with Finder's own copy.
- A folder that holds a named pipe or a socket fails whole, with "(error 45)." `copyfile` can't copy those.
- Each batch holds one of Swift's shared threads while it copies, including while a macOS privacy prompt waits. Many batches at once would queue behind each other.
- A request can name as many items as fit in a 16 MiB request file, and the engine adds no limit of its own.
- A folder that holds iCloud placeholders downloads them as it copies. A selected placeholder is skipped and reported instead.
- The engine trusts the destination check at the start of a batch. A folder that becomes read-only or locked partway fails its remaining items one by one, and their messages blame the items, not the folder.

## Open items

- Finder's "Keep Both" naming for names that end in a number, folders with a dot, and very long names waits on Vinny's check in `build/manual-test/naming`. `CopyNamer` follows the plan's reading until then.
- The quit-host and OneDrive items in ADR 0001 are in `docs/manual-test.md` as checks 14 and 21.
- ADR 0001 says to run two forged-request cases before Phase 3 builds on that decision. They didn't run. Phase 3 relies on the Phase 1 decision, and the cases wait for Vinny's call, with the default of running them in Phase 4's Developer ID test.
