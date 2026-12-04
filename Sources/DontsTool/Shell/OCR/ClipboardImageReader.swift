import AppKit
import DontsToolCore
import Foundation
import UniformTypeIdentifiers

/// 统一从系统剪贴板、本地图片文件或交互式框选截屏读取并规范化图片附件。
@MainActor
enum ClipboardImageReader {
    private static let jpegFallbackThresholdBytes = 3 * 1024 * 1024
    private static let maxDimensionPixels = 3200

    /// 零解码快速判断剪贴板是否包含可识别的图片（供 AppKit 菜单/⌘V 校验使用）。
    static func hasImage(on pasteboard: NSPasteboard = .general) -> Bool {
        guard let types = pasteboard.types, !types.isEmpty else { return false }
        if types.contains(.fileURL),
           let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            return urls.contains { isSupportedImageFileURL($0) }
        }
        if types.contains(.png) || types.contains(.tiff) {
            return true
        }
        return types.contains { type in
            guard let utType = UTType(type.rawValue) else { return false }
            return utType.conforms(to: .image)
        }
    }

    static func readImage(from pasteboard: NSPasteboard = .general) -> AIImageAttachment? {
        // 先检查文件 URL：既可避免 Finder 复制普通文件时误把文件图标 TIFF 当截图，也能对图片文件读取完整原图。
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            for url in urls {
                if let attachment = readImage(fromFileURL: url) {
                    return attachment
                }
            }
            if urls.allSatisfy({ FileManager.default.fileExists(atPath: $0.path) }) {
                return nil
            }
        }
        if let pngData = pasteboard.data(forType: .png),
           let attachment = normalizeImageData(pngData, preferredMimeType: "image/png") {
            return attachment
        }
        if let types = pasteboard.types {
            for type in types where type != .png && type != .tiff {
                guard let utType = UTType(type.rawValue), utType.conforms(to: .image),
                      let data = pasteboard.data(forType: type) else { continue }
                let preferredMime = utType.preferredMIMEType ?? "image/png"
                if let attachment = normalizeImageData(data, preferredMimeType: preferredMime) {
                    return attachment
                }
            }
        }
        if let tiffData = pasteboard.data(forType: .tiff),
           let attachment = normalizeImageData(tiffData, preferredMimeType: "image/png") {
            return attachment
        }
        if let nsImage = NSImage(pasteboard: pasteboard),
           let tiff = nsImage.tiffRepresentation,
           let attachment = normalizeImageData(tiff, preferredMimeType: "image/png") {
            return attachment
        }
        return nil
    }

    private static func isSupportedImageFileURL(_ url: URL) -> Bool {
        guard url.isFileURL else { return false }
        let ext = url.pathExtension.lowercased()
        guard let utType = UTType(filenameExtension: ext) else { return false }
        return utType.conforms(to: .image)
    }

    static func readImage(fromFileURL url: URL) -> AIImageAttachment? {
        guard url.isFileURL else { return nil }
        let ext = url.pathExtension.lowercased()
        guard let utType = UTType(filenameExtension: ext), utType.conforms(to: .image) else {
            return nil
        }
        guard let rawData = try? Data(contentsOf: url),
              rawData.count <= AIImageAttachment.maxByteLimit * 2 else {
            return nil
        }
        let preferredMime: String = switch ext {
        case "jpg", "jpeg": "image/jpeg"
        case "webp": "image/webp"
        default: "image/png"
        }
        return normalizeImageData(rawData, preferredMimeType: preferredMime)
    }

    /// 唤起 macOS 原生交互式框选截屏（不写剪贴板，识别完成后即删除临时文件）。
    static func captureRegionInteractively() async -> AIImageAttachment? {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("dontstool-ocr-capture-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let succeeded = await Task.detached(priority: .userInitiated) { () -> Bool in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            process.arguments = ["-i", "-x", tempURL.path]
            do {
                try process.run()
                process.waitUntilExit()
                return process.terminationStatus == 0 && FileManager.default.fileExists(atPath: tempURL.path)
            } catch {
                return false
            }
        }.value

        guard succeeded else { return nil }
        return readImage(fromFileURL: tempURL)
    }

    static func normalizeImageData(_ rawData: Data, preferredMimeType: String = "image/png") -> AIImageAttachment? {
        guard let imageSource = CGImageSourceCreateWithData(rawData as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return nil
        }

        let targetCGImage = downscaledIfNeeded(cgImage, maxDimension: maxDimensionPixels)
        let width = targetCGImage.width
        let height = targetCGImage.height

        // 如果原图已经是合适大小的 PNG/JPEG 且未缩放，直接复用避免多余重编码。
        if targetCGImage === cgImage,
           (preferredMimeType == "image/png" || preferredMimeType == "image/jpeg"),
           rawData.count <= jpegFallbackThresholdBytes {
            let signatureIsPNG = rawData.starts(with: [0x89, 0x50, 0x4E, 0x47])
            let signatureIsJPEG = rawData.starts(with: [0xFF, 0xD8, 0xFF])
            if (preferredMimeType == "image/png" && signatureIsPNG) || (preferredMimeType == "image/jpeg" && signatureIsJPEG) {
                return AIImageAttachment(mimeType: preferredMimeType, data: rawData, pixelWidth: width, pixelHeight: height)
            }
        }

        let bitmap = NSBitmapImageRep(cgImage: targetCGImage)
        if preferredMimeType == "image/png",
           let pngData = bitmap.representation(using: .png, properties: [:]),
           pngData.count <= jpegFallbackThresholdBytes {
            return AIImageAttachment(mimeType: "image/png", data: pngData, pixelWidth: width, pixelHeight: height)
        }

        if let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.86]),
           jpegData.count <= AIImageAttachment.maxByteLimit {
            return AIImageAttachment(mimeType: "image/jpeg", data: jpegData, pixelWidth: width, pixelHeight: height)
        }
        if let pngData = bitmap.representation(using: .png, properties: [:]),
           pngData.count <= AIImageAttachment.maxByteLimit {
            return AIImageAttachment(mimeType: "image/png", data: pngData, pixelWidth: width, pixelHeight: height)
        }
        return nil
    }

    private static func downscaledIfNeeded(_ image: CGImage, maxDimension: Int) -> CGImage {
        let maxSide = max(image.width, image.height)
        guard maxSide > maxDimension else { return image }
        let scale = Double(maxDimension) / Double(maxSide)
        let targetWidth = max(1, Int((Double(image.width) * scale).rounded()))
        let targetHeight = max(1, Int((Double(image.height) * scale).rounded()))
        guard let colorSpace = image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: targetWidth,
                  height: targetHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ) else {
            return image
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        return context.makeImage() ?? image
    }
}
