#!/bin/zsh
set -eu
cd "$(dirname "$0")/.."
mkdir -p .build/cache
swiftc -target "$(uname -m)-apple-macosx14.0" -module-cache-path .build/cache -o .build/check-spaces \
 Sources/DeskNote/{App,Desktop,Editor,Shared}/*.swift Tests/Spaces/main.swift
.build/check-spaces
