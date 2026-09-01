import AVFoundation
import AudioToolbox
import CoreImage
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import QuartzCore
import UniformTypeIdentifiers

struct VideoMetadata: Sendable {
    let duration: Double
    let pixelSize: CGSize
    let hasAudio: Bool
    let fileSize: Int64?
    let fileExtension: String
    let creationDate: String?
    let location: String?
    let device: String?
    let title: String?
    let videoBitrate: Int?
}

struct OutputNamingConfiguration: Codable, Equatable, Sendable {
    var prefix: String = ""
    var suffix: String = ""
    var includesOriginalFileName: Bool = true
    var includesDate: Bool = false
    var includesSequence: Bool = false
    var sequenceStart: Int = 1
    var sequenceDigits: Int = 3

    static let `default` = OutputNamingConfiguration()
}

struct OutputNamingContext: Sendable {
    let configuration: OutputNamingConfiguration
    let sourceBaseNames: [String]
    let date: Date

    func sequence(for outputBaseName: String) -> Int {
        let inputIndex = sourceBaseNames.firstIndex {
            outputBaseName == $0 || outputBaseName.hasPrefix($0 + "_")
        } ?? 0
        return max(1, configuration.sequenceStart) + inputIndex
    }
}

struct VideoOutputPreview: Sendable {
    let container: String
    let videoEncoding: String
    let audioEncoding: String
    let dimensions: CGSize?
    let framesPerSecond: Int?
    let videoBitrate: Int?
    let audioBitrate: Int?
    let estimatedFileSize: Int64?
    let compatibility: String
}

struct VideoTimeRange: Sendable {
    let start: Double
    let end: Double
}

enum VideoExportPreset: String, CaseIterable, Identifiable, Sendable {
    case passthrough = "保持原画"
    case highQuality = "高质量"
    case p1080 = "1080P"
    case p720 = "720P"
    case smallerFile = "体积更小"

    var id: Self { self }

    var avPresetName: String {
        switch self {
        case .passthrough:
            return AVAssetExportPresetPassthrough
        case .highQuality:
            return AVAssetExportPresetHighestQuality
        case .p1080:
            return AVAssetExportPreset1920x1080
        case .p720:
            return AVAssetExportPreset1280x720
        case .smallerFile:
            return AVAssetExportPresetMediumQuality
        }
    }
}

enum PlatformExportPreset: String, CaseIterable, Identifiable, Sendable {
    case none = "不使用平台预设"
    case douyin = "抖音（竖版 9:16）"
    case xiaohongshu = "小红书（竖版 3:4）"
    case bilibili = "B 站（横版 16:9）"
    case youtube = "YouTube（横版 16:9）"
    case instagram = "Instagram Reels（竖版 9:16）"
    case wechat = "微信视频号（横版 16:9）"

    var id: Self { self }

    var outputSize: CGSize? {
        switch self {
        case .none: return nil
        case .douyin, .instagram: return CGSize(width: 1080, height: 1920)
        case .xiaohongshu: return CGSize(width: 1080, height: 1440)
        case .bilibili, .youtube: return CGSize(width: 1920, height: 1080)
        case .wechat: return CGSize(width: 1280, height: 720)
        }
    }

    var framesPerSecond: Int {
        switch self {
        case .bilibili: return 60
        case .none, .douyin, .xiaohongshu, .youtube, .instagram, .wechat: return 30
        }
    }

    var videoBitrate: Int {
        switch self {
        case .none: return 0
        case .douyin, .xiaohongshu, .instagram: return 8_000_000
        case .bilibili, .youtube: return 12_000_000
        case .wechat: return 4_000_000
        }
    }

    var audioBitrate: Int {
        switch self {
        case .none: return 0
        case .douyin, .xiaohongshu, .bilibili, .youtube, .instagram, .wechat: return 192_000
        }
    }

    var detail: String {
        guard let outputSize else { return "沿用手动选择的导出质量与视频尺寸。" }
        return "输出 MP4（H.264 + AAC），\(Int(outputSize.width)) × \(Int(outputSize.height))、\(framesPerSecond) fps、视频约 \(videoBitrate / 1_000_000) Mbps。平台规则可能调整，请在发布前以平台最新要求为准。"
    }

    var compatibility: String {
        switch self {
        case .none: return ""
        case .douyin, .xiaohongshu, .instagram: return "竖版画面会等比缩放并以黑边补齐目标比例。"
        case .bilibili, .youtube, .wechat: return "横版画面会等比缩放并以黑边补齐目标比例。"
        }
    }
}

enum VideoOutputFormat: String, CaseIterable, Identifiable, Sendable {
    case mp4 = "MP4"
    case mov = "MOV"
    case m4v = "M4V"
    case mkv = "MKV（Matroska）"
    case avi = "AVI"
    case flv = "FLV"
    case mpegTS = "TS（MPEG-TS）"
    case webm = "WebM（VP9）"

    var id: Self { self }

    var avFileType: AVFileType? {
        switch self {
        case .mp4:
            return .mp4
        case .mov:
            return .mov
        case .m4v:
            return .m4v
        case .mkv, .avi, .flv, .mpegTS, .webm:
            return nil
        }
    }

    var pathExtension: String {
        switch self {
        case .mp4:
            return "mp4"
        case .mov:
            return "mov"
        case .m4v:
            return "m4v"
        case .mkv:
            return "mkv"
        case .avi:
            return "avi"
        case .flv:
            return "flv"
        case .mpegTS:
            return "ts"
        case .webm:
            return "webm"
        }
    }

    var usesBundledFFmpeg: Bool {
        avFileType == nil
    }

    var ffmpegMuxerName: String? {
        switch self {
        case .mkv:
            return "matroska"
        case .avi:
            return "avi"
        case .flv:
            return "flv"
        case .mpegTS:
            return "mpegts"
        case .webm:
            return "webm"
        case .mp4, .mov, .m4v:
            return nil
        }
    }

    var detail: String {
        switch self {
        case .mp4:
            return "通用性最好，适合播放和分享。"
        case .mov:
            return "Apple 和视频剪辑工作流常用。"
        case .m4v:
            return "与 MP4 接近，适合 Apple 设备生态。"
        case .mkv:
            return "灵活的多轨封装，适合保存与编辑。"
        case .avi:
            return "传统通用视频封装，适合旧版软件兼容。"
        case .flv:
            return "适合部分传统网页视频与直播工作流。"
        case .mpegTS:
            return "适合广播、传输流和部分硬件播放设备。"
        case .webm:
            return "使用 VP9 + Opus，适合网页和支持 WebM 的现代浏览器；Apple 系统应用兼容性较低。"
        }
    }

    var transparencyDetail: String {
        switch self {
        case .mov:
            return "当前 MOV 导出不保留透明通道。透明视频通常需要 ProRes 4444 MOV 等专业编码；本版本尚不提供透明视频导出。"
        case .mp4, .m4v, .mkv, .avi, .flv, .mpegTS, .webm:
            return "当前格式的本 App 导出不保留透明通道。透明素材请保留原文件，或在专业工具中导出 ProRes 4444 MOV。"
        }
    }
}

enum AudioExportFormat: String, CaseIterable, Identifiable, Sendable {
    case m4a = "M4A（AAC）"
    case mp3 = "MP3（192 kbps）"
    case wav = "WAV（无损 PCM）"
    case aiff = "AIFF（无损 PCM）"
    case caf = "CAF（无损 PCM）"

    var id: Self { self }

    var fileType: AVFileType {
        switch self {
        case .m4a:
            return .m4a
        case .mp3:
            return .mp3
        case .wav:
            return .wav
        case .aiff:
            return .aiff
        case .caf:
            return .caf
        }
    }

    var pathExtension: String {
        switch self {
        case .m4a:
            return "m4a"
        case .mp3:
            return "mp3"
        case .wav:
            return "wav"
        case .aiff:
            return "aiff"
        case .caf:
            return "caf"
        }
    }

    var detail: String {
        switch self {
        case .m4a:
            return "AAC 有损压缩，体积较小，适合日常播放和分享。"
        case .mp3:
            return "192 kbps MP3，兼容性广，适合播放、分享和多数设备。"
        case .wav:
            return "通用无损 PCM，兼容性最好，文件较大。"
        case .aiff:
            return "Apple 常用无损 PCM，适合音频编辑流程。"
        case .caf:
            return "macOS 原生无损容器，适合保留高质量音频。"
        }
    }
}

enum WatermarkPosition: String, CaseIterable, Identifiable, Sendable {
    case topLeft = "左上"
    case top = "上方"
    case topRight = "右上"
    case left = "左侧"
    case center = "居中"
    case right = "右侧"
    case bottomLeft = "左下"
    case bottom = "下方"
    case bottomRight = "右下"

    var id: Self { self }
}

enum WatermarkContent: Sendable {
    case text(String, fontSize: Double)
    case image(url: URL, widthFraction: Double)
}

struct WatermarkConfiguration: Sendable {
    let content: WatermarkContent
    let opacity: Double
    let position: WatermarkPosition
}

struct MultiMediaExportResult: Sendable {
    let outputURLs: [URL]
}

enum VideoCropAspect: String, CaseIterable, Identifiable, Sendable {
    case original = "保持原画面"
    case landscape = "16:9 横屏"
    case portrait = "9:16 竖屏"
    case square = "1:1 方形"
    case fourByThree = "4:3"
    case custom = "自定义比例"

    var id: Self { self }

    var ratio: Double? {
        switch self {
        case .original: return nil
        case .landscape: return 16.0 / 9.0
        case .portrait: return 9.0 / 16.0
        case .square: return 1
        case .fourByThree: return 4.0 / 3.0
        case .custom: return nil
        }
    }
}

enum VideoRotation: String, CaseIterable, Identifiable, Sendable {
    case none = "不旋转"
    case clockwise90 = "顺时针 90°"
    case upsideDown = "旋转 180°"
    case counterClockwise90 = "逆时针 90°"

    var id: Self { self }
}

enum VideoResizeOption: String, CaseIterable, Identifiable, Sendable {
    case original = "保持原始分辨率"
    case p2160 = "4K（2160P）"
    case p1080 = "1080P"
    case p720 = "720P"
    case customLongEdge = "自定义长边"

    var id: Self { self }

    var longEdge: Int? {
        switch self {
        case .original: return nil
        case .p2160: return 3840
        case .p1080: return 1920
        case .p720: return 1280
        case .customLongEdge: return nil
        }
    }
}

struct VideoTransformConfiguration: Sendable {
    let cropAspect: VideoCropAspect
    let customAspectWidth: Int
    let customAspectHeight: Int
    let rotation: VideoRotation
    let horizontalFlip: Bool
    let resizeOption: VideoResizeOption
    let customLongEdge: Int
    let preset: VideoExportPreset
}

enum CanvasAspect: String, CaseIterable, Identifiable, Sendable {
    case original = "保持原比例"
    case landscape = "16:9 横屏"
    case portrait = "9:16 竖屏"
    case square = "1:1 方形"
    case fourByFive = "4:5 社交平台"

    var id: Self { self }

    var ratio: Double? {
        switch self {
        case .original: return nil
        case .landscape: return 16.0 / 9.0
        case .portrait: return 9.0 / 16.0
        case .square: return 1
        case .fourByFive: return 4.0 / 5.0
        }
    }
}

enum CanvasBackgroundStyle: String, CaseIterable, Identifiable, Sendable {
    case black = "黑色背景"
    case white = "白色背景"
    case customColor = "自定义颜色"
    case blur = "模糊背景"
    case mirror = "镜像背景"

    var id: Self { self }
}

struct CanvasAdaptationConfiguration: Sendable {
    let aspect: CanvasAspect
    let backgroundStyle: CanvasBackgroundStyle
    let customBackgroundHex: String
    let contentScale: Double
    let verticalOffsetPercent: Double
    let preset: VideoExportPreset
}

enum CompressionPreset: String, CaseIterable, Identifiable, Sendable {
    case webHD = "网页分享（1080P）"
    case social = "社交分享"
    case message = "消息发送"
    case email = "邮件附件"

    var id: Self { self }

    var videoBitrate: Int {
        switch self {
        case .webHD: return 5_000_000
        case .social: return 3_000_000
        case .message: return 1_200_000
        case .email: return 600_000
        }
    }

    var audioBitrate: Int {
        switch self {
        case .webHD: return 160_000
        case .social: return 128_000
        case .message: return 96_000
        case .email: return 64_000
        }
    }

    var maximumLongEdge: Int {
        switch self {
        case .webHD: return 1920
        case .social: return 1280
        case .message: return 960
        case .email: return 640
        }
    }

    var detail: String {
        switch self {
        case .webHD: return "适合网页、网盘与 1080P 分享。"
        case .social: return "平衡清晰度和上传速度，适合社交平台。"
        case .message: return "适合聊天软件发送，显著降低文件体积。"
        case .email: return "最小体积，适合邮件附件或快速传输。"
        }
    }
}

enum SubtitlePosition: String, CaseIterable, Identifiable, Sendable {
    case bottom = "底部"
    case center = "居中"
    case top = "顶部"

    var id: Self { self }
}

struct SubtitleBurnConfiguration: Sendable {
    let subtitleURL: URL
    let fontSize: Double
    let position: SubtitlePosition
    let opacity: Double
}

struct ContactSheetConfiguration: Sendable {
    let rows: Int
    let columns: Int
    let longEdge: Int
    let imageFormat: FrameImageFormat
}

enum CoverCanvasAspect: String, CaseIterable, Identifiable, Sendable {
    case landscape = "16:9 横屏"
    case portrait = "9:16 竖屏"
    case square = "1:1 方形"
    case fourByFive = "4:5 竖图"

    var id: Self { self }

    var ratio: CGFloat {
        switch self {
        case .landscape: return 16 / 9
        case .portrait: return 9 / 16
        case .square: return 1
        case .fourByFive: return 4 / 5
        }
    }
}

enum CoverBackgroundStyle: String, CaseIterable, Identifiable, Sendable {
    case color = "纯色背景"
    case blur = "模糊背景"

