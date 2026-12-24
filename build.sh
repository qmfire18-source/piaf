#!/bin/sh
# Builds Piaf.app next to this file, for Apple silicon and Intel. Needs Apple's command line tools (xcode-select --install), not Xcode.
#   ./build.sh                      build/Piaf.app
#   ./build.sh release              also build/Piaf.zip and its checksum, for a GitHub release
set -e; cd "$(dirname "$0")"; A=build/Piaf.app; V=$(cat VERSION); rm -rf "$A"; mkdir -p "$A/Contents/MacOS" "$A/Contents/Resources"
for M in arm64 x86_64; do swiftc -swift-version 5 -O -target $M-apple-macos14.0 Sources/*.swift -o "build/piaf-$M"; done
lipo -create build/piaf-arm64 build/piaf-x86_64 -output "$A/Contents/MacOS/piaf"; rm build/piaf-arm64 build/piaf-x86_64
cp assets/Piaf.icns hook/piaf-hook.sh hook/settings.js "$A/Contents/Resources/"; mkdir "$A/Contents/Resources/fr.lproj"
echo '"NSMicrophoneUsageDescription" = "Pour écrire ce que tu dis à Claude. Le son reste sur ce Mac.";' > "$A/Contents/Resources/fr.lproj/InfoPlist.strings"
cat > "$A/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?><!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd"><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.piaf.bar</string><key>CFBundleName</key><string>Piaf</string><key>CFBundleIconFile</key><string>Piaf</string><key>CFBundleExecutable</key><string>piaf</string><key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$V</string><key>CFBundleVersion</key><string>$V</string><key>LSMinimumSystemVersion</key><string>14.0</string><key>LSUIElement</key><true/>
<key>NSMicrophoneUsageDescription</key><string>To write what you say to Claude. The sound stays on this Mac.</string>
<key>CFBundleDevelopmentRegion</key><string>en</string><key>CFBundleLocalizations</key><array><string>en</string><string>fr</string></array>
<key>CFBundleURLTypes</key><array><dict><key>CFBundleURLName</key><string>app.piaf.bar</string><key>CFBundleURLSchemes</key><array><string>piaf</string></array></dict></array>
</dict></plist>
P
# the same identity at each build, so that macOS asks for the microphone only once
codesign -s - --force -r='designated => identifier "app.piaf.bar"' "$A" 2>/dev/null
if [ "$1" = release ]; then (cd build && rm -f Piaf.zip && ditto -c -k --keepParent Piaf.app Piaf.zip && shasum -a 256 Piaf.zip | tee Piaf.zip.sha256); fi
echo "$A"
