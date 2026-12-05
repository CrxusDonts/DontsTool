import CoreImage
import Foundation

/// 基于系统 CoreImage 的离线本地二维码识别器（纯本地计算、无需网络、毫秒级响应）。
public enum ImageQRCodeDetector {
    public static func detect(in imageData: Data) -> [String] {
        guard !imageData.isEmpty,
              let ciImage = CIImage(data: imageData),
              let detector = CIDetector(
                  ofType: CIDetectorTypeQRCode,
                  context: nil,
                  options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]
              ) else {
            return []
        }
        let features = detector.features(in: ciImage)
        var seen: Set<String> = []
        var payloads: [String] = []
        for feature in features {
            guard let qr = feature as? CIQRCodeFeature,
                  let raw = qr.messageString?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  seen.insert(raw).inserted else {
                continue
            }
            payloads.append(raw)
        }
        return payloads
    }
}
