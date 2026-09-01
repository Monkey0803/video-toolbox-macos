import AVFoundation
import CoreImage
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct ExtractionResult: Sendable {
    let outputDirectory: URL
    let frameCount: Int
    let imageSize: CGSize
}

enum OutputResolution: Sendable {
    case original
    case multiplier(Double)
    case longEdge(Int)

    func targetSize(for image: CGImage) -> CGSize {
        let originalWidth = Double(image.width)
        let originalHeight = Double(image.height)
        let scale: Double

        switch self {
        case .original:
            return CGSize(width: image.width, height: image.height)
        case .multiplier(let multiplier):
            scale = multiplier
        case .longEdge(let pixels):
            scale = Double(pixels) / max(originalWidth, originalHeight)
        }

        return CGSize(
            width: max(1, (originalWidth * scale).rounded()),
            height: max(1, (originalHeight * scale).rounded())
        )
    }
}

enum FrameImageFormat: String, CaseIterable, Identifiable, Sendable {
    case png = "PNG（无损）"
    case jpeg = "JPEG（高质量）"
    case heic = "HEIC（高质量）"
    case tiff = "TIFF（无损）"

    var id: Self { self }

    var utType: UTType {
        switch self {
        case .png:
            return .png
        case .jpeg:
            return .jpeg
        case .heic:
            return .heic
        case .tiff:
            return .tiff
        }
    }

    var pathExtension: String {
        switch self {
        case .png:
            return "png"
        case .jpeg:
            return "jpg"
        case .heic:
            return "heic"
        case .tiff:
            return "tiff"
        }
    }

    var detail: String {
        switch self {
        case .png:
            return "无损，适合保存高质量帧图和后续编辑。"
        case .jpeg:
            return "高质量有损压缩，文件更小，兼容性最好。"
        case .heic:
            return "高质量且文件较小，适合 Apple 设备保存。"
        case .tiff:
            return "无损高质量，适合专业图像处理流程。"
        }
    }

    var destinationProperties: [CFString: Any]? {
        switch self {
        case .png, .tiff:
            return nil
        case .jpeg:
            return [kCGImageDestinationLossyCompressionQuality: 0.96]
        case .heic:
            return [kCGImageDestinationLossyCompressionQuality: 0.95]
        }
    }
}

enum FrameExtractionError: LocalizedError {
    case invalidDuration
    case cannotCreateImage
    case cannotResizeImage
    case cannotWriteImage(FrameImageFormat, URL)
    case outputAlreadyExists(URL)

    var errorDescription: String? {
        switch self {
        case .invalidDuration:
            return "无法读取视频时长，或视频时长为 0。"
        case .cannotCreateImage:
            return "无法从视频读取图像帧。"
        case .cannotResizeImage:
            return "无法对视频帧进行高质量缩放。"
        case .cannotWriteImage(let format, let url):
            return "无法写入 \(format.rawValue) 文件：\(url.lastPathComponent)"
        case .outputAlreadyExists(let url):
            return "输出目录已存在，已按设置跳过：\(url.lastPathComponent)"
        }
    }
}

enum FrameExtractor {
    static func extract(
        videoURL: URL,
        destinationURL: URL,
        interval: Double,
        outputResolution: OutputResolution,
        imageFormat: FrameImageFormat = .png,
        collisionStrategy: OutputCollisionStrategy = .automaticNumbering,
        progress: @escaping @Sendable (Int, Int) async -> Void
    ) async throws -> ExtractionResult {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration)
        let durationSeconds = duration.seconds
        guard durationSeconds.isFinite, durationSeconds > 0 else {
            throw FrameExtractionError.invalidDuration
        }

