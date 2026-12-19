#!/bin/bash
set -eu
cd "$(dirname "$0")"
pin=9e698708c8bc91bbeaba8db41bfed530f38da3c4
mkdir -p Dependencies
src=${1:-"$PWD/Dependencies/source"}
if [ ! -d "$src" ]; then
  git clone https://github.com/moinsen-dev/weltgraph-db.git "$src"
  git -C "$src" checkout --detach "$pin"
fi
test "$(git -C "$src" rev-parse HEAD)" = "$pin" || { echo "Expected Weltgraph DB $pin" >&2; exit 1; }
git -C "$src" diff --quiet HEAD -- crates swift tools/swift_bauen.sh Cargo.toml Cargo.lock
if [ ! -d "$src/swift/weltgraph_dbFFI.xcframework" ] || [ ! -f "$src/swift/Sources/WeltgraphDB/weltgraph_db.swift" ]; then
  bash "$src/tools/swift_bauen.sh"
fi
ditto "$src/swift" Dependencies/WeltgraphDB
