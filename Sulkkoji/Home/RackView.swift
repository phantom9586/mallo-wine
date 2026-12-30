import SwiftUI

/// 카드가 꽂힌 나무 상자. 옆으로 굴리고, 누르거나 위로 당기면 뽑힌다.
struct RackView: View {
    let drinks: [Drink]
    @Binding var query: DrinkQuery
    @Binding var current: UUID?
    @Binding var lifted: UUID?
    @Binding var arriving: UUID?
    let absent: UUID?
    /// 다른 화면이 덮고 있어서 카드가 반짝일 필요가 없다.
    let isCovered: Bool
    let isEmpty: Bool
    let onAdd: () -> Void
    let onOpen: (Drink, CGRect) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 위로 당기는 중인 거리.
    @State private var pull: CGFloat = 0
    @State private var cardFrame = CGRect.zero

    private var selected: Drink? { drinks.first { $0.id == current } ?? drinks.first }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                PixelIcon(.wordmark, dot: 4 / 3)
                    .foregroundStyle(Color.labelPaper)
                    .accessibilityHidden(false)
                    .accessibilityElement()
                    .accessibilityLabel("술꽂이")
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !isEmpty || query.filter != .all { FilterBar(filter: $query.filter) }
            }
            .frame(minHeight: 48)
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .zIndex(1)
            GeometryReader { geo in
                let layout = RackLayout(size: geo.size)
                ZStack(alignment: .top) {
                    // 첫 병을 꽂으면 불이 켜진다.
                    if layout.hasLamp { Lamp(layout: layout, isOn: !isEmpty) }
                    slot(layout)
                    if drinks.isEmpty {
                        emptyCard(layout)
                    } else {
                        wheel(layout)
                    }
                    front(layout)
                }
                .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
        }
        .onChange(of: drinks.map(\.id), initial: true) { old, ids in
            guard current.map(ids.contains) != true else { return }
            // 한 장을 지웠으면 그 옆 카드에 머문다.
            let gone = ids.count == old.count - 1 ? old.firstIndex { $0 == current } : nil
            current = gone.map { ids.isEmpty ? nil : ids[min($0, ids.count - 1)] } ?? ids.first
        }
    }

    // MARK: 카드

    private func wheel(_ layout: RackLayout) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(Array(drinks.enumerated()), id: \.element.id) { index, drink in
                    card(drink, layout)
                        .frame(width: layout.pitch)
                        .visualEffect { content, proxy in
                            // 가운데에서 떨어진 칸 수. 좌표 원점이 양옆 여백 안쪽이라 가운데 카드가 0이다.
                            let t = proxy.frame(in: .scrollView).minX / layout.pitch
                            let away = min(abs(t), 1)
                            return content
                                .brightness(-0.16 * away)
                                .rotationEffect(.degrees(t * 5), anchor: .bottom)
                                .offset(x: t * layout.pitch * 0.06, y: layout.raise * away + min(t * t, 6) * layout.dot * 2)
                        }
                        .zIndex(-Double(abs(index - currentIndex)))
                }
            }
            .scrollTargetLayout()
            .frame(height: layout.cardTop + layout.cardHeight + layout.raise, alignment: .top)
        }
        .contentMargins(.horizontal, (layout.width - layout.pitch) / 2, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
        .scrollPosition(id: $current)
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .scrollDisabled(lifted != nil)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: current)
        .onChange(of: arriving, initial: true) { if arriving != nil { drop() } }
    }

    private var currentIndex: Int { drinks.firstIndex { $0.id == current } ?? 0 }

    private func card(_ drink: Drink, _ layout: RackLayout) -> some View {
        let isCurrent = drink.id == (current ?? drinks.first?.id)
        return CardFace(drink: drink, dot: layout.dot, isLively: isCurrent && absent == nil && !isCovered)
            .frame(width: layout.cardWidth, height: layout.cardHeight)
            .contentShape(.rect)
            .offset(y: offset(of: drink, isCurrent: isCurrent, layout))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if isCurrent { cardFrame = $0 } }
            .onTapGesture {
                if isCurrent { open(drink, layout) } else { withAnimation(reduceMotion ? nil : .settle) { current = drink.id } }
            }
            .gesture(PullUp(isEnabled: isCurrent && lifted == nil) { distance in
                pull = min(distance, layout.lift)
            } onEnd: {
                if pull > layout.lift * 0.4 { open(drink, layout) } else { withAnimation(reduceMotion ? nil : .settle) { pull = 0 } }
            })
            .padding(.top, layout.cardTop)
            .opacity(arriving == drink.id || absent == drink.id ? 0 : 1)
            .accessibilityElement()
            .accessibilityLabel(drink.spokenSummary)
            .accessibilityHint(isCurrent ? "누르면 카드를 꺼내요" : "누르면 가운데로 와요")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if isCurrent { open(drink, layout) } else { current = drink.id } }
    }

    private func offset(of drink: Drink, isCurrent: Bool, _ layout: RackLayout) -> CGFloat {
        if lifted == drink.id { return -layout.lift }
        return isCurrent ? -pull : 0
    }

    private func open(_ drink: Drink, _ layout: RackLayout) {
        guard lifted == nil else { return }
        // 곧바로 날아가는 움직임이 이어지니 짧게 끊는다.
        withAnimation(reduceMotion ? nil : .easeIn(duration: 0.13)) {
            lifted = drink.id
            pull = 0
        } completion: {
            onOpen(drink, cardFrame.offsetBy(dx: 0, dy: -layout.lift))
        }
    }

    /// 새 카드가 위에서 내려와 꽂힌다.
    private func drop() {
        Task {
            // 기록 화면이 내려간 뒤에 보여준다.
            try? await Task.sleep(for: .milliseconds(450))
            // 그새 다른 카드를 뽑았으면 그 움직임을 건드리지 않는다.
            guard lifted == nil else { arriving = nil; return }
            lifted = arriving
            arriving = nil
            withAnimation(reduceMotion ? nil : .timingCurve(0.5, 0, 0.2, 1, duration: 0.42)) { lifted = nil }
        }
    }

    // MARK: 상자

    /// 카드 뒤로 보이는 상자 안쪽.
    private func slot(_ layout: RackLayout) -> some View {
        Color(hex: 0x2E1A22)
            .overlay(alignment: .top) { Color.woodDark.frame(height: layout.dot * 2) }
            .frame(height: layout.dot * 12)
            .offset(y: layout.rackTop - layout.dot * 10)
    }

    private func front(_ layout: RackLayout) -> some View {
        ZStack(alignment: .top) {
            PixelTile(image: PixelTile.rack, dot: layout.dot)
            plate
                .padding(.horizontal, 24)
                .padding(.top, layout.dot * 12)
                .frame(maxHeight: .infinity)
        }
        .frame(height: layout.rackHeight)
        .offset(y: layout.rackTop)
    }

    @ViewBuilder private var plate: some View {
        if isEmpty, query.filter != .wish {
            Button("첫 병 찍기", action: onAdd)
                .buttonStyle(PixelTextButtonStyle())
        } else if let selected {
            NamePlate(drink: selected)
                .id(selected.id)
                .transition(.identity)
        } else {
            Button(query.filter == .wish ? "마시고 싶은 술 찾기" : query.filter == .wine ? "와인 꽂기" : "위스키 꽂기", action: onAdd)
                .buttonStyle(PixelTextButtonStyle())
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    private func emptyCard(_ layout: RackLayout) -> some View {
        ZStack {
            ForEach([-1.0, 1, 0], id: \.self) { t in
                ZStack {
                    PixelBox(step: layout.dot).fill(t == 0 ? Color.raised : .cellarDark)
                    PixelBox(step: layout.dot).fill(t == 0 ? Color.cellar : .raised).padding(layout.dot * 2)
                    if t == 0 { PixelImage(image: PixelArt.silhouette(query.filter == .whisky ? .singleMalt : .red), dot: layout.dot) }
                }
                .frame(width: layout.cardWidth, height: layout.cardHeight)
                .rotationEffect(.degrees(t * 5), anchor: .bottom)
                .offset(x: t * layout.pitch, y: abs(t) * layout.raise)
            }
        }
        .padding(.top, layout.cardTop)
        .contentShape(.rect)
        .onTapGesture(perform: onAdd)
        .accessibilityHidden(true)
    }
}

/// 위로 당기기. 위로 움직일 때만 시작해서 옆으로 굴리는 손짓을 막지 않는다.
private struct PullUp: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onPull: (CGFloat) -> Void
    let onEnd: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        pan.isEnabled = isEnabled
        return pan
    }

    func updateUIGestureRecognizer(_ pan: UIPanGestureRecognizer, context: Context) { pan.isEnabled = isEnabled }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        switch pan.state {
        case .began, .changed: onPull(max(-pan.translation(in: pan.view).y, 0))
        case .ended, .cancelled: onEnd()
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return v.y < 0 && abs(v.y) > abs(v.x)
        }
    }
}

