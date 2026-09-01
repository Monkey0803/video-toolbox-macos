#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd -P)"
app_bundle="$script_dir/build/视频工具箱.app"
macos_dir="$app_bundle/Contents/MacOS"
resources_dir="$app_bundle/Contents/Resources"
iconset_dir="$script_dir/build/AppIcon.iconset"
target_arch="$(uname -m)"
bundled_ffmpeg_dir="$script_dir/Resources/FFmpeg"
licenses_dir="$resources_dir/Licenses"

if [[ "$target_arch" != "arm64" ]]; then
  printf '视频工具箱仅支持 Apple Silicon（arm64）Mac。\n' >&2
  exit 1
fi
for binary in "$bundled_ffmpeg_dir/ffmpeg" "$bundled_ffmpeg_dir/ffprobe"; do
  if [[ ! -x "$binary" ]]; then
    printf '未找到可执行的内置组件：%s\n请先运行 ./ThirdParty/FFmpeg/build_arm64_lgpl.sh\n' "$binary" >&2
    exit 1
  fi
done
for notice in LICENSE THIRD_PARTY_NOTICES.md ThirdParty/FFmpeg/FFmpeg-LGPL-2.1.txt ThirdParty/FFmpeg/LAME-LGPL-2.0-or-later.txt ThirdParty/FFmpeg/libvpx-BSD-3-Clause.txt ThirdParty/FFmpeg/FFMPEG_BUILD_INFO.md; do
  if [[ ! -f "$script_dir/$notice" ]]; then
    printf '缺少许可证或构建声明：%s\n' "$notice" >&2
    exit 1
  fi
done

rm -rf "$app_bundle"
mkdir -p "$macos_dir" "$resources_dir/FFmpeg" "$licenses_dir"
cp "$script_dir/Resources/Info.plist" "$app_bundle/Contents/Info.plist"

rm -rf "$iconset_dir"
mkdir -p "$iconset_dir"
/usr/bin/sips -s format png "$script_dir/Resources/AppIcon.svg" --out "$iconset_dir/icon_512x512@2x.png" >/dev/null
for size in 16 32 64 128 256 512; do
  /usr/bin/sips -z "$size" "$size" "$iconset_dir/icon_512x512@2x.png" \
    --out "$iconset_dir/icon_${size}x${size}.png" >/dev/null
done
cp "$iconset_dir/icon_32x32.png" "$iconset_dir/icon_16x16@2x.png"
cp "$iconset_dir/icon_64x64.png" "$iconset_dir/icon_32x32@2x.png"
cp "$iconset_dir/icon_256x256.png" "$iconset_dir/icon_128x128@2x.png"
cp "$iconset_dir/icon_512x512.png" "$iconset_dir/icon_256x256@2x.png"
/usr/bin/iconutil -c icns "$iconset_dir" -o "$resources_dir/AppIcon.icns"

/usr/bin/xcrun swiftc -O \
  -target "$target_arch-apple-macos13.0" \
  -parse-as-library \
  -framework AppKit \
  -framework AVKit \
  -framework AVFoundation \
  -framework CoreImage \
  -framework CoreText \
  -framework ImageIO \
  -framework QuartzCore \
  -framework SwiftUI \
  -framework UniformTypeIdentifiers \
  -framework UserNotifications \
  "$script_dir/Sources/AppSettings.swift" \
  "$script_dir/Sources/FrameExtractionCore.swift" \
  "$script_dir/Sources/VideoToolboxCore.swift" \
  "$script_dir/Sources/VideoFrameExtractorApp.swift" \
  -o "$macos_dir/VideoFrameExtractor"

cp "$bundled_ffmpeg_dir/ffmpeg" "$resources_dir/FFmpeg/ffmpeg"
cp "$bundled_ffmpeg_dir/ffprobe" "$resources_dir/FFmpeg/ffprobe"
cp "$script_dir/LICENSE" "$licenses_dir/MIT.txt"
cp "$script_dir/THIRD_PARTY_NOTICES.md" "$licenses_dir/THIRD_PARTY_NOTICES.md"
cp "$script_dir/ThirdParty/FFmpeg/FFmpeg-LGPL-2.1.txt" "$licenses_dir/FFmpeg-LGPL-2.1.txt"
cp "$script_dir/ThirdParty/FFmpeg/LAME-LGPL-2.0-or-later.txt" "$licenses_dir/LAME-LGPL-2.0-or-later.txt"
cp "$script_dir/ThirdParty/FFmpeg/libvpx-BSD-3-Clause.txt" "$licenses_dir/libvpx-BSD-3-Clause.txt"
cp "$script_dir/ThirdParty/FFmpeg/FFMPEG_BUILD_INFO.md" "$licenses_dir/FFMPEG_BUILD_INFO.md"

/usr/bin/codesign --force --sign - "$resources_dir/FFmpeg/ffmpeg"
/usr/bin/codesign --force --sign - "$resources_dir/FFmpeg/ffprobe"
/usr/bin/codesign --force --sign - "$app_bundle"
/usr/bin/codesign --verify --deep --strict --verbose=2 "$app_bundle"
printf '已构建：%s\n' "$app_bundle"
