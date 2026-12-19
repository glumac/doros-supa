#!/bin/bash
# Exercise both wrappers in a disposable tree without signing or opening an app.
set -euo pipefail
cd "$(dirname "$0")/../../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work"/{desktop/macos,electron,bin}
cp -R desktop/macos/{.swift-version,scripts,Resources} "$work/desktop/macos/"
cp -R electron/assets electron/helper "$work/electron/"
cd "$work"
export PATH="$work/bin:$PATH"
cat > bin/swift <<'SH'
#!/bin/bash
if [[ "$1" = --version ]]; then
    echo "Apple Swift version 6.1.2 (test)"
    echo "Target: arm64-apple-macosx15.0"
else
    [[ "$1 $2 $4 $5" = 'build -c --package-path desktop/macos' ]] || exit 1
    echo "$3" >> builds
    mkdir -p "desktop/macos/.build/$3"
    cp /usr/bin/true "desktop/macos/.build/$3/DorosNative"
fi
SH
cat > bin/codesign <<'SH'
#!/bin/bash
set -eu
if [[ "$1" == --verify ]]; then
    [[ "$2 $3" == '--strict --verbose=2' ]] || exit 1
    [[ -x "$4/Contents/MacOS/DorosNative" ]] || exit 1
    for icon in helper/doros-block.sh helper/install-helper.sh PublicConfig.plist icon.icns trayTomato.png trayTomato@2x.png; do
        [[ -s "$4/Contents/Resources/$icon" ]] || exit 1
    done
    plutil -lint "$4/Contents/Info.plist"
    echo verified >> calls
else
    [[ "$1 $2" == '--force --sign' && "$3" == 'Doros Local Development' ]] || exit 1
    echo signing >> calls
    [[ -z "${FAIL_SIGNING:-}" ]] || exit 1
fi
SH
cat > bin/open <<'SH'
#!/bin/bash
set -eu
[[ "$1" == -n && -d "$2" && "$3 $4" == '--args --isolated' ]] || exit 1
echo opened >> calls
SH
chmod +x bin/*
unset DOROS_SIGN_IDENTITY
export VITE_SUPABASE_URL=https://test.supabase.co VITE_SUPABASE_ANON_KEY=sb_publishable_test
desktop/macos/scripts/build.sh
[[ -d "release/native/Doros Native.app" ]] || exit 1
[[ "$(plutil -extract CFBundleVersion raw "release/native/Doros Native.app/Contents/Info.plist")" == 7 ]] || exit 1
desktop/macos/scripts/dev.sh
if FAIL_SIGNING=1 desktop/macos/scripts/dev.sh; then
    echo 'Expected missing signing identity to stop development launch' >&2
    exit 1
fi
diff -u <(printf '%s\n' release debug debug) builds
diff -u <(printf '%s\n' signing verified signing verified opened signing) calls
desktop/macos/scripts/build.sh --verification
[[ "$(plutil -extract CFBundleVersion raw 'release/native/verification/Doros Native.app/Contents/Info.plist')" == 8 ]] || exit 1
if plutil -extract DorosCutover raw 'release/native/verification/Doros Native.app/Contents/Info.plist' >/dev/null; then
    exit 1
fi
desktop/macos/scripts/build.sh --installed
contents="release/native/installed/Doros Native.app/Contents"
[[ "$(plutil -extract CFBundleVersion raw "$contents/Info.plist")" == 9 ]]
[[ "$(plutil -extract DorosCutover raw "$contents/Info.plist")" == enabled ]]
[[ "$(plutil -extract CFBundleIdentifier raw "$contents/Info.plist")" == com.doros.native ]]
for source in electron/helper/*.sh; do
    cmp "$source" "$contents/Resources/helper/$(basename "$source")"
done
for icon in icon.icns trayTomato.png trayTomato@2x.png; do
    cmp "electron/assets/$icon" "$contents/Resources/$icon"
done
[[ "$(grep -c '^opened$' calls)" == 1 ]]