    var id: Self { self }
}

struct CoverEditConfiguration: Sendable {
    let time: Double
    let longEdge: Int
    let imageFormat: FrameImageFormat
    let aspect: CoverCanvasAspect
    let backgroundStyle: CoverBackgroundStyle
    let backgroundColorHex: String
    let title: String
    let subtitle: String
    let logoURL: URL?
    let imageWatermarkURL: URL?
}

enum VideoPlaybackSpeed: Double, CaseIterable, Identifiable, Sendable {
    case quarter = 0.25
    case half = 0.5
    case threeQuarter = 0.75
    case normal = 1
    case oneAndQuarter = 1.25
    case oneAndHalf = 1.5
    case double = 2

    var id: Self { self }

    var title: String {
        switch self {
        case .quarter: return "0.25×"
        case .half: return "0.5×"
        case .threeQuarter: return "0.75×"
        case .normal: return "原速 1×"
        case .oneAndQuarter: return "1.25×"
        case .oneAndHalf: return "1.5×"
        case .double: return "2×"
        }
    }
}

struct TimeAudioConfiguration: Sendable {
    /// Playback speed. Values below 1.0 slow the video down; values above 1.0 speed it up.
    let playbackSpeed: Double
    let reversesVideo: Bool
    /// A point on the post-speed, post-reverse timeline where one frame is held.
    let freezeFrameTime: Double?
    let freezeDuration: Double
    let originalAudioVolume: Double
    let backgroundMusicURL: URL?
    let backgroundMusicVolume: Double
    let loopBackgroundMusic: Bool
    let backgroundMusicStartTime: Double
    let backgroundMusicTrimStartTime: Double
    let backgroundMusicTrimEndTime: Double?
    let fadeInDuration: Double
    let fadeOutDuration: Double
    let preset: VideoExportPreset
    let removeOriginalAudio: Bool
    let replacementAudioURL: URL?
    let replacementAudioVolume: Double
    let additionalAudioTracks: [AudioOverlayTrack]

    init(
        playbackSpeed: Double,
        reversesVideo: Bool,
        freezeFrameTime: Double?,
        freezeDuration: Double,
        originalAudioVolume: Double,
        backgroundMusicURL: URL?,
        backgroundMusicVolume: Double,
        loopBackgroundMusic: Bool,
        backgroundMusicStartTime: Double = 0,
        backgroundMusicTrimStartTime: Double = 0,
        backgroundMusicTrimEndTime: Double? = nil,
        fadeInDuration: Double,
        fadeOutDuration: Double,
        preset: VideoExportPreset,
        removeOriginalAudio: Bool = false,
        replacementAudioURL: URL? = nil,
        replacementAudioVolume: Double = 1,
        additionalAudioTracks: [AudioOverlayTrack] = []
    ) {
        self.playbackSpeed = playbackSpeed
        self.reversesVideo = reversesVideo
        self.freezeFrameTime = freezeFrameTime
        self.freezeDuration = freezeDuration
        self.originalAudioVolume = originalAudioVolume
        self.backgroundMusicURL = backgroundMusicURL
        self.backgroundMusicVolume = backgroundMusicVolume
        self.loopBackgroundMusic = loopBackgroundMusic
        self.backgroundMusicStartTime = backgroundMusicStartTime
        self.backgroundMusicTrimStartTime = backgroundMusicTrimStartTime
        self.backgroundMusicTrimEndTime = backgroundMusicTrimEndTime
        self.fadeInDuration = fadeInDuration
        self.fadeOutDuration = fadeOutDuration
        self.preset = preset
        self.removeOriginalAudio = removeOriginalAudio
        self.replacementAudioURL = replacementAudioURL
        self.replacementAudioVolume = replacementAudioVolume
        self.additionalAudioTracks = additionalAudioTracks
    }
}

struct AudioOverlayTrack: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var url: URL
    var startTime: Double
    var trimStartTime: Double
    var trimEndTime: Double?
    var volume: Double
    var loops: Bool
    var fadeInDuration: Double
    var fadeOutDuration: Double

    init(
        id: UUID = UUID(),
        url: URL,
        startTime: Double = 0,
        trimStartTime: Double = 0,
        trimEndTime: Double? = nil,
        volume: Double = 1,
        loops: Bool = false,
        fadeInDuration: Double = 0,
        fadeOutDuration: Double = 0
    ) {
        self.id = id
        self.url = url
        self.startTime = startTime
        self.trimStartTime = trimStartTime
        self.trimEndTime = trimEndTime
        self.volume = volume
        self.loops = loops
        self.fadeInDuration = fadeInDuration
        self.fadeOutDuration = fadeOutDuration
    }
}

struct IntroOutroConfiguration: Sendable {
    let introVideoURL: URL?
    let outroVideoURL: URL?
    let preset: VideoExportPreset
    let transition: VideoTransition
    let transitionDuration: Double

    init(
        introVideoURL: URL?,
        outroVideoURL: URL?,
        preset: VideoExportPreset,
        transition: VideoTransition = .none,
        transitionDuration: Double = 0.5
    ) {
        self.introVideoURL = introVideoURL
        self.outroVideoURL = outroVideoURL
        self.preset = preset
        self.transition = transition
        self.transitionDuration = transitionDuration
    }
}

enum VideoTransition: String, CaseIterable, Identifiable, Codable, Sendable {
    case none = "无转场"
    case fade = "淡入淡出"
    case dissolve = "叠化"

    var id: Self { self }

    var ffmpegName: String? {
        switch self {
        case .none: return nil
        case .fade: return "fade"
        case .dissolve: return "dissolve"
        }
    }
}

enum PrivacyMaskStyle: String, CaseIterable, Identifiable, Codable, Sendable {
    case pixelate = "马赛克"
    case blur = "模糊"
    case solid = "纯色块"

    var id: Self { self }
}

struct PrivacyMaskRegion: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    /// Normalized coordinates in the displayed video frame, each in the range 0...1.
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var style: PrivacyMaskStyle
    var solidColorHex: String
    var appliesToEntireVideo: Bool
    var startTime: Double
    var endTime: Double

    init(
        id: UUID = UUID(),
        x: Double = 0.25,
        y: Double = 0.25,
        width: Double = 0.30,
        height: Double = 0.20,
        style: PrivacyMaskStyle = .blur,
        solidColorHex: String = "000000",
        appliesToEntireVideo: Bool = true,
        startTime: Double = 0,
        endTime: Double = 1
    ) {
        self.id = id
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.style = style
        self.solidColorHex = solidColorHex
        self.appliesToEntireVideo = appliesToEntireVideo
        self.startTime = startTime
        self.endTime = endTime
    }
}

struct PrivacyMaskConfiguration: Sendable {
    let regions: [PrivacyMaskRegion]
    let preset: VideoExportPreset
}

struct MediaExportResult: Sendable {
    let outputURL: URL
}

enum VideoToolboxError: LocalizedError {
    case cannotReadMetadata
    case missingVideoTrack
    case missingAudioTrack
    case unsupportedAudioFormat(AudioExportFormat)
    case missingBundledFFmpeg
    case ffmpegProcessingFailed(String)
    case audioTranscodingFailed(String)
    case unsupportedPreset
    case unsupportedFileType
    case unsupportedOutputFormat(VideoOutputFormat)
    case outputAlreadyExists(URL)
    case watermarkRequiresReencoding
    case invalidWatermarkSettings
    case cannotReadWatermarkImage(URL)
    case cannotCreateVideoComposition
    case invalidTimeRange
    case invalidGIFSettings
    case gifTooManyFrames(maximum: Int)
    case cannotCreateGIF
    case cannotWriteGIF(URL)
    case invalidSegmentDuration
    case mergeRequiresMultipleVideos
    case invalidTransformSettings
    case invalidCanvasSettings
    case invalidSubtitleSettings
    case invalidSubtitleFile(URL)
    case noSubtitlesFound
    case invalidThumbnailSettings
    case invalidTimeAudioSettings
    case invalidIntroOutroSettings
    case invalidPrivacyMaskSettings
    case cannotWriteImage(FrameImageFormat, URL)
    case exportFailed(String)

    var errorDescription: String? {
        switch self {
        case .cannotReadMetadata:
            return "无法读取视频信息。"
        case .missingVideoTrack:
            return "所选文件不包含可导出的视频轨道。"
        case .missingAudioTrack:
            return "所选视频不包含音频轨道。"
        case .unsupportedAudioFormat(let format):
            return "当前视频不支持导出为 \(format.rawValue)。"
        case .missingBundledFFmpeg:
            return "未找到 App 内置的 FFmpeg，无法完成此操作。请重新安装完整的应用。"
        case .ffmpegProcessingFailed(let message):
            return "内置 FFmpeg 处理失败：\(message)"
        case .audioTranscodingFailed(let message):
            return "音频转码失败：\(message)"
        case .unsupportedPreset:
            return "当前视频不支持所选导出质量。"
        case .unsupportedFileType:
            return "当前视频不支持可导出的文件格式。"
        case .unsupportedOutputFormat(let format):
            return "当前视频和导出质量不支持输出为 \(format.rawValue)。请改用“高质量”或其他格式。"
        case .outputAlreadyExists(let url):
            return "输出文件已存在，已按设置跳过：\(url.lastPathComponent)"
        case .watermarkRequiresReencoding:
            return "添加水印需要重新编码视频，不能使用“保持原画”。"
        case .invalidWatermarkSettings:
            return "请检查水印内容、字号、透明度和图片大小设置。"
        case .cannotReadWatermarkImage(let url):
            return "无法读取水印图片：\(url.lastPathComponent)"
        case .cannotCreateVideoComposition:
            return "无法创建视频水印合成。"
        case .invalidTimeRange:
            return "裁剪结束时间必须大于开始时间，且不能超出视频时长。"
        case .invalidGIFSettings:
            return "GIF 长边必须大于 0，帧率必须在 1 到 30 FPS 之间。"
        case .gifTooManyFrames(let maximum):
            return "GIF 最多支持 \(maximum) 帧，请缩短导出范围或降低帧率。"
        case .cannotCreateGIF:
            return "无法创建 GIF 文件。"
        case .cannotWriteGIF(let url):
            return "无法写入 GIF 文件：\(url.lastPathComponent)"
        case .invalidSegmentDuration:
            return "分割时长必须大于 0 秒。"
        case .mergeRequiresMultipleVideos:
            return "合并视频至少需要在队列中添加两个视频。"
        case .invalidTransformSettings:
            return "请检查裁剪比例和自定义分辨率设置。"
        case .invalidCanvasSettings:
            return "请检查画布比例、背景颜色、主体缩放和上下偏移设置。"
        case .invalidSubtitleSettings:
            return "字幕字号必须在 12 到 120 之间，透明度必须在 0% 到 100% 之间。"
        case .invalidSubtitleFile(let url):
            return "无法读取 SRT 字幕文件：\(url.lastPathComponent)"
        case .noSubtitlesFound:
            return "SRT 文件中没有可用的字幕时间轴。"
        case .invalidThumbnailSettings:
            return "请检查封面时间、九宫格行列数和图片长边设置。"
        case .invalidTimeAudioSettings:
            return "请检查变速、定格时间、音量和淡入淡出时长设置。"
        case .invalidIntroOutroSettings:
            return "请至少选择片头或片尾视频，并确认所选文件都包含可播放的视频轨道。"
        case .invalidPrivacyMaskSettings:
            return "请检查遮挡区域的位置、尺寸、颜色和生效时间。"
        case .cannotWriteImage(let format, let url):
            return "无法写入 \(format.rawValue) 图片：\(url.lastPathComponent)"
        case .exportFailed(let message):
            return "导出失败：\(message)"
        }
    }
}

enum VideoInspector {
    static func metadata(for videoURL: URL) async throws -> VideoMetadata {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            throw VideoToolboxError.missingVideoTrack
        }
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let displaySize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        let fileSize = try? videoURL.resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
        let estimatedDataRate = try await videoTrack.load(.estimatedDataRate)
        let commonMetadata = (try? await asset.load(.commonMetadata)) ?? []
        let assetMetadata = (try? await asset.load(.metadata)) ?? []
        let metadataItems = commonMetadata + assetMetadata

        func metadataValue(matching keywords: [String]) async -> String? {
            for item in metadataItems {
                let identifier = item.identifier?.rawValue.lowercased() ?? ""
                let commonKey = item.commonKey?.rawValue.lowercased() ?? ""
                let key = "\(identifier) \(commonKey)"
                guard keywords.contains(where: { key.contains($0) }) else { continue }
                if let date = try? await item.load(.dateValue) {
                    let formatter = ISO8601DateFormatter()
                    return formatter.string(from: date)
                }
                if let value = try? await item.load(.stringValue),
                   !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return value
                }
            }
            return nil
        }

        let make = await metadataValue(matching: ["make"])
        let model = await metadataValue(matching: ["model"])
        let device = [make, model].compactMap { $0 }.joined(separator: " · ")

        guard duration.seconds.isFinite, duration.seconds > 0 else {
            throw VideoToolboxError.cannotReadMetadata
        }
        return VideoMetadata(
            duration: duration.seconds,
            pixelSize: displaySize,
            hasAudio: !audioTracks.isEmpty,
            fileSize: fileSize,
            fileExtension: videoURL.pathExtension.uppercased(),
            creationDate: await metadataValue(matching: ["creationdate", "creation_date", "contentcreatedate", "dateutc"]),
            location: await metadataValue(matching: ["location", "iso6709"]),
            device: device.isEmpty ? nil : device,
            title: await metadataValue(matching: ["title"]),
            videoBitrate: estimatedDataRate > 0 ? Int(estimatedDataRate.rounded()) : nil
        )
    }
}

enum VideoExporter {
    private static let maximumGIFFrameCount = 600

    private struct SubtitleCue: Sendable {
        let start: Double
        let end: Double
        let text: String
    }

