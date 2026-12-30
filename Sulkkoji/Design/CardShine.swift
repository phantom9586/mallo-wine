import SwiftUI

/// 여러 번 마신 카드 위를 지나는 빛. 도트 결에 맞춰 한 칸씩, 1초에 12번만 움직인다.
struct CardShine: View {
    let polish: CardPolish
    let dot: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    /// 테두리 안쪽 그림의 칸 수.
    private static let columns = PixelCard.width - 10, rows = PixelCard.height - 10
    private static let sparkles: [(x: Int, y: Int, delay: Double)] = [
        (58, 22, 0.2), (10, 40, 1.3), (62, 66, 2.1), (14, 88, 0.8), (44, 30, 2.7), (54, 92, 1.7), (24, 60, 3.2),
    ]

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation(minimumInterval: 1 / 12)) { timeline in
                let time = timeline.date.timeIntervalSince(start)
                Canvas { context, _ in
                    if polish == .prism { hologram(context, time) }
                    glint(context, time)
                    if polish >= .silver { twinkle(context, time) }
                }
            }
            .frame(width: CGFloat(Self.columns) * dot, height: CGFloat(Self.rows) * dot)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func fill(_ context: GraphicsContext, _ x: Int, _ y: Int, _ width: Int, _ height: Int, _ color: Color) {
        context.fill(Path(CGRect(x: CGFloat(x) * dot, y: CGFloat(y) * dot, width: CGFloat(width) * dot, height: CGFloat(height) * dot)), with: .color(color))
    }

    /// 비스듬한 빛줄기가 4초마다 한 번 훑고 간다.
    private func glint(_ context: GraphicsContext, _ time: Double) {
        let progress = (time - 0.4).truncatingRemainder(dividingBy: 4) / 1.1
        guard (0...1).contains(progress) else { return }
        let slant = Self.rows / 2, front = Int(progress * Double(Self.columns + slant + 20)) - 10
        for y in stride(from: 0, to: Self.rows, by: 2) {
            let x = front - y / 2
            fill(context, x, y, 8, 2, .white.opacity(0.28))
            fill(context, x + 11, y, 2, 2, .white.opacity(0.2))
        }
    }

    /// 무지갯빛 빗금이 천천히 흐른다.
    private func hologram(_ context: GraphicsContext, _ time: Double) {
        var context = context
        context.blendMode = .plusLighter
        let shift = Int(time * 6), size = 6
        // 같은 색끼리 모아 한 번에 칠한다.
        var bands = Array(repeating: Path(), count: 24)
        for y in stride(from: 0, to: Self.rows, by: size / 2) {
            for x in stride(from: -size, to: Self.columns, by: size) {
                let left = x + (y / 3) % size
                bands[((left + y + shift) % 72 + 72) % 72 / 3]
                    .addRect(CGRect(x: CGFloat(left) * dot, y: CGFloat(y) * dot, width: CGFloat(size) * dot, height: CGFloat(size / 2) * dot))
            }
        }
        for (i, band) in bands.enumerated() {
            context.fill(band, with: .color(Color(hue: Double(i) / 24, saturation: 0.75, brightness: 1).opacity(0.13)))
        }
    }

    /// 점에서 십자로 커졌다가 사라지는 반짝이.
    private func twinkle(_ context: GraphicsContext, _ time: Double) {
        for (x, y, delay) in Self.sparkles.prefix(polish == .prism ? 7 : 4) {
            let age = (time - delay).truncatingRemainder(dividingBy: 3.6)
            guard age >= 0, age < 0.75 else { continue }
            let arm = [0, 1, 2, 3, 2, 1, 0, 0, 0][Int(age * 12)]
            let color = Color(hex: 0xFFF6DF)
            fill(context, x - arm, y, arm * 2 + 1, 1, color)
            fill(context, x, y - arm, 1, arm * 2 + 1, color)
            if arm > 1 { fill(context, x - 1, y - 1, 3, 3, color) }
        }
    }
}
