import Combine
import Foundation

enum ResolutionOption: String, CaseIterable, Identifiable, Sendable {
    case original = "原始分辨率"
    case twoTimes = "2× 高质量放大"
    case fourTimes = "4× 高质量放大"
    case customLongEdge = "自定义长边"

    var id: Self { self }
}

enum SaveLocationBehavior: String, CaseIterable, Identifiable, Sendable {
    case rememberLast = "使用上次位置"
    case askEveryTime = "每次处理时询问"
    case fixedFolder = "使用固定目录"

    var id: Self { self }
}

enum OutputCollisionStrategy: String, CaseIterable, Identifiable, Sendable {
    case automaticNumbering = "自动编号（推荐）"
    case skipExisting = "跳过同名文件"

    var id: Self { self }
}

struct ProcessingTemplate: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var values: [String: String]

    init(id: UUID = UUID(), name: String, values: [String: String]) {
        self.id = id
        self.name = name
        self.values = values
    }
}

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private enum Key {
        static let saveLocationBehavior = "settings.saveLocationBehavior"
        static let fixedDestinationPath = "settings.fixedDestinationPath"
        static let revealResultsWhenFinished = "settings.revealResultsWhenFinished"
        static let completionNotificationsEnabled = "settings.completionNotificationsEnabled"
        static let defaultFrameImageFormat = "settings.defaultFrameImageFormat"
        static let defaultResolutionOption = "settings.defaultResolutionOption"
        static let defaultCustomLongEdge = "settings.defaultCustomLongEdge"
        static let defaultConversionFormat = "settings.defaultConversionFormat"
        static let defaultVideoExportPreset = "settings.defaultVideoExportPreset"
        static let outputCollisionStrategy = "settings.outputCollisionStrategy"
        static let preventSleepDuringProcessing = "settings.preventSleepDuringProcessing"
        static let processingTemplates = "settings.processingTemplates"
    }

    private let defaults: UserDefaults

    @Published var saveLocationBehavior: SaveLocationBehavior {
        didSet { defaults.set(saveLocationBehavior.rawValue, forKey: Key.saveLocationBehavior) }
    }
    @Published var fixedDestinationPath: String {
        didSet { defaults.set(fixedDestinationPath, forKey: Key.fixedDestinationPath) }
    }
    @Published var revealResultsWhenFinished: Bool {
        didSet { defaults.set(revealResultsWhenFinished, forKey: Key.revealResultsWhenFinished) }
    }
    @Published var completionNotificationsEnabled: Bool {
        didSet { defaults.set(completionNotificationsEnabled, forKey: Key.completionNotificationsEnabled) }
    }
    @Published var defaultFrameImageFormat: FrameImageFormat {
        didSet { defaults.set(defaultFrameImageFormat.rawValue, forKey: Key.defaultFrameImageFormat) }
    }
    @Published var defaultResolutionOption: ResolutionOption {
        didSet { defaults.set(defaultResolutionOption.rawValue, forKey: Key.defaultResolutionOption) }
    }
    @Published var defaultCustomLongEdge: Int {
        didSet { defaults.set(defaultCustomLongEdge, forKey: Key.defaultCustomLongEdge) }
    }
    @Published var defaultConversionFormat: VideoOutputFormat {
        didSet { defaults.set(defaultConversionFormat.rawValue, forKey: Key.defaultConversionFormat) }
    }
    @Published var defaultVideoExportPreset: VideoExportPreset {
        didSet { defaults.set(defaultVideoExportPreset.rawValue, forKey: Key.defaultVideoExportPreset) }
    }
    @Published var outputCollisionStrategy: OutputCollisionStrategy {
        didSet { defaults.set(outputCollisionStrategy.rawValue, forKey: Key.outputCollisionStrategy) }
    }
    @Published var preventSleepDuringProcessing: Bool {
        didSet { defaults.set(preventSleepDuringProcessing, forKey: Key.preventSleepDuringProcessing) }
    }
    @Published private(set) var processingTemplates: [ProcessingTemplate] {
        didSet { persistProcessingTemplates() }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        saveLocationBehavior = SaveLocationBehavior(
            rawValue: defaults.string(forKey: Key.saveLocationBehavior) ?? ""
        ) ?? .rememberLast
        fixedDestinationPath = defaults.string(forKey: Key.fixedDestinationPath) ?? ""
        revealResultsWhenFinished = defaults.bool(forKey: Key.revealResultsWhenFinished)
        completionNotificationsEnabled = defaults.bool(forKey: Key.completionNotificationsEnabled)
        defaultFrameImageFormat = FrameImageFormat(
            rawValue: defaults.string(forKey: Key.defaultFrameImageFormat) ?? ""
        ) ?? .png
        defaultResolutionOption = ResolutionOption(
            rawValue: defaults.string(forKey: Key.defaultResolutionOption) ?? ""
        ) ?? .original
        let storedLongEdge = defaults.integer(forKey: Key.defaultCustomLongEdge)
        defaultCustomLongEdge = storedLongEdge > 0 ? storedLongEdge : 3840
        defaultConversionFormat = VideoOutputFormat(
            rawValue: defaults.string(forKey: Key.defaultConversionFormat) ?? ""
        ) ?? .mp4
        defaultVideoExportPreset = VideoExportPreset(
            rawValue: defaults.string(forKey: Key.defaultVideoExportPreset) ?? ""
        ) ?? .highQuality
        outputCollisionStrategy = OutputCollisionStrategy(
            rawValue: defaults.string(forKey: Key.outputCollisionStrategy) ?? ""
        ) ?? .automaticNumbering
        preventSleepDuringProcessing = defaults.object(forKey: Key.preventSleepDuringProcessing) as? Bool ?? true
        processingTemplates = Self.loadProcessingTemplates(from: defaults)
    }

    var fixedDestinationURL: URL? {
        guard !fixedDestinationPath.isEmpty else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fixedDestinationPath, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return nil
        }
        return URL(fileURLWithPath: fixedDestinationPath, isDirectory: true)
    }

    func saveProcessingTemplate(name: String, values: [String: String]) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }
        processingTemplates.append(ProcessingTemplate(name: trimmedName, values: values))
    }

    func deleteProcessingTemplate(id: UUID) {
        processingTemplates.removeAll { $0.id == id }
    }

    private static func loadProcessingTemplates(from defaults: UserDefaults) -> [ProcessingTemplate] {
        guard let data = defaults.data(forKey: Key.processingTemplates) else { return [] }
        return (try? JSONDecoder().decode([ProcessingTemplate].self, from: data)) ?? []
    }

    private func persistProcessingTemplates() {
        guard let data = try? JSONEncoder().encode(processingTemplates) else { return }
        defaults.set(data, forKey: Key.processingTemplates)
    }
}