    static func outputPreview(
        outputFormat: VideoOutputFormat,
        preset: VideoExportPreset,
        platformPreset: PlatformExportPreset = .none,
        metadata: VideoMetadata?
    ) -> VideoOutputPreview {
        if platformPreset != .none, let outputSize = platformPreset.outputSize {
            let totalBitrate = platformPreset.videoBitrate + (metadata?.hasAudio == true ? platformPreset.audioBitrate : 0)
            return VideoOutputPreview(
                container: "MP4",
                videoEncoding: "H.264（VideoToolbox）",
                audioEncoding: metadata?.hasAudio == true ? "AAC" : "无音频轨道",
                dimensions: outputSize,
                framesPerSecond: platformPreset.framesPerSecond,
                videoBitrate: platformPreset.videoBitrate,
                audioBitrate: metadata?.hasAudio == true ? platformPreset.audioBitrate : nil,
                estimatedFileSize: metadata.map { Int64((max(0, $0.duration) * Double(totalBitrate) / 8).rounded(.up)) },
                compatibility: platformPreset.compatibility
            )
        }

        if outputFormat == .webm {
            let bitrate = webMBitrates(for: preset)
            let totalBitrate = bitrate.video + (metadata?.hasAudio == true ? bitrate.audio : 0)
            return VideoOutputPreview(
                container: "WebM",
                videoEncoding: "VP9（libvpx）",
                audioEncoding: metadata?.hasAudio == true ? "Opus" : "无音频轨道",
                dimensions: nil,
                framesPerSecond: nil,
                videoBitrate: bitrate.video,
                audioBitrate: metadata?.hasAudio == true ? bitrate.audio : nil,
                estimatedFileSize: metadata.map { Int64((max(0, $0.duration) * Double(totalBitrate) / 8).rounded(.up)) },
                compatibility: outputFormat.detail
            )
        }

        if outputFormat.usesBundledFFmpeg {
            let bitrate = standardBitrates(for: preset)
            let totalBitrate = bitrate.video + (metadata?.hasAudio == true ? bitrate.audio : 0)
            return VideoOutputPreview(
                container: outputFormat.pathExtension.uppercased(),
                videoEncoding: preset == .passthrough ? "保持源视频编码" : "H.264（VideoToolbox）",
                audioEncoding: metadata?.hasAudio == true ? (preset == .passthrough ? "保持源音频编码" : "AAC") : "无音频轨道",
                dimensions: nil,
                framesPerSecond: nil,
                videoBitrate: preset == .passthrough ? metadata?.videoBitrate : bitrate.video,
                audioBitrate: preset == .passthrough ? nil : (metadata?.hasAudio == true ? bitrate.audio : nil),
                estimatedFileSize: preset == .passthrough ? metadata?.fileSize : metadata.map { Int64((max(0, $0.duration) * Double(totalBitrate) / 8).rounded(.up)) },
                compatibility: outputFormat.detail
            )
        }

        let bitrate = standardBitrates(for: preset)
        let totalBitrate = bitrate.video + (metadata?.hasAudio == true ? bitrate.audio : 0)
        return VideoOutputPreview(
            container: outputFormat.pathExtension.uppercased(),
            videoEncoding: preset == .passthrough ? "由 macOS 保持源编码" : "由 macOS 导出预设决定",
            audioEncoding: metadata?.hasAudio == true ? (preset == .passthrough ? "保持源音频编码" : "由 macOS 导出预设决定") : "无音频轨道",
            dimensions: nil,
            framesPerSecond: nil,
            videoBitrate: preset == .passthrough ? metadata?.videoBitrate : bitrate.video,
            audioBitrate: preset == .passthrough ? nil : (metadata?.hasAudio == true ? bitrate.audio : nil),
            estimatedFileSize: preset == .passthrough ? metadata?.fileSize : metadata.map { Int64((max(0, $0.duration) * Double(totalBitrate) / 8).rounded(.up)) },
            compatibility: outputFormat.detail
        )
    }

    private static func standardBitrates(for preset: VideoExportPreset) -> (video: Int, audio: Int) {
        switch preset {
        case .passthrough, .highQuality: return (12_000_000, 192_000)
        case .p1080: return (8_000_000, 192_000)
        case .p720: return (5_000_000, 160_000)
        case .smallerFile: return (2_000_000, 128_000)
        }
    }

    private static func webMBitrates(for preset: VideoExportPreset) -> (video: Int, audio: Int) {
        switch preset {
        case .passthrough, .highQuality: return (8_000_000, 160_000)
        case .p1080: return (6_000_000, 160_000)
        case .p720: return (4_000_000, 128_000)
        case .smallerFile: return (1_500_000, 96_000)
        }
    }

    private static func exportVideoWithoutMetadata(
        videoURL: URL,
        destinationURL: URL,
        preset: VideoExportPreset,
        timeRange: VideoTimeRange,
        sourceDuration: Double,
        ffmpegURL: URL?,
        collisionStrategy: OutputCollisionStrategy
    ) async throws -> MediaExportResult {
        let suffix = timeRange.start > 0.01 || abs(timeRange.end - sourceDuration) > 0.01 ? "_trimmed" : "_export"
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + suffix,
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-ss", ffmpegTime(timeRange.start),
            "-t", ffmpegTime(timeRange.end - timeRange.start),
            "-map", "0:v:0", "-map", "0:a?",
            "-map_metadata", "-1", "-map_chapters", "-1"
        ]
        arguments.append(contentsOf: reencodingArguments(for: preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能清理元数据并导出视频。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成已清理元数据的视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    private static func exportPlatformVideo(
        videoURL: URL,
        destinationURL: URL,
        platformPreset: PlatformExportPreset,
        timeRange: VideoTimeRange,
        sourceDuration: Double,
        removesMetadata: Bool,
        ffmpegURL: URL?,
        collisionStrategy: OutputCollisionStrategy
    ) async throws -> MediaExportResult {
        guard let outputSize = platformPreset.outputSize else {
            throw VideoToolboxError.exportFailed("请选择有效的平台导出预设。")
        }
        let suffix = timeRange.start > 0.01 || abs(timeRange.end - sourceDuration) > 0.01 ? "_platform_trimmed" : "_platform"
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + suffix,
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        let width = Int(outputSize.width)
        let height = Int(outputSize.height)
        let filter = "scale=\(width):\(height):force_original_aspect_ratio=decrease:force_divisible_by=2,pad=\(width):\(height):(ow-iw)/2:(oh-ih)/2:black,fps=\(platformPreset.framesPerSecond)"
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-ss", ffmpegTime(timeRange.start),
            "-t", ffmpegTime(timeRange.end - timeRange.start),
            "-map", "0:v:0", "-map", "0:a?",
            "-vf", filter,
            "-r", String(platformPreset.framesPerSecond),
            "-c:v", "h264_videotoolbox", "-b:v", String(platformPreset.videoBitrate),
            "-c:a", "aac", "-b:a", String(platformPreset.audioBitrate)
        ]
        if removesMetadata {
            arguments.append(contentsOf: ["-map_metadata", "-1", "-map_chapters", "-1"])
        }
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能按 \(platformPreset.rawValue) 导出视频。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成平台预设视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportVideo(
        videoURL: URL,
        destinationURL: URL,
        preset: VideoExportPreset,
        timeRange: VideoTimeRange,
        platformPreset: PlatformExportPreset = .none,
        removesMetadata: Bool = false,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds
        guard timeRange.start >= 0, timeRange.end > timeRange.start, timeRange.end <= duration + 0.01 else {
            throw VideoToolboxError.invalidTimeRange
        }
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw VideoToolboxError.missingVideoTrack }
        if platformPreset != .none {
            return try await exportPlatformVideo(
                videoURL: videoURL,
                destinationURL: destinationURL,
                platformPreset: platformPreset,
                timeRange: timeRange,
                sourceDuration: duration,
                removesMetadata: removesMetadata,
                ffmpegURL: ffmpegURL,
                collisionStrategy: collisionStrategy
            )
        }
        if removesMetadata {
            return try await exportVideoWithoutMetadata(
                videoURL: videoURL,
                destinationURL: destinationURL,
                preset: preset,
                timeRange: timeRange,
                sourceDuration: duration,
                ffmpegURL: ffmpegURL,
                collisionStrategy: collisionStrategy
            )
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: preset.avPresetName) else {
            throw VideoToolboxError.unsupportedPreset
        }

        let fileType = preferredVideoFileType(for: session)
        guard let fileType else { throw VideoToolboxError.unsupportedFileType }
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: timeRange.start, preferredTimescale: 600),
            end: CMTime(seconds: timeRange.end, preferredTimescale: 600)
        )
        session.shouldOptimizeForNetworkUse = true

