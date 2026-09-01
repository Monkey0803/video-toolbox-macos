import AVFoundation
import AudioToolbox
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum SmokeTestError: LocalizedError {
    case cannotCreateWriterInput
    case cannotCreatePixelBuffer
    case writerNotReady
    case videoCreationFailed
    case unexpectedFrameCount(Int)
    case unexpectedOutputDirectory(String)
    case unexpectedCollisionDirectory(String)
    case unexpectedMetadata
    case missingExportedVideo
    case missingMetadataSanitizedVideo
    case metadataSanitizationFailed
    case missingConvertedVideo
    case unexpectedConvertedVideoExtension(String)
    case webMCodecValidationFailed
    case missingTextWatermarkedVideo
    case textWatermarkNotVisible
    case missingImageWatermarkedVideo
    case unexpectedWatermarkedMetadata
    case watermarkImageNotVisible
    case cannotCreateWatermarkImage
    case cannotReadWatermarkedFrame
    case unexpectedExportedDuration(Double)
    case speechSynthesisFailed
    case audioCompositionFailed
    case missingExportedAudio(String)
    case unexpectedExportedAudioExtension(String)
    case missingExportedGIF
    case invalidGIF
    case unexpectedGIFFrameCount(Int)
    case unexpectedGIFImageSize(width: Int, height: Int)
    case invalidPNG
    case unexpectedImageSize(width: Int, height: Int)
    case existingOutputWasNotSkipped
    case settingsDidNotPersist
    case missingSplitVideos
    case unexpectedSplitVideoCount(Int)
    case missingMergedVideo
    case unexpectedMergedDuration(Double)
    case missingAdjustedVideo
    case unexpectedAdjustedSize(width: Int, height: Int)
    case missingCanvasVideo
    case unexpectedCanvasSize(width: Int, height: Int)
    case canvasBackgroundNotVisible
    case missingCompressedVideo
    case invalidCompressedSizeEstimate
    case missingSubtitledVideo
    case subtitleNotVisible
    case missingCoverImage
    case missingContactSheet
    case unexpectedContactSheetSize(width: Int, height: Int)
    case missingTimeAudioVideo
    case unexpectedTimeAudioDuration(Double)
    case expectedTimeAudioAudioTrack
    case reverseDidNotChangeFrame
    case freezeFrameNotHeld
    case missingIntroOutroVideo
    case unexpectedIntroOutroDuration(Double)
    case expectedIntroOutroAudioTrack
    case missingPrivacyMaskedVideo
    case privacyMaskNotVisible
    case privacyMaskTimingDidNotApply
    case privacyMaskDidNotPreserveAudio
    case coverEditorDidNotRender
    case audioEnhancementValidationFailed
    case transitionValidationFailed
    case platformPresetValidationFailed
    case outputNamingValidationFailed
    case outputStatisticsValidationFailed

    var errorDescription: String? {
        switch self {
        case .cannotCreateWriterInput:
            return "无法创建视频写入器输入。"
        case .cannotCreatePixelBuffer:
            return "无法创建测试视频像素缓冲区。"
        case .writerNotReady:
            return "测试视频写入器未准备好。"
        case .videoCreationFailed:
            return "无法生成测试视频。"
        case .unexpectedFrameCount(let count):
            return "预期导出 3 张图片，实际为 \(count) 张。"
        case .unexpectedOutputDirectory(let name):
            return "导出目录为 \(name)，预期与视频同名的 fixture。"
        case .unexpectedCollisionDirectory(let name):
            return "同名目录冲突后导出目录为 \(name)，预期为 fixture 2。"
        case .unexpectedMetadata:
            return "测试视频的信息读取结果不符合预期。"
        case .missingExportedVideo:
            return "没有生成视频导出文件。"
        case .missingMetadataSanitizedVideo:
            return "没有生成清理元数据后的视频文件。"
        case .metadataSanitizationFailed:
            return "清理元数据后仍检测到测试写入的标题或备注。"
        case .missingConvertedVideo:
            return "没有生成格式转换后的视频文件。"
        case .unexpectedConvertedVideoExtension(let pathExtension):
            return "格式转换后的视频扩展名为 \(pathExtension)，预期为 mp4。"
        case .webMCodecValidationFailed:
            return "WebM 导出未检测到 VP9 视频和 Opus 音频编码。"
        case .missingTextWatermarkedVideo:
            return "没有生成文字水印视频。"
        case .textWatermarkNotVisible:
            return "文字水印没有出现在导出视频画面中。"
        case .missingImageWatermarkedVideo:
            return "没有生成图片水印视频。"
        case .unexpectedWatermarkedMetadata:
            return "水印视频的时长或分辨率不符合预期。"
        case .watermarkImageNotVisible:
            return "图片水印没有出现在导出视频中心位置。"
        case .cannotCreateWatermarkImage:
            return "无法生成测试水印图片。"
        case .cannotReadWatermarkedFrame:
            return "无法读取水印视频画面。"
        case .unexpectedExportedDuration(let duration):
            return "裁剪视频时长为 \(duration)，预期约为 2 秒。"
        case .speechSynthesisFailed:
            return "无法生成测试音频。"
        case .audioCompositionFailed:
            return "无法生成带音频的测试视频。"
        case .missingExportedAudio(let format):
            return "没有生成可读取的 \(format) 音频文件。"
        case .unexpectedExportedAudioExtension(let pathExtension):
            return "导出音频的扩展名为 \(pathExtension)，与所选格式不一致。"
        case .missingExportedGIF:
            return "没有生成 GIF 文件。"
        case .invalidGIF:
            return "无法读取导出的 GIF。"
        case .unexpectedGIFFrameCount(let count):
            return "GIF 帧数为 \(count)，预期 5 帧。"
        case .unexpectedGIFImageSize(let width, let height):
            return "GIF 尺寸为 \(width) × \(height)，预期 320 × 180。"
        case .invalidPNG:
            return "无法读取导出的 PNG。"
        case .unexpectedImageSize(let width, let height):
            return "PNG 尺寸为 \(width) × \(height)，预期 640 × 360。"
        case .existingOutputWasNotSkipped:
            return "已存在的输出目录没有按“跳过同名文件”策略跳过。"
        case .settingsDidNotPersist:
            return "设置项没有正确保存并恢复。"
        case .missingSplitVideos:
            return "没有生成分割后的视频。"
        case .unexpectedSplitVideoCount(let count):
            return "分割视频数量为 \(count)，预期为 3。"
        case .missingMergedVideo:
            return "没有生成合并后的视频。"
        case .unexpectedMergedDuration(let duration):
            return "合并视频时长为 \(duration)，预期约为 6 秒。"
        case .missingAdjustedVideo:
            return "没有生成画面调整后的视频。"
        case .unexpectedAdjustedSize(let width, let height):
            return "画面调整后的视频分辨率为 \(width) × \(height)，预期为 320 × 320。"
        case .missingCanvasVideo:
            return "没有生成画布适配后的视频。"
        case .unexpectedCanvasSize(let width, let height):
            return "画布适配后尺寸为 \(width) × \(height)，与所选画布比例不符。"
        case .canvasBackgroundNotVisible:
            return "自定义画布背景没有出现在导出视频中。"
        case .missingCompressedVideo:
            return "没有生成压缩后的视频。"
        case .invalidCompressedSizeEstimate:
            return "压缩后体积预估值不正确。"
        case .missingSubtitledVideo:
            return "没有生成字幕烧录后的视频。"
        case .subtitleNotVisible:
            return "字幕没有出现在导出视频画面中。"
        case .missingCoverImage:
            return "没有生成视频封面图片。"
        case .missingContactSheet:
            return "没有生成九宫格缩略图。"
        case .unexpectedContactSheetSize(let width, let height):
            return "九宫格缩略图尺寸为 \(width) × \(height)，预期为 960 × 540。"
        case .missingTimeAudioVideo:
            return "没有生成变速与音频处理后的视频。"
        case .unexpectedTimeAudioDuration(let duration):
            return "变速与音频处理后的视频时长为 \(duration)，不符合预期。"
        case .expectedTimeAudioAudioTrack:
            return "变速与音频处理后的视频缺少预期的音频轨道。"
        case .reverseDidNotChangeFrame:
            return "倒放视频的首帧没有匹配源视频的末段画面。"
        case .freezeFrameNotHeld:
            return "定格时间段内的两个画面不一致。"
        case .missingIntroOutroVideo:
            return "没有生成带片头片尾的视频。"
        case .unexpectedIntroOutroDuration(let duration):
            return "片头片尾视频时长为 \(duration)，预期约为 9 秒。"
        case .expectedIntroOutroAudioTrack:
            return "带片头片尾的视频缺少音频轨道。"
        case .missingPrivacyMaskedVideo:
            return "没有生成隐私遮挡视频。"
        case .privacyMaskNotVisible:
            return "马赛克、模糊或纯色遮挡没有改变目标画面区域。"
        case .privacyMaskTimingDidNotApply:
            return "遮挡区域没有仅在设置的时间段内生效。"
        case .privacyMaskDidNotPreserveAudio:
            return "隐私遮挡导出没有保留原始音频轨道。"
        case .coverEditorDidNotRender:
            return "封面编辑器没有按预期渲染标题或图片叠加层。"
        case .audioEnhancementValidationFailed:
            return "移除原声、替换音频或多轨混音的导出结果不符合预期。"
        case .transitionValidationFailed:
            return "视频转场的时长、画面混合或音频输出不符合预期。"
        case .platformPresetValidationFailed:
            return "平台导出预设的容器、编码、尺寸、帧率或码率不符合预期。"
        case .outputNamingValidationFailed:
            return "批量命名规则、稳定序号或同名文件处理不符合预期。"
        case .outputStatisticsValidationFailed:
            return "导出文件和目录的递归大小统计不符合预期。"
        }
    }
}

