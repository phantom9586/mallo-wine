import SwiftData
import SwiftUI

enum Tab { case rack, shelf }

/// 꽂이, 추가, 선반. 뽑은 카드는 이 위에 겹쳐 연다.
struct RootView: View {
    @Query private var drinks: [Drink]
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
                    withAnimation(.settle) { lifted = nil }
                }
                .id(opened.drink.id)
            }
        }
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
            button(.all, .allBottles)
            button(.wine, .wineGlass)
            button(.whisky, .tumbler)
            button(.wish, .heart)
        }
        .pixelPanel(.cellarDark)
        .sensoryFeedback(.selection, trigger: filter)
    }

    private func button(_ value: DrinkFilter, _ glyph: PixelGlyph) -> some View {
        Button { filter = value } label: {
            PixelIcon(glyph, dot: 5 / 3)
                .foregroundStyle(filter == value ? Color.labelPaper : .mutedInk.opacity(0.7))
                // 네 칸이 가운데로 내려오는 전선에 닿지 않는 너비.
                .frame(width: 42, height: 44)
                .background { if filter == value { PixelBox().fill(Color.lifted) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value.title)
        .accessibilityAddTraits(filter == value ? .isSelected : [])
    }
}