        let suffix = timeRange.start > 0.01 || abs(timeRange.end - duration) > 0.01 ? "_trimmed" : "_export"
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + suffix,
            pathExtension: fileType == .mp4 ? "mp4" : "mov",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try await session.export(to: outputURL, as: fileType)
        return MediaExportResult(outputURL: outputURL)
    }

    static func convertVideo(
        videoURL: URL,
        destinationURL: URL,
        preset: VideoExportPreset,
        outputFormat: VideoOutputFormat,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let asset = AVURLAsset(url: videoURL)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw VideoToolboxError.missingVideoTrack }

        if outputFormat.usesBundledFFmpeg {
            return try await convertVideoWithBundledFFmpeg(
                videoURL: videoURL,
                destinationURL: destinationURL,
                preset: preset,
                outputFormat: outputFormat,
                ffmpegURL: ffmpegURL,
                collisionStrategy: collisionStrategy
            )
        }

        guard let session = AVAssetExportSession(asset: asset, presetName: preset.avPresetName) else {
            throw VideoToolboxError.unsupportedPreset
        }
        guard let fileType = outputFormat.avFileType,
              session.supportedFileTypes.contains(fileType) else {
            throw VideoToolboxError.unsupportedOutputFormat(outputFormat)
        }

        session.shouldOptimizeForNetworkUse = outputFormat == .mp4 || outputFormat == .m4v
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_converted",
            pathExtension: outputFormat.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try await session.export(to: outputURL, as: fileType)
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportWatermarkedVideo(
        videoURL: URL,
        destinationURL: URL,
        preset: VideoExportPreset,
        configuration: WatermarkConfiguration,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard preset != .passthrough else {
            throw VideoToolboxError.watermarkRequiresReencoding
        }
        guard (0 ... 1).contains(configuration.opacity) else {
            throw VideoToolboxError.invalidWatermarkSettings
        }

        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else {
            throw VideoToolboxError.missingVideoTrack
        }
        guard duration.seconds.isFinite, duration.seconds > 0 else {
            throw VideoToolboxError.cannotReadMetadata
        }
        guard let session = AVAssetExportSession(asset: asset, presetName: preset.avPresetName) else {
            throw VideoToolboxError.unsupportedPreset
        }
        guard let fileType = preferredVideoFileType(for: session) else {
            throw VideoToolboxError.unsupportedFileType
        }

        let videoComposition = try await watermarkComposition(
            videoTrack: videoTrack,
            duration: duration,
            configuration: configuration
        )
        session.videoComposition = videoComposition
        session.shouldOptimizeForNetworkUse = true

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_watermarked",
            pathExtension: fileType == .mp4 ? "mp4" : "mov",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try await session.export(to: outputURL, as: fileType)
        return MediaExportResult(outputURL: outputURL)
    }

    static func extractAudio(
        videoURL: URL,
        destinationURL: URL,
        format: AudioExportFormat = .m4a,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let asset = AVURLAsset(url: videoURL)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else { throw VideoToolboxError.missingAudioTrack }

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_audio",
            pathExtension: format.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        switch format {
        case .m4a:
            guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
                throw VideoToolboxError.unsupportedPreset
            }
            guard session.supportedFileTypes.contains(.m4a) else {
                throw VideoToolboxError.unsupportedAudioFormat(format)
            }
            try await session.export(to: outputURL, as: .m4a)
        case .mp3:
            try await exportMP3Audio(
                videoURL: videoURL,
                outputURL: outputURL,
                ffmpegURL: ffmpegURL
            )
        case .wav, .aiff, .caf:
            try await exportLinearPCMAudio(
                asset: asset,
                audioTrack: audioTrack,
                outputURL: outputURL,
                format: format
            )
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportGIF(
        videoURL: URL,
        destinationURL: URL,
        timeRange: VideoTimeRange,
        longEdge: Int,
        framesPerSecond: Double,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering,
        progress: @escaping @Sendable (Int, Int) async -> Void
    ) async throws -> MediaExportResult {
        guard longEdge > 0, (1 ... 30).contains(framesPerSecond) else {
            throw VideoToolboxError.invalidGIFSettings
        }

        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds
        guard timeRange.start >= 0, timeRange.end > timeRange.start, timeRange.end <= duration + 0.01 else {
            throw VideoToolboxError.invalidTimeRange
        }
        let tracks = try await asset.loadTracks(withMediaType: .video)
        guard !tracks.isEmpty else { throw VideoToolboxError.missingVideoTrack }

        let frameInterval = 1 / framesPerSecond
        let totalFrames = Int(ceil((timeRange.end - timeRange.start) * framesPerSecond))
        guard totalFrames > 0, totalFrames <= maximumGIFFrameCount else {
            throw VideoToolboxError.gifTooManyFrames(maximum: maximumGIFFrameCount)
        }

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_animated",
            pathExtension: "gif",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        guard let destination = CGImageDestinationCreateWithURL(
            outputURL as CFURL,
            UTType.gif.identifier as CFString,
            totalFrames,
            nil
        ) else {
            throw VideoToolboxError.cannotCreateGIF
        }

        let gifProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFLoopCount: 0
            ]
        ]
        CGImageDestinationSetProperties(destination, gifProperties as CFDictionary)

        let frameProperties: [CFString: Any] = [
            kCGImagePropertyGIFDictionary: [
                kCGImagePropertyGIFDelayTime: frameInterval,
                kCGImagePropertyGIFUnclampedDelayTime: frameInterval
            ]
        ]
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = .zero

        for index in 0 ..< totalFrames {
            try Task.checkCancellation()
            let seconds = min(timeRange.start + Double(index) * frameInterval, timeRange.end - 0.001)
            let image = try await image(
                from: generator,
                at: CMTime(seconds: seconds, preferredTimescale: 600)
            )
            let outputImage = try FrameImageScaler.resize(image, to: .longEdge(longEdge))
            CGImageDestinationAddImage(destination, outputImage, frameProperties as CFDictionary)
            await progress(index + 1, totalFrames)
        }

        guard CGImageDestinationFinalize(destination) else {
            throw VideoToolboxError.cannotWriteGIF(outputURL)
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func splitVideo(
        videoURL: URL,
        destinationURL: URL,
        segmentDuration: Double,
        preset: VideoExportPreset = .highQuality,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MultiMediaExportResult {
        guard segmentDuration > 0 else { throw VideoToolboxError.invalidSegmentDuration }
        _ = try await VideoInspector.metadata(for: videoURL)

        let outputDirectory = try availableOutputDirectory(
            named: videoURL.deletingPathExtension().lastPathComponent + "_segments",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        let outputPattern = outputDirectory.appendingPathComponent("segment_%03d.mp4").path
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-map", "0:v:0", "-map", "0:a?",
            "-f", "segment", "-segment_time", ffmpegTime(segmentDuration),
            "-reset_timestamps", "1",
            "-force_key_frames", "expr:gte(t,n_forced*\(ffmpegTime(segmentDuration)))"
        ]
        arguments.append(contentsOf: reencodingArguments(for: preset))
        arguments.append(outputPattern)
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能分割视频。"
        )

        let outputs = try FileManager.default.contentsOfDirectory(
            at: outputDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "mp4" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        guard !outputs.isEmpty else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成分割视频。")
        }
        return MultiMediaExportResult(outputURLs: outputs)
    }

    static func mergeVideos(
        videoURLs: [URL],
        destinationURL: URL,
        preset: VideoExportPreset = .highQuality,
        transition: VideoTransition = .none,
        transitionDuration: Double = 0.5,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard videoURLs.count >= 2 else { throw VideoToolboxError.mergeRequiresMultipleVideos }
        var sourceMetadata: [VideoMetadata] = []
        var outputFrameRate = 30.0
        for videoURL in videoURLs {
            let metadata = try await VideoInspector.metadata(for: videoURL)
            guard metadata.duration.isFinite, metadata.duration > 0 else {
                throw VideoToolboxError.exportFailed("存在无法读取有效时长的视频，无法合并。")
            }
            sourceMetadata.append(metadata)
            let asset = AVURLAsset(url: videoURL)
            if let videoTrack = try await asset.loadTracks(withMediaType: .video).first {
                outputFrameRate = max(outputFrameRate, Double(try await videoTrack.load(.nominalFrameRate)))
            }
        }
        let targetWidth = evenPixel(Int(sourceMetadata[0].pixelSize.width.rounded()))
        let targetHeight = evenPixel(Int(sourceMetadata[0].pixelSize.height.rounded()))
        guard targetWidth > 0, targetHeight > 0 else {
            throw VideoToolboxError.exportFailed("无法读取第一个视频的画面尺寸。")
        }
        if transition != .none {
            guard transitionDuration.isFinite, transitionDuration > 0,
                  sourceMetadata.allSatisfy({ $0.duration > transitionDuration }) else {
                throw VideoToolboxError.exportFailed("转场时长必须大于 0 秒，且短于每一段视频。")
            }
        }
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: "merged_video",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var filterParts: [String] = []
        for (index, metadata) in sourceMetadata.enumerated() {
            let duration = ffmpegTime(metadata.duration)
            filterParts.append("[\(index):v]scale=\(targetWidth):\(targetHeight):force_original_aspect_ratio=decrease:force_divisible_by=2,pad=\(targetWidth):\(targetHeight):(ow-iw)/2:(oh-ih),setsar=1,fps=\(ffmpegTime(outputFrameRate)),setpts=PTS-STARTPTS[v\(index)]")
            if metadata.hasAudio {
                filterParts.append("[\(index):a]aformat=sample_rates=48000:channel_layouts=stereo,apad,atrim=duration=\(duration),asetpts=PTS-STARTPTS[a\(index)]")
            } else {
                filterParts.append("anullsrc=r=48000:cl=stereo,atrim=duration=\(duration),asetpts=PTS-STARTPTS[a\(index)]")
            }
        }
        let videoOutputLabel: String
        let audioOutputLabel: String
        if let ffmpegTransition = transition.ffmpegName {
            var currentVideoLabel = "v0"
            var currentAudioLabel = "a0"
            var currentDuration = sourceMetadata[0].duration
            for index in 1 ..< sourceMetadata.count {
                let suffix = "merge\(index)"
                let offset = currentDuration - transitionDuration
                filterParts.append("[\(currentVideoLabel)][v\(index)]xfade=transition=\(ffmpegTransition):duration=\(ffmpegTime(transitionDuration)):offset=\(ffmpegTime(offset))[v\(suffix)]")
                filterParts.append("[\(currentAudioLabel)][a\(index)]acrossfade=d=\(ffmpegTime(transitionDuration)):c1=tri:c2=tri[a\(suffix)]")
                currentVideoLabel = "v\(suffix)"
                currentAudioLabel = "a\(suffix)"
                currentDuration += sourceMetadata[index].duration - transitionDuration
            }
            videoOutputLabel = currentVideoLabel
            audioOutputLabel = currentAudioLabel
        } else {
            let concatInputs = sourceMetadata.indices.map { "[v\($0)][a\($0)]" }.joined()
            filterParts.append("\(concatInputs)concat=n=\(sourceMetadata.count):v=1:a=1[vout][aout]")
            videoOutputLabel = "vout"
            audioOutputLabel = "aout"
        }
        var arguments = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n"]
        for videoURL in videoURLs {
            arguments.append(contentsOf: ["-i", videoURL.path])
        }
        arguments.append(contentsOf: [
            "-filter_complex", filterParts.joined(separator: ";"),
            "-map", "[\(videoOutputLabel)]", "-map", "[\(audioOutputLabel)]"
        ])
        arguments.append(contentsOf: reencodingArguments(for: preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能合并视频。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成合并视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportVideoWithIntroOutro(
        videoURL: URL,
        destinationURL: URL,
        configuration: IntroOutroConfiguration,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard configuration.introVideoURL != nil || configuration.outroVideoURL != nil else {
            throw VideoToolboxError.invalidIntroOutroSettings
        }
        for url in [configuration.introVideoURL, configuration.outroVideoURL].compactMap({ $0 }) {
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw VideoToolboxError.invalidIntroOutroSettings
            }
        }

        var sourceURLs: [URL] = []
        if let introVideoURL = configuration.introVideoURL {
            sourceURLs.append(introVideoURL)
        }
        sourceURLs.append(videoURL)
        if let outroVideoURL = configuration.outroVideoURL {
            sourceURLs.append(outroVideoURL)
        }

        var sourceMetadata: [VideoMetadata] = []
        for sourceURL in sourceURLs {
            let metadata = try await VideoInspector.metadata(for: sourceURL)
            guard metadata.duration.isFinite, metadata.duration > 0 else {
                throw VideoToolboxError.invalidIntroOutroSettings
            }
            sourceMetadata.append(metadata)
        }
        let mainIndex = configuration.introVideoURL == nil ? 0 : 1
        let mainMetadata = sourceMetadata[mainIndex]
        let targetWidth = evenPixel(Int(mainMetadata.pixelSize.width.rounded()))
        let targetHeight = evenPixel(Int(mainMetadata.pixelSize.height.rounded()))
        guard targetWidth > 0, targetHeight > 0 else {
            throw VideoToolboxError.invalidIntroOutroSettings
        }
        if configuration.transition != .none {
            guard configuration.transitionDuration.isFinite, configuration.transitionDuration > 0,
                  sourceMetadata.allSatisfy({ $0.duration > configuration.transitionDuration }) else {
                throw VideoToolboxError.invalidIntroOutroSettings
            }
        }

        let mainAsset = AVURLAsset(url: videoURL)
        guard let mainVideoTrack = try await mainAsset.loadTracks(withMediaType: .video).first else {
            throw VideoToolboxError.missingVideoTrack
        }
        let outputFrameRate = max(30, Double(try await mainVideoTrack.load(.nominalFrameRate)))

        var filterParts: [String] = []
        for (index, metadata) in sourceMetadata.enumerated() {
            let duration = ffmpegTime(metadata.duration)
            filterParts.append("[\(index):v]scale=\(targetWidth):\(targetHeight):force_original_aspect_ratio=decrease:force_divisible_by=2,pad=\(targetWidth):\(targetHeight):(ow-iw)/2:(oh-ih)/2,setsar=1,fps=\(ffmpegTime(outputFrameRate)),setpts=PTS-STARTPTS[v\(index)]")
            if metadata.hasAudio {
                filterParts.append("[\(index):a]aformat=sample_rates=48000:channel_layouts=stereo,apad,atrim=duration=\(duration),asetpts=PTS-STARTPTS[a\(index)]")
            } else {
                filterParts.append("anullsrc=r=48000:cl=stereo,atrim=duration=\(duration),asetpts=PTS-STARTPTS[a\(index)]")
            }
        }
        let videoOutputLabel: String
        let audioOutputLabel: String
        if let ffmpegTransition = configuration.transition.ffmpegName {
            var currentVideoLabel = "v0"
            var currentAudioLabel = "a0"
            var currentDuration = sourceMetadata[0].duration
            for index in 1 ..< sourceMetadata.count {
                let suffix = "introoutro\(index)"
                let offset = currentDuration - configuration.transitionDuration
                filterParts.append("[\(currentVideoLabel)][v\(index)]xfade=transition=\(ffmpegTransition):duration=\(ffmpegTime(configuration.transitionDuration)):offset=\(ffmpegTime(offset))[v\(suffix)]")
                filterParts.append("[\(currentAudioLabel)][a\(index)]acrossfade=d=\(ffmpegTime(configuration.transitionDuration)):c1=tri:c2=tri[a\(suffix)]")
                currentVideoLabel = "v\(suffix)"
                currentAudioLabel = "a\(suffix)"
                currentDuration += sourceMetadata[index].duration - configuration.transitionDuration
            }
            videoOutputLabel = currentVideoLabel
            audioOutputLabel = currentAudioLabel
        } else {
            let concatInputs = sourceMetadata.indices.map { "[v\($0)][a\($0)]" }.joined()
            filterParts.append("\(concatInputs)concat=n=\(sourceURLs.count):v=1:a=1[vout][aout]")
            videoOutputLabel = "vout"
            audioOutputLabel = "aout"
        }

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_intro_outro",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var arguments = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n"]
        for sourceURL in sourceURLs {
            arguments.append(contentsOf: ["-i", sourceURL.path])
        }
        arguments.append(contentsOf: [
            "-filter_complex", filterParts.joined(separator: ";"),
            "-map", "[\(videoOutputLabel)]",
            "-map", "[\(audioOutputLabel)]"
        ])
        arguments.append(contentsOf: reencodingArguments(for: configuration.preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能添加片头片尾。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成带片头片尾的视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportPrivacyMaskedVideo(
        videoURL: URL,
        destinationURL: URL,
        configuration: PrivacyMaskConfiguration,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let metadata = try await VideoInspector.metadata(for: videoURL)
        guard !configuration.regions.isEmpty else {
            throw VideoToolboxError.invalidPrivacyMaskSettings
        }
        let sourceWidth = evenPixel(Int(metadata.pixelSize.width.rounded()))
        let sourceHeight = evenPixel(Int(metadata.pixelSize.height.rounded()))
        guard sourceWidth > 0, sourceHeight > 0, metadata.duration.isFinite, metadata.duration > 0 else {
            throw VideoToolboxError.invalidPrivacyMaskSettings
        }

        var filterParts: [String] = []
        var currentLabel = "0:v"
        for (index, region) in configuration.regions.enumerated() {
            let coordinates = try privacyMaskCoordinates(
                for: region,
                sourceWidth: sourceWidth,
                sourceHeight: sourceHeight,
                duration: metadata.duration
            )
            let outputLabel = "privacy\(index)"
            let enable = privacyMaskEnableExpression(for: region)
            switch region.style {
            case .solid:
                filterParts.append("[\(currentLabel)]drawbox=x=\(coordinates.x):y=\(coordinates.y):w=\(coordinates.width):h=\(coordinates.height):color=0x\(region.solidColorHex)@1:t=fill\(enable)[\(outputLabel)]")
            case .pixelate:
                let reducedWidth = max(2, evenPixel(max(2, coordinates.width / 16)))
                let reducedHeight = max(2, evenPixel(max(2, coordinates.height / 16)))
                filterParts.append("[\(currentLabel)]split=2[privacymain\(index)][privacycrop\(index)]")
                filterParts.append("[privacycrop\(index)]crop=\(coordinates.width):\(coordinates.height):\(coordinates.x):\(coordinates.y),scale=\(reducedWidth):\(reducedHeight):flags=neighbor,scale=\(coordinates.width):\(coordinates.height):flags=neighbor[pixeleffect\(index)]")
                filterParts.append("[privacymain\(index)][pixeleffect\(index)]overlay=\(coordinates.x):\(coordinates.y)\(enable)[\(outputLabel)]")
            case .blur:
                filterParts.append("[\(currentLabel)]split=2[privacymain\(index)][privacycrop\(index)]")
                filterParts.append("[privacycrop\(index)]crop=\(coordinates.width):\(coordinates.height):\(coordinates.x):\(coordinates.y),gblur=sigma=20:steps=2[blureffect\(index)]")
                filterParts.append("[privacymain\(index)][blureffect\(index)]overlay=\(coordinates.x):\(coordinates.y)\(enable)[\(outputLabel)]")
            }
            currentLabel = outputLabel
        }

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_privacy_masked",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-filter_complex", filterParts.joined(separator: ";"),
            "-map", "[\(currentLabel)]",
            "-map", "0:a?"
        ]
        arguments.append(contentsOf: reencodingArguments(for: configuration.preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成隐私遮挡。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成隐私遮挡视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportTransformedVideo(
        videoURL: URL,
        destinationURL: URL,
        configuration: VideoTransformConfiguration,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let metadata = try await VideoInspector.metadata(for: videoURL)
        let filter = try transformFilter(metadata: metadata, configuration: configuration)
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_adjusted",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-map", "0:v:0", "-map", "0:a?"
        ]
        if !filter.isEmpty {
            arguments.append(contentsOf: ["-vf", filter])
        }
        arguments.append(contentsOf: reencodingArguments(for: configuration.preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成画面调整。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成调整后的视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportCanvasAdaptedVideo(
        videoURL: URL,
        destinationURL: URL,
        configuration: CanvasAdaptationConfiguration,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let metadata = try await VideoInspector.metadata(for: videoURL)
        let filter = try canvasAdaptationFilter(metadata: metadata, configuration: configuration)
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_canvas",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-filter_complex", filter,
            "-map", "[canvas_video]", "-map", "0:a?"
        ]
        arguments.append(contentsOf: reencodingArguments(for: configuration.preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成画布适配。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成画布适配后的视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportTimeAdjustedVideo(
        videoURL: URL,
        destinationURL: URL,
        configuration: TimeAudioConfiguration,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let metadata = try await VideoInspector.metadata(for: videoURL)
        let asset = AVURLAsset(url: videoURL)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else { throw VideoToolboxError.missingVideoTrack }
        let sourceFrameRate = try await videoTrack.load(.nominalFrameRate)
        let outputFrameRate = max(30, Double(sourceFrameRate))
        let speed = configuration.playbackSpeed
        guard speed.isFinite, (0.25 ... 2).contains(speed),
              configuration.freezeDuration.isFinite, configuration.freezeDuration >= 0,
              configuration.originalAudioVolume.isFinite, (0 ... 2).contains(configuration.originalAudioVolume),
              configuration.backgroundMusicVolume.isFinite, (0 ... 2).contains(configuration.backgroundMusicVolume),
              configuration.backgroundMusicStartTime.isFinite, configuration.backgroundMusicStartTime >= 0,
              configuration.backgroundMusicTrimStartTime.isFinite, configuration.backgroundMusicTrimStartTime >= 0,
              configuration.replacementAudioVolume.isFinite, (0 ... 2).contains(configuration.replacementAudioVolume),
              configuration.fadeInDuration.isFinite, configuration.fadeInDuration >= 0,
              configuration.fadeOutDuration.isFinite, configuration.fadeOutDuration >= 0 else {
            throw VideoToolboxError.invalidTimeAudioSettings
        }
        if let backgroundMusicURL = configuration.backgroundMusicURL,
           !FileManager.default.fileExists(atPath: backgroundMusicURL.path) {
            throw VideoToolboxError.invalidTimeAudioSettings
        }
        if let replacementAudioURL = configuration.replacementAudioURL,
           !FileManager.default.fileExists(atPath: replacementAudioURL.path) {
            throw VideoToolboxError.invalidTimeAudioSettings
        }
        for track in configuration.additionalAudioTracks {
            guard FileManager.default.fileExists(atPath: track.url.path),
                  track.startTime.isFinite, track.startTime >= 0,
                  track.trimStartTime.isFinite, track.trimStartTime >= 0,
                  track.trimEndTime.map({ $0.isFinite && $0 > track.trimStartTime }) ?? true,
                  track.volume.isFinite, (0 ... 2).contains(track.volume),
                  track.fadeInDuration.isFinite, track.fadeInDuration >= 0,
                  track.fadeOutDuration.isFinite, track.fadeOutDuration >= 0 else {
                throw VideoToolboxError.invalidTimeAudioSettings
            }
        }

        let adjustedDuration = metadata.duration / speed
        guard adjustedDuration.isFinite, adjustedDuration > 0 else {
            throw VideoToolboxError.invalidTimeAudioSettings
        }
        let freezeTime = configuration.freezeFrameTime
        if let freezeTime,
           (!freezeTime.isFinite || freezeTime < 0 || freezeTime >= adjustedDuration || configuration.freezeDuration <= 0) {
            throw VideoToolboxError.invalidTimeAudioSettings
        }
        let finalDuration = adjustedDuration + (freezeTime == nil ? 0 : configuration.freezeDuration)
        guard configuration.fadeInDuration <= finalDuration,
              configuration.fadeOutDuration <= finalDuration else {
            throw VideoToolboxError.invalidTimeAudioSettings
        }

        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_time_audio",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )

        var filterParts: [String] = []
        var videoChain = "[0:v]"
        if configuration.reversesVideo {
            videoChain += "reverse,setpts=PTS-STARTPTS,"
        } else {
            videoChain += "setpts=PTS-STARTPTS,"
        }
        videoChain += "setpts=PTS/\(ffmpegTime(speed)),fps=\(ffmpegTime(outputFrameRate))[vbase]"
        filterParts.append(videoChain)

        let videoOutputLabel: String
        if let freezeTime {
            let frameEnd = min(adjustedDuration, freezeTime + 0.1)
            filterParts.append("[vbase]split=3[vprein][vstillin][vpostin]")
            filterParts.append("[vprein]trim=duration=\(ffmpegTime(freezeTime)),setpts=PTS-STARTPTS[vpre]")
            filterParts.append("[vstillin]trim=start=\(ffmpegTime(freezeTime)):end=\(ffmpegTime(frameEnd)),setpts=PTS-STARTPTS,loop=loop=-1:size=1:start=0,trim=duration=\(ffmpegTime(configuration.freezeDuration)),setpts=PTS-STARTPTS[vstill]")
            filterParts.append("[vpostin]trim=start=\(ffmpegTime(freezeTime)),setpts=PTS-STARTPTS[vpost]")
            filterParts.append("[vpre][vstill][vpost]concat=n=3:v=1:a=0[vout]")
            videoOutputLabel = "vout"
        } else {
            videoOutputLabel = "vbase"
        }

        var originalAudioLabel: String?
        if metadata.hasAudio && !configuration.removeOriginalAudio {
            let audioPrefix = configuration.reversesVideo ? "[0:a]areverse," : "[0:a]"
            let tempo = atempoFilterChain(for: speed)
            filterParts.append("\(audioPrefix)\(tempo)aformat=sample_rates=48000:channel_layouts=stereo[abase]")
            if let freezeTime {
                filterParts.append("[abase]asplit=2[aprein][apostin]")
                filterParts.append("[aprein]atrim=duration=\(ffmpegTime(freezeTime)),asetpts=PTS-STARTPTS[apre]")
                filterParts.append("anullsrc=r=48000:cl=stereo,atrim=duration=\(ffmpegTime(configuration.freezeDuration)),asetpts=PTS-STARTPTS[asilence]")
                filterParts.append("[apostin]atrim=start=\(ffmpegTime(freezeTime)),asetpts=PTS-STARTPTS[apost]")
                filterParts.append("[apre][asilence][apost]concat=n=3:v=0:a=1,volume=\(ffmpegTime(configuration.originalAudioVolume))[aoriginal]")
            } else {
                filterParts.append("[abase]volume=\(ffmpegTime(configuration.originalAudioVolume))[aoriginal]")
            }
            originalAudioLabel = "aoriginal"
        }

        var arguments = ["-hide_banner", "-loglevel", "error", "-nostdin", "-n", "-i", videoURL.path]
        var externalTracks: [AudioOverlayTrack] = configuration.additionalAudioTracks
        if let backgroundMusicURL = configuration.backgroundMusicURL {
            externalTracks.insert(
                AudioOverlayTrack(
                    url: backgroundMusicURL,
                    startTime: configuration.backgroundMusicStartTime,
                    trimStartTime: configuration.backgroundMusicTrimStartTime,
                    trimEndTime: configuration.backgroundMusicTrimEndTime,
                    volume: configuration.backgroundMusicVolume,
                    loops: configuration.loopBackgroundMusic,
                    fadeInDuration: 0,
                    fadeOutDuration: 0
                ),
                at: 0
            )
        }
        if let replacementAudioURL = configuration.replacementAudioURL {
            externalTracks.insert(
                AudioOverlayTrack(
                    url: replacementAudioURL,
                    volume: configuration.replacementAudioVolume,
                    loops: false
                ),
                at: 0
            )
        }

        var mixLabels = originalAudioLabel.map { [$0] } ?? []
        if mixLabels.isEmpty, !externalTracks.isEmpty {
            // amix resets a single delayed input to zero. A silent timeline anchors
            // the mix so an overlay's requested start time remains audible as silence.
            filterParts.append("anullsrc=r=48000:cl=stereo,atrim=duration=\(ffmpegTime(finalDuration)),asetpts=PTS-STARTPTS[asilencebase]")
            mixLabels.append("asilencebase")
        }
        for (offset, track) in externalTracks.enumerated() {
            let inputIndex = offset + 1
            if track.loops {
                arguments.append(contentsOf: ["-stream_loop", "-1"])
            }
            arguments.append(contentsOf: ["-i", track.url.path])
            let remainingDuration = max(0.01, finalDuration - track.startTime)
            var filters = "[\(inputIndex):a]aformat=sample_rates=48000:channel_layouts=stereo,atrim=start=\(ffmpegTime(track.trimStartTime))"
            if let trimEndTime = track.trimEndTime {
                filters += ":end=\(ffmpegTime(trimEndTime))"
            }
            filters += ",asetpts=PTS-STARTPTS,volume=\(ffmpegTime(track.volume))"
            if track.fadeInDuration > 0 {
                filters += ",afade=t=in:st=0:d=\(ffmpegTime(min(track.fadeInDuration, remainingDuration)))"
            }
            if track.fadeOutDuration > 0 {
                let fadeOutStart = max(0, remainingDuration - track.fadeOutDuration)
                filters += ",afade=t=out:st=\(ffmpegTime(fadeOutStart)):d=\(ffmpegTime(min(track.fadeOutDuration, remainingDuration)))"
            }
            filters += ",apad,atrim=duration=\(ffmpegTime(remainingDuration))[aexternalcontent\(offset)]"
            filterParts.append(filters)
            if track.startTime > 0 {
                filterParts.append("anullsrc=r=48000:cl=stereo,atrim=duration=\(ffmpegTime(track.startTime)),asetpts=PTS-STARTPTS[aexternalsilence\(offset)]")
                filterParts.append("[aexternalsilence\(offset)][aexternalcontent\(offset)]concat=n=2:v=0:a=1,atrim=duration=\(ffmpegTime(finalDuration))[aexternal\(offset)]")
            } else {
                filterParts.append("[aexternalcontent\(offset)]atrim=duration=\(ffmpegTime(finalDuration))[aexternal\(offset)]")
            }
            mixLabels.append("aexternal\(offset)")
        }

        let mixedAudioLabel: String?
        switch mixLabels.count {
        case 0:
            mixedAudioLabel = nil
        case 1:
            mixedAudioLabel = mixLabels[0]
        default:
            let inputs = mixLabels.map { "[\($0)]" }.joined()
            filterParts.append("\(inputs)amix=inputs=\(mixLabels.count):duration=longest:normalize=0[amixed]")
            mixedAudioLabel = "amixed"
        }

        let audioOutputLabel: String?
        if let mixedAudioLabel, configuration.fadeInDuration > 0 || configuration.fadeOutDuration > 0 {
            var fades: [String] = []
            if configuration.fadeInDuration > 0 {
                fades.append("afade=t=in:st=0:d=\(ffmpegTime(configuration.fadeInDuration))")
            }
            if configuration.fadeOutDuration > 0 {
                let fadeOutStart = max(0, finalDuration - configuration.fadeOutDuration)
                fades.append("afade=t=out:st=\(ffmpegTime(fadeOutStart)):d=\(ffmpegTime(configuration.fadeOutDuration))")
            }
            filterParts.append("[\(mixedAudioLabel)]\(fades.joined(separator: ","))[aout]")
            audioOutputLabel = "aout"
        } else {
            audioOutputLabel = mixedAudioLabel
        }

        arguments.append(contentsOf: ["-filter_complex", filterParts.joined(separator: ";"), "-map", "[\(videoOutputLabel)]"])
        if let audioOutputLabel {
            arguments.append(contentsOf: ["-map", "[\(audioOutputLabel)]"])
        }
        arguments.append(contentsOf: reencodingArguments(for: configuration.preset))
        arguments.append(contentsOf: ["-movflags", "+faststart", outputURL.path])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成变速与音频处理。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成变速与音频处理后的视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func estimatedCompressedFileSize(
        duration: Double,
        profile: CompressionPreset,
        hasAudio: Bool
    ) -> Int64 {
        let totalBitrate = profile.videoBitrate + (hasAudio ? profile.audioBitrate : 0)
        return Int64((max(0, duration) * Double(totalBitrate) / 8).rounded(.up))
    }

    static func exportCompressedVideo(
        videoURL: URL,
        destinationURL: URL,
        profile: CompressionPreset,
        ffmpegURL: URL? = nil,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let metadata = try await VideoInspector.metadata(for: videoURL)
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_compressed",
            pathExtension: "mp4",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        let scaleFilter = resizeFilter(
            sourceSize: metadata.pixelSize,
            targetLongEdge: profile.maximumLongEdge,
            allowsUpscaling: false
        )
        var arguments = [
            "-hide_banner", "-loglevel", "error", "-nostdin", "-n",
            "-i", videoURL.path,
            "-map", "0:v:0", "-map", "0:a?"
        ]
        if let scaleFilter {
            arguments.append(contentsOf: ["-vf", scaleFilter])
        }
        arguments.append(contentsOf: [
            "-c:v", "h264_videotoolbox", "-b:v", "\(profile.videoBitrate)",
            "-c:a", "aac", "-b:a", "\(profile.audioBitrate)",
            "-movflags", "+faststart", outputURL.path
        ])
        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成视频压缩。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成压缩视频。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    static func burnSubtitles(
        videoURL: URL,
        destinationURL: URL,
        configuration: SubtitleBurnConfiguration,
        preset: VideoExportPreset = .highQuality,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard (12 ... 120).contains(configuration.fontSize), (0 ... 1).contains(configuration.opacity) else {
            throw VideoToolboxError.invalidSubtitleSettings
        }
        let cues = try subtitleCues(from: configuration.subtitleURL)
        guard !cues.isEmpty else { throw VideoToolboxError.noSubtitlesFound }

        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard let videoTrack = videoTracks.first else { throw VideoToolboxError.missingVideoTrack }
        guard let session = AVAssetExportSession(asset: asset, presetName: preset == .passthrough ? AVAssetExportPresetHighestQuality : preset.avPresetName) else {
            throw VideoToolboxError.unsupportedPreset
        }
        guard let fileType = preferredVideoFileType(for: session) else {
            throw VideoToolboxError.unsupportedFileType
        }
        session.videoComposition = try await subtitleComposition(
            videoTrack: videoTrack,
            duration: duration,
            cues: cues,
            configuration: configuration
        )
        session.shouldOptimizeForNetworkUse = true
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_subtitled",
            pathExtension: fileType == .mp4 ? "mp4" : "mov",
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try await session.export(to: outputURL, as: fileType)
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportCoverImage(
        videoURL: URL,
        destinationURL: URL,
        time: Double,
        longEdge: Int,
        imageFormat: FrameImageFormat,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds
        guard longEdge > 0, time >= 0, duration > 0 else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let selectedTime = min(time, max(0, duration - 0.001))
        let image = try await image(from: generator, at: CMTime(seconds: selectedTime, preferredTimescale: 600))
        let resized = try FrameImageScaler.resize(image, to: .longEdge(longEdge))
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_cover",
            pathExtension: imageFormat.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try writeImage(resized, to: outputURL, format: imageFormat)
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportEditedCoverImage(
        videoURL: URL,
        destinationURL: URL,
        configuration: CoverEditConfiguration,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard configuration.longEdge >= 320,
              configuration.time.isFinite,
              configuration.time >= 0,
              configuration.backgroundColorHex.range(of: "^[0-9A-Fa-f]{6}$", options: .regularExpression) != nil else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds
        guard duration > 0 else { throw VideoToolboxError.invalidThumbnailSettings }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let source = try await image(
            from: generator,
            at: CMTime(seconds: min(configuration.time, max(0, duration - 0.001)), preferredTimescale: 600)
        )
        let canvasSize = coverCanvasSize(longEdge: configuration.longEdge, aspect: configuration.aspect)
        guard let context = CGContext(
            data: nil,
            width: Int(canvasSize.width),
            height: Int(canvasSize.height),
            bitsPerComponent: 8,
            bytesPerRow: Int(canvasSize.width) * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let bounds = CGRect(origin: .zero, size: canvasSize)
        context.interpolationQuality = .high
        switch configuration.backgroundStyle {
        case .color:
            context.setFillColor(coverColor(hex: configuration.backgroundColorHex))
            context.fill(bounds)
        case .blur:
            let blurred = try blurredCoverBackground(from: source)
            context.draw(blurred, in: aspectFillRect(sourceSize: CGSize(width: blurred.width, height: blurred.height), container: bounds))
            context.setFillColor(CGColor(gray: 0, alpha: 0.18))
            context.fill(bounds)
        }
        context.draw(source, in: aspectFitRect(sourceSize: CGSize(width: source.width, height: source.height), container: bounds))

        let textBandHeight = canvasSize.height * 0.30
        context.setFillColor(CGColor(gray: 0, alpha: 0.38))
        context.fill(CGRect(x: 0, y: 0, width: canvasSize.width, height: textBandHeight))
        let padding = max(20, canvasSize.width * 0.06)
        drawCoverText(
            configuration.title,
            fontSize: max(24, canvasSize.width * 0.075),
            color: .white,
            at: CGPoint(x: padding, y: textBandHeight * 0.56),
            in: context
        )
        drawCoverText(
            configuration.subtitle,
            fontSize: max(16, canvasSize.width * 0.038),
            color: CGColor(gray: 0.92, alpha: 1),
            at: CGPoint(x: padding, y: textBandHeight * 0.22),
            in: context
        )
        if let logo = loadCoverImage(at: configuration.logoURL) {
            let rect = overlayRect(for: logo, in: bounds, atTop: true)
            context.draw(logo, in: rect)
        }
        if let watermark = loadCoverImage(at: configuration.imageWatermarkURL) {
            let rect = overlayRect(for: watermark, in: bounds, atTop: false)
            context.draw(watermark, in: rect)
        }
        guard let finalImage = context.makeImage() else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_cover_edited",
            pathExtension: configuration.imageFormat.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try writeImage(finalImage, to: outputURL, format: configuration.imageFormat)
        return MediaExportResult(outputURL: outputURL)
    }

    static func exportContactSheet(
        videoURL: URL,
        destinationURL: URL,
        configuration: ContactSheetConfiguration,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) async throws -> MediaExportResult {
        guard (1 ... 6).contains(configuration.rows),
              (1 ... 6).contains(configuration.columns),
              configuration.longEdge >= 320 else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds
        let metadata = try await VideoInspector.metadata(for: videoURL)
        let sourceWidth = max(1, Int(metadata.pixelSize.width.rounded()))
        let sourceHeight = max(1, Int(metadata.pixelSize.height.rounded()))
        let isLandscape = sourceWidth >= sourceHeight
        let tileWidth: Int
        let tileHeight: Int
        if isLandscape {
            tileWidth = max(1, configuration.longEdge / configuration.columns)
            tileHeight = max(1, Int((Double(tileWidth) * Double(sourceHeight) / Double(sourceWidth)).rounded()))
        } else {
            tileHeight = max(1, configuration.longEdge / configuration.rows)
            tileWidth = max(1, Int((Double(tileHeight) * Double(sourceWidth) / Double(sourceHeight)).rounded()))
        }
        let canvasWidth = tileWidth * configuration.columns
        let canvasHeight = tileHeight * configuration.rows
        guard let context = CGContext(
            data: nil,
            width: canvasWidth,
            height: canvasHeight,
            bitsPerComponent: 8,
            bytesPerRow: canvasWidth * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        context.setFillColor(CGColor(gray: 0.1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight))
        context.interpolationQuality = .high

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let count = configuration.rows * configuration.columns
        for index in 0 ..< count {
            let time = min(duration - 0.001, duration * (Double(index) + 0.5) / Double(count))
            let image = try await image(from: generator, at: CMTime(seconds: max(0, time), preferredTimescale: 600))
            let column = index % configuration.columns
            let row = configuration.rows - 1 - index / configuration.columns
            context.draw(
                image,
                in: CGRect(x: column * tileWidth, y: row * tileHeight, width: tileWidth, height: tileHeight)
            )
        }
        guard let image = context.makeImage() else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_contact_sheet",
            pathExtension: configuration.imageFormat.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try writeImage(image, to: outputURL, format: configuration.imageFormat)
        return MediaExportResult(outputURL: outputURL)
    }

    private static func availableOutputDirectory(
        named baseName: String,
        in destinationURL: URL,
        collisionStrategy: OutputCollisionStrategy
    ) throws -> URL {
        let fileManager = FileManager.default
        var candidate = destinationURL.appendingPathComponent(baseName, isDirectory: true)
        if collisionStrategy == .skipExisting, fileManager.fileExists(atPath: candidate.path) {
            throw VideoToolboxError.outputAlreadyExists(candidate)
        }
        var index = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = destinationURL.appendingPathComponent("\(baseName) \(index)", isDirectory: true)
            index += 1
        }
        return candidate
    }

    private static func ffmpegTime(_ seconds: Double) -> String {
        String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), seconds)
    }

    private static func ffconcatEscapedPath(_ path: String) -> String {
        path.replacingOccurrences(of: "'", with: "\\'")
    }

    private static func reencodingArguments(for preset: VideoExportPreset) -> [String] {
        switch preset {
        case .passthrough, .highQuality:
            return ["-c:v", "h264_videotoolbox", "-b:v", "12M", "-c:a", "aac", "-b:a", "192k"]
        case .p1080:
            return ["-c:v", "h264_videotoolbox", "-b:v", "8M", "-c:a", "aac", "-b:a", "192k"]
        case .p720:
            return ["-c:v", "h264_videotoolbox", "-b:v", "5M", "-c:a", "aac", "-b:a", "160k"]
        case .smallerFile:
            return ["-c:v", "h264_videotoolbox", "-b:v", "2M", "-c:a", "aac", "-b:a", "128k"]
        }
    }

    private static func atempoFilterChain(for speed: Double) -> String {
        var remaining = speed
        var filters: [String] = []
        while remaining > 2 {
            filters.append("atempo=2")
            remaining /= 2
        }
        while remaining < 0.5 {
            filters.append("atempo=0.5")
            remaining /= 0.5
        }
        if abs(remaining - 1) > 0.000_001 {
            filters.append("atempo=\(ffmpegTime(remaining))")
        }
        return filters.isEmpty ? "" : filters.joined(separator: ",") + ","
    }

    private static func privacyMaskCoordinates(
        for region: PrivacyMaskRegion,
        sourceWidth: Int,
        sourceHeight: Int,
        duration: Double
    ) throws -> (x: Int, y: Int, width: Int, height: Int) {
        guard region.x.isFinite, region.y.isFinite, region.width.isFinite, region.height.isFinite,
              region.x >= 0, region.y >= 0, region.width > 0, region.height > 0,
              region.x + region.width <= 1.000_001,
              region.y + region.height <= 1.000_001,
              region.solidColorHex.range(of: "^[0-9A-Fa-f]{6}$", options: .regularExpression) != nil else {
            throw VideoToolboxError.invalidPrivacyMaskSettings
        }
        if !region.appliesToEntireVideo {
            guard region.startTime.isFinite, region.endTime.isFinite,
                  region.startTime >= 0, region.endTime > region.startTime,
                  region.endTime <= duration + 0.001 else {
                throw VideoToolboxError.invalidPrivacyMaskSettings
            }
        }
        let x = evenPixel(Int((region.x * Double(sourceWidth)).rounded(.down)))
        let y = evenPixel(Int((region.y * Double(sourceHeight)).rounded(.down)))
        let width = evenPixel(Int((region.width * Double(sourceWidth)).rounded(.down)))
        let height = evenPixel(Int((region.height * Double(sourceHeight)).rounded(.down)))
        guard width >= 2, height >= 2, x >= 0, y >= 0,
              x + width <= sourceWidth, y + height <= sourceHeight else {
            throw VideoToolboxError.invalidPrivacyMaskSettings
        }
        return (x, y, width, height)
    }

    private static func privacyMaskEnableExpression(for region: PrivacyMaskRegion) -> String {
        guard !region.appliesToEntireVideo else { return "" }
        // Keep the end of a user-entered interval exclusive so adjacent ranges do not
        // overlap and a mask ending at 2 seconds is already absent after 2 seconds.
        return ":enable='gte(t,\(ffmpegTime(region.startTime)))*lt(t,\(ffmpegTime(region.endTime)))'"
    }

    private static func transformFilter(
        metadata: VideoMetadata,
        configuration: VideoTransformConfiguration
    ) throws -> String {
        var width = evenPixel(Int(metadata.pixelSize.width.rounded()))
        var height = evenPixel(Int(metadata.pixelSize.height.rounded()))
        guard width > 0, height > 0 else { throw VideoToolboxError.invalidTransformSettings }
        let aspectRatio: Double?
        switch configuration.cropAspect {
        case .custom:
            guard configuration.customAspectWidth > 0, configuration.customAspectHeight > 0 else {
                throw VideoToolboxError.invalidTransformSettings
            }
            aspectRatio = Double(configuration.customAspectWidth) / Double(configuration.customAspectHeight)
        default:
            aspectRatio = configuration.cropAspect.ratio
        }

        var filters: [String] = []
        if let aspectRatio, aspectRatio.isFinite, aspectRatio > 0 {
            let currentRatio = Double(width) / Double(height)
            if currentRatio > aspectRatio {
                let cropWidth = evenPixel(Int((Double(height) * aspectRatio).rounded(.down)))
                let x = evenPixel(max(0, (width - cropWidth) / 2))
                filters.append("crop=\(cropWidth):\(height):\(x):0")
                width = cropWidth
            } else if currentRatio < aspectRatio {
                let cropHeight = evenPixel(Int((Double(width) / aspectRatio).rounded(.down)))
                let y = evenPixel(max(0, (height - cropHeight) / 2))
                filters.append("crop=\(width):\(cropHeight):0:\(y)")
                height = cropHeight
            }
        }

        switch configuration.rotation {
        case .none:
            break
        case .clockwise90:
            filters.append("transpose=1")
            swap(&width, &height)
        case .upsideDown:
            filters.append("hflip,vflip")
        case .counterClockwise90:
            filters.append("transpose=2")
            swap(&width, &height)
        }
        if configuration.horizontalFlip {
            filters.append("hflip")
        }

        let targetLongEdge: Int?
        switch configuration.resizeOption {
        case .customLongEdge:
            guard configuration.customLongEdge > 0 else { throw VideoToolboxError.invalidTransformSettings }
            targetLongEdge = configuration.customLongEdge
        default:
            targetLongEdge = configuration.resizeOption.longEdge
        }
        if let targetLongEdge {
            let target = scaledSize(
                width: width,
                height: height,
                targetLongEdge: targetLongEdge,
                allowsUpscaling: true
            )
            filters.append("scale=\(target.width):\(target.height)")
        }
        return filters.joined(separator: ",")
    }

    private static func canvasAdaptationFilter(
        metadata: VideoMetadata,
        configuration: CanvasAdaptationConfiguration
    ) throws -> String {
        guard (0.25 ... 1.5).contains(configuration.contentScale),
              (-40 ... 40).contains(configuration.verticalOffsetPercent) else {
            throw VideoToolboxError.invalidCanvasSettings
        }
        let sourceWidth = evenPixel(Int(metadata.pixelSize.width.rounded()))
        let sourceHeight = evenPixel(Int(metadata.pixelSize.height.rounded()))
        guard sourceWidth > 0, sourceHeight > 0 else {
            throw VideoToolboxError.invalidCanvasSettings
        }
        let canvas = try canvasSize(
            sourceWidth: sourceWidth,
            sourceHeight: sourceHeight,
            aspect: configuration.aspect
        )
        let fitScale = min(
            Double(canvas.width) / Double(sourceWidth),
            Double(canvas.height) / Double(sourceHeight)
        )
        let foregroundWidth = evenPixel(Int((Double(sourceWidth) * fitScale * configuration.contentScale).rounded()))
        let foregroundHeight = evenPixel(Int((Double(sourceHeight) * fitScale * configuration.contentScale).rounded()))
        let x = (canvas.width - foregroundWidth) / 2
        let y = (canvas.height - foregroundHeight) / 2 + Int(
            (Double(canvas.height) * configuration.verticalOffsetPercent / 100).rounded()
        )
        let foreground = "[0:v]scale=\(foregroundWidth):\(foregroundHeight):flags=lanczos[foreground]"
        let background: String
        switch configuration.backgroundStyle {
        case .black:
            background = "color=c=black:s=\(canvas.width)x\(canvas.height)[background]"
        case .white:
            background = "color=c=white:s=\(canvas.width)x\(canvas.height)[background]"
        case .customColor:
            let hex = try normalizedHexColor(configuration.customBackgroundHex)
            background = "color=c=0x\(hex):s=\(canvas.width)x\(canvas.height)[background]"
        case .blur:
            background = "[0:v]scale=\(canvas.width):\(canvas.height):force_original_aspect_ratio=increase:flags=lanczos,crop=\(canvas.width):\(canvas.height),gblur=sigma=20:steps=2[background]"
        case .mirror:
            background = "[0:v]scale=\(canvas.width):\(canvas.height):force_original_aspect_ratio=increase:flags=lanczos,crop=\(canvas.width):\(canvas.height),hflip[background]"
        }
        return "\(background);\(foreground);[background][foreground]overlay=\(x):\(y):shortest=1[canvas_video]"
    }

    private static func canvasSize(
        sourceWidth: Int,
        sourceHeight: Int,
        aspect: CanvasAspect
    ) throws -> (width: Int, height: Int) {
        guard sourceWidth > 0, sourceHeight > 0 else { throw VideoToolboxError.invalidCanvasSettings }
        guard let ratio = aspect.ratio else { return (sourceWidth, sourceHeight) }
        guard ratio.isFinite, ratio > 0 else { throw VideoToolboxError.invalidCanvasSettings }
        let sourceLongEdge = max(sourceWidth, sourceHeight)
        if ratio >= 1 {
            return (
                sourceLongEdge,
                evenPixel(Int((Double(sourceLongEdge) / ratio).rounded()))
            )
        }
        return (
            evenPixel(Int((Double(sourceLongEdge) * ratio).rounded())),
            sourceLongEdge
        )
    }

    private static func normalizedHexColor(_ value: String) throws -> String {
        let normalized = value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        guard normalized.count == 6,
              normalized.allSatisfy({ $0.isHexDigit }) else {
            throw VideoToolboxError.invalidCanvasSettings
        }
        return normalized
    }

    private static func resizeFilter(
        sourceSize: CGSize,
        targetLongEdge: Int,
        allowsUpscaling: Bool
    ) -> String? {
        let width = evenPixel(Int(sourceSize.width.rounded()))
        let height = evenPixel(Int(sourceSize.height.rounded()))
        guard width > 0, height > 0, max(width, height) != targetLongEdge else { return nil }
        if !allowsUpscaling, max(width, height) <= targetLongEdge { return nil }
        let target = scaledSize(
            width: width,
            height: height,
            targetLongEdge: targetLongEdge,
            allowsUpscaling: allowsUpscaling
        )
        return "scale=\(target.width):\(target.height)"
    }

    private static func scaledSize(
        width: Int,
        height: Int,
        targetLongEdge: Int,
        allowsUpscaling: Bool
    ) -> (width: Int, height: Int) {
        let currentLongEdge = max(width, height)
        let scale = allowsUpscaling
            ? Double(targetLongEdge) / Double(currentLongEdge)
            : min(1, Double(targetLongEdge) / Double(currentLongEdge))
        return (
            evenPixel(Int((Double(width) * scale).rounded())),
            evenPixel(Int((Double(height) * scale).rounded()))
        )
    }

    private static func evenPixel(_ value: Int) -> Int {
        max(2, value - value % 2)
    }

    private static func subtitleCues(from url: URL) throws -> [SubtitleCue] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            throw VideoToolboxError.invalidSubtitleFile(url)
        }
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return normalized.components(separatedBy: "\n\n").compactMap { block in
            let lines = block.components(separatedBy: "\n")
            guard let timeIndex = lines.firstIndex(where: { $0.contains("-->") }) else { return nil }
            let parts = lines[timeIndex].components(separatedBy: "-->")
            guard parts.count == 2,
                  let start = subtitleTime(parts[0]),
                  let end = subtitleTime(parts[1]),
                  end > start else {
                return nil
            }
            let subtitleText = lines.dropFirst(timeIndex + 1)
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !subtitleText.isEmpty else { return nil }
            return SubtitleCue(start: start, end: end, text: subtitleText)
        }
    }

    private static func subtitleTime(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        let parts = normalized.split(separator: ":")
        guard parts.count == 3,
              let hours = Double(parts[0]),
              let minutes = Double(parts[1]),
              let seconds = Double(parts[2]) else {
            return nil
        }
        return hours * 3600 + minutes * 60 + seconds
    }

    private static func subtitleComposition(
        videoTrack: AVAssetTrack,
        duration: CMTime,
        cues: [SubtitleCue],
        configuration: SubtitleBurnConfiguration
    ) async throws -> AVMutableVideoComposition {
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
        guard renderSize.width > 0, renderSize.height > 0 else {
            throw VideoToolboxError.cannotCreateVideoComposition
        }
        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]

        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize
        composition.frameDuration = CMTime(value: 1, timescale: 30)
        composition.instructions = [instruction]
        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = parentLayer.bounds
        parentLayer.addSublayer(videoLayer)

        let fontSize = CGFloat(configuration.fontSize)
        let horizontalMargin = max(24, renderSize.width * 0.07)
        let verticalMargin = max(24, renderSize.height * 0.06)
        for cue in cues where cue.start < duration.seconds {
            let renderedText = try renderedTextImage(
                text: cue.text.replacingOccurrences(of: "\n", with: " "),
                fontSize: fontSize,
                maximumWidth: renderSize.width - horizontalMargin * 2
            )
            let layer = CALayer()
            layer.contents = renderedText.image
            layer.contentsGravity = .resize
            layer.contentsScale = 1
            layer.opacity = 0
            let y: CGFloat
            switch configuration.position {
            case .bottom: y = verticalMargin
            case .center: y = (renderSize.height - renderedText.size.height) / 2
            case .top: y = renderSize.height - renderedText.size.height - verticalMargin
            }
            layer.frame = CGRect(
                x: (renderSize.width - renderedText.size.width) / 2,
                y: y,
                width: renderedText.size.width,
                height: renderedText.size.height
            )
            let visibleDuration = max(0.05, min(cue.end, duration.seconds) - cue.start)
            let fadeDuration = min(0.12, visibleDuration / 3)
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [0, configuration.opacity, configuration.opacity, 0]
            animation.keyTimes = [
                0,
                NSNumber(value: fadeDuration / visibleDuration),
                NSNumber(value: 1 - fadeDuration / visibleDuration),
                1
            ]
            animation.beginTime = AVCoreAnimationBeginTimeAtZero + cue.start
            animation.duration = visibleDuration
            animation.fillMode = .both
            animation.isRemovedOnCompletion = false
            layer.add(animation, forKey: "subtitle-\(cue.start)")
            parentLayer.addSublayer(layer)
        }
        composition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )
        return composition
    }

    private static func writeImage(_ image: CGImage, to url: URL, format: FrameImageFormat) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw VideoToolboxError.cannotWriteImage(format, url)
        }
        CGImageDestinationAddImage(destination, image, format.destinationProperties as CFDictionary?)
        guard CGImageDestinationFinalize(destination) else {
            throw VideoToolboxError.cannotWriteImage(format, url)
        }
    }

    private static func coverCanvasSize(longEdge: Int, aspect: CoverCanvasAspect) -> CGSize {
        let ratio = aspect.ratio
        if ratio >= 1 {
            return CGSize(width: longEdge, height: max(1, Int((CGFloat(longEdge) / ratio).rounded())))
        }
        return CGSize(width: max(1, Int((CGFloat(longEdge) * ratio).rounded())), height: longEdge)
    }

    private static func coverColor(hex: String) -> CGColor {
        let value = UInt64(hex, radix: 16) ?? 0
        return CGColor(
            red: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }

    private static func aspectFitRect(sourceSize: CGSize, container: CGRect) -> CGRect {
        guard sourceSize.width > 0, sourceSize.height > 0 else { return container }
        let scale = min(container.width / sourceSize.width, container.height / sourceSize.height)
        let size = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        return CGRect(
            x: container.midX - size.width / 2,
            y: container.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    private static func aspectFillRect(sourceSize: CGSize, container: CGRect) -> CGRect {
        guard sourceSize.width > 0, sourceSize.height > 0 else { return container }
        let scale = max(container.width / sourceSize.width, container.height / sourceSize.height)
        let size = CGSize(width: sourceSize.width * scale, height: sourceSize.height * scale)
        return CGRect(
            x: container.midX - size.width / 2,
            y: container.midY - size.height / 2,
            width: size.width,
            height: size.height
        )
    }

    private static func blurredCoverBackground(from image: CGImage) throws -> CGImage {
        let input = CIImage(cgImage: image).clampedToExtent()
        guard let filter = CIFilter(name: "CIGaussianBlur") else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(24, forKey: kCIInputRadiusKey)
        guard let output = filter.outputImage?.cropped(to: CGRect(x: 0, y: 0, width: image.width, height: image.height)),
              let blurred = CIContext(options: [.cacheIntermediates: false]).createCGImage(output, from: output.extent) else {
            throw VideoToolboxError.invalidThumbnailSettings
        }
        return blurred
    }

    private static func drawCoverText(
        _ rawText: String,
        fontSize: CGFloat,
        color: CGColor,
        at point: CGPoint,
        in context: CGContext
    ) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, fontSize, nil)
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
                NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color
            ]
        )
        context.saveGState()
        context.textMatrix = .identity
        context.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(attributed), context)
        context.restoreGState()
    }

    private static func loadCoverImage(at url: URL?) -> CGImage? {
        guard let url,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private static func overlayRect(for image: CGImage, in bounds: CGRect, atTop: Bool) -> CGRect {
        let maximumWidth = bounds.width * 0.20
        let maximumHeight = bounds.height * 0.16
        let scale = min(maximumWidth / CGFloat(image.width), maximumHeight / CGFloat(image.height), 1)
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        let margin = max(12, bounds.width * 0.035)
        return CGRect(
            x: bounds.maxX - margin - size.width,
            y: atTop ? bounds.maxY - margin - size.height : margin,
            width: size.width,
            height: size.height
        )
    }

    private static func preferredVideoFileType(for session: AVAssetExportSession) -> AVFileType? {
        if session.supportedFileTypes.contains(.mp4) {
            return .mp4
        }
        if session.supportedFileTypes.contains(.mov) {
            return .mov
        }
        return nil
    }

    private static func image(
        from generator: AVAssetImageGenerator,
        at requestedTime: CMTime
    ) async throws -> CGImage {
        try await withCheckedThrowingContinuation { continuation in
            generator.generateCGImageAsynchronously(for: requestedTime) { image, _, error in
                if let image {
                    continuation.resume(returning: image)
                } else {
                    continuation.resume(throwing: error ?? FrameExtractionError.cannotCreateImage)
                }
            }
        }
    }

    private static func watermarkComposition(
        videoTrack: AVAssetTrack,
        duration: CMTime,
        configuration: WatermarkConfiguration
    ) async throws -> AVMutableVideoComposition {
        let naturalSize = try await videoTrack.load(.naturalSize)
        let preferredTransform = try await videoTrack.load(.preferredTransform)
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let renderSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
        guard renderSize.width > 0, renderSize.height > 0 else {
            throw VideoToolboxError.cannotCreateVideoComposition
        }

        let instruction = AVMutableVideoCompositionInstruction()
        instruction.timeRange = CMTimeRange(start: .zero, duration: duration)
        let layerInstruction = AVMutableVideoCompositionLayerInstruction(assetTrack: videoTrack)
        layerInstruction.setTransform(preferredTransform, at: .zero)
        instruction.layerInstructions = [layerInstruction]

        let composition = AVMutableVideoComposition()
        composition.renderSize = renderSize
        composition.frameDuration = CMTime(value: 1, timescale: 30)
        composition.instructions = [instruction]

        let parentLayer = CALayer()
        parentLayer.frame = CGRect(origin: .zero, size: renderSize)
        let videoLayer = CALayer()
        videoLayer.frame = parentLayer.bounds
        parentLayer.addSublayer(videoLayer)

        let watermarkLayer = try watermarkLayer(for: configuration, renderSize: renderSize)
        parentLayer.addSublayer(watermarkLayer)
        composition.animationTool = AVVideoCompositionCoreAnimationTool(
            postProcessingAsVideoLayer: videoLayer,
            in: parentLayer
        )
        return composition
    }

    private static func exportLinearPCMAudio(
        asset: AVAsset,
        audioTrack: AVAssetTrack,
        outputURL: URL,
        format: AudioExportFormat
    ) async throws {
        let settings = try await linearPCMSettings(for: audioTrack, format: format)
        let reader = try AVAssetReader(asset: asset)
        let readerOutput = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: settings)
        guard reader.canAdd(readerOutput) else {
            throw VideoToolboxError.unsupportedAudioFormat(format)
        }
        reader.add(readerOutput)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: format.fileType)
        let writerInput = AVAssetWriterInput(mediaType: .audio, outputSettings: settings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else {
            throw VideoToolboxError.unsupportedAudioFormat(format)
        }
        writer.add(writerInput)

        var completed = false
        defer {
            if !completed {
                reader.cancelReading()
                writer.cancelWriting()
                try? FileManager.default.removeItem(at: outputURL)
            }
        }

        guard reader.startReading() else {
            throw VideoToolboxError.audioTranscodingFailed(reader.error?.localizedDescription ?? "无法读取源音频。")
        }
        guard writer.startWriting() else {
            throw VideoToolboxError.audioTranscodingFailed(writer.error?.localizedDescription ?? "无法创建音频文件。")
        }
        writer.startSession(atSourceTime: .zero)

        while reader.status == .reading {
            if writerInput.isReadyForMoreMediaData {
                guard let sampleBuffer = readerOutput.copyNextSampleBuffer() else { break }
                guard writerInput.append(sampleBuffer) else {
                    throw VideoToolboxError.audioTranscodingFailed(writer.error?.localizedDescription ?? "无法写入音频采样。")
                }
            } else {
                try await Task.sleep(nanoseconds: 1_000_000)
            }
        }
        guard reader.status != .failed else {
            throw VideoToolboxError.audioTranscodingFailed(reader.error?.localizedDescription ?? "读取音频时发生错误。")
        }

        writerInput.markAsFinished()
        await withCheckedContinuation { continuation in
            writer.finishWriting {
                continuation.resume()
            }
        }
        guard writer.status == .completed else {
            throw VideoToolboxError.audioTranscodingFailed(writer.error?.localizedDescription ?? "写入音频时发生错误。")
        }
        completed = true
    }

    private static func exportMP3Audio(
        videoURL: URL,
        outputURL: URL,
        ffmpegURL: URL?
    ) async throws {
        try runBundledFFmpeg(
            arguments: [
            "-hide_banner",
            "-loglevel", "error",
            "-nostdin",
            "-n",
            "-i", videoURL.path,
            "-map", "0:a:0",
            "-vn",
            "-c:a", "libmp3lame",
            "-b:a", "192k",
            outputURL.path
            ],
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能完成 MP3 编码。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成 MP3 文件。")
        }
    }

    private static func convertVideoWithBundledFFmpeg(
        videoURL: URL,
        destinationURL: URL,
        preset: VideoExportPreset,
        outputFormat: VideoOutputFormat,
        ffmpegURL: URL?,
        collisionStrategy: OutputCollisionStrategy
    ) async throws -> MediaExportResult {
        guard let muxerName = outputFormat.ffmpegMuxerName else {
            throw VideoToolboxError.unsupportedOutputFormat(outputFormat)
        }
        let outputURL = try OutputFileLocator.availableFileURL(
            baseName: videoURL.deletingPathExtension().lastPathComponent + "_converted",
            pathExtension: outputFormat.pathExtension,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )

        var arguments = [
            "-hide_banner",
            "-loglevel", "error",
            "-nostdin",
            "-n",
            "-i", videoURL.path,
            "-map", "0:v:0",
            "-map", "0:a?"
        ]
        if outputFormat == .webm {
            arguments.append(contentsOf: webMEncodingArguments(for: preset))
        } else {
            arguments.append(contentsOf: bundledVideoEncodingArguments(for: preset))
        }
        arguments.append(contentsOf: ["-f", muxerName, outputURL.path])

        try runBundledFFmpeg(
            arguments: arguments,
            ffmpegURL: ffmpegURL,
            failureDescription: "内置 FFmpeg 未能导出 \(outputFormat.rawValue)。"
        )
        guard FileManager.default.fileExists(atPath: outputURL.path) else {
            throw VideoToolboxError.ffmpegProcessingFailed("内置 FFmpeg 未生成 \(outputFormat.rawValue) 文件。")
        }
        return MediaExportResult(outputURL: outputURL)
    }

    private static func bundledVideoEncodingArguments(for preset: VideoExportPreset) -> [String] {
        switch preset {
        case .passthrough:
            return ["-c", "copy"]
        case .highQuality:
            return ["-c:v", "h264_videotoolbox", "-b:v", "12M", "-c:a", "aac", "-b:a", "192k"]
        case .p1080:
            return [
                "-vf", "scale=1920:1080:force_original_aspect_ratio=decrease:force_divisible_by=2",
                "-c:v", "h264_videotoolbox", "-b:v", "8M", "-c:a", "aac", "-b:a", "192k"
            ]
        case .p720:
            return [
                "-vf", "scale=1280:720:force_original_aspect_ratio=decrease:force_divisible_by=2",
                "-c:v", "h264_videotoolbox", "-b:v", "5M", "-c:a", "aac", "-b:a", "160k"
            ]
        case .smallerFile:
            return ["-c:v", "h264_videotoolbox", "-b:v", "2M", "-c:a", "aac", "-b:a", "128k"]
        }
    }

    private static func webMEncodingArguments(for preset: VideoExportPreset) -> [String] {
        let videoBitrate: String
        let audioBitrate: String
        switch preset {
        case .passthrough, .highQuality:
            videoBitrate = "8M"
            audioBitrate = "160k"
        case .p1080:
            videoBitrate = "6M"
            audioBitrate = "160k"
        case .p720:
            videoBitrate = "4M"
            audioBitrate = "128k"
        case .smallerFile:
            videoBitrate = "1.5M"
            audioBitrate = "96k"
        }
        var arguments = ["-c:v", "libvpx-vp9", "-b:v", videoBitrate, "-row-mt", "1", "-deadline", "good", "-strict", "-2", "-c:a", "opus", "-b:a", audioBitrate]
        switch preset {
        case .p1080:
            arguments.insert(contentsOf: ["-vf", "scale=1920:1080:force_original_aspect_ratio=decrease:force_divisible_by=2"], at: 0)
        case .p720:
            arguments.insert(contentsOf: ["-vf", "scale=1280:720:force_original_aspect_ratio=decrease:force_divisible_by=2"], at: 0)
        default:
            break
        }
        return arguments
    }

    private static func runBundledFFmpeg(
        arguments: [String],
        ffmpegURL: URL?,
        failureDescription: String
    ) throws {
        let bundledURL = ffmpegURL ?? Bundle.main.resourceURL?
            .appendingPathComponent("FFmpeg/ffmpeg", isDirectory: false)
        guard let executableURL = bundledURL,
              FileManager.default.isExecutableFile(atPath: executableURL.path) else {
            throw VideoToolboxError.missingBundledFFmpeg
        }

        let process = Process()
        let standardError = Pipe()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardError = standardError

        do {
            try process.run()
        } catch {
            throw VideoToolboxError.ffmpegProcessingFailed(error.localizedDescription)
        }
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let data = standardError.fileHandleForReading.readDataToEndOfFile()
            let message = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw VideoToolboxError.ffmpegProcessingFailed(
                message?.isEmpty == false ? message! : failureDescription
            )
        }
    }

    private static func linearPCMSettings(
        for audioTrack: AVAssetTrack,
        format: AudioExportFormat
    ) async throws -> [String: Any] {
        let descriptions = try await audioTrack.load(.formatDescriptions)
        guard let formatDescription = descriptions.first,
              let streamDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription)?.pointee,
              streamDescription.mSampleRate > 0,
              streamDescription.mChannelsPerFrame > 0 else {
            throw VideoToolboxError.audioTranscodingFailed("无法读取源音频的采样率或声道数。")
        }

        return [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: streamDescription.mSampleRate,
            AVNumberOfChannelsKey: Int(streamDescription.mChannelsPerFrame),
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: format == .aiff,
            AVLinearPCMIsNonInterleaved: false
        ]
    }

    private static func watermarkLayer(
        for configuration: WatermarkConfiguration,
        renderSize: CGSize
    ) throws -> CALayer {
        let layer: CALayer
        let layerSize: CGSize

        switch configuration.content {
        case .text(let text, let fontSize):
            let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedText.isEmpty, (8 ... 240).contains(fontSize) else {
                throw VideoToolboxError.invalidWatermarkSettings
            }
            let renderedText = try renderedTextImage(
                text: trimmedText,
                fontSize: CGFloat(fontSize),
                maximumWidth: renderSize.width * 0.8
            )
            let imageLayer = CALayer()
            imageLayer.contents = renderedText.image
            imageLayer.contentsGravity = .resize
            imageLayer.contentsScale = 1
            layerSize = renderedText.size
            layer = imageLayer

        case .image(let url, let widthFraction):
            guard (0.05 ... 0.8).contains(widthFraction),
                  let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw VideoToolboxError.cannotReadWatermarkImage(url)
            }
            let width = renderSize.width * widthFraction
            let height = width * CGFloat(image.height) / CGFloat(image.width)
            let imageLayer = CALayer()
            imageLayer.contents = image
            imageLayer.contentsGravity = .resizeAspect
            imageLayer.contentsScale = 1
            layerSize = CGSize(width: width, height: height)
            layer = imageLayer
        }

        layer.frame = watermarkFrame(
            layerSize: layerSize,
            renderSize: renderSize,
            position: configuration.position
        )
        layer.opacity = Float(configuration.opacity)
        return layer
    }

    private static func renderedTextImage(
        text: String,
        fontSize: CGFloat,
        maximumWidth: CGFloat
    ) throws -> (image: CGImage, size: CGSize) {
        let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, fontSize, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        let bounds = CTLineGetBoundsWithOptions(line, [.useGlyphPathBounds, .useOpticalBounds])
        let padding = max(4, ceil(fontSize * 0.18))
        let textWidth = max(1, ceil(bounds.width))
        let textHeight = max(fontSize, ceil(bounds.height))
        let imageSize = CGSize(
            width: min(maximumWidth, textWidth + padding * 2),
            height: textHeight + padding * 2
        )
        let width = Int(ceil(imageSize.width))
        let height = Int(ceil(imageSize.height))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw VideoToolboxError.invalidWatermarkSettings
        }
        context.clear(CGRect(origin: .zero, size: imageSize))
        context.textMatrix = .identity
        context.textPosition = CGPoint(x: padding, y: padding - bounds.origin.y)
        CTLineDraw(line, context)
        guard let image = context.makeImage() else {
            throw VideoToolboxError.invalidWatermarkSettings
        }
        return (image, imageSize)
    }

    private static func watermarkFrame(
        layerSize: CGSize,
        renderSize: CGSize,
        position: WatermarkPosition
    ) -> CGRect {
        let margin = min(max(16, min(renderSize.width, renderSize.height) * 0.04), 48)
        let x: CGFloat
        let y: CGFloat

        switch position {
        case .topLeft, .left, .bottomLeft:
            x = margin
        case .top, .center, .bottom:
            x = (renderSize.width - layerSize.width) / 2
        case .topRight, .right, .bottomRight:
            x = renderSize.width - layerSize.width - margin
        }

        switch position {
        case .bottomLeft, .bottom, .bottomRight:
            y = margin
        case .left, .center, .right:
            y = (renderSize.height - layerSize.height) / 2
        case .topLeft, .top, .topRight:
            y = renderSize.height - layerSize.height - margin
        }

        return CGRect(x: max(margin, x), y: max(margin, y), width: layerSize.width, height: layerSize.height)
    }
}

enum OutputFileLocator {
    @TaskLocal static var namingContext: OutputNamingContext?

    static func availableFileURL(
        baseName: String,
        pathExtension: String,
        in destinationURL: URL,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering
    ) throws -> URL {
        let fileManager = FileManager.default
        let decoratedBaseName = outputBaseName(from: baseName)
        var index = 1
        var candidate = destinationURL.appendingPathComponent("\(decoratedBaseName).\(pathExtension)")
        if collisionStrategy == .skipExisting, fileManager.fileExists(atPath: candidate.path) {
            throw VideoToolboxError.outputAlreadyExists(candidate)
        }
        while fileManager.fileExists(atPath: candidate.path) {
            index += 1
            candidate = destinationURL.appendingPathComponent("\(decoratedBaseName) \(index).\(pathExtension)")
        }
        return candidate
    }

    static func outputBaseName(from baseName: String) -> String {
        guard let context = namingContext else { return baseName }
        let configuration = context.configuration
        var parts: [String] = []
        if let prefix = sanitizedNamePart(configuration.prefix) {
            parts.append(prefix)
        }
        if configuration.includesOriginalFileName {
            parts.append(baseName)
        }
        if configuration.includesDate {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyyMMdd"
            parts.append(formatter.string(from: context.date))
        }
        if configuration.includesSequence {
            let digits = min(max(configuration.sequenceDigits, 1), 6)
            parts.append(String(format: "%0\(digits)d", context.sequence(for: baseName)))
        }
        if let suffix = sanitizedNamePart(configuration.suffix) {
            parts.append(suffix)
        }
        return parts.isEmpty ? "export" : parts.joined(separator: "_")
    }

    private static func sanitizedNamePart(_ value: String) -> String? {
        let invalid = CharacterSet(charactersIn: "/\\:\u{0}")
        let sanitized = value
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return sanitized.isEmpty ? nil : sanitized
    }
}

enum OutputFileStatistics {
    static func totalByteCount(for urls: [URL]) -> Int64 {
        urls.reduce(0) { partialResult, url in
            partialResult + byteCount(at: url)
        }
    }

    private static func byteCount(at url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isDirectory == true {
            let options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles, .skipsPackageDescendants]
            guard let enumerator = FileManager.default.enumerator(
                at: url,
                includingPropertiesForKeys: Array(keys),
                options: options
            ) else { return 0 }
            return enumerator.compactMap { $0 as? URL }.reduce(0) { total, childURL in
                guard let childValues = try? childURL.resourceValues(forKeys: keys),
                      childValues.isDirectory != true else { return total }
                return total + Int64(childValues.fileSize ?? 0)
            }
        }
        return Int64(values.fileSize ?? 0)
    }
}
