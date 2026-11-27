#!/bin/bash
# Creates the items docs/manual-test.md sends, under build/manual-test, which git
# ignores. Manual copy tests stay inside this folder, never in your real folders.
#
# Usage: bash scripts/make-test-fixtures.sh
#
# It adds only what's missing and never deletes anything. To start over, remove
# build/manual-test yourself. Clear its ACLs and make "Read Only" writable first:
# chmod -R -N build/manual-test && chmod 755 "build/manual-test/Read Only"
set -euo pipefail

cd "$(dirname "$0")/.."
root=build/manual-test
sources="$root/Sources"

mkdir -p "$root/Inbox" "$root/Archive" "$sources/Project/Inner" "$sources/Many"

file() {
  [ -e "$1" ] || printf '%s\n' "${2:-Okurisaki test file}" > "$1"
}

file "$sources/report.pdf"
file "$sources/locked.txt"
file "$sources/🎉 party.txt"
file "$sources/naïve résumé.txt"
file "$sources/$(printf 'L%.0s' {1..251}).txt"
file "$sources/Project/plan.txt"
file "$sources/Project/Inner/notes.txt"
[ -L "$sources/link to report" ] || ln -s report.pdf "$sources/link to report"
[ -L "$sources/broken link" ] || ln -s /nowhere/at/all "$sources/broken link"

mkdir -p "$sources/Sample.app/Contents/MacOS"
file "$sources/Sample.app/Contents/Info.plist" '<plist version="1.0"><dict/></plist>'
file "$sources/Sample.app/Contents/MacOS/Sample"

for n in $(seq -f '%04g' 1 1000); do
  file "$sources/Many/item $n.txt"
done

# A folder whose ACL denies deleting it, like Desktop, Documents, and Downloads.
mkdir -p "$sources/Shared"
file "$sources/Shared/inside.txt"
/bin/ls -led "$sources/Shared" | grep -q 'deny delete' ||
  /bin/chmod +a "everyone deny delete" "$sources/Shared"

# An unreadable file for the permission check, and a folder nothing can be added to.
chmod 000 "$sources/locked.txt"
mkdir -p "$root/Read Only"
chmod 555 "$root/Read Only"

echo "Test items are ready in $root."
