# Video Toolbox for macOS

[中文说明](README.md)

Video Toolbox is a native, local-first video utility for Apple Silicon Macs. It supports frame extraction, editing-oriented exports, format conversion, watermarking, subtitle burn-in, audio handling, and lightweight batch video workflows. Processing stays on the local Mac; the app does not require an account, cloud upload, Homebrew, or a separately installed FFmpeg.

## Requirements

- Apple Silicon Mac (arm64)
- macOS 13.0 or later

The bundled application includes arm64 builds of FFmpeg and ffprobe. It does not run on Intel Macs.

## Download and run

1. Download the latest `VideoToolbox-<version>-macos-arm64.zip` from the GitHub Releases page.
2. Double-click the ZIP file to extract `视频工具箱.app`.
3. Drag the app to `/Applications` if desired, then open it.

The release build is ad-hoc signed for local use and is **not notarized with Apple**. macOS may show a security warning the first time it is opened. If that happens, control-click the app, choose **Open**, then confirm **Open** in the dialog. Only do this for a ZIP downloaded from this repository's official Release page.

## Build from source

```bash
git clone https://github.com/Monkey0803/video-toolbox-macos.git
cd video-toolbox-macos
./build_app.sh
open "build/视频工具箱.app"
```

Run the end-to-end smoke test with:

```bash
./run_smoke_test.sh
```

## Features

1. **Frame extraction**
   - Extract PNG, JPEG, HEIC, or TIFF frames at a selected interval.
   - Export at original size, 2×, 4×, or a custom long edge.
   - PNG and TIFF are lossless; JPEG and HEIC use high-quality compression.

2. **Trim and export**
   - Trim a video by time range.
   - Use the visual timeline to set start and end points precisely.
   - Export MP4 or MOV using a selected quality preset.

3. **Split and merge**
   - Split each queued video into fixed-duration clips.
   - Merge two or more queued videos in drag-and-drop queue order.
   - Choose no transition, fade, or dissolve; set its duration and preview the resulting total duration.
   - Mixed resolutions, frame rates, and audio layouts are normalized automatically. Silent clips receive silence for a synchronized output.

4. **Video transform**
   - Crop to 16:9, 9:16, 1:1, 4:3, or a custom aspect ratio.
   - Rotate, flip horizontally, and export at original size, 4K, 1080P, 720P, or a custom long edge.

5. **Canvas adaptation and background fill**
   - Place video in 16:9, 9:16, 1:1, or 4:5 canvases.
   - Choose black, white, custom-color, blurred, or mirrored backgrounds.
   - Adjust foreground scale and vertical position while retaining the original audio track.

6. **Compression and size estimation**
   - Web HD, social sharing, messaging, and email presets.
   - Estimated output size based on target bitrate before export.

7. **Format conversion**
   - Convert to MP4, MOV, M4V, MKV, AVI, FLV, MPEG-TS, or WebM (VP9 + Opus).
   - MP4, MOV, and M4V use macOS export services when possible; other containers use bundled FFmpeg.
   - WebM is intended for modern web browsers. Compatibility with Apple system apps such as QuickTime is limited.

8. **Metadata-safe export**
   - Optionally remove embedded creation time, location, device, chapter, and other container metadata when exporting a trimmed video.
   - Metadata-safe export is re-encoded as MP4 with the bundled FFmpeg so source metadata is not copied through.

9. **Metadata inspection and delivery preview**
   - View duration, dimensions, file type/size, video bitrate, creation time, device, location, title, and audio-track availability for the selected video.
   - Before export, review the container, video/audio codecs, target bitrate, estimated file size, and compatibility guidance. Missing values are reported instead of guessed.

10. **Platform export presets**
   - Export with Douyin, Xiaohongshu, Bilibili, YouTube, Instagram Reels, or WeChat Channels presets.
   - Presets produce MP4 (H.264 + AAC), scale proportionally, and pad to their target canvas. Platform requirements can change, so confirm the platform's latest requirements before publishing.

11. **Transparency guidance**
   - This version does not preserve an alpha channel in MP4, MOV, WebM, or other app exports.
   - Keep the original transparent asset, or use a professional ProRes 4444 MOV workflow when alpha-video delivery is required.

9. **SRT subtitle burn-in**
   - Burn standard `.srt` subtitles into the picture.
   - Control font size, position, and opacity.

10. **Cover editor and contact sheets**
   - Create 16:9, 9:16, 1:1, or 4:5 cover images from a selected video time.
   - Use a solid-color or blurred background, then add a title, subtitle, logo, and image watermark.
   - Generate 1–6 row by 1–6 column contact sheets; export PNG, JPEG, HEIC, or TIFF.

