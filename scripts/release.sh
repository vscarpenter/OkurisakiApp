#!/bin/sh
# Builds a release of Okurisaki: a Developer ID app, notarized and stapled, inside a DMG
# that's signed, notarized, and stapled too, plus a signed entry in the appcast that
# Sparkle reads. It uploads nothing. Publishing is the site's `deploy.sh`.
#
# Usage: NOTARY_PROFILE=<profile> sh scripts/release.sh
#
#   NOTARY_PROFILE       required: a profile saved with `xcrun notarytool store-credentials`
#   SITE_DIR             the okurisaki.com checkout (default: ../okurisaki.com). The DMG goes
#                        in its downloads/ folder and the entry in its appcast.xml.
#   DOWNLOAD_URL_PREFIX  where the DMG will be served (default: https://okurisaki.com/downloads/)
#   ALLOW_DIRTY=1        builds with uncommitted source changes, for local test builds only.
#                        It needs SITE_DIR too, so a test build can't land in the real site.
#
# The version and build number come from Config/Base.xcconfig, and the release notes from
# docs/releases/<version>.md. Sparkle signs with the EdDSA key saved in the keychain under
# the account "okurisaki". The site changes only in the last step, so a run that stops
# early leaves it as it was.

set -eu
set -o pipefail

CALLER=$(pwd)
SITE_DIR_GIVEN=${SITE_DIR:+yes}
cd "$(dirname "$0")/.."
ROOT=$(pwd)
SITE_DIR=${SITE_DIR:-$ROOT/../okurisaki.com}
# A relative SITE_DIR means the folder the script was run from, not the repo.
case $SITE_DIR in
  /*) ;;
  *) SITE_DIR=$CALLER/$SITE_DIR ;;
esac
DOWNLOAD_URL_PREFIX=${DOWNLOAD_URL_PREFIX:-https://okurisaki.com/downloads/}
DERIVED=$ROOT/build/DerivedData
SPARKLE_BIN=$DERIVED/SourcePackages/artifacts/sparkle/Sparkle/bin
SPARKLE_ACCOUNT=okurisaki

fail() {
  echo "release: $*" >&2
  exit 1
}

say() {
  echo "release: $*"
}

setting() {
  sed -nE "s/^$1 *= *([^ ]+).*/\1/p" "$2"
}

VERSION=$(setting MARKETING_VERSION Config/Base.xcconfig)
BUILD=$(setting CURRENT_PROJECT_VERSION Config/Base.xcconfig)
DMG_NAME=Okurisaki-$VERSION.dmg
DOWNLOADS=$SITE_DIR/downloads
NOTES=$ROOT/docs/releases/$VERSION.md
OUT=$ROOT/build/release/$VERSION-$(date +%Y%m%d-%H%M%S)
APP=$OUT/export/Okurisaki.app
DMG=$OUT/$DMG_NAME
STAGE=$OUT/site

# Says that a run stopped and whether the site changed, since a failing tool doesn't
# always say so itself.
site_state="wasn't changed"
trap 'status=$?; [ "$status" = 0 ] || echo "release: stopped with exit $status. The site $site_state." >&2' EXIT

# The highest build number the appcast already offers, or 0 when it offers none.
highest_build() {
  feed=$SITE_DIR/appcast.xml
  {
    if [ -f "$feed" ]; then
      grep -oE 'sparkle:version(>|=")[0-9]+' "$feed" | grep -oE '[0-9]+$' || true
    fi
    echo 0
  } | sort -n | tail -1
}

# Every refusal happens here, before anything is built.
preflight() {
  [ -n "${NOTARY_PROFILE:-}" ] || fail "set NOTARY_PROFILE to a notarytool keychain profile"
  [ -f Config/Local.xcconfig ] || fail "Config/Local.xcconfig is missing. It holds the team ID"
  if [ "${ALLOW_DIRTY:-}" = 1 ] && [ -z "$SITE_DIR_GIVEN" ]; then
    fail "ALLOW_DIRTY=1 needs SITE_DIR set to a scratch site, so a test build can't reach the real one"
  fi
  [ -d "$SITE_DIR" ] || fail "there's no site checkout at $SITE_DIR. Set SITE_DIR"
  case "$BUILD" in
    '' | *[!0-9]*) fail "CURRENT_PROJECT_VERSION must be a whole number, not '$BUILD'" ;;
  esac
  # Untracked files count only where the build or the appcast would pick them up.
  if [ "${ALLOW_DIRTY:-}" != 1 ] && [ -n "$(git status --porcelain -- App FinderExtension \
    Packages Config project.yml docs/releases scripts)" ]; then
    fail "the sources have uncommitted changes. Commit them, or set ALLOW_DIRTY=1 for a test build"
  fi
  [ -f "$NOTES" ] || fail "there are no release notes at docs/releases/$VERSION.md"
  [ ! -e "$DOWNLOADS/$DMG_NAME" ] || fail "$DMG_NAME is already in $DOWNLOADS"
  highest=$(highest_build)
  [ "$BUILD" -gt "$highest" ] ||
    fail "build $BUILD isn't above build $highest in appcast.xml. Raise CURRENT_PROJECT_VERSION"
}

