#!/bin/bash
# Build both GitHub Release downloads from the same Xcode project.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "error: $*" >&2; exit 1; }
project=Ollupi/Ollupi.xcodeproj
settings=objects.A10000000000000000000007.buildSettings
version=$(plutil -extract "$settings.MARKETING_VERSION" raw "$project/project.pbxproj")
build=$(plutil -extract "$settings.CURRENT_PROJECT_VERSION" raw "$project/project.pbxproj")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Invalid version: $version"
[[ $# == 0 || ($# == 1 && $1 == "v$version") ]] || fail "Expected tag v$version"
out="$PWD/.build/releases/v$version"
mkdir -p "$out"
work=$(mktemp -d "$PWD/.build/package.XXXXXXXX")
trap 'rm -r "$work"' EXIT

build_app() {
    local sdk=$1 platform=$2
    local app="$work/DerivedData/Build/Products/Release-$sdk/Ollupi.app"
    xcodebuild -quiet -project "$project" -scheme Ollupi -configuration Release \
        -derivedDataPath "$work/DerivedData" -destination "generic/platform=$platform" \
        ARCHS=arm64 CODE_SIGNING_ALLOWED=NO build
    [[ $(plutil -extract CFBundleShortVersionString raw "$app/Info.plist") == "$version" &&
       $(plutil -extract CFBundleVersion raw "$app/Info.plist") == "$build" &&
       $(plutil -extract DTPlatformName raw "$app/Info.plist") == "$sdk" &&
       -x "$app/Ollupi" ]] || fail "Unexpected $sdk bundle"
    xcrun lipo -verify_arch arm64 "$app/Ollupi"
}

ipa="Ollupi-iOS-$version-unsigned.ipa"
zip="Ollupi-iOS-$version-arm64-simulator.zip"
build_app iphoneos iOS
device="$work/DerivedData/Build/Products/Release-iphoneos/Ollupi.app"
if [[ -e "$device/embedded.mobileprovision" || -e "$device/_CodeSignature" ]] ||
   codesign -d "$device" 2>/dev/null; then
    fail "Expected an unsigned device build"
fi
ditto "$device" "$work/Payload/Ollupi.app"
ditto -c -k --norsrc --keepParent "$work/Payload" "$work/$ipa"

build_app iphonesimulator 'iOS Simulator'
sim="$work/DerivedData/Build/Products/Release-iphonesimulator/Ollupi.app"
codesign --force --sign - "$sim"
codesign --verify --strict "$sim"
ditto -c -k --norsrc --keepParent "$sim" "$work/$zip"

(
    cd "$work"
    unzip -tq "$ipa"
    unzip -tq "$zip"
    shasum -a 256 "$ipa" "$zip" > SHA256SUMS
    mv "$ipa" "$zip" SHA256SUMS "$out/"
)
echo "Ollupi iOS $version ($build) downloads: $out"
