import AppKit
import AVKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications

struct QueuedVideo: Identifiable, Hashable, Sendable {
    let url: URL

    var id: String { url.resolvingSymlinksInPath().path }
}

struct MetadataOutcome: Sendable {
    let metadata: VideoMetadata?
    let errorMessage: String?
}

struct BatchOutcome: Sendable {
    let resultURLs: [URL]
    let failures: [String]
    let wasCancelled: Bool

    init(resultURLs: [URL], failures: [String], wasCancelled: Bool = false) {
        self.resultURLs = resultURLs
        self.failures = failures
        self.wasCancelled = wasCancelled
    }
}

struct BatchSummary: Equatable {
    let successfulCount: Int
    let failedCount: Int
    let totalBytes: Int64
    let wasCancelled: Bool
    let outputDirectory: URL?
}

private final class BatchCancellation: @unchecked Sendable {
    private let lock = NSLock()
    private var isRequested = false

    func request() {
        lock.lock()
        defer { lock.unlock() }
        isRequested = true
    }

    func requested() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return isRequested
    }

    func reset() {
        lock.lock()
        defer { lock.unlock() }
        isRequested = false
    }
}

private let batchCancellation = BatchCancellation()

private struct QueueDropDelegate: DropDelegate {
    let moveToTarget: () -> Void
    let finish: () -> Void

    func dropEntered(info: DropInfo) {
        moveToTarget()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        finish()
        return true
    }
}

@MainActor
private final class VideoPreviewState: ObservableObject {
    @Published private(set) var player: AVPlayer?
    @Published private(set) var currentTime = 0.0

    private var timeObserver: Any?

    func load(url: URL?) {
        tearDownCurrentPlayer()
        guard let url else { return }

        let player = AVPlayer(url: url)
        self.player = player
        timeObserver = player.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] time in
            Task { @MainActor in
                self?.currentTime = max(0, time.seconds.isFinite ? time.seconds : 0)
            }
        }
    }

    func seek(to seconds: Double) {
        let time = max(0, seconds)
        player?.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = time
    }

    func togglePlayback() {
        guard let player else { return }
        if player.timeControlStatus == .playing {
            player.pause()
        } else {
            player.play()
        }
    }

    func unload() {
        tearDownCurrentPlayer()
    }

    private func tearDownCurrentPlayer() {
        if let timeObserver, let player {
            player.removeTimeObserver(timeObserver)
        }
        timeObserver = nil
        player?.pause()
        player = nil
        currentTime = 0
    }

}

private struct VideoTrimTimeline: View {
    @Binding var start: Double
    @Binding var end: Double

    let duration: Double
    let currentTime: Double
    let isEnabled: Bool
    let onSeek: (Double) -> Void

    @State private var startDragOrigin: Double?
    @State private var endDragOrigin: Double?

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let height = max(38, proxy.size.height)
            let normalizedStart = position(for: start, in: width)
            let normalizedEnd = position(for: end, in: width)
            let playbackPosition = position(for: currentTime, in: width)

            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.10))

                ForEach(1 ..< 5, id: \.self) { tick in
                    Rectangle()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 1, height: 10)
                        .offset(x: width * Double(tick) / 5)
                }

                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.accentColor.opacity(isEnabled ? 0.45 : 0.20))
                    .frame(width: max(0, normalizedEnd - normalizedStart), height: height)
                    .offset(x: normalizedStart)

                Rectangle()
                    .fill(Color.white.opacity(0.95))
                    .frame(width: 2, height: height + 8)
                    .shadow(color: .black.opacity(0.22), radius: 1)
                    .offset(x: min(width - 2, max(0, playbackPosition)))

                trimHandle(at: normalizedStart, isStart: true, width: width, height: height)
                trimHandle(at: normalizedEnd, isStart: false, width: width, height: height)
            }
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.58)
        }
        .frame(height: 38)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("视频裁剪时间轴")
        .accessibilityValue("开始 \(formattedTime(start))，结束 \(formattedTime(end))")
    }

    @ViewBuilder
    private func trimHandle(at x: CGFloat, isStart: Bool, width: CGFloat, height: CGFloat) -> some View {
        Circle()
            .fill(isEnabled ? Color.accentColor : Color.secondary)
            .frame(width: 16, height: 16)
            .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 2))
            .shadow(color: .black.opacity(0.18), radius: 1)
            .offset(x: min(width - 16, max(0, x - 8)))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard isEnabled else { return }
                        if isStart {
                            if startDragOrigin == nil { startDragOrigin = start }
                            start = clamped((startDragOrigin ?? start) + Double(value.translation.width / width) * duration, upperBound: max(0, end - minimumGap))
                        } else {
                            if endDragOrigin == nil { endDragOrigin = end }
                            end = clamped((endDragOrigin ?? end) + Double(value.translation.width / width) * duration, lowerBound: min(duration, start + minimumGap))
                        }
                    }
                    .onEnded { _ in
                        if isStart {
                            startDragOrigin = nil
                            onSeek(start)
                        } else {
                            endDragOrigin = nil
                            onSeek(end)
                        }
                    }
            )
            .accessibilityLabel(isStart ? "裁剪开始时间" : "裁剪结束时间")
    }

    private var minimumGap: Double { min(0.1, max(0.001, duration)) }

    private func position(for value: Double, in width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, value / duration))) * width
    }

    private func clamped(_ value: Double, lowerBound: Double = 0, upperBound: Double? = nil) -> Double {
        min(upperBound ?? duration, max(lowerBound, value))
    }

    private func formattedTime(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds % 3600) / 60, totalSeconds % 60)
    }
}

private struct PrivacyMaskEditor: View {
    @Binding var regions: [PrivacyMaskRegion]
    @Binding var selectedRegionID: UUID?
    let onCreate: (CGPoint, CGPoint) -> Void

    @State private var creationStart: CGPoint?
    @State private var creationCurrent: CGPoint?
    @State private var moveOrigins: [UUID: PrivacyMaskRegion] = [:]
    @State private var resizeOrigins: [UUID: PrivacyMaskRegion] = [:]

    var body: some View {
        GeometryReader { proxy in
            let canvasSize = CGSize(width: max(1, proxy.size.width), height: max(1, proxy.size.height))
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(creationGesture(in: canvasSize))

                ForEach(regions.indices, id: \.self) { index in
                    let region = $regions[index]
                    let value = region.wrappedValue
                    let frame = frame(for: value, in: canvasSize)
                    let isSelected = value.id == selectedRegionID
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(maskColor(for: value.style).opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .stroke(maskColor(for: value.style), lineWidth: isSelected ? 3 : 1.5)
                        )
                        .overlay(alignment: .topLeading) {
                            Text(value.style.rawValue)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 3)
                                .background(maskColor(for: value.style), in: Capsule())
                                .padding(5)
                        }
                        .frame(width: frame.width, height: frame.height)
                        .position(x: frame.midX, y: frame.midY)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            selectedRegionID = value.id
                        }
                        .gesture(moveGesture(for: region, in: canvasSize))

                    if isSelected {
                        Circle()
                            .fill(Color.white)
                            .frame(width: 14, height: 14)
                            .overlay(Circle().stroke(maskColor(for: value.style), lineWidth: 3))
                            .position(x: frame.maxX, y: frame.maxY)
                            .gesture(resizeGesture(for: region, in: canvasSize))
                            .accessibilityLabel("调整遮挡区域大小")
                    }
                }

                if let creationStart, let creationCurrent {
                    let preview = normalizedFrame(from: creationStart, to: creationCurrent, in: canvasSize)
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                        .frame(width: preview.width, height: preview.height)
                        .position(x: preview.midX, y: preview.midY)
                        .allowsHitTesting(false)
                }
            }
            .clipped()
        }
        .accessibilityLabel("隐私遮挡预览画布")
    }

    private func creationGesture(in canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                if creationStart == nil { creationStart = value.startLocation }
                creationCurrent = value.location
            }
            .onEnded { value in
                guard let creationStart else { return }
                let start = normalized(value: creationStart, in: canvasSize)
                let end = normalized(value: value.location, in: canvasSize)
                onCreate(start, end)
                self.creationStart = nil
                creationCurrent = nil
            }
    }

    private func moveGesture(for region: Binding<PrivacyMaskRegion>, in canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let id = region.wrappedValue.id
                if moveOrigins[id] == nil { moveOrigins[id] = region.wrappedValue }
                guard let origin = moveOrigins[id] else { return }
                let width = origin.width
                let height = origin.height
                region.wrappedValue.x = min(1 - width, max(0, origin.x + Double(value.translation.width / canvasSize.width)))
                region.wrappedValue.y = min(1 - height, max(0, origin.y + Double(value.translation.height / canvasSize.height)))
                selectedRegionID = id
            }
            .onEnded { _ in
                moveOrigins[region.wrappedValue.id] = nil
            }
    }

    private func resizeGesture(for region: Binding<PrivacyMaskRegion>, in canvasSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let id = region.wrappedValue.id
                if resizeOrigins[id] == nil { resizeOrigins[id] = region.wrappedValue }
                guard let origin = resizeOrigins[id] else { return }
                region.wrappedValue.width = min(1 - origin.x, max(0.02, origin.width + Double(value.translation.width / canvasSize.width)))
                region.wrappedValue.height = min(1 - origin.y, max(0.02, origin.height + Double(value.translation.height / canvasSize.height)))
            }
            .onEnded { _ in
                resizeOrigins[region.wrappedValue.id] = nil
            }
    }

    private func frame(for region: PrivacyMaskRegion, in canvasSize: CGSize) -> CGRect {
        CGRect(
            x: CGFloat(region.x) * canvasSize.width,
            y: CGFloat(region.y) * canvasSize.height,
            width: CGFloat(region.width) * canvasSize.width,
            height: CGFloat(region.height) * canvasSize.height
        )
    }

    private func normalizedFrame(from start: CGPoint, to end: CGPoint, in canvasSize: CGSize) -> CGRect {
        let minimumX = min(start.x, end.x)
        let minimumY = min(start.y, end.y)
        return CGRect(x: minimumX, y: minimumY, width: abs(end.x - start.x), height: abs(end.y - start.y))
            .intersection(CGRect(origin: .zero, size: canvasSize))
    }

    private func normalized(value: CGPoint, in canvasSize: CGSize) -> CGPoint {
        CGPoint(
            x: min(1, max(0, value.x / canvasSize.width)),
            y: min(1, max(0, value.y / canvasSize.height))
        )
    }

    private func maskColor(for style: PrivacyMaskStyle) -> Color {
        switch style {
        case .pixelate: return .orange
        case .blur: return .purple
        case .solid: return .red
        }
    }
}

private struct PrivacyMaskTimeline: View {
    let regions: [PrivacyMaskRegion]
    let selectedRegionID: UUID?
    let duration: Double
    let currentTime: Double

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(0.10))
                ForEach(Array(regions.enumerated()), id: \.element.id) { index, region in
                    let start = region.appliesToEntireVideo ? 0 : region.startTime
                    let end = region.appliesToEntireVideo ? duration : region.endTime
                    let x = position(for: start, in: width)
                    let endX = position(for: end, in: width)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(timelineColor(for: region.style).opacity(region.id == selectedRegionID ? 0.85 : 0.42))
                        .frame(width: max(2, endX - x), height: 7)
                        .offset(x: x, y: CGFloat(index % 3 - 1) * 9)
                }
                Rectangle()
                    .fill(Color.white.opacity(0.95))
                    .frame(width: 2, height: 38)
                    .offset(x: min(width - 2, max(0, position(for: currentTime, in: width))))
            }
        }
        .frame(height: 38)
        .accessibilityLabel("遮挡区域生效时间轴")
    }

    private func position(for time: Double, in width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, time / duration))) * width
    }

    private func timelineColor(for style: PrivacyMaskStyle) -> Color {
        switch style {
        case .pixelate: return .orange
        case .blur: return .purple
        case .solid: return .red
        }
    }
}

private struct WindowAccessor: NSViewRepresentable {
    let onWindowAvailable: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        notifyWindow(for: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        notifyWindow(for: nsView)
    }

    private func notifyWindow(for view: NSView) {
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            onWindowAvailable(window)
        }
    }
}

@MainActor
private final class SettingsWindowController {
    static let shared = SettingsWindowController()

    private var window: NSWindow?

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let controller = NSHostingController(rootView: SettingsView())
        let window = NSWindow(contentViewController: controller)
        window.title = "设置"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 620, height: 440))
        window.isReleasedWhenClosed = false
        window.center()
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

enum ToolboxTool: String, CaseIterable, Identifiable {
    case frames = "抽帧"
    case videoExport = "裁剪与压缩"
    case splitMerge = "分割与合并"
    case transform = "画面调整"
    case canvas = "画布适配"
    case compression = "压缩与预估"
    case conversion = "格式转换"
    case subtitles = "字幕烧录"
    case thumbnails = "封面与缩略图"
    case watermark = "添加水印"
    case gif = "转 GIF"
    case audio = "提取音频"
    case timeAudio = "变速与音频"
    case introOutro = "片头片尾"
    case privacyMask = "隐私遮挡"

    var id: Self { self }
}

enum WatermarkSource: String, CaseIterable, Identifiable {
    case text = "文字水印"
    case image = "图片水印"

    var id: Self { self }
}

enum SplitMergeMode: String, CaseIterable, Identifiable {
    case split = "按时长分割"
    case merge = "按队列顺序合并"

    var id: Self { self }
}

enum ThumbnailMode: String, CaseIterable, Identifiable {
    case cover = "封面编辑"
    case contactSheet = "九宫格缩略图"

    var id: Self { self }
}

actor BatchProgressReporter {
    private let handler: @MainActor @Sendable (Int, Int, String, Int?, Int?) -> Void

    init(handler: @escaping @MainActor @Sendable (Int, Int, String, Int?, Int?) -> Void) {
        self.handler = handler
    }

    func report(
        videoIndex: Int,
        totalVideos: Int,
        name: String,
        completedFrames: Int? = nil,
        totalFrames: Int? = nil
    ) async {
        await handler(videoIndex, totalVideos, name, completedFrames, totalFrames)
    }
}

@MainActor
final class VideoToolboxViewModel: ObservableObject {
    private static let lastDestinationPathKey = "lastDestinationPath"
    private let settings: AppSettings
    private var processingActivity: NSObjectProtocol?
    private var draggingQueueID: String?
    private var historyReexportPreviousCollisionStrategy: OutputCollisionStrategy?
    private var mergeDurationRequestID = UUID()

    @Published private(set) var queue: [QueuedVideo] = []
    @Published private(set) var selectedQueueID: String?
    @Published var destinationURL: URL?
    @Published var selectedTool: ToolboxTool = .frames
    @Published var interval = 1.0
    @Published var resolutionOption: ResolutionOption = .original
    @Published var customLongEdge = 3840
    @Published var frameImageFormat: FrameImageFormat = .png
    @Published var exportPreset: VideoExportPreset = .highQuality
    @Published var conversionFormat: VideoOutputFormat = .mp4
    @Published var platformExportPreset: PlatformExportPreset = .none
    @Published var splitMergeMode: SplitMergeMode = .split
    @Published var splitDuration = 60.0
    @Published var mergeTransition: VideoTransition = .none
    @Published var mergeTransitionDuration = 0.5
    @Published var transformCropAspect: VideoCropAspect = .original
    @Published var transformCustomAspectWidth = 16
    @Published var transformCustomAspectHeight = 9
    @Published var transformRotation: VideoRotation = .none
    @Published var transformHorizontalFlip = false
    @Published var transformResizeOption: VideoResizeOption = .original
    @Published var transformCustomLongEdge = 1920
    @Published var canvasAspect: CanvasAspect = .portrait
    @Published var canvasBackgroundStyle: CanvasBackgroundStyle = .blur
    @Published var canvasCustomBackgroundColor = Color.black
    @Published var canvasContentScale = 1.0
    @Published var canvasVerticalOffsetPercent = 0.0
    @Published var compressionProfile: CompressionPreset = .social
    @Published var subtitleURL: URL?
    @Published var subtitleFontSize = 42.0
    @Published var subtitlePosition: SubtitlePosition = .bottom
    @Published var subtitleOpacity = 1.0
    @Published var thumbnailMode: ThumbnailMode = .cover
    @Published var coverTime = 0.0
    @Published var coverAspect: CoverCanvasAspect = .landscape
    @Published var coverBackgroundStyle: CoverBackgroundStyle = .blur
    @Published var coverBackgroundColor = Color.black
    @Published var coverTitle = ""
    @Published var coverSubtitle = ""
    @Published var coverLogoURL: URL?
    @Published var coverImageWatermarkURL: URL?
    @Published var thumbnailLongEdge = 1280
    @Published var thumbnailImageFormat: FrameImageFormat = .png
    @Published var contactSheetRows = 3
    @Published var contactSheetColumns = 3
    @Published var audioFormat: AudioExportFormat = .m4a
    @Published var exportEntireVideo = true
    @Published var removeMetadataOnExport = false
    @Published var trimStart = 0.0
    @Published var trimEnd = 0.0
    @Published var gifLongEdge = 960
    @Published var gifFramesPerSecond = 10.0
    @Published var watermarkSource: WatermarkSource = .text
    @Published var watermarkText = "视频工具箱"
    @Published var watermarkFontSize = 42.0
    @Published var watermarkImageURL: URL?
    @Published var watermarkImageWidthPercent = 25.0
    @Published var watermarkOpacity = 0.7
    @Published var watermarkPosition: WatermarkPosition = .bottomRight
    @Published var timeAudioSpeed: VideoPlaybackSpeed = .normal
    @Published var timeAudioReverse = false
    @Published var timeAudioFreezeEnabled = false
    @Published var timeAudioFreezeTime = 0.0
    @Published var timeAudioFreezeDuration = 1.0
    @Published var originalAudioVolume = 1.0
    @Published var removeOriginalAudio = false
    @Published var replacementAudioURL: URL?
    @Published var replacementAudioVolume = 1.0
    @Published var backgroundMusicURL: URL?
    @Published var backgroundMusicVolume = 0.35
    @Published var loopBackgroundMusic = true
    @Published var backgroundMusicStartTime = 0.0
    @Published var backgroundMusicTrimStartTime = 0.0
    @Published var backgroundMusicTrimEndTime: Double?
    @Published var additionalAudioTracks: [AudioOverlayTrack] = []
    @Published var audioFadeInDuration = 0.0
    @Published var audioFadeOutDuration = 0.0
    @Published var introVideoURL: URL?
    @Published var outroVideoURL: URL?
    @Published var introOutroTransition: VideoTransition = .none
    @Published var introOutroTransitionDuration = 0.5
    @Published var privacyRegions: [PrivacyMaskRegion] = [PrivacyMaskRegion()]
    @Published var selectedPrivacyMaskID: UUID?
    @Published private(set) var metadata: VideoMetadata?
    @Published private(set) var isInspecting = false
    @Published private(set) var isProcessing = false
    @Published private(set) var isCancellationRequested = false
    @Published private(set) var currentVideoIndex = 0
    @Published private(set) var totalVideos = 0
    @Published private(set) var completedFrames = 0
    @Published private(set) var totalFrames = 0
    @Published private(set) var statusMessage = "添加一个或多个视频，并选择保存目录后开始处理。"
    @Published private(set) var isError = false
    @Published private(set) var resultURLs: [URL] = []
    @Published private(set) var failureMessages: [String] = []
    @Published private(set) var lastBatchSummary: BatchSummary?
    @Published private(set) var mergeEstimatedDuration: Double?

