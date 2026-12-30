import SwiftUI

/// 도트 그림 한 장. dot은 한 칸의 크기.
struct PixelImage: View {
    let image: CGImage
    let dot: CGFloat

    var body: some View {
        Image(decorative: image, scale: 1)
            .interpolation(.none)
            .resizable()
            .frame(width: CGFloat(image.width) * dot, height: CGFloat(image.height) * dot)
    }
}

/// 옆으로, 아래로 이어 붙이는 도트 무늬.
struct PixelTile: View {
    let image: CGImage
    let dot: CGFloat

    static let wall = PixelCanvas(art: "wall").image()!
    static let rack = PixelCanvas(art: "rack").image()!
    static let shelf = PixelCanvas(art: "shelf").image()!

    var body: some View {
        Canvas { context, size in
            let tile = CGSize(width: CGFloat(image.width) * dot, height: CGFloat(image.height) * dot)
            let picture = Image(decorative: image, scale: 1).interpolation(.none)
            for y in stride(from: 0, to: size.height, by: tile.height) {
                for x in stride(from: 0, to: size.width, by: tile.width) {
                    context.draw(picture, in: CGRect(origin: CGPoint(x: x, y: y), size: tile))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// 카드 앞면. 찍은 사진이 있으면 사진을, 없으면 도트 병을 보여준다.
struct CardFace: View {
    private let plain: () -> CGImage
    private let mark: CardMark
    private let thumbnail: Data?
    private let key: String
    private let dot: CGFloat
    /// 크게 볼 때 쓰는 원본. 준비되기 전에는 작은 사진을 쓴다.
    private let sharp: UIImage?
    /// 가운데에 놓여 빛이 지나가는 카드.
    private let isLively: Bool
    @State private var loaded: UIImage?

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 40_000_000
        return cache
    }()

    /// asWish는 마신 술도 안 마신 모습으로 그린다.
    init(drink: Drink, dot: CGFloat, sharp: UIImage? = nil, asWish: Bool = false, isLively: Bool = false) {
        let mark = asWish ? CardMark(isWish: true) : drink.mark
        plain = { PixelArt.card(drink, mark) }
        (self.mark, thumbnail, self.dot, self.sharp, self.isLively) = (mark, drink.thumbnail, dot, sharp, isLively)
        key = "\(drink.id)-\(drink.thumbnail?.count ?? 0)"
    }

    init(draft: RecordDraft, dot: CGFloat) {
        plain = { PixelArt.card(draft) }
        (mark, thumbnail, self.dot, sharp, isLively) = (draft.mark, draft.thumbnail, dot, nil, false)
        key = "draft-\(draft.thumbnail?.hashValue ?? 0)"
    }

    var body: some View {
        if let thumbnail {
            ZStack {
                Color.cellarDark.padding(dot * 4)
                if let photo = sharp ?? Self.cache.object(forKey: key as NSString) ?? loaded {
                    Image(uiImage: photo).resizable().scaledToFill()
                        .frame(width: CGFloat(PixelCard.width - 9) * dot, height: CGFloat(PixelCard.height - 9) * dot)
                        .clipped()
                        .saturation(mark.isWish ? 0 : 1)
                        .colorMultiply(mark.isWish ? Color(hex: 0x8490B0) : .white)
                        .opacity(mark.isWish ? 0.85 : 1)
                }
                shine
                PixelImage(image: PixelArt.border(mark), dot: dot)
            }
            .frame(width: CGFloat(PixelCard.width) * dot, height: CGFloat(PixelCard.height) * dot)
            .task(id: key) {
                guard Self.cache.object(forKey: key as NSString) == nil,
                      let photo = await UIImage(data: thumbnail)?.byPreparingForDisplay() else { return }
                Self.cache.setObject(photo, forKey: key as NSString, cost: photo.bytes)
                loaded = photo
            }
        } else {
            ZStack {
                PixelImage(image: plain(), dot: dot)
                if isLively, mark.polish != .plain {
                    shine
                    PixelImage(image: PixelArt.border(mark), dot: dot)
                }
            }
        }
    }

    @ViewBuilder private var shine: some View {
        if isLively, mark.polish != .plain { CardShine(polish: mark.polish, dot: dot) }
    }
}

extension UIImage {
    /// 풀어 놓았을 때 차지하는 메모리.
    var bytes: Int { cgImage.map { $0.bytesPerRow * $0.height } ?? 0 }
}

/// 그려 둔 카드와 병. 별점이나 사진을 고치면 열쇠가 달라져 새로 그린다.
enum PixelArt {
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 1000
        return cache
    }()

    static func card(_ drink: Drink, _ mark: CardMark) -> CGImage {
        cached("card-\(mark)-\(key(drink))") {
            PixelCard.canvas(style: drink.style, name: drink.name, label: label(drink.thumbnail, drink.style), mark: mark)
        }
    }

    static func bottle(_ drink: Drink) -> CGImage {
        cached("bottle-\(drink.isWish)-\(key(drink))") {
            let bottle = PixelBottle.canvas(style: drink.style, name: drink.name, label: label(drink.thumbnail, drink.style))
            return drink.isWish ? bottle.ghost : bottle
        }
    }

    static func card(_ draft: RecordDraft) -> CGImage {
        cached("draft-\(draft.style.rawValue)-\(draft.name)-\(draft.mark)-\(draft.thumbnail?.hashValue ?? 0)") {
            PixelCard.canvas(style: draft.style, name: draft.name, label: label(draft.thumbnail, draft.style), mark: draft.mark)
        }
    }

    static func sample(_ style: DrinkStyle) -> CGImage {
        cached("sample-\(style.rawValue)") { PixelBottle.canvas(style: style, name: style.title) }
    }

    /// 종류를 고를 때 보여주는 상징. 싱글몰트는 술통, 레드는 포도송이처럼. DrinkStyle 순서대로 놓여 있다.
    static func symbol(_ style: DrinkStyle) -> CGImage { symbols[style]! }

    private static let symbols: [DrinkStyle: CGImage] = {
        let sheet = PixelCanvas(art: "symbols")
        return Dictionary(uniqueKeysWithValues: DrinkStyle.allCases.enumerated().map { index, style in
            (style, sheet.crop(x: index * sheet.height, width: sheet.height, height: sheet.height).image()!)
        })
    }()

    static func silhouette(_ style: DrinkStyle) -> CGImage {
        cached("silhouette-\(style.rawValue)") { PixelBottle.silhouette(style) }
    }

    /// 병이 벽에 드리운 그림자.
    static func shadow(_ style: DrinkStyle) -> CGImage {
        cached("shadow-\(style.rawValue)") { PixelBottle.silhouette(style, 0x0B0E17) }
    }

    static func border(_ mark: CardMark) -> CGImage {
        cached("border-\(mark)") { PixelCard.border(mark) }
    }

    private static func key(_ drink: Drink) -> String {
        "\(drink.id)-\(drink.styleRaw)-\(drink.name)-\(drink.thumbnail?.count ?? 0)"
    }

    private static func label(_ thumbnail: Data?, _ style: DrinkStyle) -> [RGB]? {
        thumbnail.flatMap { PixelBottle.label(from: $0, style: style) }
    }

    private static func cached(_ key: String, _ draw: () -> PixelCanvas) -> CGImage {
        if let image = cache.object(forKey: key as NSString) { return image }
        let image = draw().image()!
        cache.setObject(image, forKey: key as NSString)
        return image
    }
}

extension RecordDraft {
    var mark: CardMark { isWish ? CardMark(isWish: true) : CardMark(rating: rating, count: sipCount) }
}

extension Drink {
    var mark: CardMark { CardMark(rating: rating, count: max(sips.count, 1), isWish: isWish) }

    var spokenSummary: String {
        [name, style.fullTitle, isWish ? "마시고 싶은 술" : nil, mark.count > 1 ? "\(mark.count)번 마심" : nil, rating > 0 ? "별점 \(rating.formatted())점" : nil, priceText].compactMap(\.self).joined(separator: ", ")
    }
}
