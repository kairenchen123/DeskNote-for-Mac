#!/bin/zsh
# Build only the two executables and the allowlisted bundle resources.
set -euo pipefail
cd "$(dirname "$0")/.."
export COPYFILE_DISABLE=1
mkdir -p .build/cache dist
work=$(mktemp -d "$PWD/.build/dmg.XXXXXXXX")
root="$work/volume"
app="$root/DeskNote.app"
ext="$app/Contents/PlugIns/DeskNoteWidget.appex"
version=$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)
for field in CFBundleShortVersionString CFBundleVersion LSMinimumSystemVersion; do
  [[ $(plutil -extract "$field" raw Resources/Info.plist) == $(plutil -extract "$field" raw Widget/Info.plist) ]] ||
    { echo "Version mismatch: $field" >&2; exit 1; }
done
if [[ -n "${1:-}" && "$1" != "v$version" ]]; then
  echo "Expected tag v$version" >&2
  exit 1
fi
mkdir -p "$app/Contents/"{MacOS,Resources} "$ext/Contents/MacOS"
cp -X Resources/Info.plist "$app/Contents/"
cp -X Resources/AppIcon.icns "$app/Contents/Resources/"
cp -X Widget/Info.plist "$ext/Contents/"
sdk=${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}
min=$(plutil -extract LSMinimumSystemVersion raw Resources/Info.plist)
for arch in arm64 x86_64; do
  flags=(-O -whole-module-optimization -module-cache-path .build/cache -sdk "$sdk" -target "$arch-apple-macosx$min")
  swiftc "${flags[@]}" -module-name DeskNote Sources/DeskNote/**/*.swift -o "$work/DeskNote-$arch"
  swiftc "${flags[@]}" -module-name DeskNoteWidget -parse-as-library -application-extension \
    Widget/DeskNoteWidget.swift Sources/DeskNote/Shared/*.swift \
    -Xlinker -e -Xlinker _NSExtensionMain -o "$work/DeskNoteWidget-$arch"
done
for target in DeskNote DeskNoteWidget; do
  bundle=$app
  if [[ $target == DeskNoteWidget ]]; then bundle=$ext; fi
  binary="$bundle/Contents/MacOS/$target"
  lipo -create "$work/$target-arm64" "$work/$target-x86_64" -output "$binary"
  lipo "$binary" -verify_arch arm64
  lipo "$binary" -verify_arch x86_64
  if LC_ALL=C grep -aEq '/Users/|/private/var/folders/|/home/runner/' "$binary"; then
    echo "Unexpected build path in $target" >&2
    exit 1
  fi
done
codesign --force --sign - --entitlements Widget/DeskNoteWidget.entitlements "$ext"
codesign --force --sign - "$app"
codesign --verify --strict --deep --all-architectures "$app"
ln -s /Applications "$root/Applications"
hdiutil create -volname "DeskNote $version" -fs HFS+ -format UDZO -srcfolder "$root" "$work/DeskNote.dmg"
hdiutil verify "$work/DeskNote.dmg"
mv -f "$work/DeskNote.dmg" dist/DeskNote.dmg
(cd dist && shasum -a 256 DeskNote.dmg > DeskNote.dmg.sha256)
echo "Built dist/DeskNote.dmg (v$version, arm64 + x86_64)"
