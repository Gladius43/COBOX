#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

tmp=$(mktemp -d "${TMPDIR:-/tmp}/cobox-examples.XXXXXX")
trap 'rm -r "$tmp"' EXIT

# Compile the real controller's state and computed properties, without the
# application lifecycle, preference storage, timers or Bluetooth connection.
sed -e '/^    func applicationDidFinishLaunching/,$d' \
    -e 's/, NSApplicationDelegate,/,/' \
    -e '/private let link =/d' -e '/private let prefs =/d' -e '/private let connectionGuide =/d' \
    -e 's/@Published private(set)/@Published/' \
    -e 's/private var weatherFetched/var weatherFetched/' \
    Sources/COBOX/App/Controller.swift > "$tmp/Controller.swift"
echo '}' >> "$tmp/Controller.swift"

swiftc -DCOBOX_EXAMPLES -parse-as-library -o "$tmp/examples" \
    Sources/COBOX/{Models,Views}/*.swift Sources/COBOX/*.swift \
    "$tmp/Controller.swift" script/RenderExamples.swift
mkdir -p docs
TZ=Europe/Kyiv "$tmp/examples" -AppleLanguages '(en)' -AppleLocale en_US
