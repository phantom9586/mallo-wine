import SwiftUI

/// 모든 술을 선반에 세워 한눈에 본다. 검색과 정렬은 여기에서 한다.
struct ShelfView: View {
    let drinks: [Drink]
    @Binding var query: DrinkQuery
    /// 꺼내서 자리가 빈 병.
    let hidden: UUID?
    /// 새로 꽂을 술을 이 이름으로 찾는다.
    let onFind: (String) -> Void
    let onOpen: (Drink, CGRect) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var isSearching: Bool

    private var columns: Int { typeSize.isAccessibilitySize ? 2 : 3 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                SearchField(prompt: "꽂아 둔 술 검색", text: $query.search, focus: $isSearching)
                sortMenu
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 8)
            GeometryReader { geo in
                ScrollView { content(height: geo.size.height) }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    // 결과가 없어지면 스크롤해 둔 자리를 버리고 맨 위에서 다시 보여준다.
                    .id(drinks.isEmpty)
                    .overlay(alignment: .top) { if drinks.isEmpty { emptyNote } }
            }
        }
    }

    private func content(height: CGFloat) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Shelves.rows(count: drinks.count, columns: columns, atLeast: Int(height / 240) + 1), id: \.self) { row in
                ShelfRow(drinks: row.map { $0 < drinks.count ? drinks[$0] : nil }, hidden: hidden, onOpen: onOpen)
            }
        }
        .padding(.bottom, 24)
    }

    /// 빈 선반 앞에 붙은 안내. 찾던 이름으로 바로 새 술을 꽂을 수 있다.
    private var emptyNote: some View {
        VStack(spacing: 20) {
            Text(query.search.isEmpty ? query.filter.emptyText : "‘\(query.search)’ 검색 결과가 없어요")
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.labelPaper)
            Button("술 찾기") { onFind(query.search) }
                .buttonStyle(PixelTextButtonStyle())
        }
        .padding(20)
        .frame(maxWidth: 300)
        .pixelPanel()
        .padding(.top, 28)
        .padding(.horizontal, 20)
    }

    private var sortMenu: some View {
        Menu {
            Picker("정렬", selection: $query.sort) {
                ForEach(DrinkSort.allCases) { Text($0.title).tag($0) }
            }
            Picker("종류", selection: $query.filter) {
                ForEach(DrinkFilter.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            PixelIcon(.sort, dot: 5 / 3)
                .foregroundStyle(Color.labelPaper)
                .frame(width: 48, height: 48)
                .pixelPanel(.lifted)
                .overlay(alignment: .topTrailing) {
                    // 종류를 걸러 보는 중이면 점으로 알린다.
                    if query.filter != .all { Color.woodLight.frame(width: 6, height: 6).padding(6) }
                }
        }
        .accessibilityLabel("정렬과 종류")
        .accessibilityValue("\(query.sort.title), \(query.filter.title)")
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
                            if let mark = drink?.mark {
                                if mark.isWish {
                                    PixelIcon(.smallHeart, dot: 4 / 3)
                                    if let price = drink?.priceText { PriceTag(text: price) }
                                }
                                if mark.rating > 0 {
                                    PixelIcon(.smallStar, dot: 4 / 3)
                                    PixelNumber(Format.rating(mark.rating), dot: 4 / 3)
                                }
                                if mark.count > 1 { PixelNumber("×\(mark.count)", dot: 4 / 3).padding(.leading, 4) }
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

/// 선반 앞에 끼운 종이 가격표.
private struct PriceTag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(Color.cellarDark)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background { PixelBox(step: 2).fill(Color.labelPaper) }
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
            // 카드로 바뀌며 날아가는 자리는 사진이든 도트든 같은 크기다.
            Color.clear
                .frame(width: CGFloat(PixelBottle.width) * Self.dot, height: Self.height)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame = $0 }
                .overlay(alignment: .bottom) { bottle }
                .opacity(isOut ? 0 : 1)
                .padding(.horizontal, 20)
                .contentShape(.rect)
        }
        .buttonStyle(LiftButtonStyle())
        .accessibilityLabel(drink.spokenSummary)
    }

    /// 사진에서 오려 낸 병이 있으면 그것을, 없으면 도트 병을 세운다.
    @ViewBuilder private var bottle: some View {
        if let photo = BottlePhotos.image(of: drink) {
            let picture = Image(uiImage: photo).resizable()
            let size = photo.size.fitted(in: CGSize(width: 88, height: drink.style.kind == .wine ? 152 : 138))
            picture
                // 흐리게 하되 라벨은 알아보게 둔다.
                .saturation(drink.isWish ? 0 : 1)
                .brightness(drink.isWish ? 0.12 : 0)
                .colorMultiply(drink.isWish ? Color(hex: 0xA9B4D6) : .white)
                .frame(width: size.width, height: size.height)
                // 짙은 병이 어두운 벽에 묻히지 않게 가장자리를 밝힌다.
                .shadow(color: Color(hex: 0x9AA8CC).opacity(0.7), radius: 0.8)
                .background {
                    picture.renderingMode(.template).foregroundStyle(Color(hex: 0x0B0E17)).opacity(0.45).offset(x: 6)
                }
        } else {
            PixelImage(image: PixelArt.bottle(drink), dot: Self.dot)
                .background {
                    PixelImage(image: PixelArt.shadow(drink.style), dot: Self.dot).opacity(0.45).offset(x: 6)
                }
        }
    }
}

/// 풀어 둔 병 사진.
private enum BottlePhotos {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 20_000_000
        return cache
    }()

    static func image(of drink: Drink) -> UIImage? {
        guard let data = drink.cutout, !data.isEmpty else { return nil }
        let key = "\(drink.id)-\(data.count)" as NSString
        if let image = cache.object(forKey: key) { return image }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytes)
        return image
    }
}

private extension CGSize {
    func fitted(in box: CGSize) -> CGSize {
        let scale = min(box.width / width, box.height / height)
        return CGSize(width: width * scale, height: height * scale)
    }
}

/// 누르면 병이 선반에서 살짝 들린다.
private struct LiftButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .offset(y: configuration.isPressed && !reduceMotion ? -6 : 0)
            .animation(.settle, value: configuration.isPressed)
    }
}