/// 상자 앞에 붙은 종이 이름표.
private struct NamePlate: View {
    let drink: Drink

    var body: some View {
        VStack(spacing: 10) {
            Text(drink.name)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Color.cellarDark)
            if let price = drink.priceText {
                Text(price)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(Color(hex: 0x5C4A3C))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 26)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .paperPlate()
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(true)
    }
}

extension View {
    /// 못으로 박은 종이.
    fileprivate func paperPlate() -> some View {
        background {
            ZStack {
                PixelBox(step: 3).fill(Color(hex: 0x2E1A22)).padding(-3)
                PixelBox(step: 3).fill(Color.paperEdge)
                PixelBox(step: 3).fill(Color.labelPaper).padding(.bottom, 3)
                HStack {
                    nail
                    Spacer()
                    nail
                }
                .padding(.horizontal, 9)
            }
        }
    }
}

private var nail: some View {
    Color.paperEdge.frame(width: 6, height: 6)
        .overlay(alignment: .topLeading) { Color(hex: 0x5C4A3C).frame(width: 3, height: 3) }
}

/// 가운데 카드를 비추는 등. 카드 위로 벽이 넉넉할 때만 건다.
private struct Lamp: View {
    let layout: RackLayout
    let isOn: Bool

    private static let shade = PixelGlyph("""
    .........####.........
    .........####.........
    .......########.......
    .....############.....
    ...################...
    ..##################..
    .####################.
    ######################
    ######################
    """)

