import CoreImage
import SwiftUI

enum YouTubeDiagnosticQRCode {
    static let maximumByteCount = 700

    static func image(for text: String) -> UIImage? {
        let redacted = AppLog.redact(text)
        guard let data = boundedData(redacted),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("L", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        guard let image = CIContext().createCGImage(transformed, from: transformed.extent) else {
            return nil
        }
        return UIImage(cgImage: image)
    }

    private static func boundedData(_ text: String) -> Data? {
        var data = Data(text.utf8)
        if data.count > maximumByteCount {
            data.removeLast(data.count - maximumByteCount)
        }
        while !data.isEmpty, String(data: data, encoding: .utf8) == nil {
            data.removeLast()
        }
        return data.isEmpty ? nil : data
    }
}
