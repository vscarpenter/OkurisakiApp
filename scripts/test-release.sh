#!/bin/sh
# Checks how scripts/release.sh handles bad input and failing tools, without building,
# notarizing, or touching a real site. A stub xcodegen stops each full run at the build
# step, and the notarize and appcast cases run single functions against stubs.
#
# Usage: sh scripts/test-release.sh
#
# The full runs need Config/Local.xcconfig and the release notes for the current version,
# as a real release does, and are skipped without Local.xcconfig.

set -u

cd "$(dirname "$0")/.."
SCRIPT=$(pwd)/scripts/release.sh
# Normalized, because TMPDIR can end in a slash and release.sh prints the clean path.
WORK=$(cd "$(mktemp -d "${TMPDIR:-/tmp}/okurisaki-release-test.XXXXXX")" && pwd)
failures=0

check() {
  if grep -qF -- "$2" "$WORK/out"; then
    echo "pass: $1"
  else
    echo "FAIL: $1 (expected \"$2\")"
    sed 's/^/  | /' "$WORK/out"
    failures=$((failures + 1))
  fi
}

# Runs release.sh from the work folder with a stub xcodegen first on PATH.
run_release() {
  (cd "$WORK" && env PATH="$WORK/bin:$PATH" "$@" sh "$SCRIPT" > "$WORK/out" 2>&1)
}

# Prints one function from release.sh, so a case can run it alone.
fn() {
  sed -n "/^$1() {/,/^}/p" "$SCRIPT"
}

mkdir -p "$WORK/bin" "$WORK/no-builds"
printf '#!/bin/sh\necho REACHED-BUILD\nexit 1\n' > "$WORK/bin/xcodegen"
chmod +x "$WORK/bin/xcodegen"
printf '<rss><channel><title>x</title></channel></rss>\n' > "$WORK/no-builds/appcast.xml"

if [ -f Config/Local.xcconfig ]; then
  run_release env -u SITE_DIR ALLOW_DIRTY=1 NOTARY_PROFILE=x
  check "a test build needs SITE_DIR" "ALLOW_DIRTY=1 needs SITE_DIR"
  run_release ALLOW_DIRTY=1 NOTARY_PROFILE=x SITE_DIR="$WORK/no-builds"
  check "an appcast with no build numbers counts as build 0" "REACHED-BUILD"
  run_release ALLOW_DIRTY=1 NOTARY_PROFILE=x SITE_DIR=missing-site
  check "a relative SITE_DIR means the caller's folder" "no site checkout at $WORK/missing-site"
else
  echo "skip: the full runs, because Config/Local.xcconfig is missing"
fi

# notarize, against a notarytool that answers $1 and exits with $2.
notarize_case() {
  cat > "$WORK/case.sh" <<EOF
set -eu
set -o pipefail
NOTARY_PROFILE=x
xcrun() {
  case "\$2" in
    submit) echo '{"id":"abc-123","status":"$1"}'; return $2 ;;
    log) echo "APPLE-LOG for \$3" ;;
  esac
}
$(fn fail)
$(fn say)
$(fn notarize)
notarize /tmp/Okurisaki-app.zip
EOF
  sh "$WORK/case.sh" > "$WORK/out" 2>&1
}
notarize_case Invalid 1
check "a rejection that exits 1 prints Apple's log" "APPLE-LOG for abc-123"
check "a rejection that exits 1 says so" "returned Invalid (submission abc-123)"
notarize_case Invalid 0
check "a rejection that exits 0 says so" "returned Invalid (submission abc-123)"
notarize_case Accepted 0
check "an acceptance goes on" "Okurisaki-app.zip accepted (submission abc-123)"

# stage_appcast then copy_to_site, against a generate_appcast that fails or works.
appcast_case() {
  w=$WORK/appcast-$1
  mkdir -p "$w/site/downloads" "$w/bin" "$w/out"
  echo old > "$w/site/downloads/Okurisaki-0.9.0.dmg"
  echo old-feed > "$w/site/appcast.xml"
  echo new > "$w/out/Okurisaki-1.0.0.dmg"
  echo notes > "$w/notes.md"
  if [ "$1" = fails ]; then
    printf '#!/bin/sh\nexit 1\n' > "$w/bin/generate_appcast"
  else
    # The feed path follows -o, the tenth argument.
    printf '#!/bin/sh\nshift 10\necho new-feed > "$1"\n' > "$w/bin/generate_appcast"
  fi
  chmod +x "$w/bin/generate_appcast"
  cat > "$w/case.sh" <<EOF
set -eu
set -o pipefail
SITE_DIR=$w/site; DOWNLOADS=$w/site/downloads; STAGE=$w/out/site; SPARKLE_BIN=$w/bin
SPARKLE_ACCOUNT=okurisaki; DOWNLOAD_URL_PREFIX=https://okurisaki.com/downloads/
DMG=$w/out/Okurisaki-1.0.0.dmg; DMG_NAME=Okurisaki-1.0.0.dmg; NOTES=$w/notes.md; VERSION=1.0.0
$(fn stage_appcast)
$(fn copy_to_site)
stage_appcast
copy_to_site
EOF
  sh "$w/case.sh" > /dev/null 2>&1
  echo "$(ls "$w/site/downloads" | tr '\n' ' ')$(cat "$w/site/appcast.xml")" > "$WORK/out"
}
appcast_case fails
check "a failed appcast leaves the site as it was" "Okurisaki-0.9.0.dmg old-feed"
appcast_case works
check "a good appcast reaches the site" "Okurisaki-0.9.0.dmg Okurisaki-1.0.0.dmg Okurisaki-1.0.0.md new-feed"

rm -r "$WORK"
[ "$failures" = 0 ] || { echo "$failures failed"; exit 1; }
echo "all passed"