    init(settings: AppSettings) {
        self.settings = settings
        selectedPrivacyMaskID = privacyRegions.first?.id
        applyDefaultTaskOptions()
        restoreDestinationFromSettings()
    }

    func applyDefaultTaskOptions() {
        frameImageFormat = settings.defaultFrameImageFormat
        resolutionOption = settings.defaultResolutionOption
        customLongEdge = settings.defaultCustomLongEdge
        conversionFormat = settings.defaultConversionFormat
        exportPreset = settings.defaultVideoExportPreset
    }

    func refreshDestinationFromSettings() {
        guard queue.isEmpty, !isProcessing else { return }
        restoreDestinationFromSettings()
    }

    private func restoreDestinationFromSettings() {
        if settings.saveLocationBehavior == .fixedFolder {
            guard let url = settings.fixedDestinationURL else {
                destinationURL = nil
                statusMessage = "请在设置中选择有效的固定保存目录。"
                return
            }
            destinationURL = url
            statusMessage = "已使用固定保存位置：\(url.path)"
            return
        }
        guard settings.saveLocationBehavior == .rememberLast,
              let path = UserDefaults.standard.string(forKey: Self.lastDestinationPathKey) else {
            destinationURL = nil
            return
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else {
            return
        }
        destinationURL = URL(fileURLWithPath: path, isDirectory: true)
        statusMessage = "已恢复上次保存位置：\(path)"
    }

    var selectedVideo: QueuedVideo? {
        queue.first { $0.id == selectedQueueID }
    }

    var progress: Double {
        guard totalFrames > 0 else { return 0 }
        return Double(completedFrames) / Double(totalFrames)
    }

    var queueCountDescription: String {
        "\(queue.count) 个视频"
    }

    func refreshMergeEstimatedDuration() {
        let videoURLs = queue.map(\.url)
        let transition = mergeTransition
        let transitionDuration = mergeTransitionDuration
        let requestID = UUID()
        mergeDurationRequestID = requestID
        guard videoURLs.count >= 2,
              transition == .none || (transitionDuration.isFinite && transitionDuration > 0) else {
            mergeEstimatedDuration = nil
            return
        }
        Task { [weak self] in
            var durations: [Double] = []
            for videoURL in videoURLs {
                guard let metadata = try? await VideoInspector.metadata(for: videoURL),
                      metadata.duration.isFinite,
                      metadata.duration > 0 else {
                    guard self?.mergeDurationRequestID == requestID else { return }
                    self?.mergeEstimatedDuration = nil
                    return
                }
                durations.append(metadata.duration)
            }
            guard self?.mergeDurationRequestID == requestID else { return }
            let overlap = transition == .none ? 0 : Double(durations.count - 1) * transitionDuration
            self?.mergeEstimatedDuration = max(0, durations.reduce(0, +) - overlap)
        }
    }

    var canStartSelectedTool: Bool {
        !queue.isEmpty && destinationURL != nil && !isProcessing && !isInspecting
    }

    var actionTitle: String {
        let prefix: String
        switch selectedTool {
        case .frames: prefix = "批量抽帧"
        case .videoExport: prefix = "批量导出视频"
        case .splitMerge:
            prefix = splitMergeMode == .split ? "批量分割视频" : "合并队列视频"
        case .transform: prefix = "批量调整画面"
        case .canvas: prefix = "批量适配画布"
        case .compression: prefix = "批量压缩视频"
        case .conversion: prefix = "批量转换格式"
        case .subtitles: prefix = "批量烧录字幕"
        case .thumbnails:
            prefix = thumbnailMode == .cover ? "批量编辑封面" : "批量生成缩略图"
        case .watermark: prefix = "批量添加水印"
        case .gif: prefix = "批量转 GIF"
        case .audio: prefix = "批量导出 \(audioFormat.rawValue)"
        case .timeAudio: prefix = "批量处理变速与音频"
        case .introOutro: prefix = "批量添加片头片尾"
        case .privacyMask: prefix = "批量应用隐私遮挡"
        }
        return "\(prefix)（\(queue.count)）"
    }

    var outputResolution: OutputResolution? {
        switch resolutionOption {
        case .original:
            return .original
        case .twoTimes:
            return .multiplier(2)
        case .fourTimes:
            return .multiplier(4)
        case .customLongEdge:
            guard customLongEdge > 0 else { return nil }
            return .longEdge(customLongEdge)
        }
    }

    var savedProcessingTemplates: [ProcessingTemplate] {
        settings.processingTemplates
    }

    var processingHistory: [ProcessingHistoryRecord] {
        settings.processingHistory
    }

    var builtInProcessingTemplates: [ProcessingTemplate] {
        [
            ProcessingTemplate(
                id: UUID(uuidString: "7A12D68A-ABF5-42B1-908D-BEFE6CE9029A")!,
                name: "社交平台 1080P",
                values: [
                    "selectedTool": ToolboxTool.compression.rawValue,
                    "compressionProfile": CompressionPreset.social.rawValue
                ]
            ),
            ProcessingTemplate(
                id: UUID(uuidString: "A2F6621E-4BD8-4E2E-A0AF-68FF20D6C3A0")!,
                name: "消息快速发送",
                values: [
                    "selectedTool": ToolboxTool.compression.rawValue,
                    "compressionProfile": CompressionPreset.message.rawValue
                ]
            ),
            ProcessingTemplate(
                id: UUID(uuidString: "D1FE3676-275D-4741-923C-7B921666C2CF")!,
                name: "高清 PNG 抽帧",
                values: [
                    "selectedTool": ToolboxTool.frames.rawValue,
                    "interval": "1",
                    "frameImageFormat": FrameImageFormat.png.rawValue,
                    "resolutionOption": ResolutionOption.original.rawValue
                ]
            ),
            ProcessingTemplate(
                id: UUID(uuidString: "93BBEAB1-16B9-49AF-89B9-624248B100C4")!,
                name: "竖屏模糊背景",
                values: [
                    "selectedTool": ToolboxTool.canvas.rawValue,
                    "canvasAspect": CanvasAspect.portrait.rawValue,
                    "canvasBackgroundStyle": CanvasBackgroundStyle.blur.rawValue,
                    "canvasContentScale": "1",
                    "canvasVerticalOffsetPercent": "0"
                ]
            ),
            ProcessingTemplate(
                id: UUID(uuidString: "5F67C197-210D-4A7E-B4AB-C65C8314F071")!,
                name: "慢动作淡入淡出",
                values: [
                    "selectedTool": ToolboxTool.timeAudio.rawValue,
                    "timeAudioSpeed": String(VideoPlaybackSpeed.half.rawValue),
                    "timeAudioReverse": "false",
                    "timeAudioFreezeEnabled": "false",
                    "originalAudioVolume": "1",
                    "audioFadeInDuration": "0.5",
                    "audioFadeOutDuration": "0.5"
                ]
            )
        ]
    }

    func saveCurrentConfigurationAsTemplate() {
        guard !isProcessing else { return }
        let alert = NSAlert()
        alert.messageText = "保存处理模板"
        alert.informativeText = "模板会保存当前工具与处理参数，不会保存处理队列或输出目录。"
        alert.addButton(withTitle: "保存")
        alert.addButton(withTitle: "取消")
        let nameField = NSTextField(string: "我的\(selectedTool.rawValue)模板")
        nameField.frame = NSRect(x: 0, y: 0, width: 280, height: 24)
        alert.accessoryView = nameField
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        let name = nameField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            showError("模板名称不能为空。")
            return
        }
        settings.saveProcessingTemplate(name: name, values: currentTemplateValues)
        statusMessage = "已保存处理模板：\(name)"
        isError = false
    }

