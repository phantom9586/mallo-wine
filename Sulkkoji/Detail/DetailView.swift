import SwiftData
import SwiftUI

struct OpenedCard {
    let drink: Drink
    /// 카드나 병이 있던 자리. 화면 좌표.
    let source: CGRect
    let from: Tab
}

/// 뽑은 카드. 있던 자리에서 날아와 자리를 잡고, 아래로 당기면 다시 꽂힌다.
struct CardDetail: View {
    let card: OpenedCard
    /// 뒤 화면을 내리고 올린다.
    @Binding var isSpread: Bool
    /// 있던 자리의 그림을 감춰도 되는 순간.
    let onReady: () -> Void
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
    @State private var isDeleted = false
    @State private var deleteFailed = false

    private var drink: Drink { card.drink }

    var body: some View {
        GeometryReader { geo in
            let dot = cardDot(geo.size.width)
            ScrollView {
                VStack(spacing: 24) {
                    picture(dot)
                        // 지운 카드는 꽂이로 돌아가지 않고 그 자리에서 사라진다.
                        .scaleEffect(isDeleted ? 0.5 : isSpread ? 1 : sourceScale(dot))
                        .offset(isSpread || isDeleted ? .zero : sourceOffset(dot))
                        .opacity(isReady && !isDeleted ? 1 : 0)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { arrive($0) }
                        .zIndex(1)
                    if !isDeleted {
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
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { scrollY = $1 }
            .onScrollPhaseChange { old, new in
                // 맨 위에서 더 끌어내리면 도로 꽂는다.
                if old == .interacting, new != .interacting, scrollY < -72 { close() }
            }
            .overlay(alignment: .top) { buttons }
        }
        .fullScreenCover(isPresented: $isEditing) { RecordView(draft: RecordDraft(drink), editing: drink) }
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

    private func close() {
        guard isSpread else { return }
        withAnimation(reduceMotion ? nil : .travel) {
            isFlipped = false
            isSpread = false
        } completion: {
            onClose()
        }
    }

    private func delete() {
        withAnimation(reduceMotion ? nil : .travel) {
            isDeleted = true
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
                    isDeleted = false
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
        .opacity(isSpread ? 1 : 0)
    }

    /// 앞면은 찍은 사진, 뒷면은 도트 카드. 사진이 없으면 도트 카드뿐이다.
    private func picture(_ dot: CGFloat) -> some View {
        let width = CGFloat(PixelCard.width) * dot, height = CGFloat(PixelCard.height) * dot
        return ZStack {
            CardFace(drink: drink, dot: dot, sharp: image)
                .opacity(isFlipped ? 0 : 1)
            if image != nil {
                PixelImage(image: PixelArt.card(drink), dot: dot)
                    .rotation3DEffect(.degrees(180), axis: (0, 1, 0))
                    .opacity(isFlipped ? 1 : 0)
            }
        }
        .frame(width: width, height: height)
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
        if drink.rating > 0 { StarRow(rating: drink.rating, color: drink.style.color, size: 22, spacing: 4) }
        if let price = drink.priceText {
            Text(price).monospacedDigit().foregroundStyle(Color.labelPaper)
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
            ("마신 날", Format.date(drink.drankAt)),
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
}
