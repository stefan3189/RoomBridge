#!/bin/zsh
# Builds and runs the tests.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p build
swiftc -swift-version 5 $(ls Sources/*.swift | grep -v RoomBridgeApp) Tests/main.swift -o build/tests
./build/tests
