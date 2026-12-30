import SwiftData
import SwiftUI

enum Tab { case rack, shelf }

/// 꽂이, 추가, 선반. 뽑은 카드는 이 위에 겹쳐 연다.
struct RootView: View {
    @Query private var drinks: [Drink]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab = Tab.rack
    @State private var query = DrinkQuery()
    /// 새 술을 담는 화면이 어디에서 시작하는지. 비어 있으면 닫힌 상태.
    @State private var adding: AddStart?
    /// 가운데에 온 카드.
    @State private var current: UUID?
    /// 꽂이에서 들어 올린 카드.
    @State private var lifted: UUID?
    /// 새로 저장해서 위에서 내려올 카드.
    @State private var arriving: UUID?
    @State private var opened: OpenedCard?
    /// 카드를 꺼내서 뒤 화면이 내려간 상태.
    @State private var isSpread = false
    /// 꺼낸 카드가 떠난 자리.
    @State private var absent: UUID?

    /// 선반에 보이는 순서. 꺼낸 병은 조건에서 벗어나도 닫을 때까지 자리를 지킨다.
    private var shelved: [Drink] { query.apply(to: drinks, keeping: opened?.drink.id) }

    /// 마시고 싶은 술은 손에 병이 없으니 이름으로 찾는 것부터 연다.
    private func add() { adding = query.filter == .wish ? .search("") : .camera }

    var body: some View {
        ZStack {
            PixelTile(image: PixelTile.wall, dot: 3).ignoresSafeArea()
            VStack(spacing: 0) {
                Group {
                    switch tab {
                    case .rack:
                        RackView(drinks: query.withoutSearch.apply(to: drinks, keeping: opened?.drink.id), query: $query, current: $current, lifted: $lifted, arriving: $arriving,
                                 absent: absent, isCovered: adding != nil, isEmpty: drinks.isEmpty, onAdd: { add() }) { opened = OpenedCard(drink: $0, source: $1, from: .rack) }
                    case .shelf:
                        ShelfView(drinks: shelved, query: $query, hidden: absent, onFind: { adding = .search($0) }) { drink, source in
                            opened = OpenedCard(drink: drink, source: source, from: .shelf, order: shelved.map(\.id))
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                NavigationBar(tab: $tab) { add() }
            }
            .ignoresSafeArea(.keyboard)
            .visualEffect { [isSpread] content, proxy in content.offset(y: isSpread ? proxy.size.height + 80 : 0) }
            .opacity(isSpread ? 0 : 1)
            .accessibilityHidden(opened != nil)
            if let opened {
                CardDetail(card: opened, isSpread: $isSpread, onReady: { absent = opened.drink.id },
                           lostItsPlace: opened.from == .shelf && (opened.order != shelved.map(\.id) || query.apply(to: [opened.drink]).isEmpty)) {
                    self.opened = nil
                    absent = nil
                    withAnimation(reduceMotion ? nil : .settle) { lifted = nil }
                }
                .id(opened.drink.id)
            }
        }
        .background { BottleCutter() }
        // 마셔서 '마시고 싶은 술'에서 빠지면, 뒤에서 미리 전체로 바꿔 둔다.
        .onChange(of: opened.map { query.includes($0.drink) }) { _, isIncluded in
            if isIncluded == false { query.filter = .all }
        }
        .fullScreenCover(item: $adding) { start in
            AddFlow(startsAsWish: query.filter == .wish, start: start) { drink in
                if !query.includes(drink) { query.filter = .all }
                query.search = ""
                tab = .rack
                arriving = drink.id
                current = drink.id
            }
        }
    }
}

/// 사진에서 아직 병을 오려 보지 않은 술을 한 병씩 처리한다. 카드를 넘길 때마다 훑지 않게 화면과 떼어 놓는다.
private struct BottleCutter: View {
    @Query private var drinks: [Drink]
    @Environment(\.modelContext) private var context
    /// 이번에는 못 오린 술. 앱을 다시 켜면 또 해 본다.
    @State private var failed: Set<UUID> = []

    private var next: Drink? { drinks.first { $0.cutout == nil && $0.thumbnail != nil && !failed.contains($0.id) } }

    var body: some View {
        Color.clear.task(id: next.map { "\($0.id)-\($0.thumbnail?.count ?? 0)" }) {
            guard let drink = next, let photo = drink.photo ?? drink.thumbnail else { return }
            let cutout = await BottleCutout.make(from: photo)
            // 오리는 사이 지웠거나 사진을 바꿨으면 버린다.
            guard !Task.isCancelled, drink.modelContext != nil, (drink.photo ?? drink.thumbnail) == photo else { return }
            guard let cutout else { failed.insert(drink.id); return }
            drink.cutout = cutout
            try? context.save()
        }
    }
}

extension DrinkQuery {
    /// 꽂이에는 검색을 걸지 않는다.
    var withoutSearch: DrinkQuery { DrinkQuery(filter: filter, sort: sort) }
}

private struct NavigationBar: View {
    @Binding var tab: Tab
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item("꽂이", .rack, .rack)
            Button(action: onAdd) {
                PixelIcon(.plus, dot: 2.4).frame(width: 72, height: 48)
            }
            .buttonStyle(PixelButtonStyle(isPrimary: true))
            .accessibilityLabel("술 기록하기")
            item("선반", .shelf, .shelf)
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background {
            Color.cellarDark
                .overlay(alignment: .top) { Color.lifted.frame(height: 3) }
                .ignoresSafeArea()
        }
        .sensoryFeedback(.selection, trigger: tab)
    }

    private func item(_ title: String, _ value: Tab, _ glyph: PixelGlyph) -> some View {
        Button { tab = value } label: {
            PixelIcon(glyph)
                .foregroundStyle(tab == value ? Color.labelPaper : .mutedInk.opacity(0.7))
                .frame(maxWidth: .infinity, minHeight: 52)
                .overlay(alignment: .bottom) {
                    if tab == value { Color.woodLight.frame(width: 32, height: 4) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(tab == value ? .isSelected : [])
    }
}

/// 전체, 와인, 위스키, 마시고 싶은 술을 그림으로 고른다.
struct FilterBar: View {
    @Binding var filter: DrinkFilter

    var body: some View {
        HStack(spacing: 0) {
            button(.all, "전체", PixelPicture.bottles)
            button(.wine, "와인", PixelPicture.wineGlass)
            button(.whisky, "위스키", PixelPicture.tumbler)
            button(.wish, "찜", PixelPicture.heart)
        }
        .pixelPanel(.cellarDark)
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func button(_ value: DrinkFilter, _ title: String, _ picture: CGImage) -> some View {
        Button { filter = value } label: {
            VStack(spacing: 3) {
                PixelImage(image: picture, dot: 5 / 3).frame(height: 24, alignment: .bottom)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(filter == value ? Color.labelPaper : .fadedInk)
            }
                .opacity(filter == value ? 1 : 0.7)
                // 네 칸이 가운데로 내려오는 전선에 닿지 않는 너비.
                .frame(width: 42, height: 52)
                .background { if filter == value { PixelBox().fill(Color.lifted) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value.title)
        // 자리가 좁아 글자를 못 키우니, 길게 누르면 크게 보여준다.
        .accessibilityShowsLargeContentViewer { Text(value.title) }
        .accessibilityAddTraits(filter == value ? .isSelected : [])
    }
}
