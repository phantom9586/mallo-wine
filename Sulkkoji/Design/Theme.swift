import SwiftUI

extension Color {
    nonisolated init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255,
            green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }

    /// 배경. 불 꺼진 술 창고의 남색 벽.
    static let cellar = Color(hex: 0x1A1F2E)
    static let cellarDark = Color(hex: 0x10131D)
    /// 배경 위에 한 겹 올라온 면.
    static let raised = Color(hex: 0x252C3F)
    /// 버튼과 고른 칸.
    static let lifted = Color(hex: 0x3A435C)
    /// 본문 글자와 주요 버튼. 라벨지 색.
    static let labelPaper = Color(hex: 0xF4ECD6)
    static let paperEdge = Color(hex: 0xA8966F)
    static let fadedInk = Color(hex: 0xB4BACB)
    /// 입력칸 안내 글자와 안 고른 탭.
    static let mutedInk = Color(hex: 0x929AB0)
    static let wood = Color(hex: 0x9A6238)
    static let woodLight = Color(hex: 0xC98B52)
    static let woodDark = Color(hex: 0x5C3722)
}

extension Animation {
    /// 누르고 고르는 자잘한 움직임. 튕기지 않고 멈춘다.
    static let settle = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.24)
    /// 카드가 화면을 가로질러 오갈 때.
    static let travel = Animation.timingCurve(0.3, 0, 0.1, 1, duration: 0.42)
}

/// 줄이 차면 다음 줄로 넘기는 배치. 향 고르기에 쓴다.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, point) in zip(subviews, arrange(width: bounds.width, subviews: subviews).points) {
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return (points, widest, y + rowHeight)
    }
}

/// 고르면 종이색으로 뒤집히는 버튼.
struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(isOn ? Color.cellarDark : .fadedInk)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 40)
                .pixelPanel(isOn ? .labelPaper : .raised)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 둘 중 하나 고르기.
struct PixelSegments<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isOn = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(isOn ? Color.labelPaper : .mutedInk)
                        .multilineTextAlignment(.center)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                        .background { if isOn { PixelBox().fill(Color.lifted) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .pixelPanel(.cellarDark)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
