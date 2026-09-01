# FFmpeg arm64 LGPL-only 构建记录

- FFmpeg version: 9.0.1
- Target: Apple Silicon (`arm64`), macOS 13.0+
- Source archive: `https://ffmpeg.org/releases/ffmpeg-9.0.1.tar.xz`
- LAME version: 4.0
- LAME source archive: `https://downloads.sourceforge.net/project/lame/lame/4.0/lame-4.0.tar.gz`
- License target: LGPL v2.1 or later
- GPL / nonfree components: disabled
- MP3 encoder: statically linked `libmp3lame` from LAME 4.0 (LGPL v2 or later)
- WebM video encoder: statically linked `libvpx-vp9` from libvpx 1.16.0 (BSD-3-Clause)
- Runtime delivery: only `ffmpeg` and `ffprobe` are packaged; no Homebrew libraries are copied into the App.

## Rebuild

On an Apple Silicon Mac with Xcode Command Line Tools:

```bash
./ThirdParty/FFmpeg/build_arm64_lgpl.sh
```

The script downloads the exact LAME, libvpx, and FFmpeg release sources, builds static
arm64 LAME and libvpx libraries, verifies that FFmpeg is not GPL or nonfree, and places only
`ffmpeg` and `ffprobe` in `Resources/FFmpeg`. When `pkg-config` is unavailable,
the included fallback is used only to disable LAME's optional decoder integrations.

## FFmpeg configure options

```text
--arch=arm64
--disable-gpl
--disable-nonfree
--enable-static
--disable-shared
--disable-debug
--disable-doc
--disable-programs
--enable-ffmpeg
--enable-ffprobe
--enable-libmp3lame
--enable-libvpx
```