    var body: some View {
        let dot = layout.dot, top = layout.lampTop
        Canvas { context, size in
            let middle = (size.width / 2 / dot).rounded() * dot
            func fill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
                context.fill(Path(CGRect(x: middle + x * dot, y: y, width: w * dot, height: h * dot)), with: .color(color))
            }
            // 전선
            context.fill(Path(CGRect(x: middle - dot / 2, y: 0, width: dot, height: Self.above + top)), with: .color(.cellarDark))
            let shadeTop = Self.above + top
            if isOn {
                // 아래로 갈수록 넓어지고 옅어지는 빛. 계단으로 끊어 도트 결을 맞춘다.
                for step in 0..<22 {
                    let wide = 11 + CGFloat(step) * 1.5, y = shadeTop + CGFloat(9 + step * 3) * dot, fade = 1 - Double(step) / 22
                    fill(-wide, y, wide * 2, 3, Color(hex: 0xF2C879).opacity(0.13 * fade))
                    fill(-wide * 0.6, y, wide * 1.2, 3, Color(hex: 0xF2C879).opacity(0.10 * fade))
                }
                fill(-4, shadeTop + 9 * dot, 8, 2, Color(hex: 0xFFE9B0))
                fill(-3, shadeTop + 11 * dot, 6, 1, Color(hex: 0xF2C879))
            }
            let area = CGRect(x: middle - 11 * dot, y: shadeTop, width: 22 * dot, height: 9 * dot)
            context.fill(Self.shade.path(in: area), with: .color(.woodDark))
            fill(-11, shadeTop + 8 * dot, 22, 1, isOn ? .woodLight : .wood)
            fill(-7, shadeTop + 4 * dot, 3, 1, .wood)
            fill(-8, shadeTop + 5 * dot, 3, 1, .wood)
        }
        .frame(height: layout.rackTop + Self.above)
        .offset(y: -Self.above)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    /// 머리글과 상태 막대 뒤까지 전선이 이어지는 길이.
    private static let above: CGFloat = 140
}

nonisolated struct RackLayout: Sendable {
    let width: CGFloat, height: CGFloat, dot: CGFloat

    init(size: CGSize) {
        width = size.width
        height = size.height
        // 한 칸이 화면 픽셀에 딱 맞아야 도트가 또렷하다. 아이폰은 전부 3배 화면이다.
        let fit = min(size.width * 0.67 / CGFloat(PixelCard.width), size.height * 0.62 / CGFloat(PixelCard.height))
        dot = max((fit * 3).rounded(.down), 3) / 3
    }

    var cardWidth: CGFloat { CGFloat(PixelCard.width) * dot }
    var cardHeight: CGFloat { CGFloat(PixelCard.height) * dot }
    /// 카드 사이 간격.
    var pitch: CGFloat { (cardWidth * 0.6).rounded() }
    /// 가운데 카드가 옆 카드보다 솟은 높이.
    var raise: CGFloat { dot * 10 }
    /// 뽑을 때 올라가는 높이.
    var lift: CGFloat { dot * 26 }
    /// 카드 밑동이 홈에 들어간 깊이.
    var sunk: CGFloat { dot * 7 }
    var rackHeight: CGFloat { max(dot * 48, min(height * 0.32, dot * 72)) }
    var rackTop: CGFloat { height - rackHeight }
    var cardTop: CGFloat { max(rackTop + sunk - cardHeight, 0) }
    /// 등과 카드 사이가 벌어지게 놓을 자리가 있는지.
    var hasLamp: Bool { cardTop >= dot * 20 }
    var lampTop: CGFloat { ((cardTop - dot * 12) * 0.35 / dot).rounded() * dot }
}
