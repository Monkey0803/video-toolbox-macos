#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd -P)"
test_binary="$script_dir/build/frame-extractor-smoke-test"
target_arch="$(uname -m)"

/usr/bin/xcrun swiftc -O \
  -target "$target_arch-apple-macos13.0" \
  -parse-as-library \
  -framework AVFoundation \
  -framework CoreImage \
  -framework CoreVideo \
  -framework CoreText \
  -framework ImageIO \
  -framework QuartzCore \
  -framework UniformTypeIdentifiers \
  "$script_dir/Sources/AppSettings.swift" \
  "$script_dir/Sources/FrameExtractionCore.swift" \
  "$script_dir/Sources/VideoToolboxCore.swift" \
  "$script_dir/Tests/FrameExtractorSmokeTest.swift" \
  -o "$test_binary"

"$test_binary"
