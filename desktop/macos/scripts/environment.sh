# Sourced by the native build and test scripts.
cd "$(dirname "$0")/../../.."
native=desktop/macos
version=$(cat "$native/.swift-version")
compiler=$(swift --version 2>&1)
if [[ "$compiler" != *"Swift version $version "* || "$compiler" != *"Target: arm64-apple-macosx"* ]]; then
    printf 'Expected Swift %s for Apple Silicon. Found %s\n' "$version" "$compiler" >&2
    exit 1
fi

# Some Command Line Tools upgrades leave Swift 5.10's private interface
# shadowing Swift 6.1.2's public one. Use the matching interface locally.
toolchain=$(dirname "$(dirname "$(xcrun --find swiftc)")")
pm="$toolchain/lib/swift/pm"
module=ManifestAPI/PackageDescription.swiftmodule
target=arm64-apple-macos
private="$pm/$module/$target.private.swiftinterface"
public="$pm/$module/$target.swiftinterface"
if [[ -f "$private" ]] && grep -q 'Swift version 5.10 ' "$private" &&
    grep -q "Swift version $version " "$public"; then
    export SWIFTPM_CUSTOM_LIBS_DIR="$PWD/$native/.build/swiftpm-libs"
    mkdir -p "$SWIFTPM_CUSTOM_LIBS_DIR/$module"
    cp "$public" "$SWIFTPM_CUSTOM_LIBS_DIR/$module/"
    for path in ManifestAPI/libPackageDescription.dylib ManifestAPI/CompilerPluginSupport.swiftmodule PluginAPI; do
        ln -sfn "$pm/$path" "$SWIFTPM_CUSTOM_LIBS_DIR/$path"
    done
fi

# The same upgrade can leave two module maps defining SwiftBridging.
# Hide only the duplicate from this compilation, never edit the SDK.
includes="$toolchain/include/swift"
swift_package() {
    if grep -qs '^module SwiftBridging ' "$includes/module.modulemap" &&
       grep -qs '^module SwiftBridging ' "$includes/bridging.modulemap"; then
        local build="$PWD/$native/.build"
        mkdir -p "$build"
        touch "$build/empty.modulemap"
        cat > "$build/overlay.json" <<JSON
{"version":0,"roots":[
{"type":"file","name":"$includes/module.modulemap","external-contents":"$build/empty.modulemap"}
]}
JSON
        swift "$@" -Xswiftc -vfsoverlay -Xswiftc "$build/overlay.json" \
            -Xbuild-tools-swiftc -vfsoverlay -Xbuild-tools-swiftc "$build/overlay.json"
    else
        swift "$@"
    fi
}