@main
struct FrameExtractorSmokeTest {
    static func main() async {
        do {
            let rootURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("build/smoke-test", isDirectory: true)
            let fileManager = FileManager.default
            if fileManager.fileExists(atPath: rootURL.path) {
                try fileManager.removeItem(at: rootURL)
            }
            try fileManager.createDirectory(at: rootURL, withIntermediateDirectories: true)

            let settingsSuiteName = "video-toolbox-smoke-test-\(UUID().uuidString)"
            guard let settingsDefaults = UserDefaults(suiteName: settingsSuiteName) else {
                throw SmokeTestError.settingsDidNotPersist
            }
            settingsDefaults.removePersistentDomain(forName: settingsSuiteName)
            let settingsDidPersist = await MainActor.run { () -> Bool in
                let settings = AppSettings(defaults: settingsDefaults)
                settings.saveLocationBehavior = .fixedFolder
                settings.fixedDestinationPath = rootURL.path
                settings.revealResultsWhenFinished = true
                settings.completionNotificationsEnabled = true
                settings.defaultFrameImageFormat = .jpeg
                settings.defaultResolutionOption = .fourTimes
                settings.defaultCustomLongEdge = 4321
                settings.defaultConversionFormat = .mkv
                settings.defaultVideoExportPreset = .p720
                settings.outputCollisionStrategy = .skipExisting
                settings.outputNamePrefix = "campaign"
                settings.outputNameSuffix = "final"
                settings.outputNameIncludesOriginal = false
                settings.outputNameIncludesDate = true
                settings.outputNameIncludesSequence = true
                settings.outputNameSequenceStart = 7
                settings.outputNameSequenceDigits = 4
                settings.preventSleepDuringProcessing = false
                settings.saveProcessingTemplate(
                    name: "测试模板",
                    values: ["selectedTool": "抽帧", "interval": "0.5"]
                )
                settings.appendProcessingHistory(
                    toolName: "抽帧",
                    inputURLs: [rootURL.appendingPathComponent("input.mov")],
                    outputURLs: [rootURL.appendingPathComponent("output.png")],
                    failureMessages: [],
                    values: ["selectedTool": "抽帧", "interval": "0.5"]
                )

                let restored = AppSettings(defaults: settingsDefaults)
                let settingsValuesDidPersist = restored.saveLocationBehavior == .fixedFolder &&
                    restored.fixedDestinationURL == rootURL &&
                    restored.revealResultsWhenFinished &&
                    restored.completionNotificationsEnabled &&
                    restored.defaultFrameImageFormat == .jpeg &&
                    restored.defaultResolutionOption == .fourTimes &&
                    restored.defaultCustomLongEdge == 4321 &&
                    restored.defaultConversionFormat == .mkv &&
                    restored.defaultVideoExportPreset == .p720 &&
                    restored.outputCollisionStrategy == .skipExisting &&
                    restored.outputNamePrefix == "campaign" &&
                    restored.outputNameSuffix == "final" &&
                    !restored.outputNameIncludesOriginal &&
                    restored.outputNameIncludesDate &&
                    restored.outputNameIncludesSequence &&
                    restored.outputNameSequenceStart == 7 &&
                    restored.outputNameSequenceDigits == 4 &&
                    !restored.preventSleepDuringProcessing &&
                    restored.processingTemplates.count == 1 &&
                    restored.processingTemplates.first?.name == "测试模板" &&
                    restored.processingTemplates.first?.values == ["selectedTool": "抽帧", "interval": "0.5"] &&
                    restored.processingHistory.count == 1 &&
                    restored.processingHistory.first?.status == .succeeded &&
                    restored.processingHistory.first?.inputPaths == [rootURL.appendingPathComponent("input.mov").path] &&
                    restored.processingHistory.first?.outputPaths == [rootURL.appendingPathComponent("output.png").path]
                restored.deleteProcessingTemplate(id: restored.processingTemplates[0].id)
                restored.deleteProcessingHistory(id: restored.processingHistory[0].id)
                let settingsAfterDeletion = AppSettings(defaults: settingsDefaults)
                let deletionDidPersist = settingsAfterDeletion.processingTemplates.isEmpty && settingsAfterDeletion.processingHistory.isEmpty
                return settingsValuesDidPersist && deletionDidPersist
            }
            settingsDefaults.removePersistentDomain(forName: settingsSuiteName)
            guard settingsDidPersist else {
                throw SmokeTestError.settingsDidNotPersist
            }

            let videoURL = rootURL.appendingPathComponent("fixture.mov")
            try await createFixtureVideo(at: videoURL)
            let sourceMetadata = try await VideoInspector.metadata(for: videoURL)
            guard sourceMetadata.pixelSize == CGSize(width: 640, height: 360),
                  sourceMetadata.duration > 2.5,
                  sourceMetadata.hasAudio == false else {
                throw SmokeTestError.unexpectedMetadata
            }
            let bundledFFmpegURL = URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("Resources/FFmpeg/ffmpeg")
            let bundledFFprobeURL = bundledFFmpegURL
                .deletingLastPathComponent()
                .appendingPathComponent("ffprobe")
            let platformExpectations: [(PlatformExportPreset, Int, Int, Int, Int)] = [
                (.douyin, 1080, 1920, 30, 8_000_000),
                (.xiaohongshu, 1080, 1440, 30, 8_000_000),
                (.bilibili, 1920, 1080, 60, 12_000_000),
                (.youtube, 1920, 1080, 30, 12_000_000),
                (.instagram, 1080, 1920, 30, 8_000_000),
                (.wechat, 1280, 720, 30, 4_000_000)
            ]
            guard platformExpectations.allSatisfy({ preset, width, height, framesPerSecond, bitrate in
                preset.outputSize == CGSize(width: width, height: height) &&
                    preset.framesPerSecond == framesPerSecond &&
                    preset.videoBitrate == bitrate &&
                    preset.audioBitrate == 192_000 &&
                    preset.detail.contains("H.264")
            }) else {
                throw SmokeTestError.platformPresetValidationFailed
            }

            let trimmedVideo = try await VideoExporter.exportVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                timeRange: VideoTimeRange(start: 0, end: 2)
            )
            guard fileManager.fileExists(atPath: trimmedVideo.outputURL.path) else {
                throw SmokeTestError.missingExportedVideo
            }
            let trimmedMetadata = try await VideoInspector.metadata(for: trimmedVideo.outputURL)
            guard trimmedMetadata.duration > 1.5, trimmedMetadata.duration < 2.1 else {
                throw SmokeTestError.unexpectedExportedDuration(trimmedMetadata.duration)
            }

            let metadataSourceURL = rootURL.appendingPathComponent("metadata-source.mp4")
            try createMetadataFixture(
                sourceURL: videoURL,
                outputURL: metadataSourceURL,
                ffmpegURL: bundledFFmpegURL
            )
            guard try metadataTagText(in: metadataSourceURL, ffprobeURL: bundledFFprobeURL).contains("Private title") else {
                throw SmokeTestError.metadataSanitizationFailed
            }
            let metadataSanitizedVideo = try await VideoExporter.exportVideo(
                videoURL: metadataSourceURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                timeRange: VideoTimeRange(start: 0, end: 2),
                removesMetadata: true,
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: metadataSanitizedVideo.outputURL.path) else {
                throw SmokeTestError.missingMetadataSanitizedVideo
            }
            let sanitizedTagText = try metadataTagText(in: metadataSanitizedVideo.outputURL, ffprobeURL: bundledFFprobeURL)
            guard !sanitizedTagText.contains("Private title"),
                  !sanitizedTagText.contains("Private comment") else {
                throw SmokeTestError.metadataSanitizationFailed
            }

            let douyinVideo = try await VideoExporter.exportVideo(
                videoURL: metadataSourceURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                timeRange: VideoTimeRange(start: 0, end: 2),
                platformPreset: .douyin,
                removesMetadata: true,
                ffmpegURL: bundledFFmpegURL
            )
            let douyinMetadata = try await VideoInspector.metadata(for: douyinVideo.outputURL)
            let douyinDetails = try streamDetailsText(in: douyinVideo.outputURL, ffprobeURL: bundledFFprobeURL)
            let douyinTags = try metadataTagText(in: douyinVideo.outputURL, ffprobeURL: bundledFFprobeURL)
            guard douyinVideo.outputURL.pathExtension.lowercased() == "mp4",
                  douyinMetadata.pixelSize == CGSize(width: 1080, height: 1920),
                  douyinDetails.contains("codec_name=h264"),
                  douyinDetails.contains("r_frame_rate=30/1"),
                  !douyinTags.contains("Private") else {
                throw SmokeTestError.platformPresetValidationFailed
            }

            let bilibiliVideo = try await VideoExporter.exportVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                timeRange: VideoTimeRange(start: 0, end: 2),
                platformPreset: .bilibili,
                ffmpegURL: bundledFFmpegURL
            )
            let bilibiliMetadata = try await VideoInspector.metadata(for: bilibiliVideo.outputURL)
            let bilibiliDetails = try streamDetailsText(in: bilibiliVideo.outputURL, ffprobeURL: bundledFFprobeURL)
            guard bilibiliMetadata.pixelSize == CGSize(width: 1920, height: 1080),
                  bilibiliDetails.contains("codec_name=h264"),
                  bilibiliDetails.contains("r_frame_rate=60/1") else {
                throw SmokeTestError.platformPresetValidationFailed
            }

