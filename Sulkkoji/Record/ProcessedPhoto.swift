import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 저장용으로 줄인 사진 한 벌.
nonisolated struct ProcessedPhoto: Sendable {
    let full: Data
    let thumbnail: Data
    let aspect: Double
    let image: CGImage

    /// 회전 정보를 반영해 원본은 2048, 라벨 무늬용은 700픽셀로 줄인다.
    @concurrent static func make(from data: Data) async -> ProcessedPhoto? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let full = resize(source, to: 2048), let thumb = resize(source, to: 700),
              let fullData = jpeg(full, quality: 0.85), let thumbData = jpeg(thumb, quality: 0.8)
        else { return nil }
        return ProcessedPhoto(full: fullData, thumbnail: thumbData, aspect: Double(full.width) / Double(full.height), image: full)
    }

    private static func resize(_ source: CGImageSource, to pixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }

    private static func jpeg(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
