#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build/cache
files=()
for file in Sources/Porosha/*.swift; do
    if [[ "$file" != */main.swift ]]; then files+=("$file"); fi
done
xcrun swiftc -D POROSHA_TESTS -swift-version 5 -target "$(uname -m)-apple-macos14.0" -module-cache-path build/cache \
    "${files[@]}" Tests/*.swift -o build/test
build/test
