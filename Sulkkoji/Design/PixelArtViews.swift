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
    private let rating: Double
    private let thumbnail: Data?
    private let key: String
    private let dot: CGFloat
    /// 크게 볼 때 쓰는 원본. 준비되기 전에는 작은 사진을 쓴다.
    private let sharp: UIImage?
    @State private var loaded: UIImage?

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 40
        return cache
    }()

    init(drink: Drink, dot: CGFloat, sharp: UIImage? = nil) {
        plain = { PixelArt.card(drink) }
        (rating, thumbnail, self.dot, self.sharp) = (drink.rating, drink.thumbnail, dot, sharp)
        key = "\(drink.id)-\(drink.thumbnail?.count ?? 0)"
    }

    init(draft: RecordDraft, dot: CGFloat) {
        plain = { PixelArt.card(draft) }
        (rating, thumbnail, self.dot, sharp) = (draft.rating, draft.thumbnail, dot, nil)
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
                }
                PixelImage(image: PixelArt.border(rating: rating), dot: dot)
            }
            .frame(width: CGFloat(PixelCard.width) * dot, height: CGFloat(PixelCard.height) * dot)
            .task(id: key) {
                guard Self.cache.object(forKey: key as NSString) == nil,
                      let photo = await UIImage(data: thumbnail)?.byPreparingForDisplay() else { return }
                Self.cache.setObject(photo, forKey: key as NSString)
                loaded = photo
            }
        } else {
            PixelImage(image: plain(), dot: dot)
        }
    }
}

/// 그려 둔 카드와 병. 별점이나 사진을 고치면 열쇠가 달라져 새로 그린다.
enum PixelArt {
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 400
        return cache
    }()

    static func card(_ drink: Drink) -> CGImage {
        cached("card-\(drink.rating)-\(key(drink))") {
            PixelCard.canvas(style: drink.style, name: drink.name, label: label(drink.thumbnail, drink.style), rating: drink.rating)
        }
    }

    static func bottle(_ drink: Drink) -> CGImage {
        cached("bottle-\(key(drink))") {
            PixelBottle.canvas(style: drink.style, name: drink.name, label: label(drink.thumbnail, drink.style))
        }
    }

    static func card(_ draft: RecordDraft) -> CGImage {
        cached("draft-\(draft.style.rawValue)-\(draft.name)-\(draft.rating)-\(draft.thumbnail?.hashValue ?? 0)") {
            PixelCard.canvas(style: draft.style, name: draft.name, label: label(draft.thumbnail, draft.style), rating: draft.rating)
        }
    }

    static func sample(_ style: DrinkStyle) -> CGImage {
        cached("sample-\(style.rawValue)") { PixelBottle.canvas(style: style, name: style.title) }
    }

    static func silhouette(_ style: DrinkStyle) -> CGImage {
        cached("silhouette-\(style.rawValue)") { PixelBottle.silhouette(style) }
    }

    static func border(rating: Double) -> CGImage {
        cached("border-\(rating)") { PixelCard.border(rating: rating) }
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

extension Drink {
    var spokenSummary: String {
        [name, style.fullTitle, rating > 0 ? "별점 \(rating.formatted())" : nil, priceText].compactMap(\.self).joined(separator: ", ")
    }
}
