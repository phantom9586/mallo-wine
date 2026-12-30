import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

/// 사진에서 배경을 지우고 병만 오려 낸다. 전부 폰 안에서 처리한다.
nonisolated enum BottleCutout {
    /// 선반에 세울 크기. 3배 화면에서 병 높이 160포인트.
    private static let height = 480
    private static let context = CIContext()

    /// 오려 낸 그림(HEIC). 선반에 세울 만한 병이 없으면 빈 Data, 기기가 배경을 지울 수 없으면 nil.
    @concurrent static func make(from data: Data) async -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceCreateThumbnailWithTransform: true,
                  kCGImageSourceThumbnailMaxPixelSize: 1600,
              ] as CFDictionary)
        else { return Data() }
        let handler = ImageRequestHandler(image)
        do {
            guard let found = try await handler.perform(GenerateForegroundInstanceMaskRequest()) else { return Data() }
            // 상자나 잔이 같이 찍혔으면 병 모양인 것 가운데 가장 큰 것을 고른다.
            var best: (instance: Int, outline: BottleOutline)?
            for instance in found.allInstances {
                let mask = try found.generateScaledMask(for: [instance], scaledToImageFrom: handler)
                guard let outline = BottleOutline(points: points(in: mask), in: CGSize(width: image.width, height: image.height)) else { continue }
                if outline.area > best?.outline.area ?? 0 { best = (instance, outline) }
            }
            guard let best else { return Data() }
            let cut = try found.generateMaskedImage(for: [best.instance], imageFrom: handler, croppedToInstancesExtent: false)
            return encode(CIImage(cvPixelBuffer: cut), best.outline) ?? Data()
        } catch {
            return nil
        }
    }

    /// 마스크에서 칠해진 점을 듬성듬성 뽑는다. 원점은 왼쪽 위.
    private static func points(in mask: CVPixelBuffer) -> [CGPoint] {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float, let base = CVPixelBufferGetBaseAddress(mask) else { return [] }
        let rowBytes = CVPixelBufferGetBytesPerRow(mask), gap = Int(BottleOutline.gap)
        return stride(from: 0, to: CVPixelBufferGetHeight(mask), by: gap).flatMap { y in
            let row = (base + y * rowBytes).assumingMemoryBound(to: Float.self)
            return stride(from: 0, to: CVPixelBufferGetWidth(mask), by: gap).compactMap { row[$0] > 0.5 ? CGPoint(x: $0, y: y) : nil }
        }
    }

    /// 병을 똑바로 세우고 몸통 너비로 자른다. 옆으로 삐져나온 손은 이때 빠진다.
    private static func encode(_ picture: CIImage, _ outline: BottleOutline) -> Data? {
        let box = outline.box, scale = min(CGFloat(height) / box.height, 1)
        // Core Image는 원점이 왼쪽 아래라서 뒤집어 계산하고 다시 뒤집는다.
        let flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: picture.extent.height)
        let small = picture
            .transformed(by: flip.concatenating(CGAffineTransform(rotationAngle: outline.angle))
                .concatenating(CGAffineTransform(translationX: -box.minX, y: -box.maxY))
                .concatenating(CGAffineTransform(scaleX: 1, y: -1)), highQualityDownsample: true)
            .applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: scale])
        let size = CGRect(x: 0, y: 0, width: (box.width * scale).rounded(), height: (box.height * scale).rounded())
        let data = NSMutableData()
        guard let image = context.createCGImage(small, from: size),
              let destination = CGImageDestinationCreateWithData(data, UTType.heic.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// 칠해진 점들에서 찾은 병의 자리. 병 모양이 아니면 만들어지지 않는다.
nonisolated struct BottleOutline {
    /// 점 사이 간격.
    static let gap: CGFloat = 4
    /// 가로줄 하나의 높이. 비스듬히 돌려도 빈 줄이 생기지 않게 점 간격보다 넓다.
    private static let line = gap * 1.5

    /// 똑바로 세우려면 돌릴 각도(라디안).
    let angle: CGFloat
    /// 돌린 뒤 병이 차지하는 칸. 원점은 왼쪽 위.
    let box: CGRect

    var area: CGFloat { box.width * box.height }

    init?(points: [CGPoint], in size: CGSize) {
        // 목과 어깨의 가운데가 한 줄로 서는 각도를 찾는다.
        let found = (-40...40).compactMap { degree -> (angle: CGFloat, rows: Rows, wobble: CGFloat)? in
            let angle = CGFloat(degree) * .pi / 180, rows = Rows(points, turned: angle)
            guard rows.count >= 20 else { return nil }
            let centers = rows.centers(in: 0.02..<0.35)
            return (angle, rows, centers.map { abs($0 - Self.middle(centers)) }.reduce(0, +))
        }.min { $0.wobble < $1.wobble }
        guard let (angle, rows, _) = found else { return nil }

        let axis = Self.middle(rows.centers(in: 0.02..<0.35))
        // 손은 보통 한쪽으로 튀어나오니, 가운데에서 가까운 쪽 너비를 믿는다.
        let halves = rows.spans.prefix { $0.contains(axis) }.map { min(axis - $0.lowerBound, $0.upperBound - axis) }
        let height = CGFloat(halves.count) * Self.line
        let body = Self.middle(Array(halves.dropFirst(halves.count / 2))) * 1.03
        let neck = Self.middle(Array(halves.dropFirst(halves.count / 50).prefix(halves.count / 10)))
        // 목이 몸통만큼 넓으면 상자나 잔이다.
        guard halves.count >= 20, height > size.height * 0.25, height > body * 2 * 1.7, height < body * 2 * 6, neck < body * 0.7 else { return nil }
        // 주둥이가 잘린 병은 세우지 않는다. 바닥은 잘려도 선반에 닿아 티가 안 난다.
        guard let top = points.map(\.y).min(), top > Self.gap else { return nil }
        self.angle = angle
        box = CGRect(x: axis - body, y: rows.top, width: body * 2, height: height)
    }

    private static func middle(_ values: [CGFloat]) -> CGFloat { values.isEmpty ? 0 : values.sorted()[values.count / 2] }

    /// 돌려 놓은 점들을 가로줄로 묶은 것. 줄마다 왼쪽 끝과 오른쪽 끝을 안다.
    private struct Rows {
        let top: CGFloat
        let spans: [ClosedRange<CGFloat>]
        var count: Int { spans.count }

        init(_ points: [CGPoint], turned angle: CGFloat) {
            let turn = CGAffineTransform(rotationAngle: angle), turned = points.map { $0.applying(turn) }
            let top = turned.map(\.y).min() ?? 0, bottom = turned.map(\.y).max() ?? 0
            var ends = Array(repeating: (left: CGFloat.infinity, right: -CGFloat.infinity), count: Int((bottom - top) / BottleOutline.line) + 1)
            for point in turned {
                let row = Int((point.y - top) / BottleOutline.line)
                ends[row] = (min(ends[row].left, point.x), max(ends[row].right, point.x))
            }
            self.top = top
            spans = ends.prefix { $0.left <= $0.right }.map { $0.left...$0.right }
        }

        func centers(in part: Range<Double>) -> [CGFloat] {
            spans[Int(Double(count) * part.lowerBound)..<Int(Double(count) * part.upperBound)].map { ($0.lowerBound + $0.upperBound) / 2 }
        }
    }
}