        let timestamps = frameTimestamps(duration: durationSeconds, interval: interval)
        let outputDirectory = try makeOutputDirectory(
            for: videoURL,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = .zero // Keep the source frame's original resolution.

        var exportedImageSize = CGSize.zero
        for (index, seconds) in timestamps.enumerated() {
            try Task.checkCancellation()
            let requestedTime = CMTime(seconds: seconds, preferredTimescale: 600)
            let image = try await image(from: generator, at: requestedTime)
            let outputImage = try FrameImageScaler.resize(image, to: outputResolution)
            if exportedImageSize == .zero {
                exportedImageSize = CGSize(width: outputImage.width, height: outputImage.height)
            }

            let outputURL = outputDirectory.appendingPathComponent(
                String(format: "frame_%06d.%@", index + 1, imageFormat.pathExtension)
            )
            try writeImage(outputImage, to: outputURL, format: imageFormat)
            await progress(index + 1, timestamps.count)
        }

        return ExtractionResult(
            outputDirectory: outputDirectory,
            frameCount: timestamps.count,
            imageSize: exportedImageSize
        )
    }

    private static func frameTimestamps(duration: Double, interval: Double) -> [Double] {
        var timestamps: [Double] = []
        var current = 0.0
        while current < duration {
            timestamps.append(current)
            current += interval
        }
        return timestamps
    }

    private static func makeOutputDirectory(
        for videoURL: URL,
        in destinationURL: URL,
        collisionStrategy: OutputCollisionStrategy
    ) throws -> URL {
        let baseName = videoURL.deletingPathExtension().lastPathComponent
        let outputDirectory = try availableOutputDirectory(
            named: baseName,
            in: destinationURL,
            collisionStrategy: collisionStrategy
        )
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        return outputDirectory
    }

    private static func availableOutputDirectory(
        named baseName: String,
        in destinationURL: URL,
        collisionStrategy: OutputCollisionStrategy
    ) throws -> URL {
        let fileManager = FileManager.default
        let decoratedBaseName = OutputFileLocator.outputBaseName(from: baseName)
        var candidate = destinationURL.appendingPathComponent(decoratedBaseName, isDirectory: true)
        if collisionStrategy == .skipExisting, fileManager.fileExists(atPath: candidate.path) {
            throw FrameExtractionError.outputAlreadyExists(candidate)
        }
        var index = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = destinationURL.appendingPathComponent("\(decoratedBaseName) \(index)", isDirectory: true)
            index += 1
        }
        return candidate
    }

    private static func writeImage(_ image: CGImage, to url: URL, format: FrameImageFormat) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            format.utType.identifier as CFString,
            1,
            nil
        ) else {
            throw FrameExtractionError.cannotWriteImage(format, url)
        }
        CGImageDestinationAddImage(destination, image, format.destinationProperties as CFDictionary?)
        guard CGImageDestinationFinalize(destination) else {
            throw FrameExtractionError.cannotWriteImage(format, url)
        }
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

}

enum FrameImageScaler {
    static func resize(_ image: CGImage, to outputResolution: OutputResolution) throws -> CGImage {
        let targetSize = outputResolution.targetSize(for: image)
        let targetWidth = Int(targetSize.width)
        let targetHeight = Int(targetSize.height)
        guard targetWidth > 0, targetHeight > 0 else {
            throw FrameExtractionError.cannotResizeImage
        }
        guard targetWidth != image.width || targetHeight != image.height else {
            return image
        }

        let scale = CGFloat(targetWidth) / CGFloat(image.width)
        let inputImage = CIImage(cgImage: image)
        guard let filter = CIFilter(name: "CILanczosScaleTransform") else {
            throw FrameExtractionError.cannotResizeImage
        }
        filter.setValue(inputImage, forKey: kCIInputImageKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        filter.setValue(1.0, forKey: kCIInputAspectRatioKey)
        guard let scaledImage = filter.outputImage else {
            throw FrameExtractionError.cannotResizeImage
        }

        let context = CIContext(options: [.cacheIntermediates: false])
        let bounds = CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight)
        guard let resizedImage = context.createCGImage(scaledImage, from: bounds) else {
            throw FrameExtractionError.cannotResizeImage
        }
        return resizedImage
    }

}