11. **Text and image watermarks**
    - Add a text watermark or an image watermark with alpha transparency.
    - Control font size, opacity, image width, and any of nine placement positions.

12. **GIF export**
    - Export a chosen time range as a looping GIF.
    - Configure GIF long edge and frame rate; each GIF is capped at 600 frames.

13. **Audio extraction**
    - Extract M4A (AAC), MP3 (192 kbps), WAV, AIFF, or CAF.
    - MP3 uses the bundled encoder; no Homebrew, LAME, or system FFmpeg installation is required.

14. **Speed and audio controls**
    - Export at 0.25×, 0.5×, 0.75×, 1×, 1.25×, 1.5×, or 2× speed.
    - Reverse video and its original audio together.
    - Freeze a frame at a point on the processed timeline; silence is inserted in the original track to keep audio and video in sync.
   - Remove the original audio, or replace it with a local audio file.
   - Mix BGM and multiple independent audio overlays. Each overlay can have its own start time, trim range, volume, loop, fade-in, and fade-out.

15. **Intro and outro**
    - Add an optional intro and/or outro clip to every queued video.
    - Different resolutions are scaled proportionally and padded to the main video's dimensions.
   - Silent intro/outro clips receive a silent audio track so the final output remains synchronized.
   - Apply the same no-transition, fade, or dissolve choices at each intro/main/outro join.

16. **Privacy masking**
    - Draw, move, and resize multiple regions directly on the preview, or enter normalized X/Y/width/height coordinates.
    - Each region can use pixelation, blur, or a solid-color block.
    - A mask can cover the whole video or a start/end time interval. The same relative-coordinate rules are applied to every video in the queue and are saved in processing templates.

## Batch workflow and templates

- Add multiple videos and process them in queue order.
- Drag items to reorder the queue; merge uses this exact order.
- A failed item does not stop the rest of the queue. Cancelling stops the remaining queue after the current file finishes.
- Click **Show Results in Finder** to reveal successful outputs.
- Each completed batch also reports successful/failed counts and total output size, with controls to reveal result files or open the output folder.
- Configure a prefix, suffix, original filename, date, stable sequence number, starting number, and zero padding in **Settings > Output > Batch naming**. The rule applies to every batch tool and preserves tool-specific suffixes such as `_converted`.
- Built-in templates include Social 1080P, Fast Messaging, High-resolution PNG Frames, Portrait Blur Background, and Slow Motion Fade.
- Save custom templates for the current tool and its parameters. Template paths for subtitles, image watermarks, BGM, intro, and outro are cleared safely if their source file no longer exists.
- The latest 100 task records persist locally. Each record stores the tool, source/output files, core settings, time, and success/failure/cancelled status. Missing files are shown clearly, and **Re-export** restores the saved settings while temporarily using automatic numbering to preserve previous output files.

## Settings

The Settings button in the upper-right corner opens a separate settings window. Settings persist on the current Mac.

- **General**: last-used folder, ask-every-time, or fixed output folder; Finder reveal and system-notification preferences.
- **Output**: default frame format, resolution mode, conversion format, export quality, naming-collision behavior, and batch naming rules.
- **Processing**: prevent the Mac from sleeping while work is running.
- **Advanced and About**: app version, bundled FFmpeg/LAME information, local-processing details, and license files.

## License and third-party components

The Swift source code is released under the [MIT License](LICENSE).

Bundled FFmpeg and LAME components remain under their respective LGPL licenses; bundled libvpx is BSD-3-Clause. The FFmpeg build is arm64-only and excludes GPL and nonfree components. See [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and the files in [ThirdParty/FFmpeg](ThirdParty/FFmpeg) for full notices, licenses, build details, and the reproducible build script.

## Verification

`./run_smoke_test.sh` creates isolated test media in `build/smoke-test` and verifies settings/template/history persistence, metadata inspection, metadata-safe export, Douyin 1080 × 1920 / 30 fps and Bilibili 1920 × 1080 / 60 fps H.264 platform presets, stable batch naming/collision behavior, recursive output-size statistics, trim/split/merge, transition mixed frames and duration, intro/outro stitching with silent clips and transitions, transform, canvas backgrounds, compression estimation, subtitle burn-in, edited-cover text/logo rendering, cover/contact sheet generation, MP4 and bundled-container conversion (including WebM), text/image watermark output, multi-region and timed privacy masking at different input resolutions, M4A/MP3/WAV/AIFF/CAF extraction, speed/reverse/freeze, original-audio removal, replacement audio, delayed multi-track mixing, GIF export, and multi-format frame extraction.
