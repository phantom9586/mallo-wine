import SwiftUI

/// 모든 술을 선반에 세워 한눈에 본다. 검색과 정렬은 여기에서 한다.
struct ShelfView: View {
    let drinks: [Drink]
    @Binding var query: DrinkQuery
    /// 꺼내서 자리가 빈 병.
    let hidden: UUID?
    let onOpen: (Drink, CGRect) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isSearching: Bool

    private var columns: Int { typeSize.isAccessibilitySize ? 2 : 3 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                searchField
                sortMenu
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 8)
            GeometryReader { geo in
                ScrollView { content(height: geo.size.height) }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.immediately)
            }
        }
    }

    @ViewBuilder private func content(height: CGFloat) -> some View {
        if drinks.isEmpty, !query.search.isEmpty {
            Text("‘\(query.search)’에 맞는 술이 없어요")
                .font(.headline)
                .foregroundStyle(Color.labelPaper)
                .padding(.top, 40)
        } else {
            LazyVStack(spacing: 0) {
                ForEach(Shelves.rows(count: drinks.count, columns: columns, atLeast: Int(height / 240) + 1), id: \.self) { row in
                    ShelfRow(drinks: row.map { $0 < drinks.count ? drinks[$0] : nil }, hidden: hidden, onOpen: onOpen)
                }
            }
            .padding(.bottom, 24)
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            PixelIcon(.search, dot: 4 / 3).foregroundStyle(Color.mutedInk)
            TextField("검색", text: $query.search, prompt: Text("검색").foregroundStyle(Color.mutedInk))
                .foregroundStyle(Color.labelPaper)
                .focused($isSearching)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !query.search.isEmpty {
                Button { query.search = "" } label: {
                    PixelIcon(.close, dot: 1).foregroundStyle(Color.fadedInk).frame(width: 32, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .pixelPanel(.cellarDark)
        .contentShape(.rect)
        .onTapGesture { isSearching = true }
    }

    private var sortMenu: some View {
        Menu {
            Picker("정렬", selection: $query.sort) {
                ForEach(DrinkSort.allCases) { Text($0.title).tag($0) }
            }
            Picker("종류", selection: $query.kind) {
                Text("전체").tag(DrinkKind?.none)
                ForEach(DrinkKind.allCases) { Text($0.title).tag(Optional($0)) }
            }
        } label: {
            PixelIcon(.sort, dot: 5 / 3)
                .foregroundStyle(Color.labelPaper)
                .frame(width: 48, height: 48)
                .pixelPanel(.lifted)
                .overlay(alignment: .topTrailing) {
                    // 종류를 걸러 보는 중이면 점으로 알린다.
                    if query.kind != nil { Color.woodLight.frame(width: 6, height: 6).padding(6) }
                }
        }
        .accessibilityLabel("정렬과 종류")
        .accessibilityValue([query.sort.title, query.kind?.title].compactMap(\.self).joined(separator: ", "))
    }
}

nonisolated enum Shelves {
    /// 선반 줄마다 놓을 자리 번호. 병이 적어도 빈 선반으로 화면을 채운다.
    static func rows(count: Int, columns: Int, atLeast: Int) -> [[Int]] {
        let rows = max((count + columns - 1) / columns, atLeast)
        return (0..<rows).map { row in (0..<columns).map { row * columns + $0 } }
    }
}

private struct ShelfRow: View {
    let drinks: [Drink?]
    let hidden: UUID?
    let onOpen: (Drink, CGRect) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(drinks.enumerated()), id: \.offset) { _, drink in
                    Group {
                        if let drink {
                            ShelfBottle(drink: drink, isOut: hidden == drink.id) { onOpen(drink, $0) }
                        } else {
                            Color.clear.frame(height: ShelfBottle.height)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 16)
            ZStack {
                PixelTile(image: PixelTile.shelf, dot: 2).frame(height: 32)
                HStack(spacing: 0) {
                    ForEach(Array(drinks.enumerated()), id: \.offset) { _, drink in
                        HStack(spacing: 4) {
                            if let drink, drink.rating > 0 {
                                PixelIcon(.smallStar, dot: 4 / 3)
                                PixelNumber(Format.rating(drink.rating), dot: 4 / 3)
                            }
                        }
                        .foregroundStyle(Color(hex: 0xFFF3D0))
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(.horizontal, 8)
                .offset(y: 1)
            }
            .accessibilityHidden(true)
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(drinks.enumerated()), id: \.offset) { _, drink in
                    Text(drink?.name ?? " ")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color.fadedInk)
                        .multilineTextAlignment(.center)
                        .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 2)
            .accessibilityHidden(true)
        }
    }
}

private struct ShelfBottle: View {
    static let dot: CGFloat = 2
    static let height = CGFloat(PixelBottle.height) * dot

    let drink: Drink
    let isOut: Bool
    let onTap: (CGRect) -> Void
    @State private var frame = CGRect.zero

    var body: some View {
        Button { onTap(frame) } label: {
            PixelImage(image: PixelArt.bottle(drink), dot: Self.dot)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                .opacity(isOut ? 0 : 1)
                .padding(.horizontal, 20)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(drink.spokenSummary)
    }
}