            let convertedVideo = try await VideoExporter.convertVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                outputFormat: .mp4
            )
            guard fileManager.fileExists(atPath: convertedVideo.outputURL.path) else {
                throw SmokeTestError.missingConvertedVideo
            }
            guard convertedVideo.outputURL.pathExtension.lowercased() == "mp4" else {
                throw SmokeTestError.unexpectedConvertedVideoExtension(convertedVideo.outputURL.pathExtension)
            }
            for format in VideoOutputFormat.allCases where format.usesBundledFFmpeg {
                let externalFormatVideo = try await VideoExporter.convertVideo(
                    videoURL: videoURL,
                    destinationURL: rootURL,
                    preset: .smallerFile,
                    outputFormat: format,
                    ffmpegURL: bundledFFmpegURL
                )
                guard fileManager.fileExists(atPath: externalFormatVideo.outputURL.path),
                      let attributes = try? fileManager.attributesOfItem(atPath: externalFormatVideo.outputURL.path),
                      (attributes[.size] as? NSNumber)?.intValue ?? 0 > 0,
                      externalFormatVideo.outputURL.pathExtension.lowercased() == format.pathExtension else {
                    throw SmokeTestError.missingConvertedVideo
                }
            }

            let textWatermarkedVideo = try await VideoExporter.exportWatermarkedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                preset: .highQuality,
                configuration: WatermarkConfiguration(
                    content: .text("TEXT", fontSize: 72),
                    opacity: 1,
                    position: .center
                )
            )
            guard fileManager.fileExists(atPath: textWatermarkedVideo.outputURL.path) else {
                throw SmokeTestError.missingTextWatermarkedVideo
            }
            let textWatermarkedFrame = try await videoFrame(from: textWatermarkedVideo.outputURL)
            guard containsBrightTextPixel(in: textWatermarkedFrame) else {
                throw SmokeTestError.textWatermarkNotVisible
            }

            let watermarkImageURL = rootURL.appendingPathComponent("watermark.png")
            try createWatermarkImage(at: watermarkImageURL)
            let editedCover = try await VideoExporter.exportEditedCoverImage(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CoverEditConfiguration(
                    time: 1,
                    longEdge: 640,
                    imageFormat: .png,
                    aspect: .square,
                    backgroundStyle: .blur,
                    backgroundColorHex: "000000",
                    title: "COVER",
                    subtitle: "SUBTITLE",
                    logoURL: watermarkImageURL,
                    imageWatermarkURL: watermarkImageURL
                )
            )
            guard let coverSource = CGImageSourceCreateWithURL(editedCover.outputURL as CFURL, nil),
                  let coverImage = CGImageSourceCreateImageAtIndex(coverSource, 0, nil),
                  coverImage.width == 640,
                  coverImage.height == 640,
                  containsBrightTextPixel(in: coverImage),
                  let coverLogoPixel = pixelColor(in: coverImage, x: 580, y: 60),
                  coverLogoPixel.red > 180,
                  coverLogoPixel.red > coverLogoPixel.blue + 80 else {
                throw SmokeTestError.coverEditorDidNotRender
            }
            let imageWatermarkedVideo = try await VideoExporter.exportWatermarkedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                preset: .highQuality,
                configuration: WatermarkConfiguration(
                    content: .image(url: watermarkImageURL, widthFraction: 0.25),
                    opacity: 1,
                    position: .center
                )
            )
            guard fileManager.fileExists(atPath: imageWatermarkedVideo.outputURL.path) else {
                throw SmokeTestError.missingImageWatermarkedVideo
            }
            let watermarkedMetadata = try await VideoInspector.metadata(for: imageWatermarkedVideo.outputURL)
            guard watermarkedMetadata.pixelSize == sourceMetadata.pixelSize,
                  watermarkedMetadata.duration > 2.5 else {
                throw SmokeTestError.unexpectedWatermarkedMetadata
            }
            let imageWatermarkedFrame = try await videoFrame(from: imageWatermarkedVideo.outputURL)
            guard let centerPixel = pixelColor(in: imageWatermarkedFrame, x: 320, y: 180) else {
                throw SmokeTestError.cannotReadWatermarkedFrame
            }
            guard centerPixel.red > 180, centerPixel.red > centerPixel.blue + 80 else {
                throw SmokeTestError.watermarkImageNotVisible
            }

            let exportedGIF = try await VideoExporter.exportGIF(
                videoURL: videoURL,
                destinationURL: rootURL,
                timeRange: VideoTimeRange(start: 0, end: 1),
                longEdge: 320,
                framesPerSecond: 5
            ) { _, _ in }
            guard fileManager.fileExists(atPath: exportedGIF.outputURL.path) else {
                throw SmokeTestError.missingExportedGIF
            }
            guard let gifSource = CGImageSourceCreateWithURL(exportedGIF.outputURL as CFURL, nil),
                  CGImageSourceGetType(gifSource) == UTType.gif.identifier as CFString,
                  CGImageSourceGetCount(gifSource) == 5,
                  let gifImage = CGImageSourceCreateImageAtIndex(gifSource, 0, nil) else {
                throw SmokeTestError.invalidGIF
            }
            guard gifImage.width == 320, gifImage.height == 180 else {
                throw SmokeTestError.unexpectedGIFImageSize(width: gifImage.width, height: gifImage.height)
            }

            let speechURL = rootURL.appendingPathComponent("speech.aiff")
            try createSpeechAudio(at: speechURL)
            let videoWithAudioURL = rootURL.appendingPathComponent("fixture_with_audio.mov")
            try await merge(video: videoURL, audio: speechURL, into: videoWithAudioURL)
            let audioVideoMetadata = try await VideoInspector.metadata(for: videoWithAudioURL)
            guard audioVideoMetadata.hasAudio else {
                throw SmokeTestError.audioCompositionFailed
            }
            let webMVideo = try await VideoExporter.convertVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                preset: .smallerFile,
                outputFormat: .webm,
                ffmpegURL: bundledFFmpegURL
            )
            let webMCodecs = try streamCodecText(in: webMVideo.outputURL, ffprobeURL: bundledFFprobeURL)
            guard webMVideo.outputURL.pathExtension.lowercased() == "webm",
                  webMCodecs.contains("vp9,video"),
                  webMCodecs.contains("opus,audio") else {
                throw SmokeTestError.webMCodecValidationFailed
            }

            let timedPrivacyResult = try await VideoExporter.exportPrivacyMaskedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: PrivacyMaskConfiguration(
                    regions: [
                        PrivacyMaskRegion(
                            x: 0.4,
                            y: 0.4,
                            width: 0.2,
                            height: 0.2,
                            style: .solid,
                            solidColorHex: "E010D0",
                            appliesToEntireVideo: false,
                            startTime: 1,
                            endTime: 2
                        ),
                        PrivacyMaskRegion(
                            x: 0.05,
                            y: 0.05,
                            width: 0.15,
                            height: 0.15,
                            style: .solid,
                            solidColorHex: "FFFFFF",
                            appliesToEntireVideo: true,
                            startTime: 0,
                            endTime: 3
                        )
                    ],
                    preset: .highQuality
                ),
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: timedPrivacyResult.outputURL.path) else {
                throw SmokeTestError.missingPrivacyMaskedVideo
            }
            let timedPrivacyMetadata = try await VideoInspector.metadata(for: timedPrivacyResult.outputURL)
            guard timedPrivacyMetadata.hasAudio else {
                throw SmokeTestError.privacyMaskDidNotPreserveAudio
            }
            let beforePrivacyFrame = try await videoFrame(from: timedPrivacyResult.outputURL, at: 0.5)
            let duringPrivacyFrame = try await videoFrame(from: timedPrivacyResult.outputURL, at: 1.5)
            let afterPrivacyFrame = try await videoFrame(from: timedPrivacyResult.outputURL, at: 2.5)
            guard let beforePrivacyPixel = pixelColor(in: beforePrivacyFrame, x: 320, y: 180),
                  let duringPrivacyPixel = pixelColor(in: duringPrivacyFrame, x: 320, y: 180),
                  let afterPrivacyPixel = pixelColor(in: afterPrivacyFrame, x: 320, y: 180),
                  let multiRegionPixel = pixelColor(in: duringPrivacyFrame, x: 48, y: 36) else {
                throw SmokeTestError.privacyMaskNotVisible
            }
            guard duringPrivacyPixel.red > 160,
                  duringPrivacyPixel.blue > 150,
                  duringPrivacyPixel.green < 100,
                  multiRegionPixel.red > 210,
                  multiRegionPixel.green > 210,
                  multiRegionPixel.blue > 210 else {
                throw SmokeTestError.privacyMaskNotVisible
            }
            guard colorDifference(beforePrivacyPixel, duringPrivacyPixel) > 140,
                  colorDifference(afterPrivacyPixel, duringPrivacyPixel) > 140 else {
                throw SmokeTestError.privacyMaskTimingDidNotApply
            }

            let patternVideoURL = rootURL.appendingPathComponent("privacy_pattern.mov")
            try await createPatternFixtureVideo(at: patternVideoURL)
            let patternSourceFrame = try await videoFrame(from: patternVideoURL, at: 1)
            for style in [PrivacyMaskStyle.pixelate, .blur] {
                let privacyResult = try await VideoExporter.exportPrivacyMaskedVideo(
                    videoURL: patternVideoURL,
                    destinationURL: rootURL,
                    configuration: PrivacyMaskConfiguration(
                        regions: [
                            PrivacyMaskRegion(
                                x: 0.25,
                                y: 0.25,
                                width: 0.5,
                                height: 0.5,
                                style: style,
                                solidColorHex: "000000",
                                appliesToEntireVideo: true,
                                startTime: 0,
                                endTime: 3
                            )
                        ],
                        preset: .highQuality
                    ),
                    ffmpegURL: bundledFFmpegURL
                )
                guard fileManager.fileExists(atPath: privacyResult.outputURL.path) else {
                    throw SmokeTestError.missingPrivacyMaskedVideo
                }
                let privacyFrame = try await videoFrame(from: privacyResult.outputURL, at: 1)
                let change = meanColorDifference(
                    between: patternSourceFrame,
                    and: privacyFrame,
                    in: CGRect(x: 180, y: 100, width: 280, height: 160)
                )
                guard change > 45 else {
                    throw SmokeTestError.privacyMaskNotVisible
                }
            }
            let smallPatternVideoURL = rootURL.appendingPathComponent("privacy_pattern_small.mov")
            try await createPatternFixtureVideo(at: smallPatternVideoURL, width: 320, height: 240)
            let scaledPrivacyResult = try await VideoExporter.exportPrivacyMaskedVideo(
                videoURL: smallPatternVideoURL,
                destinationURL: rootURL,
                configuration: PrivacyMaskConfiguration(
                    regions: [
                        PrivacyMaskRegion(
                            x: 0.5,
                            y: 0.5,
                            width: 0.2,
                            height: 0.2,
                            style: .solid,
                            solidColorHex: "F08010",
                            appliesToEntireVideo: true,
                            startTime: 0,
                            endTime: 3
                        )
                    ],
                    preset: .highQuality
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let scaledPrivacyMetadata = try await VideoInspector.metadata(for: scaledPrivacyResult.outputURL)
            let scaledPrivacyFrame = try await videoFrame(from: scaledPrivacyResult.outputURL, at: 1)
            guard scaledPrivacyMetadata.pixelSize == CGSize(width: 320, height: 240),
                  let scaledPrivacyPixel = pixelColor(in: scaledPrivacyFrame, x: 192, y: 144),
                  scaledPrivacyPixel.red > 190,
                  scaledPrivacyPixel.green > 80,
                  scaledPrivacyPixel.green < 180,
                  scaledPrivacyPixel.blue < 80 else {
                throw SmokeTestError.privacyMaskNotVisible
            }
            for format in AudioExportFormat.allCases {
                let exportedAudio = try await VideoExporter.extractAudio(
                    videoURL: videoWithAudioURL,
                    destinationURL: rootURL,
                    format: format,
                    ffmpegURL: format == .mp3 ? bundledFFmpegURL : nil
                )
                let exportedAudioAsset = AVURLAsset(url: exportedAudio.outputURL)
                let exportedAudioTracks = try await exportedAudioAsset.loadTracks(withMediaType: .audio)
                guard fileManager.fileExists(atPath: exportedAudio.outputURL.path), !exportedAudioTracks.isEmpty else {
                    throw SmokeTestError.missingExportedAudio(format.rawValue)
                }
                guard exportedAudio.outputURL.pathExtension.lowercased() == format.pathExtension else {
                    throw SmokeTestError.unexpectedExportedAudioExtension(exportedAudio.outputURL.pathExtension)
                }
            }

            let doubleSpeedResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 2,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let doubleSpeedMetadata = try await VideoInspector.metadata(for: doubleSpeedResult.outputURL)
            guard fileManager.fileExists(atPath: doubleSpeedResult.outputURL.path) else {
                throw SmokeTestError.missingTimeAudioVideo
            }
            guard doubleSpeedMetadata.duration > 1.3, doubleSpeedMetadata.duration < 1.7 else {
                throw SmokeTestError.unexpectedTimeAudioDuration(doubleSpeedMetadata.duration)
            }
            guard doubleSpeedMetadata.hasAudio else {
                throw SmokeTestError.expectedTimeAudioAudioTrack
            }

            let halfSpeedResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 0.5,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let halfSpeedMetadata = try await VideoInspector.metadata(for: halfSpeedResult.outputURL)
            guard halfSpeedMetadata.duration > 5.5, halfSpeedMetadata.duration < 6.5 else {
                throw SmokeTestError.unexpectedTimeAudioDuration(halfSpeedMetadata.duration)
            }

            let reversedResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: true,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let reversedFrame = try await videoFrame(from: reversedResult.outputURL, at: 0.1)
            guard let reversedPixel = pixelColor(in: reversedFrame, x: 320, y: 180),
                  reversedPixel.red > 200, reversedPixel.green > 80, reversedPixel.blue < 100 else {
                throw SmokeTestError.reverseDidNotChangeFrame
            }

            let frozenResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: false,
                    freezeFrameTime: 1,
                    freezeDuration: 1,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let frozenMetadata = try await VideoInspector.metadata(for: frozenResult.outputURL)
            guard frozenMetadata.duration > 3.7, frozenMetadata.duration < 4.3 else {
                throw SmokeTestError.unexpectedTimeAudioDuration(frozenMetadata.duration)
            }
            guard frozenMetadata.hasAudio else {
                throw SmokeTestError.expectedTimeAudioAudioTrack
            }
            let earlyFrozenFrame = try await videoFrame(from: frozenResult.outputURL, at: 1.2)
            let lateFrozenFrame = try await videoFrame(from: frozenResult.outputURL, at: 1.8)
            guard let earlyPixel = pixelColor(in: earlyFrozenFrame, x: 320, y: 180),
                  let latePixel = pixelColor(in: lateFrozenFrame, x: 320, y: 180),
                  abs(Int(earlyPixel.red) - Int(latePixel.red)) < 12,
                  abs(Int(earlyPixel.green) - Int(latePixel.green)) < 12,
                  abs(Int(earlyPixel.blue) - Int(latePixel.blue)) < 12 else {
                throw SmokeTestError.freezeFrameNotHeld
            }

            let mixedAudioResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 0.6,
                    backgroundMusicURL: speechURL,
                    backgroundMusicVolume: 0.35,
                    loopBackgroundMusic: true,
                    fadeInDuration: 0.25,
                    fadeOutDuration: 0.25,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let mixedAudioMetadata = try await VideoInspector.metadata(for: mixedAudioResult.outputURL)
            guard fileManager.fileExists(atPath: mixedAudioResult.outputURL.path),
                  mixedAudioMetadata.hasAudio,
                  mixedAudioMetadata.duration > 2.5,
                  mixedAudioMetadata.duration < 3.2 else {
                throw SmokeTestError.expectedTimeAudioAudioTrack
            }

            let toneURL = rootURL.appendingPathComponent("tone.m4a")
            try createToneAudio(at: toneURL, ffmpegURL: bundledFFmpegURL)
            let silentResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile,
                    removeOriginalAudio: true
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let silentMetadata = try await VideoInspector.metadata(for: silentResult.outputURL)
            guard !silentMetadata.hasAudio else {
                throw SmokeTestError.audioEnhancementValidationFailed
            }

            let replacementResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 1,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile,
                    removeOriginalAudio: true,
                    replacementAudioURL: toneURL,
                    replacementAudioVolume: 0.8
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let replacementMetadata = try await VideoInspector.metadata(for: replacementResult.outputURL)
            guard replacementMetadata.hasAudio,
                  try await audioMeanAmplitude(in: replacementResult.outputURL, start: 0.1, duration: 0.5) > 0.01 else {
                throw SmokeTestError.audioEnhancementValidationFailed
            }

            let overlayResult = try await VideoExporter.exportTimeAdjustedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: TimeAudioConfiguration(
                    playbackSpeed: 1,
                    reversesVideo: false,
                    freezeFrameTime: nil,
                    freezeDuration: 0,
                    originalAudioVolume: 0,
                    backgroundMusicURL: nil,
                    backgroundMusicVolume: 0,
                    loopBackgroundMusic: false,
                    fadeInDuration: 0,
                    fadeOutDuration: 0,
                    preset: .smallerFile,
                    removeOriginalAudio: true,
                    additionalAudioTracks: [
                        AudioOverlayTrack(
                            url: toneURL,
                            startTime: 1,
                            trimStartTime: 0,
                            volume: 0.5,
                            loops: true,
                            fadeInDuration: 0.1,
                            fadeOutDuration: 0.1
                        ),
                        AudioOverlayTrack(
                            url: toneURL,
                            startTime: 1.5,
                            trimStartTime: 0.1,
                            trimEndTime: 0.8,
                            volume: 0.35,
                            loops: false
                        )
                    ]
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let overlayMetadata = try await VideoInspector.metadata(for: overlayResult.outputURL)
            let earlyOverlayAmplitude = try await audioMeanAmplitude(in: overlayResult.outputURL, start: 0.1, duration: 0.5)
            let lateOverlayAmplitude = try await audioMeanAmplitude(in: overlayResult.outputURL, start: 1.2, duration: 0.5)
            guard overlayMetadata.hasAudio,
                  earlyOverlayAmplitude < 0.005,
                  lateOverlayAmplitude > 0.01 else {
                throw SmokeTestError.audioEnhancementValidationFailed
            }

            let introOutroResult = try await VideoExporter.exportVideoWithIntroOutro(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: IntroOutroConfiguration(
                    introVideoURL: videoURL,
                    outroVideoURL: videoURL,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let introOutroMetadata = try await VideoInspector.metadata(for: introOutroResult.outputURL)
            guard fileManager.fileExists(atPath: introOutroResult.outputURL.path) else {
                throw SmokeTestError.missingIntroOutroVideo
            }
            guard introOutroMetadata.duration > 8.5, introOutroMetadata.duration < 9.5 else {
                throw SmokeTestError.unexpectedIntroOutroDuration(introOutroMetadata.duration)
            }
            guard introOutroMetadata.hasAudio else {
                throw SmokeTestError.expectedIntroOutroAudioTrack
            }

            let splitResult = try await VideoExporter.splitVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                segmentDuration: 1,
                preset: .smallerFile,
                ffmpegURL: bundledFFmpegURL
            )
            guard splitResult.outputURLs.allSatisfy({ fileManager.fileExists(atPath: $0.path) }) else {
                throw SmokeTestError.missingSplitVideos
            }
            guard splitResult.outputURLs.count == 3 else {
                throw SmokeTestError.unexpectedSplitVideoCount(splitResult.outputURLs.count)
            }

            let mergedResult = try await VideoExporter.mergeVideos(
                videoURLs: [videoURL, videoURL],
                destinationURL: rootURL,
                preset: .smallerFile,
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: mergedResult.outputURL.path) else {
                throw SmokeTestError.missingMergedVideo
            }
            let mergedMetadata = try await VideoInspector.metadata(for: mergedResult.outputURL)
            guard mergedMetadata.duration > 5.5, mergedMetadata.duration < 6.5 else {
                throw SmokeTestError.unexpectedMergedDuration(mergedMetadata.duration)
            }

            let transitionResult = try await VideoExporter.mergeVideos(
                videoURLs: [videoURL, videoURL],
                destinationURL: rootURL,
                preset: .smallerFile,
                transition: .dissolve,
                transitionDuration: 0.5,
                ffmpegURL: bundledFFmpegURL
            )
            let transitionMetadata = try await VideoInspector.metadata(for: transitionResult.outputURL)
            let transitionFrame = try await videoFrame(from: transitionResult.outputURL, at: 2.75)
            guard transitionMetadata.hasAudio,
                  transitionMetadata.duration > 5.2,
                  transitionMetadata.duration < 5.8,
                  let transitionPixel = pixelColor(in: transitionFrame, x: 320, y: 180),
                  transitionPixel.red > 80,
                  transitionPixel.green > 100,
                  transitionPixel.blue > 70,
                  transitionPixel.red < 220,
                  transitionPixel.blue < 210 else {
                throw SmokeTestError.transitionValidationFailed
            }

            let introOutroTransitionResult = try await VideoExporter.exportVideoWithIntroOutro(
                videoURL: videoWithAudioURL,
                destinationURL: rootURL,
                configuration: IntroOutroConfiguration(
                    introVideoURL: videoURL,
                    outroVideoURL: videoURL,
                    preset: .smallerFile,
                    transition: .fade,
                    transitionDuration: 0.5
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let introOutroTransitionMetadata = try await VideoInspector.metadata(for: introOutroTransitionResult.outputURL)
            guard introOutroTransitionMetadata.hasAudio,
                  introOutroTransitionMetadata.duration > 7.7,
                  introOutroTransitionMetadata.duration < 8.3 else {
                throw SmokeTestError.transitionValidationFailed
            }

            let adjustedResult = try await VideoExporter.exportTransformedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: VideoTransformConfiguration(
                    cropAspect: .square,
                    customAspectWidth: 1,
                    customAspectHeight: 1,
                    rotation: .clockwise90,
                    horizontalFlip: false,
                    resizeOption: .customLongEdge,
                    customLongEdge: 320,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let adjustedMetadata = try await VideoInspector.metadata(for: adjustedResult.outputURL)
            guard fileManager.fileExists(atPath: adjustedResult.outputURL.path) else {
                throw SmokeTestError.missingAdjustedVideo
            }
            guard adjustedMetadata.pixelSize == CGSize(width: 320, height: 320) else {
                throw SmokeTestError.unexpectedAdjustedSize(
                    width: Int(adjustedMetadata.pixelSize.width),
                    height: Int(adjustedMetadata.pixelSize.height)
                )
            }

            let customCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .portrait,
                    backgroundStyle: .customColor,
                    customBackgroundHex: "F020A0",
                    contentScale: 1,
                    verticalOffsetPercent: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: customCanvasResult.outputURL.path) else {
                throw SmokeTestError.missingCanvasVideo
            }
            let customCanvasMetadata = try await VideoInspector.metadata(for: customCanvasResult.outputURL)
            guard customCanvasMetadata.pixelSize == CGSize(width: 360, height: 640) else {
                throw SmokeTestError.unexpectedCanvasSize(
                    width: Int(customCanvasMetadata.pixelSize.width),
                    height: Int(customCanvasMetadata.pixelSize.height)
                )
            }
            let customCanvasFrame = try await videoFrame(from: customCanvasResult.outputURL, at: 0.5)
            guard let canvasPixel = pixelColor(in: customCanvasFrame, x: 10, y: 10),
                  canvasPixel.red > 180,
                  canvasPixel.green < 110,
                  canvasPixel.blue > 100 else {
                throw SmokeTestError.canvasBackgroundNotVisible
            }

            let blackCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .portrait,
                    backgroundStyle: .black,
                    customBackgroundHex: "000000",
                    contentScale: 1,
                    verticalOffsetPercent: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let whiteCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .fourByFive,
                    backgroundStyle: .white,
                    customBackgroundHex: "000000",
                    contentScale: 1,
                    verticalOffsetPercent: 0,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )

            let blurCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .square,
                    backgroundStyle: .blur,
                    customBackgroundHex: "000000",
                    contentScale: 0.8,
                    verticalOffsetPercent: -10,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let mirrorCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .fourByFive,
                    backgroundStyle: .mirror,
                    customBackgroundHex: "000000",
                    contentScale: 1.1,
                    verticalOffsetPercent: 10,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            let landscapeCanvasResult = try await VideoExporter.exportCanvasAdaptedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: CanvasAdaptationConfiguration(
                    aspect: .landscape,
                    backgroundStyle: .mirror,
                    customBackgroundHex: "000000",
                    contentScale: 1.1,
                    verticalOffsetPercent: 10,
                    preset: .smallerFile
                ),
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: blurCanvasResult.outputURL.path),
                  fileManager.fileExists(atPath: mirrorCanvasResult.outputURL.path),
                  fileManager.fileExists(atPath: blackCanvasResult.outputURL.path),
                  fileManager.fileExists(atPath: whiteCanvasResult.outputURL.path),
                  fileManager.fileExists(atPath: landscapeCanvasResult.outputURL.path) else {
                throw SmokeTestError.missingCanvasVideo
            }
            let blurCanvasMetadata = try await VideoInspector.metadata(for: blurCanvasResult.outputURL)
            let mirrorCanvasMetadata = try await VideoInspector.metadata(for: mirrorCanvasResult.outputURL)
            let landscapeCanvasMetadata = try await VideoInspector.metadata(for: landscapeCanvasResult.outputURL)
            guard blurCanvasMetadata.pixelSize == CGSize(width: 640, height: 640),
                  mirrorCanvasMetadata.pixelSize == CGSize(width: 512, height: 640),
                  landscapeCanvasMetadata.pixelSize == CGSize(width: 640, height: 360) else {
                throw SmokeTestError.unexpectedCanvasSize(
                    width: Int(mirrorCanvasMetadata.pixelSize.width),
                    height: Int(mirrorCanvasMetadata.pixelSize.height)
                )
            }
            let blackCanvasFrame = try await videoFrame(from: blackCanvasResult.outputURL, at: 0.5)
            let whiteCanvasFrame = try await videoFrame(from: whiteCanvasResult.outputURL, at: 0.5)
            guard let blackPixel = pixelColor(in: blackCanvasFrame, x: 10, y: 10),
                  let whitePixel = pixelColor(in: whiteCanvasFrame, x: 10, y: 10),
                  blackPixel.red < 50, blackPixel.green < 50, blackPixel.blue < 50,
                  whitePixel.red > 200, whitePixel.green > 200, whitePixel.blue > 200 else {
                throw SmokeTestError.canvasBackgroundNotVisible
            }

            let estimatedCompressedSize = VideoExporter.estimatedCompressedFileSize(
                duration: sourceMetadata.duration,
                profile: .message,
                hasAudio: false
            )
            guard estimatedCompressedSize > 0 else {
                throw SmokeTestError.invalidCompressedSizeEstimate
            }
            let compressedResult = try await VideoExporter.exportCompressedVideo(
                videoURL: videoURL,
                destinationURL: rootURL,
                profile: .message,
                ffmpegURL: bundledFFmpegURL
            )
            guard fileManager.fileExists(atPath: compressedResult.outputURL.path) else {
                throw SmokeTestError.missingCompressedVideo
            }

            let subtitleURL = rootURL.appendingPathComponent("fixture.srt")
            try """
            1
            00:00:00,200 --> 00:00:01,800
            SUBTITLE
            """.write(to: subtitleURL, atomically: true, encoding: .utf8)
            let subtitledResult = try await VideoExporter.burnSubtitles(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: SubtitleBurnConfiguration(
                    subtitleURL: subtitleURL,
                    fontSize: 56,
                    position: .bottom,
                    opacity: 1
                ),
                preset: .highQuality
            )
            guard fileManager.fileExists(atPath: subtitledResult.outputURL.path) else {
                throw SmokeTestError.missingSubtitledVideo
            }
            let subtitledFrame = try await videoFrame(from: subtitledResult.outputURL, at: 0.5)
            guard containsBrightTextPixel(in: subtitledFrame) else {
                throw SmokeTestError.subtitleNotVisible
            }

            let coverResult = try await VideoExporter.exportCoverImage(
                videoURL: videoURL,
                destinationURL: rootURL,
                time: 0.5,
                longEdge: 320,
                imageFormat: .png
            )
            guard fileManager.fileExists(atPath: coverResult.outputURL.path) else {
                throw SmokeTestError.missingCoverImage
            }
            let lateCoverResult = try await VideoExporter.exportCoverImage(
                videoURL: videoURL,
                destinationURL: rootURL,
                time: sourceMetadata.duration + 10,
                longEdge: 320,
                imageFormat: .png
            )
            guard fileManager.fileExists(atPath: lateCoverResult.outputURL.path) else {
                throw SmokeTestError.missingCoverImage
            }
            let contactSheetResult = try await VideoExporter.exportContactSheet(
                videoURL: videoURL,
                destinationURL: rootURL,
                configuration: ContactSheetConfiguration(rows: 3, columns: 3, longEdge: 960, imageFormat: .png)
            )
            guard fileManager.fileExists(atPath: contactSheetResult.outputURL.path),
                  let contactSource = CGImageSourceCreateWithURL(contactSheetResult.outputURL as CFURL, nil),
                  let contactImage = CGImageSourceCreateImageAtIndex(contactSource, 0, nil) else {
                throw SmokeTestError.missingContactSheet
            }
            guard contactImage.width == 960, contactImage.height == 540 else {
                throw SmokeTestError.unexpectedContactSheetSize(width: contactImage.width, height: contactImage.height)
            }

            let result = try await FrameExtractor.extract(
                videoURL: videoURL,
                destinationURL: rootURL,
                interval: 1.0,
                outputResolution: .original
            ) { _, _ in }
            guard result.outputDirectory.lastPathComponent == "fixture" else {
                throw SmokeTestError.unexpectedOutputDirectory(result.outputDirectory.lastPathComponent)
            }
            let existingOutputWasSkipped: Bool
            do {
                _ = try await FrameExtractor.extract(
                    videoURL: videoURL,
                    destinationURL: rootURL,
                    interval: 1.0,
                    outputResolution: .original,
                    collisionStrategy: .skipExisting
                ) { _, _ in }
                existingOutputWasSkipped = false
            } catch FrameExtractionError.outputAlreadyExists {
                existingOutputWasSkipped = true
            }
            guard existingOutputWasSkipped else {
                throw SmokeTestError.existingOutputWasNotSkipped
            }
            let secondResult = try await FrameExtractor.extract(
                videoURL: videoURL,
                destinationURL: rootURL,
                interval: 1.0,
                outputResolution: .multiplier(2)
            ) { _, _ in }
            guard secondResult.outputDirectory.lastPathComponent == "fixture 2" else {
                throw SmokeTestError.unexpectedCollisionDirectory(secondResult.outputDirectory.lastPathComponent)
            }

            let namingDate = Calendar.current.date(from: DateComponents(year: 2026, month: 9, day: 1, hour: 12))!
            let namingContext = OutputNamingContext(
                configuration: OutputNamingConfiguration(
                    prefix: "campaign",
                    suffix: "final",
                    includesOriginalFileName: true,
                    includesDate: true,
                    includesSequence: true,
                    sequenceStart: 7,
                    sequenceDigits: 4
                ),
                sourceBaseNames: ["fixture", "secondary"],
                date: namingDate
            )
            let namedURLs = try OutputFileLocator.$namingContext.withValue(namingContext) {
                let first = try OutputFileLocator.availableFileURL(
                    baseName: "fixture_converted",
                    pathExtension: "mp4",
                    in: rootURL
                )
                try Data([0x01]).write(to: first)
                let collision = try OutputFileLocator.availableFileURL(
                    baseName: "fixture_converted",
                    pathExtension: "mp4",
                    in: rootURL
                )
                let second = try OutputFileLocator.availableFileURL(
                    baseName: "secondary_export",
                    pathExtension: "mp4",
                    in: rootURL
                )
                return (first, collision, second)
            }
            guard namedURLs.0.lastPathComponent == "campaign_fixture_converted_20260901_0007_final.mp4",
                  namedURLs.1.lastPathComponent == "campaign_fixture_converted_20260901_0007_final 2.mp4",
                  namedURLs.2.lastPathComponent == "campaign_secondary_export_20260901_0008_final.mp4" else {
                throw SmokeTestError.outputNamingValidationFailed
            }
            let namedDirectory = try await OutputFileLocator.$namingContext.withValue(namingContext) {
                try await FrameExtractor.extract(
                    videoURL: videoURL,
                    destinationURL: rootURL,
                    interval: 1,
                    outputResolution: .original
                ) { _, _ in }
            }
            guard namedDirectory.outputDirectory.lastPathComponent == "campaign_fixture_20260901_0007_final" else {
                throw SmokeTestError.outputNamingValidationFailed
            }
            let skippedNamedOutput: Bool
            do {
                _ = try OutputFileLocator.$namingContext.withValue(namingContext) {
                    try OutputFileLocator.availableFileURL(
                        baseName: "fixture_converted",
                        pathExtension: "mp4",
                        in: rootURL,
                        collisionStrategy: .skipExisting
                    )
                }
                skippedNamedOutput = false
            } catch VideoToolboxError.outputAlreadyExists {
                skippedNamedOutput = true
            }
            guard skippedNamedOutput else {
                throw SmokeTestError.outputNamingValidationFailed
            }

            let sizeDirectory = rootURL.appendingPathComponent("output-size-check", isDirectory: true)
            try fileManager.createDirectory(at: sizeDirectory, withIntermediateDirectories: true)
            let nestedDirectory = sizeDirectory.appendingPathComponent("nested", isDirectory: true)
            try fileManager.createDirectory(at: nestedDirectory, withIntermediateDirectories: true)
            try Data(repeating: 0, count: 5).write(to: sizeDirectory.appendingPathComponent("a.bin"))
            try Data(repeating: 0, count: 7).write(to: nestedDirectory.appendingPathComponent("b.bin"))
            let standaloneFile = rootURL.appendingPathComponent("output-size-file.bin")
            try Data(repeating: 0, count: 3).write(to: standaloneFile)
            guard OutputFileStatistics.totalByteCount(for: [sizeDirectory, standaloneFile]) == 15 else {
                throw SmokeTestError.outputStatisticsValidationFailed
            }

            let images = try fileManager.contentsOfDirectory(
                at: result.outputDirectory,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard images.count == 3 else {
                throw SmokeTestError.unexpectedFrameCount(images.count)
            }
            guard let source = CGImageSourceCreateWithURL(images[0] as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw SmokeTestError.invalidPNG
            }
            guard image.width == 640, image.height == 360 else {
                throw SmokeTestError.unexpectedImageSize(width: image.width, height: image.height)
            }

            let doubledImages = try fileManager.contentsOfDirectory(
                at: secondResult.outputDirectory,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard doubledImages.count == 3,
                  let doubledSource = CGImageSourceCreateWithURL(doubledImages[0] as CFURL, nil),
                  let doubledImage = CGImageSourceCreateImageAtIndex(doubledSource, 0, nil),
                  doubledImage.width == 1280, doubledImage.height == 720 else {
                throw SmokeTestError.unexpectedImageSize(width: doubledImages.count, height: 0)
            }

            let fourTimesResult = try await FrameExtractor.extract(
                videoURL: videoURL,
                destinationURL: rootURL,
                interval: 1.0,
                outputResolution: .multiplier(4)
            ) { _, _ in }
            let fourTimesImages = try fileManager.contentsOfDirectory(
                at: fourTimesResult.outputDirectory,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard fourTimesImages.count == 3,
                  let fourTimesSource = CGImageSourceCreateWithURL(fourTimesImages[0] as CFURL, nil),
                  let fourTimesImage = CGImageSourceCreateImageAtIndex(fourTimesSource, 0, nil),
                  fourTimesImage.width == 2560, fourTimesImage.height == 1440 else {
                throw SmokeTestError.unexpectedImageSize(width: fourTimesImages.count, height: 0)
            }

            let customResult = try await FrameExtractor.extract(
                videoURL: videoURL,
                destinationURL: rootURL,
                interval: 1.0,
                outputResolution: .longEdge(1000)
            ) { _, _ in }
            let customImages = try fileManager.contentsOfDirectory(
                at: customResult.outputDirectory,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "png" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
            guard customImages.count == 3,
                  let customSource = CGImageSourceCreateWithURL(customImages[0] as CFURL, nil),
                  let customImage = CGImageSourceCreateImageAtIndex(customSource, 0, nil),
                  customImage.width == 1000, customImage.height == 563 else {
                throw SmokeTestError.unexpectedImageSize(width: customImages.count, height: 0)
            }

            for format in [FrameImageFormat.jpeg, .heic, .tiff] {
                let formatResult = try await FrameExtractor.extract(
                    videoURL: videoURL,
                    destinationURL: rootURL,
                    interval: 1.0,
                    outputResolution: .original,
                    imageFormat: format
                ) { _, _ in }
                let formatImages = try fileManager.contentsOfDirectory(
                    at: formatResult.outputDirectory,
                    includingPropertiesForKeys: nil
                ).filter { $0.pathExtension.lowercased() == format.pathExtension }
                guard formatImages.count == 3,
                      let formatSource = CGImageSourceCreateWithURL(formatImages[0] as CFURL, nil),
                      CGImageSourceGetType(formatSource) == format.utType.identifier as CFString,
                      let formatImage = CGImageSourceCreateImageAtIndex(formatSource, 0, nil),
                      formatImage.width == 640,
                      formatImage.height == 360 else {
                    throw SmokeTestError.invalidPNG
                }
            }

            print("Smoke test passed: settings/template persistence, metadata inspection and sanitization, Douyin/Bilibili platform presets, stable batch naming and recursive output-size statistics, MP4/WebM and bundled-container conversion, trim/split/merge with transitions, intro/outro with silent clips and transitions, crop/rotate/resize, canvas backgrounds, compression estimate, SRT subtitle burning, cover/contact sheet, text/image watermark output, multi-region/timed/scaled privacy masks, M4A/MP3/WAV/AIFF/CAF extraction, speed/reverse/freeze, audio removal/replacement/multi-track mixing, GIF, and multi-format frame extraction")
        } catch {
            fputs("Smoke test failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func createFixtureVideo(at outputURL: URL) async throws {
        let width = 640
        let height = 360
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
        )
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )
        guard writer.canAdd(input) else {
            throw SmokeTestError.cannotCreateWriterInput
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? SmokeTestError.videoCreationFailed
        }
        writer.startSession(atSourceTime: .zero)

        for index in 0 ..< 3 {
            guard input.isReadyForMoreMediaData else {
                throw SmokeTestError.writerNotReady
            }
            guard let pixelBuffer = makePixelBuffer(
                width: width,
                height: height,
                color: [(0x34, 0xA8, 0xEB), (0x5C, 0xC8, 0x4D), (0xFF, 0x95, 0x00)][index]
            ) else {
                throw SmokeTestError.cannotCreatePixelBuffer
            }
            let timestamp = CMTime(value: Int64(index), timescale: 1)
            guard adaptor.append(pixelBuffer, withPresentationTime: timestamp) else {
                throw writer.error ?? SmokeTestError.videoCreationFailed
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw writer.error ?? SmokeTestError.videoCreationFailed
        }
    }

    private static func createPatternFixtureVideo(at outputURL: URL, width: Int = 640, height: Int = 360) async throws {
        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mov)
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height
            ]
        )
        let attributes: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferIOSurfacePropertiesKey as String: [:]
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: attributes
        )
        guard writer.canAdd(input) else {
            throw SmokeTestError.cannotCreateWriterInput
        }
        writer.add(input)
        guard writer.startWriting() else {
            throw writer.error ?? SmokeTestError.videoCreationFailed
        }
        writer.startSession(atSourceTime: .zero)
        for index in 0 ..< 3 {
            guard input.isReadyForMoreMediaData,
                  let pixelBuffer = makeCheckerboardPixelBuffer(width: width, height: height) else {
                throw SmokeTestError.cannotCreatePixelBuffer
            }
            guard adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: Int64(index), timescale: 1)) else {
                throw writer.error ?? SmokeTestError.videoCreationFailed
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw writer.error ?? SmokeTestError.videoCreationFailed
        }
    }

    private static func createSpeechAudio(at outputURL: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-o", outputURL.path, "Video toolbox smoke test"]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: outputURL.path) else {
            throw SmokeTestError.speechSynthesisFailed
        }
    }

    private static func createToneAudio(at outputURL: URL, ffmpegURL: URL) throws {
        let process = Process()
        process.executableURL = ffmpegURL
        process.arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-y",
            "-f", "lavfi", "-i", "sine=frequency=880:sample_rate=48000:duration=1",
            "-c:a", "aac", "-b:a", "128k", outputURL.path
        ]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: outputURL.path) else {
            throw SmokeTestError.speechSynthesisFailed
        }
    }

    private static func createMetadataFixture(
        sourceURL: URL,
        outputURL: URL,
        ffmpegURL: URL
    ) throws {
        let process = Process()
        process.executableURL = ffmpegURL
        process.arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-y",
            "-i", sourceURL.path,
            "-map", "0", "-c", "copy",
            "-metadata", "title=Private title",
            "-metadata", "comment=Private comment",
            outputURL.path
        ]
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: outputURL.path) else {
            throw SmokeTestError.videoCreationFailed
        }
    }

    private static func metadataTagText(in mediaURL: URL, ffprobeURL: URL) throws -> String {
        let process = Process()
        let standardOutput = Pipe()
        process.executableURL = ffprobeURL
        process.arguments = [
            "-v", "error",
            "-show_entries", "format_tags=title,comment",
            "-of", "default=noprint_wrappers=1",
            mediaURL.path
        ]
        process.standardOutput = standardOutput
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SmokeTestError.metadataSanitizationFailed
        }
        return String(data: standardOutput.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    private static func streamCodecText(in mediaURL: URL, ffprobeURL: URL) throws -> String {
        let process = Process()
        let standardOutput = Pipe()
        process.executableURL = ffprobeURL
        process.arguments = [
            "-v", "error",
            "-show_entries", "stream=codec_name,codec_type",
            "-of", "csv=p=0",
            mediaURL.path
        ]
        process.standardOutput = standardOutput
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SmokeTestError.webMCodecValidationFailed
        }
        return String(data: standardOutput.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    private static func streamDetailsText(in mediaURL: URL, ffprobeURL: URL) throws -> String {
        let process = Process()
        let standardOutput = Pipe()
        process.executableURL = ffprobeURL
        process.arguments = [
            "-v", "error",
            "-select_streams", "v:0",
            "-show_entries", "stream=codec_name,width,height,r_frame_rate,bit_rate",
            "-of", "default=noprint_wrappers=1",
            mediaURL.path
        ]
        process.standardOutput = standardOutput
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw SmokeTestError.platformPresetValidationFailed
        }
        return String(data: standardOutput.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    }

    private static func audioMeanAmplitude(in videoURL: URL, start: Double, duration: Double) async throws -> Double {
        let asset = AVURLAsset(url: videoURL)
        guard let audioTrack = try await asset.loadTracks(withMediaType: .audio).first else {
            return 0
        }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 48_000),
            duration: CMTime(seconds: duration, preferredTimescale: 48_000)
        )
        let output = AVAssetReaderTrackOutput(
            track: audioTrack,
            outputSettings: [
                AVFormatIDKey: kAudioFormatLinearPCM,
                AVLinearPCMBitDepthKey: 32,
                AVLinearPCMIsFloatKey: true,
                AVLinearPCMIsBigEndianKey: false
            ]
        )
        guard reader.canAdd(output) else { return 0 }
        reader.add(output)
        guard reader.startReading() else { return 0 }

        var total = 0.0
        var sampleCount = 0
        while let sampleBuffer = output.copyNextSampleBuffer(),
              let dataBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) {
            var dataLength = 0
            var dataPointer: UnsafeMutablePointer<Int8>?
            guard CMBlockBufferGetDataPointer(
                dataBuffer,
                atOffset: 0,
                lengthAtOffsetOut: nil,
                totalLengthOut: &dataLength,
                dataPointerOut: &dataPointer
            ) == kCMBlockBufferNoErr,
            let dataPointer else {
                continue
            }
            let samples = dataPointer.withMemoryRebound(to: Float.self, capacity: dataLength / MemoryLayout<Float>.stride) {
                UnsafeBufferPointer(start: $0, count: dataLength / MemoryLayout<Float>.stride)
            }
            for sample in samples {
                total += Double(abs(sample))
            }
            sampleCount += samples.count
        }
        return sampleCount > 0 ? total / Double(sampleCount) : 0
    }

    private static func createWatermarkImage(at outputURL: URL) throws {
        let width = 128
        let height = 128
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw SmokeTestError.cannotCreateWatermarkImage
        }
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(
                  outputURL as CFURL,
                  UTType.png.identifier as CFString,
                  1,
                  nil
              ) else {
            throw SmokeTestError.cannotCreateWatermarkImage
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SmokeTestError.cannotCreateWatermarkImage
        }
    }

    private static func videoFrame(from videoURL: URL, at time: Double = 0) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: videoURL))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await withCheckedThrowingContinuation { continuation in
            generator.generateCGImageAsynchronously(for: CMTime(seconds: time, preferredTimescale: 600)) { image, _, error in
                if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: error ?? SmokeTestError.cannotReadWatermarkedFrame)
                }
            }
        }
    }

    private static func pixelColor(in image: CGImage, x: Int, y: Int) -> (red: UInt8, green: UInt8, blue: UInt8)? {
        guard x >= 0, y >= 0, x < image.width, y < image.height,
              let context = CGContext(
                  data: nil,
                  width: 1,
                  height: 1,
                  bitsPerComponent: 8,
                  bytesPerRow: 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return nil
        }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: -x, y: y - image.height + 1, width: image.width, height: image.height))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (red: bytes[0], green: bytes[1], blue: bytes[2])
    }

    private static func colorDifference(
        _ lhs: (red: UInt8, green: UInt8, blue: UInt8),
        _ rhs: (red: UInt8, green: UInt8, blue: UInt8)
    ) -> Double {
        Double(abs(Int(lhs.red) - Int(rhs.red)) + abs(Int(lhs.green) - Int(rhs.green)) + abs(Int(lhs.blue) - Int(rhs.blue)))
    }

    private static func meanColorDifference(between source: CGImage, and output: CGImage, in rect: CGRect) -> Double {
        let sampleRect = rect.intersection(CGRect(x: 0, y: 0, width: source.width, height: source.height))
        guard !sampleRect.isNull else { return 0 }
        var total = 0.0
        var samples = 0
        for y in stride(from: Int(sampleRect.minY) + 4, to: Int(sampleRect.maxY), by: 12) {
            for x in stride(from: Int(sampleRect.minX) + 4, to: Int(sampleRect.maxX), by: 12) {
                guard let sourcePixel = pixelColor(in: source, x: x, y: y),
                      let outputPixel = pixelColor(in: output, x: x, y: y) else { continue }
                total += colorDifference(sourcePixel, outputPixel)
                samples += 1
            }
        }
        return samples > 0 ? total / Double(samples) : 0
    }

    private static func containsBrightTextPixel(in image: CGImage) -> Bool {
        let width = image.width
        let height = image.height
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        for offset in stride(from: 0, to: width * height * 4, by: 4) {
            if bytes[offset] > 235, bytes[offset + 1] > 235, bytes[offset + 2] > 235 {
                return true
            }
        }
        return false
    }

    private static func merge(video videoURL: URL, audio audioURL: URL, into outputURL: URL) async throws {
        let videoAsset = AVURLAsset(url: videoURL)
        let audioAsset = AVURLAsset(url: audioURL)
        guard let videoTrack = try await videoAsset.loadTracks(withMediaType: .video).first,
              let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first else {
            throw SmokeTestError.audioCompositionFailed
        }
        let videoDuration = try await videoAsset.load(.duration)
        let audioDuration = try await audioAsset.load(.duration)
        let composition = AVMutableComposition()
        guard let compositionVideoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let compositionAudioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else {
            throw SmokeTestError.audioCompositionFailed
        }
        try compositionVideoTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: videoDuration),
            of: videoTrack,
            at: .zero
        )
        try compositionAudioTrack.insertTimeRange(
            CMTimeRange(start: .zero, duration: CMTimeMinimum(videoDuration, audioDuration)),
            of: audioTrack,
            at: .zero
        )
        guard let session = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw SmokeTestError.audioCompositionFailed
        }
        try await session.export(to: outputURL, as: .mov)
    }

    private static func makePixelBuffer(
        width: Int,
        height: Int,
        color: (UInt8, UInt8, UInt8)
    ) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let result = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary,
            &buffer
        )
        guard result == kCVReturnSuccess, let buffer else { return nil }

        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for row in 0 ..< height {
            let rowStart = row * bytesPerRow
            for column in stride(from: 0, to: width * 4, by: 4) {
                bytes[rowStart + column] = color.2
                bytes[rowStart + column + 1] = color.1
                bytes[rowStart + column + 2] = color.0
                bytes[rowStart + column + 3] = 255
            }
        }
        return buffer
    }

    private static func makeCheckerboardPixelBuffer(width: Int, height: Int) -> CVPixelBuffer? {
        var buffer: CVPixelBuffer?
        let result = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            [kCVPixelBufferIOSurfacePropertiesKey as String: [:]] as CFDictionary,
            &buffer
        )
        guard result == kCVReturnSuccess, let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let baseAddress = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        for row in 0 ..< height {
            let rowStart = row * bytesPerRow
            for column in 0 ..< width {
                let isLight = ((row / 6) + (column / 6)).isMultiple(of: 2)
                let value: UInt8 = isLight ? 245 : 10
                let offset = rowStart + column * 4
                bytes[offset] = value
                bytes[offset + 1] = value
                bytes[offset + 2] = value
                bytes[offset + 3] = 255
            }
        }
        return buffer
    }
}
