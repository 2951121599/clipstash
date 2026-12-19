import AppKit
import Foundation
import Vision

/// 本机图片文字识别（Apple Vision，完全离线）
public enum OCR {

    private static let queue = DispatchQueue(label: "app.clipstash.ocr", qos: .utility)

    public static func recognize(imageData: Data,
                                 completion: @escaping (String, [String]) -> Void) {
        queue.async {
            autoreleasepool {
                var text = ""
                var codes: [String] = []

                let handler = VNImageRequestHandler(data: imageData, options: [:])

                let textRequest = VNRecognizeTextRequest()
                textRequest.recognitionLevel = .accurate
                textRequest.usesLanguageCorrection = true
                textRequest.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]

                let barcodeRequest = VNDetectBarcodesRequest()

                do {
                    try handler.perform([textRequest, barcodeRequest])
                    if let observations = textRequest.results {
                        text = observations
                            .compactMap { $0.topCandidates(1).first?.string }
                            .joined(separator: "\n")
                    }
                    if let results = barcodeRequest.results {
                        codes = results.compactMap { $0.payloadStringValue }
                    }
                } catch {
                    text = ""
                }

                DispatchQueue.main.async {
                    completion(text, codes)
                }
            }
        }
    }

    /// 同步识别，供命令行使用
    public static func recognizeSync(imageData: Data) -> (String, [String]) {
        var output: (String, [String]) = ("", [])
        let semaphore = DispatchSemaphore(value: 0)
        recognize(imageData: imageData) { text, codes in
            output = (text, codes)
            semaphore.signal()
        }
        semaphore.wait()
        return output
    }
}