build_app() {
  say "archiving $VERSION ($BUILD) into $OUT"
  xcodegen generate --quiet
  xcodebuild -project Okurisaki.xcodeproj -scheme Okurisaki -configuration Release \
    -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' \
    -archivePath "$OUT/Okurisaki.xcarchive" -quiet archive
  team=$(sed -nE 's/^DEVELOPMENT_TEAM *= *([A-Z0-9]{10}).*/\1/p' Config/Local.xcconfig)
  [ -n "$team" ] || fail "Config/Local.xcconfig has no DEVELOPMENT_TEAM"
  plutil -create xml1 "$OUT/export-options.plist"
  plutil -insert method -string developer-id "$OUT/export-options.plist"
  plutil -insert signingStyle -string manual "$OUT/export-options.plist"
  plutil -insert signingCertificate -string "Developer ID Application" "$OUT/export-options.plist"
  plutil -insert teamID -string "$team" "$OUT/export-options.plist"
  xcodebuild -exportArchive -archivePath "$OUT/Okurisaki.xcarchive" -exportPath "$OUT/export" \
    -exportOptionsPlist "$OUT/export-options.plist" -quiet
}

# Config/Local.xcconfig comes last in the build settings, so it could override the version.
check_version() {
  info=$APP/Contents/Info.plist
  short=$(plutil -extract CFBundleShortVersionString raw "$info")
  built="$short ($(plutil -extract CFBundleVersion raw "$info"))"
  [ "$built" = "$VERSION ($BUILD)" ] ||
    fail "the app was built as $built, not $VERSION ($BUILD). Check Config/Local.xcconfig"
}

# Submits a file, waits for Apple's answer, and stops with Apple's log unless it's Accepted.
# The status decides, because notarytool may exit with an error on a rejection.
notarize() {
  say "notarizing ${1##*/}"
  result=$(xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait \
    --output-format json) || true
  id=$(printf '%s\n' "$result" | plutil -extract id raw -o - - 2>/dev/null) || id=
  status=$(printf '%s\n' "$result" | plutil -extract status raw -o - - 2>/dev/null) || status=
  if [ "$status" != Accepted ]; then
    [ -z "$id" ] || xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 ||
      echo "release: couldn't fetch the notary log" >&2
    fail "notarization of ${1##*/} returned ${status:-no status} (submission ${id:-none})"
  fi
  say "${1##*/} accepted (submission $id)"
}

# The keychain holds several certificates named "Developer ID Application", so the DMG is
# signed with the exact one Xcode used for the app, named by its SHA-1 fingerprint.
app_certificate() {
  codesign -d --extract-certificates="$OUT/cert" "$APP" 2>/dev/null
  openssl x509 -inform DER -in "$OUT/cert0" -noout -fingerprint -sha1 | sed 's/.*=//; s/://g'
}

build_dmg() {
  mkdir "$OUT/dmg"
  ditto "$APP" "$OUT/dmg/Okurisaki.app"
  ln -s /Applications "$OUT/dmg/Applications"
  hdiutil create -volname Okurisaki -srcfolder "$OUT/dmg" -format UDZO "$DMG" > /dev/null
  codesign --sign "$(app_certificate)" --timestamp "$DMG"
}

# Checks what a download gets: the DMG, and the app inside it.
verify() {
  spctl --assess --type open --context context:primary-signature "$DMG"
  xcrun stapler validate "$DMG"
  mkdir "$OUT/mnt"
  hdiutil attach -nobrowse -readonly -mountpoint "$OUT/mnt" "$DMG" > /dev/null
  # The volume comes off even when a check fails.
  ok=yes
  spctl --assess --type exec "$OUT/mnt/Okurisaki.app" || ok=no
  xcrun stapler validate "$OUT/mnt/Okurisaki.app" || ok=no
  hdiutil detach "$OUT/mnt" > /dev/null
  [ "$ok" = yes ] || fail "Gatekeeper or the ticket check rejected the app inside the DMG"
  say "Gatekeeper accepts the DMG and the app inside it, and both carry their tickets"
}

# Builds the new appcast in a copy of the site's downloads, so a failure here leaves the
# site alone and a rerun isn't refused for a DMG with no entry.
stage_appcast() {
  mkdir -p "$STAGE/downloads"
  [ ! -d "$DOWNLOADS" ] || ditto "$DOWNLOADS" "$STAGE/downloads"
  [ ! -f "$SITE_DIR/appcast.xml" ] || cp "$SITE_DIR/appcast.xml" "$STAGE/appcast.xml"
  cp "$DMG" "$STAGE/downloads/$DMG_NAME"
  cp "$NOTES" "$STAGE/downloads/Okurisaki-$VERSION.md"
  "$SPARKLE_BIN/generate_appcast" --account "$SPARKLE_ACCOUNT" \
    --download-url-prefix "$DOWNLOAD_URL_PREFIX" --link https://okurisaki.com \
    --embed-release-notes --maximum-deltas 0 -o "$STAGE/appcast.xml" "$STAGE/downloads"
}

copy_to_site() {
  site_state="may be partly changed"
  mkdir -p "$DOWNLOADS"
  cp "$STAGE/downloads/$DMG_NAME" "$STAGE/downloads/Okurisaki-$VERSION.md" "$DOWNLOADS/"
  cp "$STAGE/appcast.xml" "$SITE_DIR/appcast.xml"
}

preflight
build_app
check_version
ditto -c -k --keepParent "$APP" "$OUT/Okurisaki-app.zip"
notarize "$OUT/Okurisaki-app.zip"
xcrun stapler staple "$APP"
build_dmg
notarize "$DMG"
xcrun stapler staple "$DMG"
verify
stage_appcast
copy_to_site
say "done: $DOWNLOADS/$DMG_NAME and $SITE_DIR/appcast.xml"
say "next: review the appcast, commit it in the site repo, and publish with bash deploy.sh"
