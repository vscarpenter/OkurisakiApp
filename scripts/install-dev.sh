#!/bin/sh
# Builds Okurisaki in Debug, installs it to /Applications, and registers its Finder
# extension. Finder only loads extensions reliably from an installed app, and a copy
# left in DerivedData confuses pluginkit, so this script unregisters the build copy.
#
# Usage: scripts/install-dev.sh [--restart-finder]
#
# Restarting Finder closes its open windows, so the script only does it when asked.

set -eu

cd "$(dirname "$0")/.."

restart_finder=no
case "${1:-}" in
  "") ;;
  --restart-finder) restart_finder=yes ;;
  *) echo "Usage: $0 [--restart-finder]" >&2; exit 64 ;;
esac

lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
built=build/DerivedData/Build/Products/Debug/Okurisaki.app
installed=/Applications/Okurisaki.app
extension_path=Contents/PlugIns/OkurisakiFinder.appex
# pluginkit applies changes asynchronously. Three seconds covered every delay seen so far.
settle_seconds=3

xcodegen generate --quiet
xcodebuild -project Okurisaki.xcodeproj -scheme Okurisaki -configuration Debug \
  -derivedDataPath build/DerivedData -destination 'platform=macOS' -quiet build

app_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$built/Contents/Info.plist")
extension_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$built/$extension_path/Contents/Info.plist")

# Replace only an app this project installed. Anything else at that path stays put.
if [ -e "$installed" ]; then
  existing_id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$installed/Contents/Info.plist" 2>/dev/null || echo unknown)
  if [ "$existing_id" != "$app_id" ]; then
    echo "$installed belongs to $existing_id, not $app_id. Move it aside first." >&2
    exit 1
  fi
fi

# A running host would keep executing the old binary. pkill exits 1 when no host is
# running, which is fine.
pkill -x Okurisaki || true
# Finder relaunches the extension on demand, so this makes it load the new build.
pkill -x OkurisakiFinder || true

# --delete removes files the new build no longer has, which would otherwise break
# the bundle's code signature. It only touches the Okurisaki.app bundle.
rsync -a --delete "$built/" "$installed/"

# These two fail when the build copy was never registered, which is the goal anyway.
pluginkit -r "$built/$extension_path" || true
"$lsregister" -u "$built" || true
# Register the app with LaunchServices before the extension. Registering the app
# drops its extension from pluginkit, asynchronously. Skipping this only delays the
# drop to the app's first launch, which kills the extension in the middle of a click.
# So register first, give pluginkit time to process the drop, then add the extension.
"$lsregister" -f "$installed"
sleep "$settle_seconds"
pluginkit -a "$installed/$extension_path"
pluginkit -e use -i "$extension_id"

# The app's first launch after an install rebuilds its LaunchServices record, which
# restarts the extension. Later launches don't. Launch and quit it once here, so that
# restart doesn't land in the middle of a manual test. The launch argument keeps the
# first-launch guide closed, so the guide still opens on the first real launch.
open -g "$installed" --args -OkurisakiSkipLaunchWindow YES
sleep "$settle_seconds"
pkill -x Okurisaki || true

if [ "$restart_finder" = yes ]; then
  killall Finder
fi

# Any other registered copy could be the one Finder loads, such as a test build in
# DerivedData with extra entitlements, so the installed copy has to be the only one.
# The check runs twice, a few seconds apart, to catch a late drop.
check_registration() {
  registered=$(pluginkit -m -A -D -v -i "$extension_id" | awk -F '\t' 'NF > 1 { print $NF }')
  if [ "$registered" != "$installed/$extension_path" ]; then
    echo "pluginkit should list only $installed/$extension_path for $extension_id. It lists:" >&2
    echo "${registered:-nothing}" >&2
    exit 1
  fi
}
check_registration
sleep "$settle_seconds"
check_registration
echo "Installed $app_id and enabled its Finder extension:"
pluginkit -m -v -i "$extension_id" | grep "$extension_id"
