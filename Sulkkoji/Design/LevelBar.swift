import SwiftUI

/// 맛 한 항목의 5단계 눈금. 고른 자리 하나만 술 색으로 칠한다. onChange가 없으면 보기 전용.
struct LevelBar: View {
    let axis: TasteAxis
    let level: Int
    let color: Color
    var onChange: ((Int) -> Void)?

    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: onChange == nil ? 8 : 4) {
            HStack {
                Text(axis.title).foregroundStyle(Color.fadedInk)
                Spacer()
                Text(level == 0 ? "" : axis.words[level - 1])
                    .foregroundStyle(Color.labelPaper)
            }
            .font(.subheadline)
            if let onChange {
                bar(height: 16)
                    .padding(.vertical, 8)
                    .contentShape(.rect)
                    .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
                    .gesture(SpatialTapGesture().onEnded { tap in
                        let value = step(at: tap.location.x)
                        change(value == level ? 0 : value, onChange)
                    })
                    .gesture(DragGesture(minimumDistance: 8).onChanged { change(step(at: $0.location.x), onChange) })
                    .sensoryFeedback(.selection, trigger: level)
            } else {
                bar(height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(axis.title)
        .accessibilityValue(level == 0 ? "안 고름" : axis.words[level - 1])
        .modifier(AdjustableLevel(level: level, onChange: onChange))
    }

    private func bar(height: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { i in
                PixelBox(step: height / 8)
                    .fill(i == level ? color : .lifted)
            }
        }
        .frame(height: height)
    }

    private func step(at x: CGFloat) -> Int {
        min(max(Int(x / max(width, 1) * 5) + 1, 1), 5)
    }

    private func change(_ value: Int, _ onChange: (Int) -> Void) {
        guard value != level else { return }
        withAnimation(reduceMotion ? nil : .settle) { onChange(value) }
    }
}

/// 고칠 수 있는 막대만 VoiceOver에서 조절 가능하게 한다.
private struct AdjustableLevel: ViewModifier {
    let level: Int
    let onChange: ((Int) -> Void)?

    func body(content: Content) -> some View {
        if let onChange {
            content.accessibilityAdjustableAction { direction in
                onChange(min(max(level + (direction == .increment ? 1 : -1), 0), 5))
            }
        } else {
            content
        }
    }
}
