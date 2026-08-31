#!/usr/bin/env bash

set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd -P)"
project_dir="$(cd "$script_dir/../.." && pwd -P)"
ffmpeg_version="9.0.1"
ffmpeg_archive="ffmpeg-${ffmpeg_version}.tar.xz"
ffmpeg_url="https://ffmpeg.org/releases/${ffmpeg_archive}"
lame_version="4.0"
lame_archive="lame-${lame_version}.tar.gz"
lame_url="https://downloads.sourceforge.net/project/lame/lame/${lame_version}/${lame_archive}"
work_dir="$(mktemp -d "${TMPDIR:-/tmp}/video-toolbox-ffmpeg.XXXXXX")"
source_dir="$work_dir/ffmpeg-${ffmpeg_version}"
lame_source_dir="$work_dir/lame-${lame_version}"
lame_install_dir="$work_dir/lame-install"
ffmpeg_install_dir="$work_dir/ffmpeg-install"
encoder_dir="$project_dir/Resources/FFmpeg"
sdk_path="$(xcrun --show-sdk-path)"
clang_path="$(xcrun --find clang)"
cpu_count="$(sysctl -n hw.ncpu)"
deployment_target="13.0"
pkg_config_path="$(command -v pkg-config || true)"

if [[ -z "$pkg_config_path" && -x "/opt/homebrew/opt/pkgconf/bin/pkg-config" ]]; then
  pkg_config_path="/opt/homebrew/opt/pkgconf/bin/pkg-config"
fi

cleanup() {
  rm -rf "$work_dir"
}
trap cleanup EXIT

if [[ "$(uname -m)" != "arm64" ]]; then
  printf '此脚本只能在 Apple Silicon（arm64）Mac 上运行。\n' >&2
  exit 1
fi
if [[ -z "$pkg_config_path" ]]; then
  pkg_config_path="$script_dir/pkg-config-stub.sh"
fi
printf '下载 LAME %s 源码…\n' "$lame_version"
curl --fail --location --retry 3 --output "$work_dir/$lame_archive" "$lame_url"
tar -xzf "$work_dir/$lame_archive" -C "$work_dir"

pushd "$lame_source_dir" >/dev/null
CC="$clang_path" \
PKG_CONFIG="$pkg_config_path" \
CFLAGS="-arch arm64 -isysroot $sdk_path -mmacosx-version-min=$deployment_target -O3" \
LDFLAGS="-arch arm64 -isysroot $sdk_path -mmacosx-version-min=$deployment_target" \
./configure \
  --prefix="$lame_install_dir" \
  --disable-shared \
  --enable-static \
  --disable-decoder \
  --disable-frontend
make -j"$cpu_count"
make install
popd >/dev/null

if [[ ! -f "$lame_install_dir/lib/libmp3lame.a" || ! -d "$lame_install_dir/include/lame" ]]; then
  printf '静态 LAME 构建不完整。\n' >&2
  exit 1
fi

printf '下载 FFmpeg %s 源码…\n' "$ffmpeg_version"
curl --fail --location --retry 3 --output "$work_dir/$ffmpeg_archive" "$ffmpeg_url"
tar -xJf "$work_dir/$ffmpeg_archive" -C "$work_dir"

pushd "$source_dir" >/dev/null
./configure \
  --prefix="$ffmpeg_install_dir" \
  --arch=arm64 \
  --target-os=darwin \
  --enable-cross-compile \
  --sysroot="$sdk_path" \
  --cc="$clang_path" \
  --extra-cflags="-arch arm64 -isysroot $sdk_path -mmacosx-version-min=$deployment_target -I$lame_install_dir/include" \
  --extra-ldflags="-arch arm64 -isysroot $sdk_path -mmacosx-version-min=$deployment_target -L$lame_install_dir/lib" \
  --extra-libs="-lmp3lame" \
  --disable-gpl \
  --disable-nonfree \
  --enable-static \
  --disable-shared \
  --disable-debug \
  --disable-doc \
  --disable-programs \
  --enable-ffmpeg \
  --enable-ffprobe \
  --enable-libmp3lame

if ! grep -q '^#define CONFIG_GPL 0' config.h || ! grep -q '^#define CONFIG_NONFREE 0' config.h; then
  printf 'FFmpeg 配置不符合 LGPL-only 要求。\n' >&2
  exit 1
fi

make -j"$cpu_count"
make install
popd >/dev/null

rm -rf "$encoder_dir"
mkdir -p "$encoder_dir"
cp "$ffmpeg_install_dir/bin/ffmpeg" "$encoder_dir/ffmpeg"
cp "$ffmpeg_install_dir/bin/ffprobe" "$encoder_dir/ffprobe"
cp "$source_dir/COPYING.LGPLv2.1" "$script_dir/FFmpeg-LGPL-2.1.txt"
cp "$lame_source_dir/COPYING" "$script_dir/LAME-LGPL-2.0-or-later.txt"

if otool -L "$encoder_dir/ffmpeg" "$encoder_dir/ffprobe" | grep -Eq 'libmp3lame|/opt/homebrew|/usr/local'; then
  printf 'FFmpeg 仍依赖外部动态库，拒绝生成不可移植的资源。\n' >&2
  exit 1
fi

chmod 755 "$encoder_dir/ffmpeg" "$encoder_dir/ffprobe"
printf '已构建并准备内置 FFmpeg：%s\n' "$encoder_dir"
"$encoder_dir/ffmpeg" -hide_banner -version | sed -n '1,3p'
"$encoder_dir/ffmpeg" -hide_banner -encoders | grep 'libmp3lame'
