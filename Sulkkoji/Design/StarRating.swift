import SwiftUI

nonisolated enum StarMath {
    /// 별점만큼 색을 채울 너비. 별 사이 간격은 건너뛴다.
    static func fillWidth(rating: Double, size: CGFloat, spacing: CGFloat) -> CGFloat {
        let whole = rating.rounded(.down)
        return whole * (size + spacing) + (rating - whole) * size
    }

    /// 손가락 위치를 0.5 단위 별점으로. 첫 별 왼쪽 끝으로 밀면 0.
    static func rating(at x: CGFloat, size: CGFloat, spacing: CGFloat) -> Double {
        guard x > size * 0.12 else { return 0 }
        let step = size + spacing
        let index = min((x / step).rounded(.down), 4)
        return min(index + (x - index * step <= size / 2 ? 0.5 : 1), 5)
    }
}

/// 도트 별 다섯 개에 술 색이 왼쪽부터 차오른다.
struct StarRow: View {
    let rating: Double
    let color: Color
    var size: CGFloat
    var spacing: CGFloat

    var body: some View {
        stars(Color.lifted)
            .overlay(alignment: .leading) {
                stars(color)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: StarMath.fillWidth(rating: rating, size: size, spacing: spacing))
                    }
            }
            .accessibilityElement()
            .accessibilityLabel("별점")
            .accessibilityValue(rating == 0 ? "없음" : "5점 만점에 \(rating.formatted())점")
    }

    private func stars(_ fill: Color) -> some View {
        HStack(spacing: spacing) {
            ForEach(0..<5, id: \.self) { _ in
                PixelGlyph.star.fill(fill).frame(width: size, height: size)
            }
        }
    }
}

struct StarInput: View {
    @Binding var rating: Double
    let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let size: CGFloat = 44, spacing: CGFloat = 8

    var body: some View {
        HStack(spacing: 0) {
            StarRow(rating: rating, color: color, size: size, spacing: spacing)
                .contentShape(.rect)
                .gesture(SpatialTapGesture().onEnded { tap in
                    let value = StarMath.rating(at: tap.location.x, size: size, spacing: spacing)
                    set(value == rating ? 0 : value)
                })
                .gesture(DragGesture(minimumDistance: 8).onChanged { drag in
                    set(StarMath.rating(at: drag.location.x, size: size, spacing: spacing))
                })
            Spacer(minLength: 12)
            if rating > 0 {
                PixelNumber(Format.rating(rating), dot: 3).foregroundStyle(Color.labelPaper)
            }
        }
        .sensoryFeedback(.selection, trigger: rating)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("별점")
        .accessibilityValue(rating == 0 ? "없음" : "\(rating.formatted())점")
        .accessibilityAdjustableAction { direction in
            set(min(max(rating + (direction == .increment ? 0.5 : -0.5), 0), 5))
        }
    }

    private func set(_ value: Double) {
        guard value != rating else { return }
        withAnimation(reduceMotion ? nil : .settle) { rating = value }
    }
}
