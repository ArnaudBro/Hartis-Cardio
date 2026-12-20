#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
export CLANG_MODULE_CACHE_PATH="$PWD/build/Cache"
mkdir -p build/Hartis
out=$(mktemp -d "$PWD/build/Hartis/test.XXXXXX")
echo "$out"
"${PYTHON:-python3}" Hartis/Tests/phantom.py "$out"
swiftc -swift-version 6 -O Hartis/Sources/{Calcium,Display,Report,Window}.swift Hartis/Tests/Test.swift -o "$out/check"
"$out/check" "$out"
