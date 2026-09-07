import AVFoundation
import Foundation
import UIKit
import Vision

struct LocalVideoEvidence: Sendable {
    let recognizedText: String
    let imageDataURLs: [String]

    var isEmpty: Bool {
        recognizedText.isEmpty && imageDataURLs.isEmpty
    }
}

enum LocalVideoImportStage: Sendable {
    case extractingEvidence
    case analyzingEvidence
    case reducingVideo
    case uploadingVideoFallback
}

enum LocalVideoEvidenceExtractor {
    nonisolated private static let maximumFrames = 8
    nonisolated private static let maximumImageBytes = 2_500_000
    nonisolated private static let maximumRecognizedCharacters = 12_000

    nonisolated static func extract(from fileURL: URL, language: String) async throws -> LocalVideoEvidence {
        let asset = AVURLAsset(url: fileURL)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite, duration > 0 else {
            return LocalVideoEvidence(recognizedText: "", imageDataURLs: [])
        }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 1280, height: 1280)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2, preferredTimescale: 600)

        let count = min(12, max(6, Int(ceil(duration / 15))))
        let times = (0..<count).map { index in
            CMTime(
                seconds: duration * Double(index + 1) / Double(count + 1),
                preferredTimescale: 600
            )
        }

        var acceptedFeaturePrints: [VNFeaturePrintObservation] = []
        var recognizedLines: [String] = []
        var normalizedLines = Set<String>()
        var encodedFrames: [String] = []
        var encodedByteCount = 0

        for time in times {
            try Task.checkCancellation()
            guard let image = try? await generator.image(at: time).image,
                  let featurePrint = featurePrint(for: image),
                  !isDuplicate(featurePrint, comparedWith: acceptedFeaturePrints)
            else { continue }

            acceptedFeaturePrints.append(featurePrint)
            for line in recognizeText(in: image, language: language) {
                let normalized = line
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard normalized.count >= 2, normalizedLines.insert(normalized).inserted else { continue }
                recognizedLines.append(line)
            }

            guard encodedFrames.count < maximumFrames,
                  let data = compressedJPEG(from: image),
                  encodedByteCount + data.count <= maximumImageBytes
            else { continue }
            encodedByteCount += data.count
            encodedFrames.append("data:image/jpeg;base64,\(data.base64EncodedString())")
        }

        var recognizedText = recognizedLines.joined(separator: "\n")
        if recognizedText.count > maximumRecognizedCharacters {
            recognizedText = String(recognizedText.prefix(maximumRecognizedCharacters))
        }
        return LocalVideoEvidence(recognizedText: recognizedText, imageDataURLs: encodedFrames)
    }

    nonisolated static func makeReducedVideoCopy(from fileURL: URL) async -> URL? {
        let asset = AVURLAsset(url: fileURL)
        guard let exporter = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPreset1280x720
        ) else { return nil }

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("mesa-import-\(UUID().uuidString)")
            .appendingPathExtension("mp4")
        do {
            try await exporter.export(to: outputURL, as: .mp4)
            try Task.checkCancellation()
            let originalSize = try fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
            let reducedSize = try outputURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? .max
            guard reducedSize < originalSize else {
                try? FileManager.default.removeItem(at: outputURL)
                return nil
            }
            return outputURL
        } catch {
            try? FileManager.default.removeItem(at: outputURL)
            return nil
        }
    }

    nonisolated private static func recognizeText(in image: CGImage, language: String) -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.minimumTextHeight = 0.015
        request.recognitionLanguages = language == "en"
            ? ["en-US", "pt-BR"]
            : ["pt-BR", "en-US"]

        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return [] }
        return (request.results ?? []).compactMap { observation in
            observation.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    nonisolated private static func featurePrint(for image: CGImage) -> VNFeaturePrintObservation? {
        let request = VNGenerateImageFeaturePrintRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        guard (try? handler.perform([request])) != nil else { return nil }
        return request.results?.first as? VNFeaturePrintObservation
    }

    nonisolated private static func isDuplicate(
        _ candidate: VNFeaturePrintObservation,
        comparedWith existing: [VNFeaturePrintObservation]
    ) -> Bool {
        return existing.contains { previous in
            var distance: Float = 1
            try? candidate.computeDistance(&distance, to: previous)
            return distance < 0.08
        }
    }

    nonisolated private static func compressedJPEG(from image: CGImage) -> Data? {
        let source = UIImage(cgImage: image)
        let target = CGSize(width: 960, height: 960)
        let resized = source.preparingThumbnail(of: target) ?? source
        return resized.jpegData(compressionQuality: 0.48)
    }
}
