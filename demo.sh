#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/cache
xcrun swiftc -swift-version 5 -target "$(uname -m)-apple-macos14.0" -module-cache-path build/cache \
    Sources/Porosha/{SnowPaint,SculptureArt,Weather,Drift,SnowWorkshop}.swift Tools/Demo/main.swift -o build/demo
(cd build && ./demo)
