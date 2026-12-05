---
name: disk-cleanup
description: >
  Find what's filling this Mac's disk and safely reclaim space — Time Machine local snapshots, Xcode
  DerivedData, simulators and simulator runtimes, leftover build folders in /tmp and Claude session temp,
  and developer caches. Scans read-only first, reports the biggest wins as a table, then deletes only what
  the user confirms. Use it whenever the user says the disk is full or low, asks to free up / clean up /
  reclaim space, asks what's taking up space, or when builds, simulators or commands fail or time out with
  "No space left on device" / ENOSPC. Triggers on: "disk full", "out of space", "low on storage",
  "free up space", "clean up my mac", "what's using my disk", "storage cleanup", "clear derived data",
  "delete old simulators", "disk cleanup".
---

# Disk Cleanup

Find the space, explain it, delete only what the user approves. This Mac has filled up more than once
and the causes repeat; check the known ones first (see *What has filled this disk before*).

## Step 1: Scan (read-only)

Run the bundled script **in the background** — on a nearly full disk even `du` is slow, and foreground
commands hit the Bash tool's timeout:

```bash
<skill_dir>/scripts/scan.sh 45
```

The argument is the per-folder time limit in seconds; anything that doesn't finish prints `slow`. Don't
launch a second copy while one runs. While waiting you can run quick checks yourself (`df -h
/System/Volumes/Data`, `tmutil listlocalsnapshots /`). If the disk is critically full (under ~2 GB),
tell the user about snapshots right away, before the scan finishes.

## Step 2: Report

Lead with free space (`df` on `/System/Volumes/Data`, not `/`). Then one table, biggest first:
what it is, size, whether it's safe to delete, and what the user loses (usually "rebuilds next time,
slower first build"). Group many same-named folders (e.g. 14 `Hearth-*` DerivedData folders) into one
row with a total. Say plainly what the main cause is and *why* it piled up, not just that it's big.

## Step 3: Delete only what the user confirms

Every deletion here is permanent. List exactly what will go and its size, say it can't be undone, and
wait for a yes in chat. One yes covers the items named, nothing more.

| Item | How | Notes |
|---|---|---|
| Time Machine local snapshots | `tmutil deletelocalsnapshots /` | Do these **first**: snapshots hold on to deleted files, so other deletions free nothing until they're gone. Only removes the copies on this Mac, not backups on the Time Machine drive. The user can run it themselves, or you can after a yes. |
| Xcode DerivedData folders | `rm -rf` each folder by name | **Skip any folder a running build uses** — the scan prints `in use:` paths from running `xcodebuild -derivedDataPath`. Leave `ModuleCache.noindex`, `SDKStatCaches.noindex` etc. unless clearing everything. Delete folder by folder in a loop with exact names, never `rm -rf DerivedData/*` with an active build. |
| Leftover build folders in `/private/tmp` | `rm -rf` by name | One-off `-derivedDataPath`/`--scratch-path` folders. Check none is in use. |
| Claude session temp (`/private/tmp/claude-501/<project>`) | `rm -rf` by name | Old sessions' scratch and task output. Never the current session's own folder (its path is in your task output paths). |
| Unavailable simulators | `xcrun simctl delete unavailable` | Devices for runtimes no longer installed. Safe. |
| Specific simulators | `xcrun simctl delete <UDID>` | Ask which ones the user still uses; never delete a **Booted** one. |
| Simulator runtimes | `xcrun simctl runtime delete <identifier>` | Several GB each. Check no project still needs that OS (e.g. a beta runtime kept for a device type). |
| Old device support | `rm -rf ~/Library/Developer/Xcode/"iOS DeviceSupport"/<version>` | Re-copied from the phone next time it's plugged in. |
| Xcode Archives | ask per archive | Needed to symbolicate crashes from that build. Don't bulk-delete. |
| Caches (`~/Library/Caches/<app>`, SwiftPM, Homebrew `brew cleanup`, `npm cache clean --force`) | per item | Rebuild on demand. Skip caches of apps that are running. |
| `.build` / `node_modules` / in-repo `build/DerivedData` | `rm -rf` by name | Rebuild on demand. Confirm the repo isn't mid-build. |

Never touch: anything under `~/Documents`, `~/Desktop`, `~/Pictures`, Mail, Photos libraries, iCloud
Drive contents, `~/.Trash` (emptying it is the user's call — offer, don't do), system folders, or
another app's container data. Prefer moving user files to Trash over `rm` if any come up.

After deleting, run `df -h /System/Volumes/Data` again and report before → after. If free space barely
moved, snapshots are the usual reason: check `tmutil listlocalsnapshots /` again.

## Step 4: Stop it coming back

If the cause was a build habit (a new `-derivedDataPath` per task, builds into `/tmp`), find that
project's `CLAUDE.md` (often `.claude/CLAUDE.md`) and offer to add a rule: build into the default
DerivedData or one reused folder, and `rm -rf` any one-off build folder when its run is done. Record the
incident (date, how many folders, how much space) as the reason — rules with a reason get followed.
Don't commit it on someone else's branch; tell the user it's uncommitted.

## What has filled this disk before

- **October 2026 — `/tmp` build folders, 33 GB.** 147 one-off `-derivedDataPath`/`--scratch-path`
  folders in `/tmp` from Claude sessions (Multitrack, `bhavik-ios`). Nothing cleans `/tmp` while the Mac
  stays up. Rule added to that repo's `CLAUDE.md`.
- **November 2026 — Hearth DerivedData, ~55 GB, down to 731 MB free.** 14 `Hearth-*` folders
  (`Hearth-wf-home`, `Hearth-mutation`, `Hearth-tvremote-mut`, …, 4–7.6 GB each) from sessions on the
  Hearth project (`bhavik-iptv`) each building into its own folder. Five Time Machine local snapshots
  from the same day held the space until cleared. Rule added to `bhavik-iptv/.claude/CLAUDE.md`.
- **Simulators** run 10–15 GB normally; a leftover beta runtime (iOS 27.0) and its iPhone kept another
  ~11 GB.
- At very low free space, `xcrun simctl` and `du` stop finishing — that's a symptom, not a separate bug.

When this skill finds a new recurring cause, add a line here.
