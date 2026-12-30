#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/cache
swiftc -target "$(uname -m)-apple-macosx14.0" -D WIDGET_TEST -module-cache-path .build/cache \
 Widget/DeskNoteWidget.swift Sources/DeskNote/Shared/*.swift \
 Tests/Widget/main.swift -o .build/widget-check
.build/widget-check