    func applyProcessingTemplate(_ template: ProcessingTemplate) {
        guard !isProcessing else { return }
        let values = template.values
        if let rawValue = values["selectedTool"], let value = ToolboxTool(rawValue: rawValue) {
            selectedTool = value
        }
        if let rawValue = values["frameImageFormat"], let value = FrameImageFormat(rawValue: rawValue) {
            frameImageFormat = value
        }
        if let rawValue = values["resolutionOption"], let value = ResolutionOption(rawValue: rawValue) {
            resolutionOption = value
        }
        if let rawValue = values["exportPreset"], let value = VideoExportPreset(rawValue: rawValue) {
            exportPreset = value
        }
        if let rawValue = values["conversionFormat"], let value = VideoOutputFormat(rawValue: rawValue) {
            conversionFormat = value
        }
        if let rawValue = values["platformExportPreset"], let value = PlatformExportPreset(rawValue: rawValue) {
            platformExportPreset = value
        }
        if let rawValue = values["splitMergeMode"], let value = SplitMergeMode(rawValue: rawValue) {
            splitMergeMode = value
        }
        if let rawValue = values["mergeTransition"], let value = VideoTransition(rawValue: rawValue) {
            mergeTransition = value
        }
        if let rawValue = values["introOutroTransition"], let value = VideoTransition(rawValue: rawValue) {
            introOutroTransition = value
        }
        if let rawValue = values["transformCropAspect"], let value = VideoCropAspect(rawValue: rawValue) {
            transformCropAspect = value
        }
        if let rawValue = values["transformRotation"], let value = VideoRotation(rawValue: rawValue) {
            transformRotation = value
        }
        if let rawValue = values["transformResizeOption"], let value = VideoResizeOption(rawValue: rawValue) {
            transformResizeOption = value
        }
        if let rawValue = values["canvasAspect"], let value = CanvasAspect(rawValue: rawValue) {
            canvasAspect = value
        }
        if let rawValue = values["canvasBackgroundStyle"], let value = CanvasBackgroundStyle(rawValue: rawValue) {
            canvasBackgroundStyle = value
        }
        if let rawValue = values["compressionProfile"], let value = CompressionPreset(rawValue: rawValue) {
            compressionProfile = value
        }
        if let rawValue = values["subtitlePosition"], let value = SubtitlePosition(rawValue: rawValue) {
            subtitlePosition = value
        }
        if let rawValue = values["thumbnailMode"], let value = ThumbnailMode(rawValue: rawValue) {
            thumbnailMode = value
        }
        if let rawValue = values["thumbnailImageFormat"], let value = FrameImageFormat(rawValue: rawValue) {
            thumbnailImageFormat = value
        }
        if let rawValue = values["coverAspect"], let value = CoverCanvasAspect(rawValue: rawValue) {
            coverAspect = value
        }
        if let rawValue = values["coverBackgroundStyle"], let value = CoverBackgroundStyle(rawValue: rawValue) {
            coverBackgroundStyle = value
        }
        if let rawValue = values["watermarkSource"], let value = WatermarkSource(rawValue: rawValue) {
            watermarkSource = value
        }
        if let rawValue = values["watermarkPosition"], let value = WatermarkPosition(rawValue: rawValue) {
            watermarkPosition = value
        }
        if let rawValue = values["audioFormat"], let value = AudioExportFormat(rawValue: rawValue) {
            audioFormat = value
        }
        if let rawValue = values["timeAudioSpeed"], let rawSpeed = Double(rawValue),
           let value = VideoPlaybackSpeed(rawValue: rawSpeed) {
            timeAudioSpeed = value
        }
        removeOriginalAudio = templateBool(values["removeOriginalAudio"], or: removeOriginalAudio)
        if let rawValue = values["privacyRegions"],
           let data = rawValue.data(using: .utf8),
           let regions = try? JSONDecoder().decode([PrivacyMaskRegion].self, from: data),
           !regions.isEmpty {
            privacyRegions = regions
            selectedPrivacyMaskID = regions.first?.id
        }

        interval = templateDouble(values["interval"], or: interval)
        customLongEdge = templateInt(values["customLongEdge"], or: customLongEdge)
        splitDuration = templateDouble(values["splitDuration"], or: splitDuration)
        mergeTransitionDuration = templateDouble(values["mergeTransitionDuration"], or: mergeTransitionDuration)
        introOutroTransitionDuration = templateDouble(values["introOutroTransitionDuration"], or: introOutroTransitionDuration)
        transformCustomAspectWidth = templateInt(values["transformCustomAspectWidth"], or: transformCustomAspectWidth)
        transformCustomAspectHeight = templateInt(values["transformCustomAspectHeight"], or: transformCustomAspectHeight)
        transformCustomLongEdge = templateInt(values["transformCustomLongEdge"], or: transformCustomLongEdge)
        canvasContentScale = templateDouble(values["canvasContentScale"], or: canvasContentScale)
        canvasVerticalOffsetPercent = templateDouble(values["canvasVerticalOffsetPercent"], or: canvasVerticalOffsetPercent)
        subtitleFontSize = templateDouble(values["subtitleFontSize"], or: subtitleFontSize)
        subtitleOpacity = templateDouble(values["subtitleOpacity"], or: subtitleOpacity)
        coverTime = templateDouble(values["coverTime"], or: coverTime)
        thumbnailLongEdge = templateInt(values["thumbnailLongEdge"], or: thumbnailLongEdge)
        contactSheetRows = templateInt(values["contactSheetRows"], or: contactSheetRows)
        contactSheetColumns = templateInt(values["contactSheetColumns"], or: contactSheetColumns)
        gifLongEdge = templateInt(values["gifLongEdge"], or: gifLongEdge)
        gifFramesPerSecond = templateDouble(values["gifFramesPerSecond"], or: gifFramesPerSecond)
        watermarkText = values["watermarkText"] ?? watermarkText
        watermarkFontSize = templateDouble(values["watermarkFontSize"], or: watermarkFontSize)
        watermarkImageWidthPercent = templateDouble(values["watermarkImageWidthPercent"], or: watermarkImageWidthPercent)
        watermarkOpacity = templateDouble(values["watermarkOpacity"], or: watermarkOpacity)
        timeAudioFreezeTime = templateDouble(values["timeAudioFreezeTime"], or: timeAudioFreezeTime)
        timeAudioFreezeDuration = templateDouble(values["timeAudioFreezeDuration"], or: timeAudioFreezeDuration)
        originalAudioVolume = templateDouble(values["originalAudioVolume"], or: originalAudioVolume)
        backgroundMusicVolume = templateDouble(values["backgroundMusicVolume"], or: backgroundMusicVolume)
        replacementAudioVolume = templateDouble(values["replacementAudioVolume"], or: replacementAudioVolume)
        backgroundMusicStartTime = templateDouble(values["backgroundMusicStartTime"], or: backgroundMusicStartTime)
        backgroundMusicTrimStartTime = templateDouble(values["backgroundMusicTrimStartTime"], or: backgroundMusicTrimStartTime)
        if let rawValue = values["backgroundMusicTrimEndTime"], !rawValue.isEmpty {
            backgroundMusicTrimEndTime = templateDouble(rawValue, or: backgroundMusicTrimEndTime ?? 0)
        } else if values["backgroundMusicTrimEndTime"] != nil {
            backgroundMusicTrimEndTime = nil
        }
        audioFadeInDuration = templateDouble(values["audioFadeInDuration"], or: audioFadeInDuration)
        audioFadeOutDuration = templateDouble(values["audioFadeOutDuration"], or: audioFadeOutDuration)
        transformHorizontalFlip = templateBool(values["transformHorizontalFlip"], or: transformHorizontalFlip)
        exportEntireVideo = templateBool(values["exportEntireVideo"], or: exportEntireVideo)
        removeMetadataOnExport = templateBool(values["removeMetadataOnExport"], or: removeMetadataOnExport)
        timeAudioReverse = templateBool(values["timeAudioReverse"], or: timeAudioReverse)
        timeAudioFreezeEnabled = templateBool(values["timeAudioFreezeEnabled"], or: timeAudioFreezeEnabled)
        loopBackgroundMusic = templateBool(values["loopBackgroundMusic"], or: loopBackgroundMusic)
        trimStart = templateDouble(values["trimStart"], or: trimStart)
        trimEnd = templateDouble(values["trimEnd"], or: trimEnd)

        if let path = values["watermarkImagePath"] {
            watermarkImageURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let path = values["subtitlePath"] {
            subtitleURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let path = values["backgroundMusicPath"] {
            backgroundMusicURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let path = values["replacementAudioPath"] {
            replacementAudioURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let rawValue = values["additionalAudioTracks"],
           let data = rawValue.data(using: .utf8),
           let tracks = try? JSONDecoder().decode([AudioOverlayTrack].self, from: data) {
            additionalAudioTracks = tracks.filter { FileManager.default.fileExists(atPath: $0.url.path) }
        }
        if let path = values["introVideoPath"] {
            introVideoURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let path = values["outroVideoPath"] {
            outroVideoURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let hex = values["canvasCustomBackgroundHex"], let color = canvasColor(from: hex) {
            canvasCustomBackgroundColor = color
        }
        if let hex = values["coverBackgroundHex"], let color = canvasColor(from: hex) {
            coverBackgroundColor = color
        }
        coverTitle = values["coverTitle"] ?? coverTitle
        coverSubtitle = values["coverSubtitle"] ?? coverSubtitle
        if let path = values["coverLogoPath"] {
            coverLogoURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }
        if let path = values["coverImageWatermarkPath"] {
            coverImageWatermarkURL = !path.isEmpty && FileManager.default.fileExists(atPath: path)
                ? URL(fileURLWithPath: path)
                : nil
        }

        refreshMergeEstimatedDuration()
        statusMessage = "已套用处理模板：\(template.name)"
        isError = false
    }

    func deleteProcessingTemplate(_ template: ProcessingTemplate) {
        settings.deleteProcessingTemplate(id: template.id)
        statusMessage = "已删除处理模板：\(template.name)"
        isError = false
    }

    func revealHistoryFiles(_ paths: [String]) {
        let existingURLs = paths.map(URL.init(fileURLWithPath:)).filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existingURLs.isEmpty else {
            statusMessage = "记录中的文件已不存在，无法在 Finder 中定位。"
            isError = true
            return
        }
        NSWorkspace.shared.activateFileViewerSelecting(existingURLs)
    }

    func reexportHistory(_ record: ProcessingHistoryRecord) {
        guard !isProcessing else { return }
        let existingInputs = record.inputPaths
            .map(URL.init(fileURLWithPath:))
            .filter { FileManager.default.fileExists(atPath: $0.path) }
        guard !existingInputs.isEmpty else {
            showError("历史任务的输入文件已不存在，无法重新导出。")
            return
        }
        queue = existingInputs.map(QueuedVideo.init(url:))
        selectedQueueID = queue.first?.id
        if let previousOutput = record.outputPaths.first {
            let previousFolder = URL(fileURLWithPath: previousOutput).deletingLastPathComponent()
            if FileManager.default.fileExists(atPath: previousFolder.path) {
                destinationURL = previousFolder
            }
        }
        applyProcessingTemplate(ProcessingTemplate(name: "历史任务：\(record.toolName)", values: record.values))
        historyReexportPreviousCollisionStrategy = settings.outputCollisionStrategy
        settings.outputCollisionStrategy = .automaticNumbering
        statusMessage = "已恢复历史任务参数；将使用自动编号保护原输出。"
        isError = false
        startSelectedTool()
    }

    func deleteHistory(_ record: ProcessingHistoryRecord) {
        settings.deleteProcessingHistory(id: record.id)
        statusMessage = "已删除历史任务记录。"
        isError = false
    }

    func clearHistory() {
        settings.clearProcessingHistory()
        statusMessage = "已清除全部任务历史。"
        isError = false
    }

    private var currentTemplateValues: [String: String] {
        [
            "selectedTool": selectedTool.rawValue,
            "interval": String(interval),
            "resolutionOption": resolutionOption.rawValue,
            "customLongEdge": String(customLongEdge),
            "frameImageFormat": frameImageFormat.rawValue,
            "exportPreset": exportPreset.rawValue,
            "conversionFormat": conversionFormat.rawValue,
            "platformExportPreset": platformExportPreset.rawValue,
            "splitMergeMode": splitMergeMode.rawValue,
            "splitDuration": String(splitDuration),
            "mergeTransition": mergeTransition.rawValue,
            "mergeTransitionDuration": String(mergeTransitionDuration),
            "transformCropAspect": transformCropAspect.rawValue,
            "transformCustomAspectWidth": String(transformCustomAspectWidth),
            "transformCustomAspectHeight": String(transformCustomAspectHeight),
            "transformRotation": transformRotation.rawValue,
            "transformHorizontalFlip": String(transformHorizontalFlip),
            "transformResizeOption": transformResizeOption.rawValue,
            "transformCustomLongEdge": String(transformCustomLongEdge),
            "canvasAspect": canvasAspect.rawValue,
            "canvasBackgroundStyle": canvasBackgroundStyle.rawValue,
            "canvasCustomBackgroundHex": canvasCustomBackgroundHex,
            "canvasContentScale": String(canvasContentScale),
            "canvasVerticalOffsetPercent": String(canvasVerticalOffsetPercent),
            "compressionProfile": compressionProfile.rawValue,
            "subtitlePath": subtitleURL?.path ?? "",
            "subtitleFontSize": String(subtitleFontSize),
            "subtitlePosition": subtitlePosition.rawValue,
            "subtitleOpacity": String(subtitleOpacity),
            "thumbnailMode": thumbnailMode.rawValue,
            "coverTime": String(coverTime),
            "coverAspect": coverAspect.rawValue,
            "coverBackgroundStyle": coverBackgroundStyle.rawValue,
            "coverBackgroundHex": coverBackgroundHex,
            "coverTitle": coverTitle,
            "coverSubtitle": coverSubtitle,
            "coverLogoPath": coverLogoURL?.path ?? "",
            "coverImageWatermarkPath": coverImageWatermarkURL?.path ?? "",
            "thumbnailLongEdge": String(thumbnailLongEdge),
            "thumbnailImageFormat": thumbnailImageFormat.rawValue,
            "contactSheetRows": String(contactSheetRows),
            "contactSheetColumns": String(contactSheetColumns),
            "audioFormat": audioFormat.rawValue,
            "exportEntireVideo": String(exportEntireVideo),
            "removeMetadataOnExport": String(removeMetadataOnExport),
            "trimStart": String(trimStart),
            "trimEnd": String(trimEnd),
            "gifLongEdge": String(gifLongEdge),
            "gifFramesPerSecond": String(gifFramesPerSecond),
            "watermarkSource": watermarkSource.rawValue,
            "watermarkText": watermarkText,
            "watermarkFontSize": String(watermarkFontSize),
            "watermarkImagePath": watermarkImageURL?.path ?? "",
            "watermarkImageWidthPercent": String(watermarkImageWidthPercent),
            "watermarkOpacity": String(watermarkOpacity),
            "watermarkPosition": watermarkPosition.rawValue,
            "timeAudioSpeed": String(timeAudioSpeed.rawValue),
            "timeAudioReverse": String(timeAudioReverse),
            "timeAudioFreezeEnabled": String(timeAudioFreezeEnabled),
            "timeAudioFreezeTime": String(timeAudioFreezeTime),
            "timeAudioFreezeDuration": String(timeAudioFreezeDuration),
            "originalAudioVolume": String(originalAudioVolume),
            "removeOriginalAudio": String(removeOriginalAudio),
            "replacementAudioPath": replacementAudioURL?.path ?? "",
            "replacementAudioVolume": String(replacementAudioVolume),
            "backgroundMusicPath": backgroundMusicURL?.path ?? "",
            "backgroundMusicVolume": String(backgroundMusicVolume),
            "loopBackgroundMusic": String(loopBackgroundMusic),
            "backgroundMusicStartTime": String(backgroundMusicStartTime),
            "backgroundMusicTrimStartTime": String(backgroundMusicTrimStartTime),
            "backgroundMusicTrimEndTime": backgroundMusicTrimEndTime.map { String($0) } ?? "",
            "additionalAudioTracks": additionalAudioTracksTemplateValue,
            "audioFadeInDuration": String(audioFadeInDuration),
            "audioFadeOutDuration": String(audioFadeOutDuration),
            "introVideoPath": introVideoURL?.path ?? "",
            "outroVideoPath": outroVideoURL?.path ?? "",
            "introOutroTransition": introOutroTransition.rawValue,
            "introOutroTransitionDuration": String(introOutroTransitionDuration),
            "privacyRegions": privacyRegionsTemplateValue
        ]
    }

    private var privacyRegionsTemplateValue: String {
        guard let data = try? JSONEncoder().encode(privacyRegions),
              let rawValue = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return rawValue
    }

    private var additionalAudioTracksTemplateValue: String {
        guard let data = try? JSONEncoder().encode(additionalAudioTracks),
              let rawValue = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return rawValue
    }

    private func templateDouble(_ rawValue: String?, or fallback: Double) -> Double {
        guard let rawValue, let value = Double(rawValue), value.isFinite else { return fallback }
        return value
    }

    private func templateInt(_ rawValue: String?, or fallback: Int) -> Int {
        guard let rawValue, let value = Int(rawValue) else { return fallback }
        return value
    }

    private func templateBool(_ rawValue: String?, or fallback: Bool) -> Bool {
        guard let rawValue, let value = Bool(rawValue) else { return fallback }
        return value
    }

    private var canvasCustomBackgroundHex: String {
        let color = NSColor(canvasCustomBackgroundColor).usingColorSpace(.sRGB) ?? .black
        return String(
            format: "%02X%02X%02X",
            Int((color.redComponent * 255).rounded()),
            Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded())
        )
    }

    private var coverBackgroundHex: String {
        let color = NSColor(coverBackgroundColor).usingColorSpace(.sRGB) ?? .black
        return String(
            format: "%02X%02X%02X",
            Int((color.redComponent * 255).rounded()),
            Int((color.greenComponent * 255).rounded()),
            Int((color.blueComponent * 255).rounded())
        )
    }

    private func canvasColor(from hex: String) -> Color? {
        let normalized = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        guard normalized.count == 6, let value = UInt64(normalized, radix: 16) else { return nil }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    func addVideos() {
        let panel = NSOpenPanel()
        panel.title = "添加视频到处理队列"
        panel.allowedContentTypes = [.movie]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK else { return }

        let existingIDs = Set(queue.map(\.id))
        let additions = panel.urls
            .map(QueuedVideo.init(url:))
            .filter { !existingIDs.contains($0.id) }
        guard !additions.isEmpty else {
            statusMessage = "所选视频已在处理队列中。"
            isError = false
            return
        }
        queue.append(contentsOf: additions)
        refreshMergeEstimatedDuration()
        resultURLs = []
        failureMessages = []
        statusMessage = "已加入 \(additions.count) 个视频，队列共 \(queue.count) 个。"
        isError = false
        if selectedQueueID == nil {
            selectVideo(additions[0])
        }
    }

    func beginQueueDrag(_ video: QueuedVideo) {
        guard !isProcessing else { return }
        draggingQueueID = video.id
    }

    func moveDraggingQueueItem(before targetID: String) {
        guard !isProcessing,
              let draggingQueueID,
              draggingQueueID != targetID,
              let sourceIndex = queue.firstIndex(where: { $0.id == draggingQueueID }),
              let targetIndex = queue.firstIndex(where: { $0.id == targetID }) else {
            return
        }
        let item = queue.remove(at: sourceIndex)
        let insertionIndex = sourceIndex < targetIndex ? targetIndex - 1 : targetIndex
        queue.insert(item, at: insertionIndex)
        refreshMergeEstimatedDuration()
    }

    func moveDraggingQueueItemToEnd() {
        guard !isProcessing,
              let draggingQueueID,
              let sourceIndex = queue.firstIndex(where: { $0.id == draggingQueueID }) else {
            return
        }
        let item = queue.remove(at: sourceIndex)
        queue.append(item)
        refreshMergeEstimatedDuration()
    }

    func finishQueueDrag() {
        guard draggingQueueID != nil else { return }
        draggingQueueID = nil
        statusMessage = "已调整处理队列顺序。"
        isError = false
    }

    func selectVideo(_ video: QueuedVideo) {
        guard !isProcessing else { return }
        selectedQueueID = video.id
        metadata = nil
        trimStart = 0
        trimEnd = 0
        statusMessage = "正在读取：\(video.url.lastPathComponent)"
        isError = false
        loadMetadata(for: video.url)
    }

    func removeSelectedVideo() {
        guard let selectedQueueID, !isProcessing else { return }
        guard let index = queue.firstIndex(where: { $0.id == selectedQueueID }) else { return }
        queue.remove(at: index)
        refreshMergeEstimatedDuration()
        resultURLs = []
        failureMessages = []
        metadata = nil
        if let next = queue.indices.contains(index) ? queue[index] : queue.last {
            selectVideo(next)
        } else {
            self.selectedQueueID = nil
            self.isInspecting = false
            statusMessage = "处理队列为空。"
        }
    }

    func clearQueue() {
        guard !isProcessing else { return }
        queue = []
        refreshMergeEstimatedDuration()
        selectedQueueID = nil
        metadata = nil
        isInspecting = false
        resultURLs = []
        failureMessages = []
        statusMessage = "处理队列已清空。"
        isError = false
    }

    @discardableResult
    func chooseDestination() -> Bool {
        let panel = NSOpenPanel()
        panel.title = "选择保存位置"
        panel.message = "抽帧会创建同名文件夹；视频和音频将直接保存到此目录。"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return false }

        destinationURL = url
        UserDefaults.standard.set(url.path, forKey: Self.lastDestinationPathKey)
        if settings.saveLocationBehavior == .fixedFolder {
            settings.fixedDestinationPath = url.path
        }
        resultURLs = []
        failureMessages = []
        statusMessage = "保存到：\(url.path)"
        isError = false
        return true
    }

    func chooseWatermarkImage() {
        let panel = NSOpenPanel()
        panel.title = "选择图片水印"
        panel.message = "支持 PNG、JPEG、HEIC 等系统可读取的图片格式。"
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        watermarkImageURL = url
        statusMessage = "已选择图片水印：\(url.lastPathComponent)"
        isError = false
    }

    func chooseSubtitleFile() {
        let panel = NSOpenPanel()
        panel.title = "选择 SRT 字幕文件"
        panel.message = "当前支持标准 .srt 字幕，并会将文字烧录到视频画面中。"
        panel.allowedContentTypes = [UTType(filenameExtension: "srt") ?? .plainText]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        subtitleURL = url
        statusMessage = "已选择字幕：\(url.lastPathComponent)"
        isError = false
    }

    func chooseBackgroundMusic() {
        let panel = NSOpenPanel()
        panel.title = "选择背景音乐"
        panel.message = "支持 macOS 可读取的常见音频文件。"
        panel.allowedContentTypes = [.audio]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        backgroundMusicURL = url
        statusMessage = "已选择背景音乐：\(url.lastPathComponent)"
        isError = false
    }

    func chooseReplacementAudio() {
        chooseAudio(title: "选择替换原声的音频") { [weak self] url in
            self?.replacementAudioURL = url
            self?.removeOriginalAudio = true
            self?.statusMessage = "已选择替换音频：\(url.lastPathComponent)"
            self?.isError = false
        }
    }

    func addAdditionalAudioTracks() {
        let panel = NSOpenPanel()
        panel.title = "添加混音音频轨道"
        panel.message = "可一次选择多个本地音频文件。"
        panel.allowedContentTypes = [.audio]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let existing = Set(additionalAudioTracks.map(\.url))
        let tracks = panel.urls
            .filter { !existing.contains($0) }
            .map { AudioOverlayTrack(url: $0) }
        guard !tracks.isEmpty else { return }
        additionalAudioTracks.append(contentsOf: tracks)
        statusMessage = "已添加 \(tracks.count) 条混音音频。"
        isError = false
    }

    func removeAdditionalAudioTrack(id: UUID) {
        additionalAudioTracks.removeAll { $0.id == id }
    }

    private func chooseAudio(title: String, completion: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = [.audio]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        completion(url)
    }

    func chooseIntroVideo() {
        chooseAttachedVideo(title: "选择片头视频", message: "片头会自动适配为每个队列视频的画面尺寸。") { [weak self] url in
            self?.introVideoURL = url
            self?.statusMessage = "已选择片头：\(url.lastPathComponent)"
            self?.isError = false
        }
    }

    func addPrivacyMask() {
        let duration = max(1, metadata?.duration ?? 1)
        let region = PrivacyMaskRegion(endTime: duration)
        privacyRegions.append(region)
        selectedPrivacyMaskID = region.id
    }

    func removeSelectedPrivacyMask() {
        guard privacyRegions.count > 1,
              let selectedID = selectedPrivacyMaskID,
              let index = privacyRegions.firstIndex(where: { $0.id == selectedID }) else { return }
        privacyRegions.remove(at: index)
        selectedPrivacyMaskID = privacyRegions.first?.id
    }

    func appendPrivacyMask(from start: CGPoint, to end: CGPoint) {
        let x = min(max(0, min(start.x, end.x)), 1)
        let y = min(max(0, min(start.y, end.y)), 1)
        let width = min(1 - x, abs(end.x - start.x))
        let height = min(1 - y, abs(end.y - start.y))
        guard width >= 0.02, height >= 0.02 else { return }
        let region = PrivacyMaskRegion(
            x: x,
            y: y,
            width: width,
            height: height,
            endTime: max(1, metadata?.duration ?? 1)
        )
        privacyRegions.append(region)
        selectedPrivacyMaskID = region.id
    }

    func privacyMaskColorBinding(for id: UUID) -> Binding<Color> {
        Binding(
            get: { [weak self] in
                guard let self,
                      let region = self.privacyRegions.first(where: { $0.id == id }) else { return .black }
                return self.color(fromPrivacyHex: region.solidColorHex) ?? .black
            },
            set: { [weak self] color in
                guard let self,
                      let index = self.privacyRegions.firstIndex(where: { $0.id == id }) else { return }
                self.privacyRegions[index].solidColorHex = self.privacyHex(from: color)
            }
        )
    }

    private func privacyHex(from color: Color) -> String {
        let nsColor = NSColor(color).usingColorSpace(.sRGB) ?? .black
        return String(
            format: "%02X%02X%02X",
            Int((nsColor.redComponent * 255).rounded()),
            Int((nsColor.greenComponent * 255).rounded()),
            Int((nsColor.blueComponent * 255).rounded())
        )
    }

    private func color(fromPrivacyHex hex: String) -> Color? {
        let normalized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized.count == 6, let value = UInt64(normalized, radix: 16) else { return nil }
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    func chooseOutroVideo() {
        chooseAttachedVideo(title: "选择片尾视频", message: "片尾会自动适配为每个队列视频的画面尺寸。") { [weak self] url in
            self?.outroVideoURL = url
            self?.statusMessage = "已选择片尾：\(url.lastPathComponent)"
            self?.isError = false
        }
    }

    func chooseCoverLogo() {
        chooseCoverImage(title: "选择封面 Logo") { [weak self] url in
            self?.coverLogoURL = url
            self?.statusMessage = "已选择封面 Logo：\(url.lastPathComponent)"
            self?.isError = false
        }
    }

    func chooseCoverImageWatermark() {
        chooseCoverImage(title: "选择封面图片水印") { [weak self] url in
            self?.coverImageWatermarkURL = url
            self?.statusMessage = "已选择封面图片水印：\(url.lastPathComponent)"
            self?.isError = false
        }
    }

    private func chooseCoverImage(title: String, completion: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.allowedContentTypes = [.image]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        completion(url)
    }

    private func chooseAttachedVideo(title: String, message: String, completion: (URL) -> Void) {
        let panel = NSOpenPanel()
        panel.title = title
        panel.message = message
        panel.allowedContentTypes = [.movie]
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        completion(url)
    }

    func startSelectedTool() {
        if settings.saveLocationBehavior == .askEveryTime {
            guard chooseDestination() else {
                statusMessage = "已取消选择保存目录，未启动任务。"
                isError = false
                return
            }
        } else if settings.saveLocationBehavior == .fixedFolder {
            destinationURL = settings.fixedDestinationURL
        }
        guard let destinationURL else {
            showError("请先选择保存目录。")
            return
        }
        let videos = queue.map(\.url)
        guard !videos.isEmpty else {
            showError("请至少添加一个视频。")
            return
        }

        switch selectedTool {
        case .frames:
            extractFrames(videos: videos, destinationURL: destinationURL)
        case .videoExport:
            exportVideos(videos: videos, destinationURL: destinationURL)
        case .splitMerge:
            splitOrMergeVideos(videos: videos, destinationURL: destinationURL)
        case .transform:
            transformVideos(videos: videos, destinationURL: destinationURL)
        case .canvas:
            adaptCanvasVideos(videos: videos, destinationURL: destinationURL)
        case .compression:
            compressVideos(videos: videos, destinationURL: destinationURL)
        case .conversion:
            convertVideos(videos: videos, destinationURL: destinationURL)
        case .subtitles:
            burnSubtitles(videos: videos, destinationURL: destinationURL)
        case .thumbnails:
            exportThumbnails(videos: videos, destinationURL: destinationURL)
        case .watermark:
            exportWatermarkedVideos(videos: videos, destinationURL: destinationURL)
        case .gif:
            exportGIFs(videos: videos, destinationURL: destinationURL)
        case .audio:
            extractAudio(videos: videos, destinationURL: destinationURL)
        case .timeAudio:
            exportTimeAdjustedVideos(videos: videos, destinationURL: destinationURL)
        case .introOutro:
            exportVideosWithIntroOutro(videos: videos, destinationURL: destinationURL)
        case .privacyMask:
            exportPrivacyMaskedVideos(videos: videos, destinationURL: destinationURL)
        }
    }

    func revealResults() {
        guard !resultURLs.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(resultURLs)
    }

    func openLastOutputDirectory() {
        guard let outputDirectory = lastBatchSummary?.outputDirectory else { return }
        NSWorkspace.shared.open(outputDirectory)
    }

    private func outputNamingContext(for videos: [URL]) -> OutputNamingContext {
        OutputNamingContext(
            configuration: settings.outputNamingConfiguration,
            sourceBaseNames: videos.map { $0.deletingPathExtension().lastPathComponent },
            date: Date()
        )
    }

    private nonisolated static func runBatch<Output: Sendable>(
        namingContext: OutputNamingContext,
        operation: @escaping @Sendable () async -> Output
    ) async -> Output {
        await Task.detached(priority: .userInitiated) {
            await OutputFileLocator.$namingContext.withValue(namingContext) {
                await operation()
            }
        }.value
    }

    private func loadMetadata(for videoURL: URL) {
        isInspecting = true
        Task { [weak self] in
            let outcome = await Task.detached(priority: .userInitiated) {
                do {
                    return MetadataOutcome(metadata: try await VideoInspector.metadata(for: videoURL), errorMessage: nil)
                } catch {
                    return MetadataOutcome(metadata: nil, errorMessage: error.localizedDescription)
                }
            }.value

            guard let self, self.selectedVideo?.url == videoURL else { return }
            self.isInspecting = false
            if let metadata = outcome.metadata {
                self.metadata = metadata
                self.trimStart = 0
                self.trimEnd = metadata.duration
                self.statusMessage = "已读取视频信息。"
                self.isError = false
            } else {
                self.showError("读取视频失败：\(outcome.errorMessage ?? "未知错误")")
            }
        }
    }

    private func extractFrames(videos: [URL], destinationURL: URL) {
        guard interval >= 0.1 else {
            showError("抽帧间隔不能小于 0.1 秒。")
            return
        }
        guard let outputResolution else {
            showError("自定义长边必须大于 0 像素。")
            return
        }

        beginProcessing(message: "准备批量抽帧…", videoCount: videos.count)
        let interval = interval
        let imageFormat = frameImageFormat
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, frames, frameTotal in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.completedFrames = frames ?? 0
            self?.totalFrames = frameTotal ?? 0
            if let frames, let frameTotal {
                self?.statusMessage = "抽帧 \(index) / \(total)：\(name)（\(frames) / \(frameTotal)）"
            } else {
                self?.statusMessage = "正在处理 \(index) / \(total)：\(name)"
            }
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(
                        videoIndex: offset + 1,
                        totalVideos: videos.count,
                        name: videoURL.lastPathComponent
                    )
                    do {
                        let result = try await FrameExtractor.extract(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            interval: interval,
                            outputResolution: outputResolution,
                            imageFormat: imageFormat,
                            collisionStrategy: collisionStrategy
                        ) { completed, total in
                            await reporter.report(
                                videoIndex: offset + 1,
                                totalVideos: videos.count,
                                name: videoURL.lastPathComponent,
                                completedFrames: completed,
                                totalFrames: total
                            )
                        }
                        results.append(result.outputDirectory)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "抽帧")
        }
    }

    private func exportVideos(videos: [URL], destinationURL: URL) {
        guard exportEntireVideo || trimEnd > trimStart, trimStart >= 0 else {
            showError("裁剪结束时间必须大于开始时间。")
            return
        }

        beginProcessing(message: "准备批量导出视频…", videoCount: videos.count)
        let preset = exportPreset
        let platformPreset = platformExportPreset
        let exportEntireVideo = exportEntireVideo
        let trimStart = trimStart
        let trimEnd = trimEnd
        let removesMetadata = removeMetadataOnExport
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在导出视频 \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let metadata = try await VideoInspector.metadata(for: videoURL)
                        let timeRange = VideoTimeRange(
                            start: exportEntireVideo ? 0 : trimStart,
                            end: exportEntireVideo ? metadata.duration : trimEnd
                        )
                        let result = try await VideoExporter.exportVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            preset: preset,
                            timeRange: timeRange,
                            platformPreset: platformPreset,
                            removesMetadata: removesMetadata,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "视频导出")
        }
    }

    private func splitOrMergeVideos(videos: [URL], destinationURL: URL) {
        let mode = splitMergeMode
        let preset = exportPreset
        let transition = mergeTransition
        let transitionDuration = mergeTransitionDuration
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)

        if mode == .merge {
            guard videos.count >= 2 else {
                showError("合并视频至少需要添加两个视频。")
                return
            }
            guard transition == .none || (transitionDuration.isFinite && transitionDuration > 0) else {
                showError("转场时长必须大于 0 秒。")
                return
            }
            beginProcessing(message: "准备合并队列中的视频…", videoCount: 1)
            Task { [weak self] in
                let outcome = await Self.runBatch(namingContext: namingContext) {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: [], failures: [], wasCancelled: true)
                    }
                    do {
                        let result = try await VideoExporter.mergeVideos(
                            videoURLs: videos,
                            destinationURL: destinationURL,
                            preset: preset,
                            transition: transition,
                            transitionDuration: transitionDuration,
                            collisionStrategy: collisionStrategy
                        )
                        return BatchOutcome(
                            resultURLs: [result.outputURL],
                            failures: [],
                            wasCancelled: batchCancellation.requested()
                        )
                    } catch {
                        return BatchOutcome(resultURLs: [], failures: ["队列合并：\(error.localizedDescription)"])
                    }
                }
                self?.finishBatch(outcome, successLabel: "视频合并")
            }
            return
        }

        guard splitDuration > 0 else {
            showError("分割时长必须大于 0 秒。")
            return
        }
        beginProcessing(message: "准备批量分割视频…", videoCount: videos.count)
        let segmentDuration = splitDuration
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在分割视频 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.splitVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            segmentDuration: segmentDuration,
                            preset: preset,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(contentsOf: result.outputURLs)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "视频分割")
        }
    }

    private func transformVideos(videos: [URL], destinationURL: URL) {
        if transformCropAspect == .custom,
           (transformCustomAspectWidth <= 0 || transformCustomAspectHeight <= 0) {
            showError("自定义裁剪比例的宽和高都必须大于 0。")
            return
        }
        if transformResizeOption == .customLongEdge, transformCustomLongEdge <= 0 {
            showError("自定义输出长边必须大于 0 像素。")
            return
        }
        let configuration = VideoTransformConfiguration(
            cropAspect: transformCropAspect,
            customAspectWidth: transformCustomAspectWidth,
            customAspectHeight: transformCustomAspectHeight,
            rotation: transformRotation,
            horizontalFlip: transformHorizontalFlip,
            resizeOption: transformResizeOption,
            customLongEdge: transformCustomLongEdge,
            preset: exportPreset
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量调整画面…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在调整画面 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportTransformedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "画面调整")
        }
    }

    private func adaptCanvasVideos(videos: [URL], destinationURL: URL) {
        guard (0.25 ... 1.5).contains(canvasContentScale),
              (-40 ... 40).contains(canvasVerticalOffsetPercent) else {
            showError("主体缩放必须在 25% 到 150% 之间，上下偏移必须在 -40% 到 40% 之间。")
            return
        }
        let configuration = CanvasAdaptationConfiguration(
            aspect: canvasAspect,
            backgroundStyle: canvasBackgroundStyle,
            customBackgroundHex: canvasCustomBackgroundHex,
            contentScale: canvasContentScale,
            verticalOffsetPercent: canvasVerticalOffsetPercent,
            preset: exportPreset
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量适配画布…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在适配画布 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportCanvasAdaptedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "画布适配")
        }
    }

    private func compressVideos(videos: [URL], destinationURL: URL) {
        let profile = compressionProfile
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量压缩视频…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在压缩视频 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportCompressedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            profile: profile,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "视频压缩")
        }
    }

    private func burnSubtitles(videos: [URL], destinationURL: URL) {
        guard let subtitleURL else {
            showError("请先选择 SRT 字幕文件。")
            return
        }
        guard (12 ... 120).contains(subtitleFontSize), (0 ... 1).contains(subtitleOpacity) else {
            showError("字幕字号必须在 12 到 120 之间，透明度必须在 0% 到 100% 之间。")
            return
        }
        let configuration = SubtitleBurnConfiguration(
            subtitleURL: subtitleURL,
            fontSize: subtitleFontSize,
            position: subtitlePosition,
            opacity: subtitleOpacity
        )
        let preset = exportPreset
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量烧录字幕…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在烧录字幕 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.burnSubtitles(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            preset: preset,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "字幕烧录")
        }
    }

    private func exportThumbnails(videos: [URL], destinationURL: URL) {
        guard thumbnailLongEdge >= 320 else {
            showError("图片长边不能小于 320 像素。")
            return
        }
        if thumbnailMode == .cover, coverTime < 0 {
            showError("封面时间不能小于 0 秒。")
            return
        }
        if thumbnailMode == .contactSheet,
           (!(1 ... 6).contains(contactSheetRows) || !(1 ... 6).contains(contactSheetColumns)) {
            showError("九宫格行数和列数必须在 1 到 6 之间。")
            return
        }
        let mode = thumbnailMode
        let coverTime = coverTime
        let longEdge = thumbnailLongEdge
        let imageFormat = thumbnailImageFormat
        let rows = contactSheetRows
        let columns = contactSheetColumns
        let coverConfiguration = CoverEditConfiguration(
            time: coverTime,
            longEdge: longEdge,
            imageFormat: imageFormat,
            aspect: coverAspect,
            backgroundStyle: coverBackgroundStyle,
            backgroundColorHex: coverBackgroundHex,
            title: coverTitle,
            subtitle: coverSubtitle,
            logoURL: coverLogoURL,
            imageWatermarkURL: coverImageWatermarkURL
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量生成缩略图…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在生成图片 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result: MediaExportResult
                        switch mode {
                        case .cover:
                            result = try await VideoExporter.exportEditedCoverImage(
                                videoURL: videoURL,
                                destinationURL: destinationURL,
                                configuration: coverConfiguration,
                                collisionStrategy: collisionStrategy
                            )
                        case .contactSheet:
                            result = try await VideoExporter.exportContactSheet(
                                videoURL: videoURL,
                                destinationURL: destinationURL,
                                configuration: ContactSheetConfiguration(
                                    rows: rows,
                                    columns: columns,
                                    longEdge: longEdge,
                                    imageFormat: imageFormat
                                ),
                                collisionStrategy: collisionStrategy
                            )
                        }
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: mode == .cover ? "封面编辑导出" : "缩略图生成")
        }
    }

    private func convertVideos(videos: [URL], destinationURL: URL) {
        beginProcessing(message: "准备批量转换视频格式…", videoCount: videos.count)
        let preset = exportPreset
        let outputFormat = conversionFormat
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在转换格式 \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.convertVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            preset: preset,
                            outputFormat: outputFormat,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "格式转换")
        }
    }

    private func exportWatermarkedVideos(videos: [URL], destinationURL: URL) {
        guard exportPreset != .passthrough else {
            showError("添加水印需要重新编码视频，请选择“高质量”或其他导出质量。")
            return
        }
        guard (0 ... 1).contains(watermarkOpacity) else {
            showError("水印透明度必须在 0% 到 100% 之间。")
            return
        }

        let content: WatermarkContent
        switch watermarkSource {
        case .text:
            guard !watermarkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  (8 ... 240).contains(watermarkFontSize) else {
                showError("请输入水印文字，并将字号设置在 8 到 240 之间。")
                return
            }
            content = .text(watermarkText, fontSize: watermarkFontSize)
        case .image:
            guard let watermarkImageURL,
                  (5 ... 80).contains(watermarkImageWidthPercent) else {
                showError("请选择图片水印，并将图片宽度设置在画面宽度的 5% 到 80% 之间。")
                return
            }
            content = .image(url: watermarkImageURL, widthFraction: watermarkImageWidthPercent / 100)
        }

        beginProcessing(message: "准备批量添加水印…", videoCount: videos.count)
        let preset = exportPreset
        let configuration = WatermarkConfiguration(
            content: content,
            opacity: watermarkOpacity,
            position: watermarkPosition
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在添加水印 \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportWatermarkedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            preset: preset,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "水印导出")
        }
    }

    private func extractAudio(videos: [URL], destinationURL: URL) {
        beginProcessing(message: "准备批量导出 \(audioFormat.rawValue)…", videoCount: videos.count)
        let format = audioFormat
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在导出 \(format.rawValue) \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.extractAudio(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            format: format,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "\(format.rawValue) 音频导出")
        }
    }

    private func exportTimeAdjustedVideos(videos: [URL], destinationURL: URL) {
        guard !timeAudioFreezeEnabled ||
                (timeAudioFreezeTime >= 0 && timeAudioFreezeDuration > 0) else {
            showError("定格时间必须大于等于 0 秒，定格时长必须大于 0 秒。")
            return
        }
        guard (0 ... 2).contains(originalAudioVolume),
              (0 ... 2).contains(replacementAudioVolume),
              (0 ... 2).contains(backgroundMusicVolume),
              backgroundMusicStartTime >= 0,
              backgroundMusicTrimStartTime >= 0,
              audioFadeInDuration >= 0,
              audioFadeOutDuration >= 0 else {
            showError("原声和 BGM 音量必须在 0% 到 200% 之间，淡入淡出时长不能小于 0。")
            return
        }

        let configuration = TimeAudioConfiguration(
            playbackSpeed: timeAudioSpeed.rawValue,
            reversesVideo: timeAudioReverse,
            freezeFrameTime: timeAudioFreezeEnabled ? timeAudioFreezeTime : nil,
            freezeDuration: timeAudioFreezeDuration,
            originalAudioVolume: originalAudioVolume,
            backgroundMusicURL: backgroundMusicURL,
            backgroundMusicVolume: backgroundMusicVolume,
            loopBackgroundMusic: loopBackgroundMusic,
            backgroundMusicStartTime: backgroundMusicStartTime,
            backgroundMusicTrimStartTime: backgroundMusicTrimStartTime,
            backgroundMusicTrimEndTime: backgroundMusicTrimEndTime,
            fadeInDuration: audioFadeInDuration,
            fadeOutDuration: audioFadeOutDuration,
            preset: exportPreset,
            removeOriginalAudio: removeOriginalAudio,
            replacementAudioURL: replacementAudioURL,
            replacementAudioVolume: replacementAudioVolume,
            additionalAudioTracks: additionalAudioTracks
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量处理变速与音频…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在处理变速与音频 \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportTimeAdjustedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "变速与音频处理")
        }
    }

    private func exportVideosWithIntroOutro(videos: [URL], destinationURL: URL) {
        guard introVideoURL != nil || outroVideoURL != nil else {
            showError("请至少选择一个片头或片尾视频。")
            return
        }
        guard introOutroTransition == .none ||
                (introOutroTransitionDuration.isFinite && introOutroTransitionDuration > 0) else {
            showError("转场时长必须大于 0 秒。")
            return
        }
        let configuration = IntroOutroConfiguration(
            introVideoURL: introVideoURL,
            outroVideoURL: outroVideoURL,
            preset: exportPreset,
            transition: introOutroTransition,
            transitionDuration: introOutroTransitionDuration
        )
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量添加片头片尾…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在添加片头片尾 \(index) / \(total)：\(name)"
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportVideoWithIntroOutro(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "片头片尾导出")
        }
    }

    private func exportPrivacyMaskedVideos(videos: [URL], destinationURL: URL) {
        guard !privacyRegions.isEmpty else {
            showError("请至少添加一个遮挡区域。")
            return
        }
        let configuration = PrivacyMaskConfiguration(regions: privacyRegions, preset: exportPreset)
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        beginProcessing(message: "准备批量应用隐私遮挡…", videoCount: videos.count)
        let reporter = BatchProgressReporter { [weak self] index, total, name, _, _ in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.statusMessage = "正在应用隐私遮挡 \(index) / \(total)：\(name)"
        }
        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(videoIndex: offset + 1, totalVideos: videos.count, name: videoURL.lastPathComponent)
                    do {
                        let result = try await VideoExporter.exportPrivacyMaskedVideo(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            configuration: configuration,
                            collisionStrategy: collisionStrategy
                        )
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "隐私遮挡导出")
        }
    }

    private func exportGIFs(videos: [URL], destinationURL: URL) {
        guard exportEntireVideo || trimEnd > trimStart, trimStart >= 0 else {
            showError("GIF 结束时间必须大于开始时间。")
            return
        }
        guard gifLongEdge >= 160 else {
            showError("GIF 长边不能小于 160 像素。")
            return
        }
        guard (1 ... 30).contains(gifFramesPerSecond) else {
            showError("GIF 帧率必须在 1 到 30 FPS 之间。")
            return
        }

        beginProcessing(message: "准备批量导出 GIF…", videoCount: videos.count)
        let exportEntireVideo = exportEntireVideo
        let trimStart = trimStart
        let trimEnd = trimEnd
        let longEdge = gifLongEdge
        let framesPerSecond = gifFramesPerSecond
        let collisionStrategy = settings.outputCollisionStrategy
        let namingContext = outputNamingContext(for: videos)
        let reporter = BatchProgressReporter { [weak self] index, total, name, frames, frameTotal in
            self?.currentVideoIndex = index
            self?.totalVideos = total
            self?.completedFrames = frames ?? 0
            self?.totalFrames = frameTotal ?? 0
            if let frames, let frameTotal {
                self?.statusMessage = "导出 GIF \(index) / \(total)：\(name)（\(frames) / \(frameTotal)）"
            } else {
                self?.statusMessage = "正在导出 GIF \(index) / \(total)：\(name)"
            }
        }

        Task { [weak self] in
            let outcome = await Self.runBatch(namingContext: namingContext) {
                var results: [URL] = []
                var failures: [String] = []
                for (offset, videoURL) in videos.enumerated() {
                    if batchCancellation.requested() {
                        return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: true)
                    }
                    await reporter.report(
                        videoIndex: offset + 1,
                        totalVideos: videos.count,
                        name: videoURL.lastPathComponent
                    )
                    do {
                        let metadata = try await VideoInspector.metadata(for: videoURL)
                        let timeRange = VideoTimeRange(
                            start: exportEntireVideo ? 0 : trimStart,
                            end: exportEntireVideo ? metadata.duration : trimEnd
                        )
                        let result = try await VideoExporter.exportGIF(
                            videoURL: videoURL,
                            destinationURL: destinationURL,
                            timeRange: timeRange,
                            longEdge: longEdge,
                            framesPerSecond: framesPerSecond,
                            collisionStrategy: collisionStrategy
                        ) { completed, total in
                            await reporter.report(
                                videoIndex: offset + 1,
                                totalVideos: videos.count,
                                name: videoURL.lastPathComponent,
                                completedFrames: completed,
                                totalFrames: total
                            )
                        }
                        results.append(result.outputURL)
                    } catch {
                        failures.append("\(videoURL.lastPathComponent)：\(error.localizedDescription)")
                    }
                }
                return BatchOutcome(resultURLs: results, failures: failures, wasCancelled: batchCancellation.requested())
            }
            self?.finishBatch(outcome, successLabel: "GIF 导出")
        }
    }

    private func beginProcessing(message: String, videoCount: Int) {
        batchCancellation.reset()
        isProcessing = true
        isCancellationRequested = false
        isError = false
        resultURLs = []
        failureMessages = []
        lastBatchSummary = nil
        currentVideoIndex = 0
        totalVideos = videoCount
        completedFrames = 0
        totalFrames = 0
        statusMessage = message
        if settings.preventSleepDuringProcessing {
            processingActivity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleSystemSleepDisabled],
                reason: "视频工具箱正在处理视频"
            )
        }
    }

    private func finishBatch(_ outcome: BatchOutcome, successLabel: String) {
        if let historyReexportPreviousCollisionStrategy {
            settings.outputCollisionStrategy = historyReexportPreviousCollisionStrategy
            self.historyReexportPreviousCollisionStrategy = nil
        }
        isProcessing = false
        isCancellationRequested = false
        endProcessingActivity()
        resultURLs = outcome.resultURLs
        failureMessages = outcome.failures
        lastBatchSummary = BatchSummary(
            successfulCount: outcome.resultURLs.count,
            failedCount: outcome.failures.count,
            totalBytes: OutputFileStatistics.totalByteCount(for: outcome.resultURLs),
            wasCancelled: outcome.wasCancelled,
            outputDirectory: outcome.resultURLs.first?.deletingLastPathComponent()
        )
        settings.appendProcessingHistory(
            toolName: selectedTool.rawValue,
            inputURLs: queue.map(\.url),
            outputURLs: outcome.resultURLs,
            failureMessages: outcome.failures,
            values: currentTemplateValues,
            status: outcome.wasCancelled ? .cancelled : nil
        )
        if outcome.wasCancelled {
            isError = false
            statusMessage = "已取消\(successLabel)：已完成 \(outcome.resultURLs.count) 个视频，未继续处理剩余队列。"
        } else if outcome.failures.isEmpty {
            isError = false
            statusMessage = "\(successLabel)完成：成功处理 \(outcome.resultURLs.count) 个视频。"
        } else if outcome.resultURLs.isEmpty {
            isError = true
            statusMessage = "\(successLabel)失败：\(outcome.failures.count) 个视频未完成。"
        } else {
            isError = false
            statusMessage = "\(successLabel)完成：成功 \(outcome.resultURLs.count) 个，失败 \(outcome.failures.count) 个。"
        }
        if settings.revealResultsWhenFinished, !outcome.resultURLs.isEmpty {
            revealResults()
        }
        if settings.completionNotificationsEnabled {
            sendCompletionNotification(outcome: outcome, successLabel: successLabel)
        }
    }

    private func showError(_ message: String) {
        if let historyReexportPreviousCollisionStrategy {
            settings.outputCollisionStrategy = historyReexportPreviousCollisionStrategy
            self.historyReexportPreviousCollisionStrategy = nil
        }
        isProcessing = false
        isCancellationRequested = false
        endProcessingActivity()
        isError = true
        statusMessage = message
    }

    func cancelCurrentProcessing() {
        guard isProcessing, !isCancellationRequested else { return }
        isCancellationRequested = true
        statusMessage = "已请求取消：当前文件处理完成后将停止剩余队列。"
        batchCancellation.request()
    }

    private func endProcessingActivity() {
        guard let processingActivity else { return }
        ProcessInfo.processInfo.endActivity(processingActivity)
        self.processingActivity = nil
    }

    private func sendCompletionNotification(outcome: BatchOutcome, successLabel: String) {
        let content = UNMutableNotificationContent()
        content.title = "视频工具箱"
        content.body = outcome.failures.isEmpty
            ? "\(successLabel)完成：成功处理 \(outcome.resultURLs.count) 个视频。"
            : "\(successLabel)完成：成功 \(outcome.resultURLs.count) 个，失败 \(outcome.failures.count) 个。"
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

private struct AudioOverlayTrackEditor: View {
    @Binding var track: AudioOverlayTrack
    let onRemove: () -> Void

    private var hasTrimEnd: Binding<Bool> {
        Binding(
            get: { track.trimEndTime != nil },
            set: { enabled in
                track.trimEndTime = enabled
                    ? max(track.trimStartTime + 0.01, track.trimEndTime ?? track.trimStartTime + 30)
                    : nil
            }
        )
    }

    private var trimEnd: Binding<Double> {
        Binding(
            get: { track.trimEndTime ?? track.trimStartTime + 30 },
            set: { track.trimEndTime = max($0, track.trimStartTime + 0.01) }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                    .foregroundStyle(.secondary)
                Text(track.url.lastPathComponent)
                    .lineLimit(1)
                Spacer()
                Button("移除", role: .destructive, action: onRemove)
                    .focusable(false)
            }
            .font(.callout)

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("开始")
                    HStack {
                        TextField("秒", value: $track.startTime, format: .number.precision(.fractionLength(0 ... 3)))
                            .frame(width: 88)
                        Text("秒")
                            .foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Text("裁剪")
                    HStack {
                        Text("从")
                        TextField("秒", value: $track.trimStartTime, format: .number.precision(.fractionLength(0 ... 3)))
                            .frame(width: 76)
                        Text("秒")
                        Toggle("设置结束", isOn: hasTrimEnd)
                            .focusable(false)
                        if track.trimEndTime != nil {
                            TextField("结束", value: trimEnd, format: .number.precision(.fractionLength(0 ... 3)))
                                .frame(width: 76)
                            Text("秒")
                        }
                    }
                }
                GridRow {
                    Text("音量")
                    HStack {
                        Slider(value: $track.volume, in: 0 ... 2, step: 0.05)
                            .frame(width: 160)
                        Text("\(Int((track.volume * 100).rounded()))%")
                            .monospacedDigit()
                            .frame(width: 48, alignment: .trailing)
                        Toggle("循环", isOn: $track.loops)
                            .focusable(false)
                    }
                }
                GridRow {
                    Text("淡入 / 淡出")
                    HStack {
                        TextField("淡入", value: $track.fadeInDuration, format: .number.precision(.fractionLength(0 ... 3)))
                            .frame(width: 76)
                        Text("/ ")
                        TextField("淡出", value: $track.fadeOutDuration, format: .number.precision(.fractionLength(0 ... 3)))
                            .frame(width: 76)
                        Text("秒")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(10)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

@MainActor
struct ContentView: View {
    @StateObject private var model: VideoToolboxViewModel
    @StateObject private var preview = VideoPreviewState()
    @ObservedObject private var settings: AppSettings
    @State private var appWindow: NSWindow?

    init(settings: AppSettings) {
        _settings = ObservedObject(wrappedValue: settings)
        _model = StateObject(wrappedValue: VideoToolboxViewModel(settings: settings))
    }

    var body: some View {
        mainContent
            .background(WindowAccessor { window in
                appWindow = window
                compactWindowForEmptyQueueIfNeeded(window)
            })
            .onChange(of: model.queue.isEmpty) { isEmpty in
                if isEmpty {
                    compactWindowForEmptyQueueIfNeeded()
                }
            }
            .onChange(of: model.selectedQueueID) { _ in
                preview.load(url: model.selectedVideo?.url)
            }
            .onChange(of: model.mergeTransition) { _ in
                model.refreshMergeEstimatedDuration()
            }
            .onChange(of: model.mergeTransitionDuration) { _ in
                model.refreshMergeEstimatedDuration()
            }
            .onAppear {
                preview.load(url: model.selectedVideo?.url)
            }
            .onDisappear {
                preview.unload()
            }
            .onChange(of: settings.defaultFrameImageFormat) { _ in
                model.applyDefaultTaskOptions()
            }
            .onChange(of: settings.defaultResolutionOption) { _ in
                model.applyDefaultTaskOptions()
            }
            .onChange(of: settings.defaultCustomLongEdge) { _ in
                model.applyDefaultTaskOptions()
            }
            .onChange(of: settings.defaultConversionFormat) { _ in
                model.applyDefaultTaskOptions()
            }
            .onChange(of: settings.defaultVideoExportPreset) { _ in
                model.applyDefaultTaskOptions()
            }
            .onChange(of: settings.saveLocationBehavior) { _ in
                model.refreshDestinationFromSettings()
            }
            .onChange(of: settings.fixedDestinationPath) { _ in
                model.refreshDestinationFromSettings()
            }
            .frame(minWidth: 760, minHeight: 500)
    }

    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                appHeader
                queueSection
                metadataSection
                destinationSection
                templateSection
                historySection
                toolPicker

                GroupBox(model.selectedTool.rawValue) {
                    toolSettings
                        .padding(.vertical, 4)
                        .frame(
                            maxWidth: .infinity,
                            minHeight: stableToolSettingsHeight,
                            alignment: .topLeading
                        )
                }

                processingStatus
                batchSummarySection
                failureSection
                actionSection
            }
            .padding(24)
        }
    }

    private var appHeader: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("视频工具箱").font(.largeTitle.bold())
                Text("批量本地处理视频：抽帧、裁剪分割、画面调整、压缩、字幕、水印、缩略图、转码与音频提取。所有文件仅保存在你的 Mac 上。")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                SettingsWindowController.shared.show()
            } label: {
                Image(systemName: "gearshape")
                    .imageScale(.medium)
                    .padding(7)
                    .background {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.primary.opacity(0.06))
                    }
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityLabel("设置")
            .help("打开设置")
        }
    }

    private var queueSection: some View {
        GroupBox("处理队列（\(model.queueCountDescription)）") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Button("添加视频…", action: model.addVideos)
                        .focusable(false)
                        .disabled(model.isProcessing)
                    Button("移除所选", action: model.removeSelectedVideo)
                        .focusable(false)
                        .disabled(model.selectedVideo == nil || model.isProcessing)
                    Button("清空队列", action: model.clearQueue)
                        .focusable(false)
                        .disabled(model.queue.isEmpty || model.isProcessing)
                    Spacer()
                }
                if model.queue.isEmpty {
                    Text("尚未添加视频。可一次选择多个文件。").foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(model.queue) { video in
                                HStack(spacing: 8) {
                                    Image(systemName: "line.3.horizontal")
                                        .foregroundStyle(.secondary)
                                        .help("拖拽调整处理顺序")
                                        .onDrag {
                                            model.beginQueueDrag(video)
                                            return NSItemProvider(object: video.id as NSString)
                                        }
                                    Button { model.selectVideo(video) } label: {
                                        HStack(spacing: 7) {
                                            Image(systemName: video.id == model.selectedQueueID ? "checkmark.circle.fill" : "video")
                                            Text(video.url.lastPathComponent).lineLimit(1)
                                            Spacer()
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .focusable(false)
                                    .foregroundStyle(video.id == model.selectedQueueID ? Color.accentColor : Color.primary)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(video.id == model.selectedQueueID ? Color.accentColor.opacity(0.10) : Color.clear)
                                )
                                .onDrop(of: [.text], delegate: QueueDropDelegate(
                                    moveToTarget: { model.moveDraggingQueueItem(before: video.id) },
                                    finish: model.finishQueueDrag
                                ))
                            }
                            Text("拖到此处可移至队列末尾")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.vertical, 5)
                                .onDrop(of: [.text], delegate: QueueDropDelegate(
                                    moveToTarget: model.moveDraggingQueueItemToEnd,
                                    finish: model.finishQueueDrag
                                ))
                        }
                    }
                    .frame(height: min(CGFloat(model.queue.count + 1) * 34, 174))
                }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var metadataSection: some View {
        if let metadata = model.metadata {
            GroupBox("所选视频信息") {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                    GridRow { Text("时长"); Text(formattedDuration(metadata.duration)) }
                    GridRow { Text("分辨率"); Text("\(Int(metadata.pixelSize.width)) × \(Int(metadata.pixelSize.height))") }
                    GridRow { Text("格式 / 文件大小"); Text("\(metadata.fileExtension) / \(metadata.fileSize.map(formattedFileSize) ?? "未知")") }
                    GridRow { Text("音频轨道"); Text(metadata.hasAudio ? "有，可提取音频" : "无") }
                    GridRow { Text("视频码率"); Text(metadata.videoBitrate.map(formattedBitrate) ?? "未包含 / 无法读取") }
                    GridRow { Text("创建时间"); Text(metadata.creationDate ?? "未包含 / 无法读取") }
                    GridRow { Text("设备"); Text(metadata.device ?? "未包含 / 无法读取") }
                    GridRow { Text("位置"); Text(metadata.location ?? "未包含 / 无法读取") }
                    if let title = metadata.title {
                        GridRow { Text("标题"); Text(title) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        } else if model.isInspecting {
            ProgressView("正在读取所选视频信息…")
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var batchSummarySection: some View {
        if let summary = model.lastBatchSummary {
            GroupBox("本次导出汇总") {
                HStack(spacing: 16) {
                    Text("成功 \(summary.successfulCount)")
                    Text("失败 \(summary.failedCount)")
                    Text("总大小 \(formattedFileSize(summary.totalBytes))")
                    if summary.wasCancelled {
                        Text("已取消")
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !model.resultURLs.isEmpty {
                        Button("定位输出文件", action: model.revealResults)
                            .focusable(false)
                    }
                    if summary.outputDirectory != nil {
                        Button("打开输出目录", action: model.openLastOutputDirectory)
                            .focusable(false)
                    }
                }
                .font(.callout)
                .padding(.vertical, 3)
            }
        }
    }

    private var destinationSection: some View {
        GroupBox("保存位置") {
            HStack {
                Text(model.destinationURL?.path ?? "尚未选择目录")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(model.destinationURL == nil ? .secondary : .primary)
                Spacer()
                Button("选择目录…") { model.chooseDestination() }
                    .focusable(false)
                    .disabled(model.isProcessing)
            }
            .padding(.vertical, 4)
        }
    }

    private var templateSection: some View {
        GroupBox("处理模板") {
            HStack(spacing: 10) {
                Menu {
                    Section("内置模板") {
                        ForEach(model.builtInProcessingTemplates) { template in
                            Button(template.name) {
                                model.applyProcessingTemplate(template)
                            }
                        }
                    }
                    if !model.savedProcessingTemplates.isEmpty {
                        Section("我的模板") {
                            ForEach(model.savedProcessingTemplates) { template in
                                Button(template.name) {
                                    model.applyProcessingTemplate(template)
                                }
                            }
                        }
                    }
                } label: {
                    Label("套用模板", systemImage: "slider.horizontal.3")
                }
                .focusable(false)
                .disabled(model.isProcessing)

                Button("保存当前配置为模板…") {
                    model.saveCurrentConfigurationAsTemplate()
                }
                .focusable(false)
                .disabled(model.isProcessing)

                if !model.savedProcessingTemplates.isEmpty {
                    Menu("删除我的模板") {
                        ForEach(model.savedProcessingTemplates) { template in
                            Button(template.name, role: .destructive) {
                                model.deleteProcessingTemplate(template)
                            }
                        }
                    }
                    .focusable(false)
                    .disabled(model.isProcessing)
                }
                Spacer()
                Text("模板不保存队列和输出目录")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var historySection: some View {
        if !model.processingHistory.isEmpty {
            GroupBox("任务历史") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("最多保留 100 条；重新导出会恢复参数，并以自动编号保留已有输出。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("清除全部", role: .destructive, action: model.clearHistory)
                            .focusable(false)
                            .disabled(model.isProcessing)
                    }
                    ForEach(model.processingHistory.prefix(8)) { record in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(record.toolName).font(.subheadline.weight(.semibold))
                                Text(record.status.displayName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(historyStatusColor(record.status))
                                Spacer()
                                Text(record.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text("输入 \(record.inputPaths.count) 个 · 输出 \(record.outputPaths.count) 个 · \(historyFileStatus(record))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 8) {
                                Button("定位输入") { model.revealHistoryFiles(record.inputPaths) }
                                    .focusable(false)
                                Button("定位输出") { model.revealHistoryFiles(record.outputPaths) }
                                    .focusable(false)
                                Button("重新导出") { model.reexportHistory(record) }
                                    .focusable(false)
                                    .disabled(model.isProcessing)
                                Spacer()
                                Button("删除", role: .destructive) { model.deleteHistory(record) }
                                    .focusable(false)
                                    .disabled(model.isProcessing)
                            }
                        }
                        .padding(.vertical, 6)
                        if record.id != model.processingHistory.prefix(8).last?.id {
                            Divider()
                        }
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }

    private func historyStatusColor(_ status: ProcessingHistoryStatus) -> Color {
        switch status {
        case .succeeded: return .green
        case .partiallySucceeded: return .orange
        case .failed: return .red
        case .cancelled: return .secondary
        }
    }

    private func historyFileStatus(_ record: ProcessingHistoryRecord) -> String {
        let inputCount = record.inputPaths.filter { FileManager.default.fileExists(atPath: $0) }.count
        let outputCount = record.outputPaths.filter { FileManager.default.fileExists(atPath: $0) }.count
        return "文件可用：输入 \(inputCount)/\(record.inputPaths.count)，输出 \(outputCount)/\(record.outputPaths.count)"
    }

    @ViewBuilder
    private var videoTrimPreview: some View {
        if let player = preview.player, let metadata = model.metadata, metadata.duration > 0 {
            VStack(alignment: .leading, spacing: 10) {
                VideoPlayer(player: player)
                    .frame(maxWidth: .infinity)
                    .frame(height: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack {
                    Text("可视化裁剪")
                        .font(.headline)
                    Spacer()
                    Text("播放位置：\(formattedDuration(preview.currentTime))")
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }

                VideoTrimTimeline(
                    start: $model.trimStart,
                    end: $model.trimEnd,
                    duration: metadata.duration,
                    currentTime: preview.currentTime,
                    isEnabled: !model.exportEntireVideo && !model.isProcessing,
                    onSeek: preview.seek(to:)
                )

                HStack(spacing: 8) {
                    Text("\(formattedDuration(model.trimStart))")
                        .font(.caption.monospacedDigit())
                    Spacer()
                    Text("拖动两端圆点选择导出范围")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(formattedDuration(model.trimEnd))")
                        .font(.caption.monospacedDigit())
                }

                HStack(spacing: 8) {
                    Button("当前帧设为开始") {
                        model.exportEntireVideo = false
                        model.trimStart = min(preview.currentTime, max(0, model.trimEnd - 0.1))
                    }
                    .focusable(false)
                    Button("当前帧设为结束") {
                        model.exportEntireVideo = false
                        model.trimEnd = max(preview.currentTime, min(metadata.duration, model.trimStart + 0.1))
                    }
                    .focusable(false)
                    Button("预览开始位置") {
                        preview.seek(to: model.trimStart)
                    }
                    .focusable(false)
                    .disabled(model.exportEntireVideo)
                    if model.exportEntireVideo {
                        Text("关闭“每个视频完整导出”后可拖动时间轴裁剪。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        } else if model.selectedVideo != nil {
            Text("正在准备视频预览与时间轴…")
                .foregroundStyle(.secondary)
        } else {
            Text("添加并选择一个视频后，可在此预览画面并拖动时间轴裁剪。")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var privacyMaskPreview: some View {
        if let player = preview.player, let metadata = model.metadata, metadata.duration > 0 {
            VStack(alignment: .leading, spacing: 10) {
                ZStack {
                    VideoPlayer(player: player)
                        .allowsHitTesting(false)
                    PrivacyMaskEditor(
                        regions: $model.privacyRegions,
                        selectedRegionID: $model.selectedPrivacyMaskID,
                        onCreate: model.appendPrivacyMask(from:to:)
                    )
                }
                .aspectRatio(metadata.pixelSize.width / metadata.pixelSize.height, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 280)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                HStack {
                    Button("播放 / 暂停", action: preview.togglePlayback)
                        .focusable(false)
                    Text("拖拽预览可新增遮挡区域；拖动区域可移动，右下角圆点可调整大小。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("播放位置：\(formattedDuration(preview.currentTime))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                PrivacyMaskTimeline(
                    regions: model.privacyRegions,
                    selectedRegionID: model.selectedPrivacyMaskID,
                    duration: metadata.duration,
                    currentTime: preview.currentTime
                )
            }
        } else if model.selectedVideo != nil {
            Text("正在准备视频预览与遮挡画布…")
                .foregroundStyle(.secondary)
        } else {
            Text("添加并选择一个视频后，可在预览中拖拽创建遮挡区域。")
                .foregroundStyle(.secondary)
        }
    }

    private func privacyMaskCoordinateBinding(
        for id: UUID,
        keyPath: WritableKeyPath<PrivacyMaskRegion, Double>
    ) -> Binding<Double> {
        Binding(
            get: {
                guard let region = model.privacyRegions.first(where: { $0.id == id }) else { return 0 }
                return region[keyPath: keyPath]
            },
            set: { rawValue in
                guard rawValue.isFinite,
                      let index = model.privacyRegions.firstIndex(where: { $0.id == id }) else { return }
                var region = model.privacyRegions[index]
                region[keyPath: keyPath] = rawValue
                region.width = min(max(0.02, region.width), 1)
                region.height = min(max(0.02, region.height), 1)
                region.x = min(max(0, region.x), 1 - region.width)
                region.y = min(max(0, region.y), 1 - region.height)
                model.privacyRegions[index] = region
            }
        )
    }

    private func privacyMaskTimeBinding(
        for id: UUID,
        keyPath: WritableKeyPath<PrivacyMaskRegion, Double>
    ) -> Binding<Double> {
        Binding(
            get: {
                guard let region = model.privacyRegions.first(where: { $0.id == id }) else { return 0 }
                return region[keyPath: keyPath]
            },
            set: { rawValue in
                guard rawValue.isFinite,
                      let index = model.privacyRegions.firstIndex(where: { $0.id == id }) else { return }
                let duration = max(0.01, model.metadata?.duration ?? 1)
                var region = model.privacyRegions[index]
                region[keyPath: keyPath] = min(duration, max(0, rawValue))
                region.startTime = min(max(0, region.startTime), max(0, duration - 0.01))
                region.endTime = min(duration, max(region.startTime + 0.01, region.endTime))
                model.privacyRegions[index] = region
            }
        )
    }

    private func privacyMaskFullDurationBinding(for id: UUID) -> Binding<Bool> {
        Binding(
            get: {
                model.privacyRegions.first(where: { $0.id == id })?.appliesToEntireVideo ?? true
            },
            set: { appliesToEntireVideo in
                guard let index = model.privacyRegions.firstIndex(where: { $0.id == id }) else { return }
                model.privacyRegions[index].appliesToEntireVideo = appliesToEntireVideo
                if !appliesToEntireVideo {
                    model.privacyRegions[index].startTime = 0
                    model.privacyRegions[index].endTime = max(0.01, model.metadata?.duration ?? 1)
                }
            }
        )
    }

    private func privacyMaskRegionSettings(_ region: PrivacyMaskRegion, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Button("区域 \(index + 1)") {
                    model.selectedPrivacyMaskID = region.id
                }
                .buttonStyle(.bordered)
                .tint(model.selectedPrivacyMaskID == region.id ? .accentColor : .gray)
                .focusable(false)

                Picker("遮挡方式", selection: Binding(
                    get: { model.privacyRegions.first(where: { $0.id == region.id })?.style ?? region.style },
                    set: { style in
                        guard let targetIndex = model.privacyRegions.firstIndex(where: { $0.id == region.id }) else { return }
                        model.privacyRegions[targetIndex].style = style
                    }
                )) {
                    ForEach(PrivacyMaskStyle.allCases) { style in
                        Text(style.rawValue).tag(style)
                    }
                }
                .labelsHidden()
                .frame(width: 130)
                .focusable(false)

                Spacer()

                if model.privacyRegions.count > 1 {
                    Button("删除") {
                        model.selectedPrivacyMaskID = region.id
                        model.removeSelectedPrivacyMask()
                    }
                    .focusable(false)
                }
            }

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                GridRow {
                    Text("X")
                    TextField("0–1", value: privacyMaskCoordinateBinding(for: region.id, keyPath: \.x), format: .number.precision(.fractionLength(0 ... 4)))
                        .frame(width: 95)
                    Text("Y")
                    TextField("0–1", value: privacyMaskCoordinateBinding(for: region.id, keyPath: \.y), format: .number.precision(.fractionLength(0 ... 4)))
                        .frame(width: 95)
                }
                GridRow {
                    Text("宽")
                    TextField("0–1", value: privacyMaskCoordinateBinding(for: region.id, keyPath: \.width), format: .number.precision(.fractionLength(0 ... 4)))
                        .frame(width: 95)
                    Text("高")
                    TextField("0–1", value: privacyMaskCoordinateBinding(for: region.id, keyPath: \.height), format: .number.precision(.fractionLength(0 ... 4)))
                        .frame(width: 95)
                }
                if region.style == .solid {
                    GridRow {
                        Text("色块颜色")
                        ColorPicker("色块颜色", selection: model.privacyMaskColorBinding(for: region.id), supportsOpacity: false)
                            .labelsHidden()
                            .focusable(false)
                    }
                }
                GridRow {
                    Text("生效时段")
                    Toggle("全时段", isOn: privacyMaskFullDurationBinding(for: region.id))
                        .focusable(false)
                }
                if !region.appliesToEntireVideo {
                    GridRow {
                        Text("开始 / 结束")
                        HStack(spacing: 6) {
                            TextField("开始秒数", value: privacyMaskTimeBinding(for: region.id, keyPath: \.startTime), format: .number.precision(.fractionLength(0 ... 3)))
                                .frame(width: 95)
                            Text("至")
                            TextField("结束秒数", value: privacyMaskTimeBinding(for: region.id, keyPath: \.endTime), format: .number.precision(.fractionLength(0 ... 3)))
                                .frame(width: 95)
                            Text("秒")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(model.selectedPrivacyMaskID == region.id ? Color.accentColor.opacity(0.08) : Color.primary.opacity(0.035))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(model.selectedPrivacyMaskID == region.id ? Color.accentColor.opacity(0.7) : Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var toolPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("工具")
                .font(.headline)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 108, maximum: 138), spacing: 7)],
                alignment: .leading,
                spacing: 7
            ) {
                ForEach(ToolboxTool.allCases) { tool in
                    Button {
                        model.selectedTool = tool
                    } label: {
                        Text(tool.rawValue)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .focusable(false)
                    .foregroundStyle(model.selectedTool == tool ? Color.white : Color.primary)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(model.selectedTool == tool ? Color.accentColor : Color.primary.opacity(0.06))
                    )
                    .accessibilityLabel(tool.rawValue)
                }
            }
        }
        .disabled(model.isProcessing)
    }

    private var stableToolSettingsHeight: CGFloat {
        switch model.selectedTool {
        case .frames, .videoExport, .conversion:
            return 180
        case .splitMerge, .transform, .canvas, .compression, .subtitles, .thumbnails,
             .watermark, .gif, .audio, .timeAudio, .introOutro, .privacyMask:
            return 0
        }
    }

    @ViewBuilder
    private var failureSection: some View {
        if !model.failureMessages.isEmpty {
            GroupBox("失败项（\(model.failureMessages.count)）") {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(model.failureMessages, id: \.self) { message in
                        Text(message).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private var actionSection: some View {
        if !model.queue.isEmpty || !model.resultURLs.isEmpty {
            HStack {
                if !model.resultURLs.isEmpty {
                    Button("在 Finder 中显示结果（\(model.resultURLs.count)）", action: model.revealResults)
                        .focusable(false)
                }
                Spacer()
                if model.isProcessing {
                    Button("取消处理", role: .destructive, action: model.cancelCurrentProcessing)
                        .focusable(false)
                        .disabled(model.isCancellationRequested)
                }
                Button(model.actionTitle, action: model.startSelectedTool)
                    .keyboardShortcut(.defaultAction)
                    .focusable(false)
                    .disabled(!model.canStartSelectedTool)
            }
        }
    }

    private func compactWindowForEmptyQueueIfNeeded(_ suppliedWindow: NSWindow? = nil) {
        guard model.queue.isEmpty, let window = suppliedWindow ?? appWindow else { return }
        let targetContentHeight: CGFloat = 520
        let targetFrameHeight = window.frameRect(
            forContentRect: NSRect(x: 0, y: 0, width: window.contentLayoutRect.width, height: targetContentHeight)
        ).height
        guard window.frame.height > targetFrameHeight + 1 else { return }

        var frame = window.frame
        frame.origin.y += frame.height - targetFrameHeight
        frame.size.height = targetFrameHeight
        window.setFrame(frame, display: true, animate: true)
    }

    @ViewBuilder
    private var toolSettings: some View {
        switch model.selectedTool {
        case .frames:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("抽帧间隔")
                    HStack {
                        TextField("秒", value: $model.interval, format: .number.precision(.fractionLength(1 ... 3)))
                            .frame(width: 90)
                        Text("秒抽取一张；应用会对队列中的每个视频依次执行。")
                            .foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Text("输出分辨率")
                    HStack {
                        Picker("输出分辨率", selection: $model.resolutionOption) {
                            ForEach(ResolutionOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                        if model.resolutionOption == .customLongEdge {
                            TextField("长边像素", value: $model.customLongEdge, format: .number)
                                .frame(width: 100)
                            Text("px")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                GridRow {
                    Text("输出格式")
                    Picker("输出格式", selection: $model.frameImageFormat) {
                        ForEach(FrameImageFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 190)
                }
                GridRow {
                    Text("格式说明")
                    Text(model.frameImageFormat.detail)
                        .foregroundStyle(.secondary)
                }
            }
        case .videoExport:
            VStack(alignment: .leading, spacing: 16) {
                videoTrimPreview

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Text("平台预设")
                        Picker("平台预设", selection: $model.platformExportPreset) {
                            ForEach(PlatformExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 250)
                        .focusable(false)
                    }
                    if model.platformExportPreset != .none {
                        GridRow {
                            Text("预设参数")
                            Text(model.platformExportPreset.detail)
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("导出质量")
                        Picker("导出质量", selection: $model.exportPreset) {
                            ForEach(VideoExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                        .disabled(model.platformExportPreset != .none)
                    }
                    GridRow {
                        Text("导出范围")
                        Toggle("每个视频完整导出", isOn: $model.exportEntireVideo)
                            .focusable(false)
                    }
                    GridRow {
                        Text("开始 / 结束")
                        HStack {
                            TextField("开始", value: $model.trimStart, format: .number.precision(.fractionLength(1 ... 3)))
                                .frame(width: 90)
                            Text("至")
                            TextField("结束", value: $model.trimEnd, format: .number.precision(.fractionLength(1 ... 3)))
                                .frame(width: 90)
                            Text("秒")
                                .foregroundStyle(.secondary)
                            if let duration = model.metadata?.duration {
                                Text("所选视频总长：\(formattedDuration(duration))")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(model.exportEntireVideo)
                    }
                    GridRow {
                        Text("输出格式")
                        Text(model.platformExportPreset == .none ? "优先 MP4；当前预设不支持时自动使用 MOV" : "MP4（H.264 + AAC）；画面等比缩放并补黑边")
                            .foregroundStyle(.secondary)
                    }
                    GridRow {
                        Text("隐私元数据")
                        Toggle("导出时清理设备、创建时间、位置和章节信息", isOn: $model.removeMetadataOnExport)
                            .focusable(false)
                    }
                }
                outputPreviewDetails(
                    VideoExporter.outputPreview(
                        outputFormat: .mp4,
                        preset: model.exportPreset,
                        platformPreset: model.platformExportPreset,
                        metadata: model.metadata
                    )
                )
                Text(model.platformExportPreset == .none
                    ? "清理元数据会改用内置 FFmpeg 重新编码为 MP4，以避免保留原始文件中的可识别信息。"
                    : "平台预设会覆盖手动质量中的尺寸、帧率和码率；裁剪范围、元数据清理与同名文件策略仍然生效。")
                    .foregroundStyle(.secondary)
            }
        case .splitMerge:
            VStack(alignment: .leading, spacing: 14) {
                Picker("处理方式", selection: $model.splitMergeMode) {
                    ForEach(SplitMergeMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .focusable(false)

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    switch model.splitMergeMode {
                    case .split:
                        GridRow {
                            Text("分割时长")
                            HStack {
                                TextField("秒", value: $model.splitDuration, format: .number.precision(.fractionLength(0 ... 2)))
                                    .frame(width: 100)
                                Text("秒；每个视频将输出到独立的同名文件夹。")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    case .merge:
                        GridRow {
                            Text("合并顺序")
                            Text("按处理队列从上到下的顺序合并；至少需要两个视频。")
                                .foregroundStyle(.secondary)
                        }
                        GridRow {
                            Text("转场效果")
                            Picker("转场效果", selection: $model.mergeTransition) {
                                ForEach(VideoTransition.allCases) { transition in
                                    Text(transition.rawValue).tag(transition)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 220)
                            .focusable(false)
                        }
                        if model.mergeTransition != .none {
                            GridRow {
                                Text("转场时长")
                                HStack {
                                    TextField("秒", value: $model.mergeTransitionDuration, format: .number.precision(.fractionLength(1 ... 3)))
                                        .frame(width: 100)
                                    Text("秒；每一次转场会让总时长减少该时长。")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        GridRow {
                            Text("预计总时长")
                            if let duration = model.mergeEstimatedDuration {
                                Text("\(formattedDuration(duration))（按当前队列与转场设置计算）")
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("正在读取队列视频时长…")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GridRow {
                        Text("导出质量")
                        Picker("导出质量", selection: $model.exportPreset) {
                            ForEach(VideoExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                    GridRow {
                        Text("提示")
                        Text(model.splitMergeMode == .split
                            ? "分割时会重新编码，以确保每段均可独立播放。"
                            : model.mergeTransition == .none
                                ? "合并时会统一重新编码，提升不同来源视频的兼容性。"
                                : "会自动统一画布、帧率和音频格式；没有音频的片段会补静音。")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        case .transform:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("裁剪比例")
                    Picker("裁剪比例", selection: $model.transformCropAspect) {
                        ForEach(VideoCropAspect.allCases) { aspect in
                            Text(aspect.rawValue).tag(aspect)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .focusable(false)
                }
                if model.transformCropAspect == .custom {
                    GridRow {
                        Text("自定义比例")
                        HStack {
                            TextField("宽", value: $model.transformCustomAspectWidth, format: .number)
                                .frame(width: 80)
                            Text(":")
                            TextField("高", value: $model.transformCustomAspectHeight, format: .number)
                                .frame(width: 80)
                            Text("将从画面中央裁剪")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                GridRow {
                    Text("旋转")
                    Picker("旋转", selection: $model.transformRotation) {
                        ForEach(VideoRotation.allCases) { rotation in
                            Text(rotation.rawValue).tag(rotation)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .focusable(false)
                }
                GridRow {
                    Text("镜像")
                    Toggle("水平镜像", isOn: $model.transformHorizontalFlip)
                        .focusable(false)
                }
                GridRow {
                    Text("输出尺寸")
                    HStack {
                        Picker("输出尺寸", selection: $model.transformResizeOption) {
                            ForEach(VideoResizeOption.allCases) { option in
                                Text(option.rawValue).tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                        if model.transformResizeOption == .customLongEdge {
                            TextField("长边像素", value: $model.transformCustomLongEdge, format: .number)
                                .frame(width: 100)
                            Text("px")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                GridRow {
                    Text("导出质量")
                    Picker("导出质量", selection: $model.exportPreset) {
                        ForEach(VideoExportPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .focusable(false)
                }
            }
        case .canvas:
            VStack(alignment: .leading, spacing: 14) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Text("目标画布")
                        Picker("目标画布", selection: $model.canvasAspect) {
                            ForEach(CanvasAspect.allCases) { aspect in
                                Text(aspect.rawValue).tag(aspect)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                    GridRow {
                        Text("背景填充")
                        Picker("背景填充", selection: $model.canvasBackgroundStyle) {
                            ForEach(CanvasBackgroundStyle.allCases) { style in
                                Text(style.rawValue).tag(style)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                    if model.canvasBackgroundStyle == .customColor {
                        GridRow {
                            Text("背景颜色")
                            ColorPicker("背景颜色", selection: $model.canvasCustomBackgroundColor, supportsOpacity: false)
                                .labelsHidden()
                                .frame(width: 220, alignment: .leading)
                                .focusable(false)
                        }
                    }
                    GridRow {
                        Text("主体缩放")
                        HStack {
                            Slider(value: $model.canvasContentScale, in: 0.25 ... 1.5, step: 0.05)
                                .frame(width: 220)
                            Text("\(Int((model.canvasContentScale * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    GridRow {
                        Text("上下偏移")
                        HStack {
                            Slider(value: $model.canvasVerticalOffsetPercent, in: -40 ... 40, step: 1)
                                .frame(width: 220)
                            Text("\(Int(model.canvasVerticalOffsetPercent.rounded()))%")
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                    }
                    GridRow {
                        Text("导出质量")
                        Picker("导出质量", selection: $model.exportPreset) {
                            ForEach(VideoExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                }
                Text("画面会等比缩放并放入目标画布；超出画布的部分会裁切。模糊和镜像背景会使用同一视频画面生成，音频轨道会保留。")
                    .foregroundStyle(.secondary)
            }
        case .compression:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("压缩预设")
                    Picker("压缩预设", selection: $model.compressionProfile) {
                        ForEach(CompressionPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .focusable(false)
                }
                GridRow {
                    Text("预设说明")
                    Text(model.compressionProfile.detail)
                        .foregroundStyle(.secondary)
                }
                GridRow {
                    Text("目标尺寸")
                    Text("最长边不超过 \(model.compressionProfile.maximumLongEdge) px")
                        .foregroundStyle(.secondary)
                }
                GridRow {
                    Text("体积预估")
                    if let metadata = model.metadata {
                        let bytes = VideoExporter.estimatedCompressedFileSize(
                            duration: metadata.duration,
                            profile: model.compressionProfile,
                            hasAudio: metadata.hasAudio
                        )
                        Text("所选视频约 \(formattedFileSize(bytes))（实际体积取决于画面复杂度）")
                            .foregroundStyle(.secondary)
                    } else {
                        Text("选择队列中的视频后显示预估体积。")
                            .foregroundStyle(.secondary)
                    }
                }
            }
        case .conversion:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("目标格式")
                    Picker("目标格式", selection: $model.conversionFormat) {
                        ForEach(VideoOutputFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)
                    .focusable(false)
                }
                GridRow {
                    Text("格式说明")
                    Text(model.conversionFormat.detail)
                        .foregroundStyle(.secondary)
                }
                GridRow {
                    Text("导出质量")
                    Picker("导出质量", selection: $model.exportPreset) {
                        ForEach(VideoExportPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                    .focusable(false)
                }
                GridRow {
                    Text("转换范围")
                    Text("始终转换每个视频的完整内容，并尽量保留原有音频轨道")
                        .foregroundStyle(.secondary)
                }
                GridRow {
                    Text("提示")
                    Text(model.conversionFormat.usesBundledFFmpeg
                        ? "该格式使用 App 内置 FFmpeg 导出；“保持原画”取决于源文件兼容性。"
                        : "“保持原画”取决于源文件兼容性；若失败，请改用“高质量”。")
                        .foregroundStyle(.secondary)
                }
            }
            outputPreviewDetails(
                VideoExporter.outputPreview(
                    outputFormat: model.conversionFormat,
                    preset: model.exportPreset,
                    metadata: model.metadata
                )
            )
            Text(model.conversionFormat.transparencyDetail)
                .font(.caption)
                .foregroundStyle(.secondary)
        case .subtitles:
            VStack(alignment: .leading, spacing: 14) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Text("SRT 字幕")
                        HStack {
                            Text(model.subtitleURL?.lastPathComponent ?? "尚未选择字幕文件")
                                .lineLimit(1)
                                .foregroundStyle(model.subtitleURL == nil ? .secondary : .primary)
                            Button("选择 SRT…") {
                                model.chooseSubtitleFile()
                            }
                            .focusable(false)
                        }
                    }
                    GridRow {
                        Text("文字字号")
                        HStack {
                            TextField("字号", value: $model.subtitleFontSize, format: .number.precision(.fractionLength(0 ... 1)))
                                .frame(width: 100)
                            Text("px（12–160）")
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("字幕位置")
                        Picker("字幕位置", selection: $model.subtitlePosition) {
                            ForEach(SubtitlePosition.allCases) { position in
                                Text(position.rawValue).tag(position)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 180)
                        .focusable(false)
                    }
                    GridRow {
                        Text("字幕透明度")
                        HStack {
                            Slider(value: $model.subtitleOpacity, in: 0 ... 1, step: 0.05)
                                .frame(width: 220)
                            Text("\(Int((model.subtitleOpacity * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                }
                Text("仅支持标准 .srt 格式。字幕会按其时间码烧录到队列中的每个视频，请确保字幕与视频时长匹配。")
                    .foregroundStyle(.secondary)
            }
        case .thumbnails:
            VStack(alignment: .leading, spacing: 14) {
                Picker("生成方式", selection: $model.thumbnailMode) {
                    ForEach(ThumbnailMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .focusable(false)

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    if model.thumbnailMode == .cover {
                        GridRow {
                            Text("封面时间")
                            HStack {
                                TextField("秒", value: $model.coverTime, format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 100)
                                Text("秒；超出视频时长时会使用最后可用画面。")
                                .foregroundStyle(.secondary)
                            }
                        }
                        GridRow {
                            Text("发布尺寸")
                            Picker("发布尺寸", selection: $model.coverAspect) {
                                ForEach(CoverCanvasAspect.allCases) { aspect in
                                    Text(aspect.rawValue).tag(aspect)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 190)
                            .focusable(false)
                        }
                        GridRow {
                            Text("背景")
                            HStack {
                                Picker("背景", selection: $model.coverBackgroundStyle) {
                                    ForEach(CoverBackgroundStyle.allCases) { style in
                                        Text(style.rawValue).tag(style)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 150)
                                .focusable(false)
                                if model.coverBackgroundStyle == .color {
                                    ColorPicker("背景颜色", selection: $model.coverBackgroundColor, supportsOpacity: false)
                                        .labelsHidden()
                                        .focusable(false)
                                }
                            }
                        }
                        GridRow {
                            Text("标题")
                            TextField("可选，例如：新品发布", text: $model.coverTitle)
                                .frame(width: 280)
                        }
                        GridRow {
                            Text("副标题")
                            TextField("可选，例如：今日 20:00", text: $model.coverSubtitle)
                                .frame(width: 280)
                        }
                        GridRow {
                            Text("Logo")
                            HStack(spacing: 8) {
                                Text(model.coverLogoURL?.lastPathComponent ?? "未添加")
                                    .lineLimit(1)
                                    .foregroundStyle(model.coverLogoURL == nil ? .secondary : .primary)
                                    .frame(width: 185, alignment: .leading)
                                Button("选择…", action: model.chooseCoverLogo)
                                    .focusable(false)
                                if model.coverLogoURL != nil {
                                    Button("清除") { model.coverLogoURL = nil }
                                        .focusable(false)
                                }
                            }
                        }
                        GridRow {
                            Text("图片水印")
                            HStack(spacing: 8) {
                                Text(model.coverImageWatermarkURL?.lastPathComponent ?? "未添加")
                                    .lineLimit(1)
                                    .foregroundStyle(model.coverImageWatermarkURL == nil ? .secondary : .primary)
                                    .frame(width: 185, alignment: .leading)
                                Button("选择…", action: model.chooseCoverImageWatermark)
                                    .focusable(false)
                                if model.coverImageWatermarkURL != nil {
                                    Button("清除") { model.coverImageWatermarkURL = nil }
                                        .focusable(false)
                                }
                            }
                        }
                    } else {
                        GridRow {
                            Text("缩略图布局")
                            HStack {
                                TextField("行", value: $model.contactSheetRows, format: .number)
                                    .frame(width: 70)
                                Text("行 ×")
                                TextField("列", value: $model.contactSheetColumns, format: .number)
                                    .frame(width: 70)
                                Text("列；等时间间隔抽取画面。")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GridRow {
                        Text("图片长边")
                        HStack {
                            TextField("长边像素", value: $model.thumbnailLongEdge, format: .number)
                                .frame(width: 100)
                            Text("px")
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("输出格式")
                        Picker("输出格式", selection: $model.thumbnailImageFormat) {
                            ForEach(FrameImageFormat.allCases) { format in
                                Text(format.rawValue).tag(format)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 190)
                        .focusable(false)
                    }
                    GridRow {
                        Text("格式说明")
                        Text(model.thumbnailImageFormat.detail)
                            .foregroundStyle(.secondary)
                    }
                }
                if model.thumbnailMode == .cover {
                    Text("封面会先按发布尺寸创建画布，再以完整画面置中显示。标题与副标题位于底部信息带，Logo 位于右上角，图片水印位于右下角。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        case .watermark:
            VStack(alignment: .leading, spacing: 16) {
                Picker("水印类型", selection: $model.watermarkSource) {
                    ForEach(WatermarkSource.allCases) { source in
                        Text(source.rawValue).tag(source)
                    }
                }
                .pickerStyle(.segmented)

                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    switch model.watermarkSource {
                    case .text:
                        GridRow {
                            Text("水印文字")
                            TextField("请输入文字", text: $model.watermarkText)
                                .frame(minWidth: 360)
                        }
                        GridRow {
                            Text("文字字号")
                            HStack {
                                TextField("字号", value: $model.watermarkFontSize, format: .number.precision(.fractionLength(0 ... 1)))
                                    .frame(width: 100)
                                Text("px（8–240）")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    case .image:
                        GridRow {
                            Text("水印图片")
                            HStack {
                                Text(model.watermarkImageURL?.lastPathComponent ?? "尚未选择图片")
                                    .lineLimit(1)
                                    .foregroundStyle(model.watermarkImageURL == nil ? .secondary : .primary)
                                Button("选择图片…") {
                                    model.chooseWatermarkImage()
                                }
                            }
                        }
                        GridRow {
                            Text("图片宽度")
                            HStack {
                                TextField("百分比", value: $model.watermarkImageWidthPercent, format: .number.precision(.fractionLength(0 ... 1)))
                                    .frame(width: 100)
                                Text("% 画面宽度（5–80%）")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GridRow {
                        Text("水印透明度")
                        HStack {
                            Slider(value: $model.watermarkOpacity, in: 0 ... 1, step: 0.05)
                                .frame(width: 220)
                            Text("\(Int((model.watermarkOpacity * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 42, alignment: .trailing)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("九宫格位置")
                    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                        GridRow {
                            watermarkPositionButton(.topLeft)
                            watermarkPositionButton(.top)
                            watermarkPositionButton(.topRight)
                        }
                        GridRow {
                            watermarkPositionButton(.left)
                            watermarkPositionButton(.center)
                            watermarkPositionButton(.right)
                        }
                        GridRow {
                            watermarkPositionButton(.bottomLeft)
                            watermarkPositionButton(.bottom)
                            watermarkPositionButton(.bottomRight)
                        }
                    }
                }

                Text("水印会应用到每个视频的完整画面；导出使用当前选择的质量，并尽量保留原有音频。")
                    .foregroundStyle(.secondary)
            }
        case .gif:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("导出范围")
                    Toggle("每个视频完整导出", isOn: $model.exportEntireVideo)
                }
                GridRow {
                    Text("开始 / 结束")
                    HStack {
                        TextField("开始", value: $model.trimStart, format: .number.precision(.fractionLength(1 ... 3)))
                            .frame(width: 90)
                        Text("至")
                        TextField("结束", value: $model.trimEnd, format: .number.precision(.fractionLength(1 ... 3)))
                            .frame(width: 90)
                        Text("秒")
                            .foregroundStyle(.secondary)
                        if let duration = model.metadata?.duration {
                            Text("所选视频总长：\(formattedDuration(duration))")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(model.exportEntireVideo)
                }
                GridRow {
                    Text("GIF 长边")
                    HStack {
                        TextField("像素", value: $model.gifLongEdge, format: .number)
                            .frame(width: 100)
                        Text("px（建议 640–1280）")
                            .foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Text("GIF 帧率")
                    HStack {
                        TextField("FPS", value: $model.gifFramesPerSecond, format: .number.precision(.fractionLength(0 ... 1)))
                            .frame(width: 100)
                        Text("FPS（建议 8–15）")
                            .foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Text("输出格式")
                    Text("GIF 循环播放；单个 GIF 最多 600 帧，过长请裁剪或降低帧率")
                        .foregroundStyle(.secondary)
                }
            }
        case .audio:
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    Text("音频格式")
                    Picker("音频格式", selection: $model.audioFormat) {
                        ForEach(AudioExportFormat.allCases) { format in
                            Text(format.rawValue).tag(format)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 210)
                }
                GridRow {
                    Text("格式说明")
                    Text(model.audioFormat.detail)
                        .foregroundStyle(.secondary)
                }
                GridRow {
                    Text("批量处理")
                    Text("将依次导出队列中每个含音频轨道的视频；失败项不会影响其余任务。")
                        .foregroundStyle(.secondary)
                }
            }
        case .timeAudio:
            VStack(alignment: .leading, spacing: 16) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Text("播放速度")
                        Picker("播放速度", selection: $model.timeAudioSpeed) {
                            ForEach(VideoPlaybackSpeed.allCases) { speed in
                                Text(speed.title).tag(speed)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 180)
                        .focusable(false)
                    }
                    GridRow {
                        Text("倒放")
                        Toggle("同步倒放原声", isOn: $model.timeAudioReverse)
                            .focusable(false)
                    }
                    GridRow {
                        Text("定格画面")
                        Toggle("在指定时间点定格", isOn: $model.timeAudioFreezeEnabled)
                            .focusable(false)
                    }
                    if model.timeAudioFreezeEnabled {
                        GridRow {
                            Text("定格时间")
                            HStack {
                                TextField("秒", value: $model.timeAudioFreezeTime, format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 100)
                                Text("秒（按变速、倒放后的时间轴计算）")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        GridRow {
                            Text("定格时长")
                            HStack {
                                TextField("秒", value: $model.timeAudioFreezeDuration, format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 100)
                                Text("秒；定格期间原声会插入静音保持同步")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GridRow {
                        Text("原声音轨")
                        Toggle("移除原声（输出不保留原声音轨）", isOn: $model.removeOriginalAudio)
                            .focusable(false)
                    }
                    GridRow {
                        Text("原声音量")
                        HStack {
                            Slider(value: $model.originalAudioVolume, in: 0 ... 2, step: 0.05)
                                .frame(width: 220)
                            Text("\(Int((model.originalAudioVolume * 100).rounded()))%")
                                .monospacedDigit()
                                .frame(width: 48, alignment: .trailing)
                        }
                        .disabled(model.removeOriginalAudio)
                    }
                    GridRow {
                        Text("替换原声")
                        HStack(spacing: 8) {
                            Text(model.replacementAudioURL?.lastPathComponent ?? "未选择")
                                .lineLimit(1)
                                .foregroundStyle(model.replacementAudioURL == nil ? .secondary : .primary)
                                .frame(maxWidth: 260, alignment: .leading)
                            Button("选择音频…", action: model.chooseReplacementAudio)
                                .focusable(false)
                            if model.replacementAudioURL != nil {
                                Button("清除") {
                                    model.replacementAudioURL = nil
                                }
                                .focusable(false)
                            }
                        }
                    }
                    if model.replacementAudioURL != nil {
                        GridRow {
                            Text("替换音量")
                            HStack {
                                Slider(value: $model.replacementAudioVolume, in: 0 ... 2, step: 0.05)
                                    .frame(width: 220)
                                Text("\(Int((model.replacementAudioVolume * 100).rounded()))%")
                                    .monospacedDigit()
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                    }
                    GridRow {
                        Text("背景音乐")
                        HStack(spacing: 8) {
                            Text(model.backgroundMusicURL?.lastPathComponent ?? "未添加 BGM")
                                .lineLimit(1)
                                .foregroundStyle(model.backgroundMusicURL == nil ? .secondary : .primary)
                                .frame(maxWidth: 260, alignment: .leading)
                            Button("选择音乐…") {
                                model.chooseBackgroundMusic()
                            }
                            .focusable(false)
                            if model.backgroundMusicURL != nil {
                                Button("清除") {
                                    model.backgroundMusicURL = nil
                                }
                                .focusable(false)
                            }
                        }
                    }
                    if model.backgroundMusicURL != nil {
                        GridRow {
                            Text("BGM 音量")
                            HStack {
                                Slider(value: $model.backgroundMusicVolume, in: 0 ... 2, step: 0.05)
                                    .frame(width: 220)
                                Text("\(Int((model.backgroundMusicVolume * 100).rounded()))%")
                                    .monospacedDigit()
                                    .frame(width: 48, alignment: .trailing)
                            }
                        }
                        GridRow {
                            Text("BGM 循环")
                            Toggle("循环到视频结束", isOn: $model.loopBackgroundMusic)
                                .focusable(false)
                        }
                        GridRow {
                            Text("BGM 开始")
                            HStack {
                                TextField("秒", value: $model.backgroundMusicStartTime, format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 100)
                                Text("秒后开始播放")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        GridRow {
                            Text("BGM 裁剪")
                            HStack {
                                Text("从")
                                TextField("秒", value: $model.backgroundMusicTrimStartTime, format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 85)
                                Text("秒开始")
                                Toggle("设置结束", isOn: Binding(
                                    get: { model.backgroundMusicTrimEndTime != nil },
                                    set: { enabled in
                                        model.backgroundMusicTrimEndTime = enabled
                                            ? max(model.backgroundMusicTrimStartTime + 0.01, model.backgroundMusicTrimEndTime ?? model.backgroundMusicTrimStartTime + 30)
                                            : nil
                                    }
                                ))
                                .focusable(false)
                                if model.backgroundMusicTrimEndTime != nil {
                                    TextField("结束", value: Binding(
                                        get: { model.backgroundMusicTrimEndTime ?? 0 },
                                        set: { model.backgroundMusicTrimEndTime = max($0, model.backgroundMusicTrimStartTime + 0.01) }
                                    ), format: .number.precision(.fractionLength(0 ... 3)))
                                    .frame(width: 85)
                                    Text("秒")
                                }
                            }
                        }
                    }
                    GridRow {
                        Text("音频淡入")
                        HStack {
                            TextField("秒", value: $model.audioFadeInDuration, format: .number.precision(.fractionLength(0 ... 3)))
                                .frame(width: 100)
                            Text("秒")
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("音频淡出")
                        HStack {
                            TextField("秒", value: $model.audioFadeOutDuration, format: .number.precision(.fractionLength(0 ... 3)))
                                .frame(width: 100)
                            Text("秒")
                                .foregroundStyle(.secondary)
                        }
                    }
                    GridRow {
                        Text("导出质量")
                        Picker("导出质量", selection: $model.exportPreset) {
                            ForEach(VideoExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                }
                GroupBox("附加混音轨道") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("为当前视频添加额外音频，可单独设置开始、裁剪、循环、音量和淡入淡出。")
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("添加音频…", action: model.addAdditionalAudioTracks)
                                .focusable(false)
                        }
                        ForEach($model.additionalAudioTracks) { $track in
                            AudioOverlayTrackEditor(track: $track) {
                                model.removeAdditionalAudioTrack(id: track.id)
                            }
                        }
                    }
                    .padding(.top, 2)
                }
                Text("替换原声会自动移除原声；倒放只影响未移除的原声，BGM 和附加轨道保持正向播放。")
                    .foregroundStyle(.secondary)
            }
        case .introOutro:
            VStack(alignment: .leading, spacing: 16) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 14) {
                    GridRow {
                        Text("片头视频")
                        HStack(spacing: 8) {
                            Text(model.introVideoURL?.lastPathComponent ?? "未添加")
                                .lineLimit(1)
                                .foregroundStyle(model.introVideoURL == nil ? .secondary : .primary)
                                .frame(maxWidth: 280, alignment: .leading)
                            Button("选择片头…") {
                                model.chooseIntroVideo()
                            }
                            .focusable(false)
                            if model.introVideoURL != nil {
                                Button("清除") {
                                    model.introVideoURL = nil
                                }
                                .focusable(false)
                            }
                        }
                    }
                    GridRow {
                        Text("片尾视频")
                        HStack(spacing: 8) {
                            Text(model.outroVideoURL?.lastPathComponent ?? "未添加")
                                .lineLimit(1)
                                .foregroundStyle(model.outroVideoURL == nil ? .secondary : .primary)
                                .frame(maxWidth: 280, alignment: .leading)
                            Button("选择片尾…") {
                                model.chooseOutroVideo()
                            }
                            .focusable(false)
                            if model.outroVideoURL != nil {
                                Button("清除") {
                                    model.outroVideoURL = nil
                                }
                                .focusable(false)
                            }
                        }
                    }
                    GridRow {
                        Text("转场效果")
                        Picker("转场效果", selection: $model.introOutroTransition) {
                            ForEach(VideoTransition.allCases) { transition in
                                Text(transition.rawValue).tag(transition)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                    if model.introOutroTransition != .none {
                        GridRow {
                            Text("转场时长")
                            HStack {
                                TextField("秒", value: $model.introOutroTransitionDuration, format: .number.precision(.fractionLength(1 ... 3)))
                                    .frame(width: 100)
                                Text("秒；片头/主视频/片尾的每个衔接处都会应用。")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    GridRow {
                        Text("导出质量")
                        Picker("导出质量", selection: $model.exportPreset) {
                            ForEach(VideoExportPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 220)
                        .focusable(false)
                    }
                }
                Text("片头和片尾会分别添加到队列中每个视频的前后。不同分辨率会自动等比缩放、留边适配；没有音频的片段会自动补静音。")
                    .foregroundStyle(.secondary)
            }
        case .privacyMask:
            VStack(alignment: .leading, spacing: 14) {
                privacyMaskPreview

                HStack {
                    Button("新增区域") {
                        model.addPrivacyMask()
                    }
                    .focusable(false)

                    Button("删除所选区域") {
                        model.removeSelectedPrivacyMask()
                    }
                    .focusable(false)
                    .disabled(model.privacyRegions.count <= 1 || model.selectedPrivacyMaskID == nil)

                    Spacer()

                    Picker("导出质量", selection: $model.exportPreset) {
                        ForEach(VideoExportPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 180)
                    .focusable(false)
                }

                Text("拖拽预览可直接创建、移动和调整多个区域。坐标以画面比例（0–1）保存；同一组规则会复制到队列中的所有视频，并按每个视频的实际分辨率适配。处理模板也会保存这些规则。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ForEach(Array(model.privacyRegions.enumerated()), id: \.element.id) { index, region in
                    privacyMaskRegionSettings(region, index: index)
                }
            }
        }
    }

    @ViewBuilder
    private var processingStatus: some View {
        if model.isProcessing {
            if (model.selectedTool == .frames || model.selectedTool == .gif), model.totalFrames > 0 {
                ProgressView(value: model.progress) {
                    Text(model.statusMessage)
                } currentValueLabel: {
                    Text("视频 \(model.currentVideoIndex) / \(model.totalVideos) · \(Int(model.progress * 100))%")
                }
            } else {
                ProgressView(model.statusMessage)
            }
        } else {
            Text(model.statusMessage)
                .foregroundStyle(model.isError ? .red : .secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func watermarkPositionButton(_ position: WatermarkPosition) -> some View {
        Button(position.rawValue) {
            model.watermarkPosition = position
        }
        .buttonStyle(.bordered)
        .tint(model.watermarkPosition == position ? .accentColor : .gray)
        .frame(width: 72)
    }

    private func formattedDuration(_ seconds: Double) -> String {
        let totalSeconds = max(0, Int(seconds.rounded()))
        return String(format: "%02d:%02d:%02d", totalSeconds / 3600, (totalSeconds % 3600) / 60, totalSeconds % 60)
    }

    private func formattedFileSize(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    private func formattedBitrate(_ bitsPerSecond: Int) -> String {
        if bitsPerSecond >= 1_000_000 {
            return String(format: "%.1f Mbps", Double(bitsPerSecond) / 1_000_000)
        }
        return "\(max(0, bitsPerSecond) / 1_000) kbps"
    }

    @ViewBuilder
    private func outputPreviewDetails(_ preview: VideoOutputPreview) -> some View {
        GroupBox("导出预览") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 7) {
                GridRow { Text("容器 / 编码"); Text("\(preview.container) · \(preview.videoEncoding) · \(preview.audioEncoding)") }
                if let dimensions = preview.dimensions {
                    GridRow { Text("目标尺寸"); Text("\(Int(dimensions.width)) × \(Int(dimensions.height))") }
                }
                if let fps = preview.framesPerSecond {
                    GridRow { Text("帧率"); Text("\(fps) fps") }
                }
                GridRow {
                    Text("目标码率")
                    Text("视频 \(preview.videoBitrate.map(formattedBitrate) ?? "保持源文件")\(preview.audioBitrate.map { " · 音频 \(formattedBitrate($0))" } ?? "")")
                }
                GridRow { Text("预计体积"); Text(preview.estimatedFileSize.map(formattedFileSize) ?? "选择视频后显示") }
                GridRow { Text("兼容性"); Text(preview.compatibility) }
            }
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 2)
        }
    }
}

@MainActor
struct SettingsView: View {
    private enum SettingsTab: String, CaseIterable, Identifiable {
        case general = "通用"
        case output = "输出"
        case processing = "处理"
        case advanced = "高级"
        case about = "关于"

        var id: Self { self }
    }

    @ObservedObject var settings = AppSettings.shared
    @State private var selectedTab: SettingsTab = .general

    var body: some View {
        VStack(spacing: 8) {
            settingsTabBar
            settingsContent
        }
        .padding(20)
        .frame(width: 620, height: 440)
    }

    private var settingsTabBar: some View {
        HStack(spacing: 2) {
            ForEach(SettingsTab.allCases) { tab in
                Button(tab.rawValue) {
                    selectedTab = tab
                }
                .buttonStyle(.plain)
                .focusable(false)
                .font(.system(size: 13, weight: selectedTab == tab ? .semibold : .regular))
                .foregroundStyle(selectedTab == tab ? Color.primary : Color.secondary)
                .padding(.horizontal, 13)
                .padding(.vertical, 5)
                .background {
                    Capsule()
                        .fill(selectedTab == tab ? Color.primary.opacity(0.12) : .clear)
                }
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }

    @ViewBuilder
    private var settingsContent: some View {
        switch selectedTab {
        case .general:
            generalSettings
        case .output:
            outputSettings
        case .processing:
            processingSettings
        case .advanced:
            advancedSettings
        case .about:
            aboutSettings
        }
    }

    private var generalSettings: some View {
        Form {
            Picker("保存位置", selection: $settings.saveLocationBehavior) {
                ForEach(SaveLocationBehavior.allCases) { behavior in
                    Text(behavior.rawValue).tag(behavior)
                }
            }
            .focusable(false)
            if settings.saveLocationBehavior == .fixedFolder {
                LabeledContent("固定目录") {
                    HStack {
                        Text(settings.fixedDestinationURL?.path ?? "尚未选择有效目录")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            Button("选择目录…", action: chooseFixedDestination)
                                .focusable(false)
                    }
                }
            }
            Toggle("任务完成后在 Finder 中显示结果", isOn: $settings.revealResultsWhenFinished)
            Toggle("任务完成时发送系统通知", isOn: $settings.completionNotificationsEnabled)
                .onChange(of: settings.completionNotificationsEnabled) { enabled in
                    if enabled {
                        requestNotificationPermission()
                    }
                }
        }
        .formStyle(.grouped)
    }

    private var outputSettings: some View {
        Form {
            Section("抽帧默认值") {
                Picker("图片格式", selection: $settings.defaultFrameImageFormat) {
                    ForEach(FrameImageFormat.allCases) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .focusable(false)
                Picker("输出分辨率", selection: $settings.defaultResolutionOption) {
                    ForEach(ResolutionOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
                .focusable(false)
                if settings.defaultResolutionOption == .customLongEdge {
                    TextField("默认长边（px）", value: $settings.defaultCustomLongEdge, format: .number)
                }
            }
            Section("视频转换默认值") {
                Picker("目标格式", selection: $settings.defaultConversionFormat) {
                    ForEach(VideoOutputFormat.allCases) { format in
                        Text(format.rawValue).tag(format)
                    }
                }
                .focusable(false)
                Picker("导出质量", selection: $settings.defaultVideoExportPreset) {
                    ForEach(VideoExportPreset.allCases) { preset in
                        Text(preset.rawValue).tag(preset)
                    }
                }
                .focusable(false)
            }
            Section("同名文件") {
                Picker("处理方式", selection: $settings.outputCollisionStrategy) {
                    ForEach(OutputCollisionStrategy.allCases) { strategy in
                        Text(strategy.rawValue).tag(strategy)
                    }
                }
                .focusable(false)
                Text("自动编号会保留已有文件；“跳过同名文件”会将该视频记录为失败项后继续处理队列。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("批量命名") {
                TextField("前缀", text: $settings.outputNamePrefix)
                TextField("后缀", text: $settings.outputNameSuffix)
                Toggle("包含原文件名", isOn: $settings.outputNameIncludesOriginal)
                    .focusable(false)
                Toggle("包含日期（yyyyMMdd）", isOn: $settings.outputNameIncludesDate)
                    .focusable(false)
                Toggle("包含序号", isOn: $settings.outputNameIncludesSequence)
                    .focusable(false)
                if settings.outputNameIncludesSequence {
                    TextField("起始序号", value: $settings.outputNameSequenceStart, format: .number)
                    TextField("序号补零位数", value: $settings.outputNameSequenceDigits, format: .number)
                }
                Text("示例：\(outputNamingExample)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("命名规则会应用到所有批量工具；工具自身的后缀（例如 _converted）会保留。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var outputNamingExample: String {
        let configuration = settings.outputNamingConfiguration
        let context = OutputNamingContext(
            configuration: configuration,
            sourceBaseNames: ["travel_clip"],
            date: Date()
        )
        return OutputFileLocator.$namingContext.withValue(context) {
            OutputFileLocator.outputBaseName(from: "travel_clip_converted") + ".mp4"
        }
    }

    private var processingSettings: some View {
        Form {
            Toggle("处理期间阻止 Mac 自动睡眠", isOn: $settings.preventSleepDuringProcessing)
            Text("当前版本按队列顺序一次处理一个视频，以优先保证稳定性和避免多个转码任务争用硬件编码器。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }

    private var advancedSettings: some View {
        Form {
            Section("内置媒体组件") {
                LabeledContent("架构", value: "Apple Silicon（arm64）")
                LabeledContent("FFmpeg 构建", value: "LGPL-only")
                LabeledContent("MP3 编码", value: "静态 LAME 4.0")
                Text("App 使用内置 FFmpeg，不会调用系统或 Homebrew 的 ffmpeg。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("第三方许可证") {
                HStack {
                    Button("显示 FFmpeg 许可证") { revealLicenseFile(named: "FFmpeg-LGPL-2.1.txt") }
                    Button("显示 LAME 许可证") { revealLicenseFile(named: "LAME-LGPL-2.0-or-later.txt") }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var aboutSettings: some View {
        Form {
            Section("视频工具箱") {
                LabeledContent("版本", value: appVersion)
                Text("所有视频和图片均在本机处理，不会上传到网络服务。")
                    .foregroundStyle(.secondary)
            }
            Section("许可证") {
                Text("本项目源码使用 MIT License；内置 FFmpeg 与 LAME 分别遵循其 LGPL 许可证。")
                HStack {
                    Button("显示 MIT 许可证") { revealLicenseFile(named: "MIT.txt") }
                    Button("显示第三方声明") { revealLicenseFile(named: "THIRD_PARTY_NOTICES.md") }
                }
            }
        }
        .formStyle(.grouped)
    }

    private var appVersion: String {
        let shortVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "开发版本"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return build.isEmpty ? shortVersion : "\(shortVersion)（\(build)）"
    }

    private func chooseFixedDestination() {
        let panel = NSOpenPanel()
        panel.title = "选择固定保存位置"
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.fixedDestinationPath = url.path
    }

    private func requestNotificationPermission() {
        Task { @MainActor in
            let center = UNUserNotificationCenter.current()
            let currentSettings = await center.notificationSettings()
            guard currentSettings.authorizationStatus == .notDetermined else { return }
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    private func revealLicenseFile(named fileName: String) {
        guard let fileURL = Bundle.main.resourceURL?
            .appendingPathComponent("Licenses", isDirectory: true)
            .appendingPathComponent(fileName),
            FileManager.default.fileExists(atPath: fileURL.path) else {
            return
        }
        let didSelectFile = NSWorkspace.shared.selectFile(
            fileURL.path,
            inFileViewerRootedAtPath: fileURL.deletingLastPathComponent().path
        )
        if !didSelectFile {
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        }
    }
}

@main
@MainActor
struct VideoFrameExtractorApp: App {
    var body: some Scene {
        WindowGroup("视频工具箱") {
            ContentView(settings: AppSettings.shared)
        }
        .defaultSize(width: 860, height: 520)
        .windowResizability(.contentMinSize)

        Settings {
            SettingsView()
        }
    }
}
