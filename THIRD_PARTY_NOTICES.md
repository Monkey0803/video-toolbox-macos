# 第三方组件声明

## FFmpeg 9.0.1

应用内置的 `ffmpeg` 和 `ffprobe` 为 Apple Silicon (`arm64`) 构建，使用
LGPL v2.1 或更高版本许可。构建脚本、确切版本和配置参数记录于
`ThirdParty/FFmpeg/FFMPEG_BUILD_INFO.md`。

该构建不启用 GPL 或 nonfree 组件。对应源码可从 FFmpeg 官方 9.0.1 发布包获取；
构建脚本会下载并使用该精确版本。

## LAME 4.0

FFmpeg 的 MP3 编码使用 LAME 4.0 的静态 `libmp3lame`。LAME 以 LGPL v2 或
更高版本许可。其源码、构建脚本和完整许可证文本会随本项目和 App 一起提供；
最终 App 不包含 Homebrew 的动态库。

本项目自身的 Swift 源码采用 MIT License；第三方组件仍遵循各自的许可证，
不会被重新许可为 MIT。

## libvpx 1.16.0

WebM（VP9）编码使用 libvpx 1.16.0 的静态 `libvpx`。libvpx 采用 BSD 3-Clause
许可证；完整许可证文本随项目和最终 App 一起提供。该静态库仅用于 App 内置的
Apple Silicon FFmpeg，不引入 Homebrew 或其他外部动态库依赖。
