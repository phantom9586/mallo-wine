import SwiftData
import SwiftUI

struct OpenedCard {
    let drink: Drink
    /// 카드나 병이 있던 자리. 화면 좌표.
    let source: CGRect
    let from: Tab
    /// 선반에서 꺼낼 때 병이 놓인 순서.
    var order: [UUID] = []
}

/// 더하거나 고칠 마신 기록. index가 비어 있으면 새로 마신 것.
private struct SipTarget: Identifiable {
    var index: Int?
    let sip: Sip
    var id: Int { index ?? -1 }
}

/// 병에 술이 차오르듯 위에서부터 도트 한 줄씩 걷힌다.
private nonisolated struct Draining: Shape {
    var left: CGFloat
    let dot: CGFloat
    var animatableData: CGFloat {
        get { left }
        set { left = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: (rect.height * left / dot).rounded() * dot))
    }
}

/// 뽑은 카드. 있던 자리에서 날아와 자리를 잡고, 아래로 당기면 다시 꽂힌다.
struct CardDetail: View {
    let card: OpenedCard
    /// 뒤 화면을 내리고 올린다.
    @Binding var isSpread: Bool
    /// 있던 자리의 그림을 감춰도 되는 순간.
    let onReady: () -> Void
    /// 선반에서 병이 다른 자리로 옮겨 가서 돌아갈 곳이 없다.
    let lostItsPlace: Bool
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.modelContext) private var context
    @State private var target = CGRect.zero
    @State private var scrollY: CGFloat = 0
    @State private var isReady = false
    @State private var isFlipped = false
    @State private var image: UIImage?
    @State private var isEditing = false
    @State private var confirmsDelete = false
    /// 돌아갈 자리가 없어서 그 자리에서 사라진다.
    @State private var isGone = false
    @State private var sipTarget: SipTarget?
    @State private var isPricing = false
    /// 막 마신 술 위에 남아 있는 흐린 그림의 높이. 0이 되면 색이 다 찬 것.
    @State private var ghost: CGFloat = 0
    @State private var isGhostly = false
    /// 새로 마신 기록이 카드에 반영된 횟수. 바뀔 때마다 카드가 한 번 들썩이고 빛이 지나간다.
    @State private var cheers = 0
    @State private var sipCountBefore = 0
    @State private var deleteFailed = false

    private var drink: Drink { card.drink }

    var body: some View {
        GeometryReader { geo in
            let dot = cardDot(geo.size.width)
            ScrollView {
                VStack(spacing: 24) {
                    picture(dot)
                        // 지운 카드는 꽂이로 돌아가지 않고 그 자리에서 사라진다.
                        .scaleEffect(isGone ? 0.5 : isSpread ? 1 : sourceScale(dot))
                        .offset(isSpread || isGone ? .zero : sourceOffset(dot))
                        .opacity(isReady && !isGone ? 1 : 0)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { arrive($0) }
                        .zIndex(1)
                    if !isGone {
                        information
                            .geometryGroup()
                            .offset(y: isSpread ? 0 : geo.size.height * 0.6)
                            .opacity(isSpread ? 1 : 0)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 68)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: {
                // 막대가 다 칠해진 뒤에는 값을 묶어, 읽어 내리는 동안 화면을 다시 그리지 않는다.
                scrollY = min($1, 8)
            }
            .onScrollPhaseChange { old, new in
                // 맨 위에서 더 끌어내리면 도로 꽂는다.
                if old == .interacting, new != .interacting, scrollY < -72 { close() }
            }
            .overlay(alignment: .top) { buttons }
            .allowsHitTesting(isSpread)
        }
        .fullScreenCover(isPresented: $isEditing, onDismiss: fill) { RecordView(draft: RecordDraft(drink), editing: drink) }
        .sheet(item: $sipTarget, onDismiss: fill) { SipSheet(drink: drink, index: $0.index, sip: $0.sip) }
        .sheet(isPresented: $isPricing) { WishPriceSheet(drink: drink) }
        .onAppear { sipCountBefore = drink.sips.count }
        .onChange(of: drink.isWish) { _, isWish in
            isGhostly = !isWish
            ghost = isWish ? 0 : 1
        }
        .sensoryFeedback(.impact(weight: .heavy), trigger: cheers)
        .task(id: drink.photo?.count) {
            guard let data = drink.photo else { image = nil; isFlipped = false; return }
            image = await UIImage(data: data)?.byPreparingThumbnail(ofSize: CGSize(width: 1200, height: 1200 / max(drink.photoAspect, 0.3)))
        }
        .accessibilityAction(.escape, close)
        .alert("지우지 못했어요", isPresented: $deleteFailed) {} message: { Text("기록은 그대로 있어요. 다시 지워 주세요.") }
    }

    // MARK: 오가는 움직임

    private func cardDot(_ width: CGFloat) -> CGFloat {
        card.from == .rack ? card.source.width / CGFloat(PixelCard.width) : (width * 0.67 / CGFloat(PixelCard.width) * 3).rounded(.down) / 3
    }

    private func sourceScale(_ dot: CGFloat) -> CGFloat {
        card.from == .rack ? 1 : card.source.width / (CGFloat(PixelBottle.width) * dot)
    }

    private func sourceOffset(_ dot: CGFloat) -> CGSize {
        // 선반에서 왔으면 카드 속 병이 선반의 병과 겹치게 맞춘다.
        let shift = card.from == .rack ? 0 : (CGFloat(PixelCard.bottle.y) + CGFloat(PixelBottle.height) / 2 - CGFloat(PixelCard.height) / 2) * dot * sourceScale(dot)
        return CGSize(width: card.source.midX - target.midX, height: card.source.midY - shift - target.midY)
    }

    private func arrive(_ frame: CGRect) {
        guard !isReady else {
            // 스크롤한 만큼 움직인 자리도 따라간다.
            target = frame
            return
        }
        target = frame
        isReady = true
        onReady()
        withAnimation(reduceMotion ? nil : .travel) { isSpread = true }
    }

    /// 입력 화면이 닫힌 뒤, 처음 마신 술은 아래에서부터 색이 차고 또 마신 술은 카드가 들썩인다.
    private func fill() {
        let count = drink.sips.count
        defer { sipCountBefore = count }
        if isGhostly {
            isFlipped = false
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 1.1)) { ghost = 0 } completion: {
                isGhostly = false
                if isSpread { cheers += 1 }
            }
        } else if count > sipCountBefore {
            cheers += 1
        }
    }

    private func close() {
        guard isSpread else { return }
        isGhostly = false
        withAnimation(reduceMotion ? nil : .travel) {
            isGone = lostItsPlace
            isFlipped = false
            isSpread = false
        } completion: {
            onClose()
        }
    }

    private func delete() {
        guard isSpread else { return }
        withAnimation(reduceMotion ? nil : .travel) {
            isGone = true
            isSpread = false
        } completion: {
            context.delete(drink)
            do {
                try context.save()
                onClose()
            } catch {
                context.rollback()
                deleteFailed = true
                withAnimation(reduceMotion ? nil : .travel) {
                    isGone = false
                    isSpread = true
                }
            }
        }
    }

    // MARK: 화면

    private var buttons: some View {
        HStack(spacing: 12) {
            PixelIconButton("다시 꽂기", .chevron, action: close)
            Spacer()
            PixelIconButton("수정", .edit) { isEditing = true }
            PixelIconButton("삭제", .trash) { confirmsDelete = true }
                .confirmationDialog("이 기록을 지울까요?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                    Button("기록 지우기", role: .destructive, action: delete)
                } message: {
                    Text("사진과 메모까지 지워지고 되돌릴 수 없어요.")
                }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .padding(.bottom, 8)
        .background {
            BarBackground(edge: .top).opacity(max(scrollY / 8, 0))
        }
        .opacity(isSpread ? 1 : 0)
    }

    /// 앞면은 찍은 사진, 뒷면은 도트 카드. 사진이 없으면 도트 카드뿐이다.
    private func picture(_ dot: CGFloat) -> some View {
        let width = CGFloat(PixelCard.width) * dot, height = CGFloat(PixelCard.height) * dot
        return ZStack {
            CardFace(drink: drink, dot: dot, sharp: image, isLively: !isFlipped && !isEditing && sipTarget == nil)
                .id(cheers)
                .overlay {
                    if isGhostly { CardFace(drink: drink, dot: dot, sharp: image, asWish: true).mask { Draining(left: ghost, dot: dot) } }
                }
                .opacity(isFlipped ? 0 : 1)
            if image != nil {
                PixelImage(image: PixelArt.card(drink, drink.mark), dot: dot)
                    .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
                    .opacity(isFlipped ? 1 : 0)
            }
        }
        .frame(width: width, height: height)
        .keyframeAnimator(initialValue: 1.0, trigger: cheers) { [reduceMotion] content, scale in
            content.scaleEffect(reduceMotion ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(1.05, duration: 0.12)
            CubicKeyframe(1, duration: 0.22)
        }
        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (0, 1, 0), perspective: 0.4)
        .contentShape(.rect)
        .onTapGesture {
            guard image != nil else { return }
            withAnimation(reduceMotion ? nil : .travel) { isFlipped.toggle() }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: isFlipped)
        .accessibilityElement()
        .accessibilityLabel(image != nil && !isFlipped ? "\(drink.name) 사진" : "\(drink.name) 카드")
        .accessibilityHint(image == nil ? "" : "누르면 뒤집어요")
        .accessibilityAddTraits(image == nil ? .isImage : .isButton)
    }

    private var information: some View {
        VStack(alignment: .leading, spacing: 28) {
            heading
            VStack(spacing: 8) {
                Button(drink.isWish ? "마셨어요" : "또 마셨어요") {
                    // 지난번 별점과 가격에서 시작해서, 달라진 것만 고치면 된다.
                    sipTarget = SipTarget(sip: Sip(rating: drink.rating, price: drink.price, unit: drink.priceUnit))
                }
                .buttonStyle(PixelTextButtonStyle(isPrimary: drink.isWish))
                if drink.isWish {
                    Button("가격 알아보기") { isPricing = true }
                        .buttonStyle(PixelTextButtonStyle(isPrimary: false))
                }
            }
            if !drink.note.isEmpty {
                Text(drink.note)
                    .lineSpacing(5)
                    .foregroundStyle(Color.labelPaper)
                    .textSelection(.enabled)
            }
            if !levels.isEmpty {
                VStack(spacing: 18) {
                    ForEach(levels, id: \.0) { LevelBar(axis: $0, level: $1, color: drink.style.color) }
                }
            }
            facts
            if drink.sips.count > 1 { history }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background { PixelBox(step: 3).fill(Color.raised) }
        .padding(.horizontal, 16)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(drink.name)
                .font((drink.name.count > 40 ? Font.title3 : .title2).weight(.semibold))
                .foregroundStyle(Color.labelPaper)
                .textSelection(.enabled)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { ratingAndPrice }
                VStack(alignment: .leading, spacing: 8) { ratingAndPrice }
            }
        }
    }

    @ViewBuilder private var ratingAndPrice: some View {
        if drink.isWish {
            HStack(spacing: 8) {
                PixelIcon(.smallHeart).foregroundStyle(drink.style.color)
                Text("마시고 싶은 술").foregroundStyle(Color.labelPaper)
            }
        } else {
            if drink.rating > 0 { StarRow(rating: drink.rating, color: drink.style.color, size: 22, spacing: 4) }
            Text("\(drink.sips.count)번 마심").monospacedDigit().foregroundStyle(Color.labelPaper)
        }
        if let price = drink.priceText {
            Text(price).monospacedDigit().foregroundStyle(Color.fadedInk)
        }
    }

    private var levels: [(TasteAxis, Int)] {
        drink.style.tasteAxes.compactMap { axis in drink.tastes[axis.rawValue].map { (axis, $0) } }
    }

    private var facts: some View {
        let rows: [(String, String?)] = [
            ("향", drink.aromas.joined(separator: ", ")),
            ("종류", drink.style.fullTitle),
            ("빈티지", drink.vintage.map(String.init)),
            ("숙성", drink.age.map { "\($0)년" }),
            ("도수", drink.abv.map(Format.abv)),
            ("품종", drink.grape),
            ("지역", drink.region),
            // 여러 번 마셨으면 아래 목록에 날짜가 다 있다.
            (drink.isWish ? "담은 날" : "마신 날", drink.sips.count > 1 ? nil : Format.date(drink.drankAt)),
        ]
        return Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 24, verticalSpacing: 12) {
            ForEach(rows.filter { !($0.1 ?? "").isEmpty }, id: \.0) { title, value in
                GridRow {
                    Text(title).foregroundStyle(Color.fadedInk)
                    Text(value ?? "").foregroundStyle(Color.labelPaper).textSelection(.enabled)
                }
            }
        }
        .font(.subheadline)
    }

    /// 마신 날마다 한 줄. 누르면 고치거나 지운다.
    private var history: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("마신 기록").font(.headline).foregroundStyle(Color.labelPaper)
            ForEach(Array(drink.sips.enumerated()), id: \.offset) { index, sip in
                Button { sipTarget = SipTarget(index: index, sip: sip) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Format.date(sip.date)).foregroundStyle(Color.labelPaper)
                            if let price = sip.priceText { Text(price).font(.footnote).foregroundStyle(Color.fadedInk) }
                        }
                        .monospacedDigit()
                        Spacer(minLength: 0)
                        if sip.rating > 0 {
                            HStack(spacing: 6) {
                                PixelIcon(.smallStar)
                                PixelNumber(Format.rating(sip.rating), dot: 2)
                            }
                            .foregroundStyle(drink.style.color)
                        }
                        PixelIcon(.chevron, dot: 1).rotationEffect(.degrees(-90)).foregroundStyle(Color.mutedInk)
                    }
                    .font(.subheadline)
                    .padding(.vertical, 10)
                    .frame(minHeight: 48)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .overlay(alignment: .bottom) { if index < drink.sips.count - 1 { Color.lifted.frame(height: 2) } }
                .accessibilityElement()
                .accessibilityLabel([Format.date(sip.date), sip.rating > 0 ? "별점 \(sip.rating.formatted())점" : nil, sip.priceText].compactMap(\.self).joined(separator: ", "))
                .accessibilityHint("누르면 고쳐요")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { sipTarget = SipTarget(index: index, sip: sip) }
            }
        }
    }
}
