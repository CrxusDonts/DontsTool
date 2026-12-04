import Foundation
import Vision

@MainActor
public protocol LocalOCRServicing: AnyObject {
    func recognizeText(from imageData: Data) async throws -> String
}

/// 基于 macOS 原生 Vision 的离线快速 OCR 引擎：零网络、低延迟、优先中英文识别。
@MainActor
public final class AppleVisionOCRService: LocalOCRServicing {
    public init() {}

    public func recognizeText(from imageData: Data) async throws -> String {
        guard !imageData.isEmpty else {
            throw ActionError.invalidInput("图片数据为空，无法识别")
        }
        return try await Task.detached(priority: .userInitiated) {
            try Self.performRecognition(on: imageData)
        }.value
    }

    private nonisolated static func performRecognition(on imageData: Data) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true
        request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

        let handler = VNImageRequestHandler(data: imageData, options: [:])
        do {
            try handler.perform([request])
        } catch {
            throw ActionError.invalidInput("本地识图失败：\(error.localizedDescription)")
        }

        let observations = request.results ?? []
        let lines = observations.compactMap { observation -> String? in
            let text = observation.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }
        guard !lines.isEmpty else {
            throw ActionError.invalidInput("未在图片中识别到文字")
        }
        return lines.joined(separator: "\n")
    }
}
