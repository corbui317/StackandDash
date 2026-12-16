#!/bin/sh
# Ad-hoc build for checking the app without a signing identity. No App Group or shared Keychain group.
# For a real run, open StacknDash.xcodeproj and pick your Personal Team under Signing & Capabilities.
set -e
cd "$(dirname "$0")/.."
xcodebuild -project StacknDash.xcodeproj -scheme StacknDash -configuration Debug -derivedDataPath .build/xcode \
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual CODE_SIGN_ENTITLEMENTS="$PWD/Config/Local.entitlements" "$@" build
echo "App: $PWD/.build/xcode/Build/Products/Debug/StacknDash.app"
