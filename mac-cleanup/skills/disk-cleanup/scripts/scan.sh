#!/bin/bash
# Read-only disk-space scan for this Mac. Deletes nothing.
#
# Every `du` runs under a time limit: on a nearly full disk a plain `du` over
# ~/Library took minutes and blew Bash tool timeouts (November 2026). A folder
# that doesn't finish in time prints as "slow" instead of hanging the scan.
#
# Usage: scan.sh [seconds-per-du]   (default 45)

LIMIT="${1:-45}"
DATA=/System/Volumes/Data

# macOS has no `timeout`; perl's alarm does the same job.
limited() { perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$@"; }

size() {  # size <path> — prints "<size>\t<path>", or "slow"/"absent"
  local p="$1" out
  [ -e "$p" ] || { printf 'absent\t%s\n' "$p"; return; }
  out=$(limited du -xsh "$p" 2>/dev/null | cut -f1)
  printf '%s\t%s\n' "${out:-slow}" "$p"
}

biggest() {  # biggest <dir> <n> — largest n children of dir
  # One du per child, each under the limit: a single du over all of ~ ran past
  # the limit and printed nothing at all.
  local d="$1" n="${2:-8}" c out sizes="" slow=""
  [ -d "$d" ] || return
  for c in "$d"/* "$d"/.[!.]*; do
    [ -e "$c" ] || continue
    if out=$(limited du -xsh "$c" 2>/dev/null); then sizes+="$out"$'\n'
    else slow+="slow	$c"$'\n'; fi
  done
  printf '%s' "$sizes" | sort -h | tail -n "$n"
  # A timed-out folder may be the biggest of all; sort -h would drop it.
  printf '%s' "$slow"
}

section() { printf '\n=== %s ===\n' "$1"; }

section "Free space"
df -h "$DATA" | tail -1

section "Time Machine local snapshots"
tmutil listlocalsnapshots / 2>&1 | tail -n +2
echo "(snapshots pin deleted files: clear them first or deleting frees nothing)"

section "Active builds (do not delete folders these write to)"
pgrep -lf 'xcodebuild|XCBBuildService|swift-build|swift-frontend' 2>/dev/null | cut -c1-200 | head -10
for pid in $(pgrep xcodebuild 2>/dev/null); do
  ps -o args= -p "$pid" | tr ' ' '\n' | grep -A1 -E -- '-derivedDataPath|--scratch-path' | grep -v -- '^-' | sed 's/^/  in use: /'
done

section "Xcode DerivedData (biggest)"
size ~/Library/Developer/Xcode/DerivedData
biggest ~/Library/Developer/Xcode/DerivedData 12
echo "folders: $(ls ~/Library/Developer/Xcode/DerivedData 2>/dev/null | wc -l | tr -d ' ')"

section "Other Xcode data"
size ~/Library/Developer/Xcode/Archives
size ~/Library/Developer/Xcode/"iOS DeviceSupport"
size ~/Library/Developer/Xcode/"watchOS DeviceSupport"
size ~/Library/Developer/Xcode/"tvOS DeviceSupport"
size ~/Library/Developer/Xcode/"macOS DeviceSupport"
size ~/Library/Caches/com.apple.dt.Xcode
size ~/Library/Caches/org.swift.swiftpm
size ~/Library/org.swift.swiftpm

section "Simulators"
size ~/Library/Developer/CoreSimulator/Devices
biggest ~/Library/Developer/CoreSimulator/Devices 6
size ~/Library/Developer/CoreSimulator/Caches
echo "-- booted:"
limited xcrun simctl list devices 2>/dev/null | grep Booted
echo "-- unavailable devices: $(limited xcrun simctl list devices unavailable 2>/dev/null | grep -c '(')"
echo "-- runtimes:"
limited xcrun simctl runtime list 2>/dev/null | grep -E 'OS |Total'

section "Temp folders (/private/tmp, Claude session temp)"
size /private/tmp
biggest /private/tmp 8
size /private/tmp/claude-501
biggest /private/tmp/claude-501 8

section "Caches"
size ~/Library/Caches
biggest ~/Library/Caches 8
command -v brew >/dev/null && size "$(brew --cache 2>/dev/null)"
size ~/.npm
size ~/.cache
size ~/.gradle/caches
size ~/Library/Containers/com.docker.docker

section "Home folder (biggest)"
biggest ~ 10
size ~/Library
size ~/Downloads
size ~/.Trash

section "Build output inside projects (.build, node_modules, build/DerivedData)"
GIT="${GITWORKSPACE:-$HOME/Documents/Bhavik/Personal/Projects/GitWorkSpace}"
if [ -d "$GIT" ]; then
  limited find "$GIT" -maxdepth 4 -type d \( -name .build -o -name node_modules -o -name DerivedData \) -prune -print 2>/dev/null \
    | while read -r d; do size "$d"; done | sort -h | tail -12
fi

echo
echo "scan done (per-du limit ${LIMIT}s; 'slow' = didn't finish, rerun with a bigger limit if it matters)"
