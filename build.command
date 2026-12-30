#!/bin/zsh
set -eu
cd "$(dirname "$0")"
mkdir -p .build/cache
export CLANG_MODULE_CACHE_PATH="$PWD/.build/cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
swift build -c release
BUNDLE="$PWD/.build/packaged/DeskNote.app"
APP="$BUNDLE/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
cp Resources/Info.plist "$APP/"
if [[ -f Resources/AppIcon.icns ]]; then cp Resources/AppIcon.icns "$APP/Resources/"; fi
install -m755 .build/release/DeskNote "$APP/MacOS/DeskNote"
./Scripts/build-widget.sh "$BUNDLE"
codesign --force --sign - "$BUNDLE"
codesign --verify --strict --deep "$BUNDLE"
if [[ "${1:-}" == "--stage" ]]; then exit 0; fi
ditto "$BUNDLE" "$PWD/DeskNote.app"
codesign --verify --strict --deep "$PWD/DeskNote.app"
echo "已生成 $PWD/DeskNote.app"
