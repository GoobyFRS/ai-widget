#!/bin/sh
# Builds "build/AI Widget.app". Needs only the Xcode Command Line Tools.
set -eu
cd "$(dirname "$0")"
app="build/AI Widget.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
swiftc -O -parse-as-library -swift-version 6 -target "$(uname -m)-apple-macos14.0" \
    Sources/*.swift -o "$app/Contents/MacOS/AIWidget"
codesign --force --sign - "$app"
echo "Built $app"
