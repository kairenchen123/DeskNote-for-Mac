#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
EXT="$1/Contents/PlugIns/DeskNoteWidget.appex"
mkdir -p "$EXT/Contents/MacOS"
cp Widget/Info.plist "$EXT/Contents/"
swiftc -parse-as-library -O -module-cache-path .build/cache -application-extension \
   -module-name DeskNoteWidget -target "$(uname -m)-apple-macosx14.0" \
   Widget/DeskNoteWidget.swift Sources/DeskNote/Shared/*.swift \
   -Xlinker -e -Xlinker _NSExtensionMain -o "$EXT/Contents/MacOS/DeskNoteWidget"
codesign --force --sign - --entitlements Widget/DeskNoteWidget.entitlements "$EXT"
