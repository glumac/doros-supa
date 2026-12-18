#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/environment.sh"

configuration=release
output=release/native
if [[ "${1:-}" == --development ]]; then
    configuration=debug
    output+=/debug
elif [[ "${1:-}" == --verification ]]; then
    output+=/verification
elif [[ "${1:-}" == --installed ]]; then
    output+=/installed
elif [[ $# != 0 ]]; then
    echo "Usage: $0 [--development|--verification|--installed]" >&2
    exit 2
fi

swift_package build -c "$configuration" --package-path "$native"
mkdir -p "$output"
staging=$(mktemp -d "$output/.build.XXXXXXXX")
trap 'rm -rf "$staging"' EXIT
app="$staging/Doros Native.app"
contents="$app/Contents"
mkdir -p "$contents"/{MacOS,Resources}
cp "$native/.build/$configuration/DorosNative" "$contents/MacOS/"
cp "$native/Resources/Info.plist" "$contents/"
cp electron/assets/{icon.icns,trayTomato.png,trayTomato@2x.png} "$contents/Resources/"
python3 "$native/scripts/config.py" "$contents/Resources/PublicConfig.plist"
mkdir -p "$contents/Resources/helper"
cp electron/helper/*.sh "$contents/Resources/helper/"
for resource in "$native/.build/$configuration"/*.bundle; do
    if [[ -d "$resource" ]]; then cp -R "$resource" "$contents/Resources/"; fi
done
if [[ "${1:-}" == --verification ]]; then
    plutil -replace CFBundleVersion -string 2 "$contents/Info.plist"
elif [[ "${1:-}" == --installed ]]; then
    plutil -replace CFBundleVersion -string 3 "$contents/Info.plist"
    plutil -insert DorosCutover -string enabled "$contents/Info.plist"
fi
plutil -lint "$contents/Info.plist"

identity="${DOROS_SIGN_IDENTITY:-Doros Local Development}"
if ! codesign --force --sign "$identity" "$app"; then
    echo "Cannot sign Doros Native with '$identity'. Check the Code Signing identity in Keychain Access." >&2
    exit 1
fi
codesign --verify --strict --verbose=2 "$app"

# Keep the previous bundle in place until the new signature passes.
destination="$output/Doros Native.app"
if [[ -e "$destination" ]]; then
    mv "$destination" "$staging/previous.app"
fi
if ! mv "$app" "$destination"; then
    if [[ -d "$staging/previous.app" ]]; then
        mv "$staging/previous.app" "$destination"
    fi
    exit 1
fi
echo "$PWD/$destination"
