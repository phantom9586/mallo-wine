import Foundation
import SwiftData

nonisolated enum PriceUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case bottle, glass
    var id: Self { self }
    var title: String { self == .bottle ? "병" : "잔" }
}

/// 한 번 마신 기록.
nonisolated struct Sip: Codable, Equatable, Sendable {
    var date = Date.now
    var rating = 0.0
    var price: Int?
    var unit = PriceUnit.bottle

    var priceText: String? { price.map { Format.price($0, unit: unit) } }
}

@Model
final class Drink {
    var id = UUID()
    var name = ""
    var styleRaw = DrinkStyle.red.rawValue
    /// 0은 별점을 안 매긴 상태.
    var rating = 0.0
    var price: Int?
    var priceUnitRaw = PriceUnit.bottle.rawValue
    var note = ""
    var drankAt = Date.now
    var createdAt = Date.now
    /// 아직 안 마신, 마시고 싶은 술.
    var isWish = false
    /// 지난번까지 마신 기록([Sip]). 가장 최근 것은 위의 rating, price, drankAt에 있다.
    var pastData: Data?

    var vintage: Int?
    var grape = ""
    var region = ""
    var age: Int?
    var abv: Double?

    /// TasteAxis.rawValue: 1...5
    var tastes: [String: Int] = [:]
    var aromas: [String] = []

    @Attribute(.externalStorage) var photo: Data?
    var thumbnail: Data?
    /// 가로 ÷ 세로
    var photoAspect = 0.75
    /// 사진에서 오려 내 선반에 세우는 병. nil은 아직 안 오려 본 것, 빈 Data는 세울 만한 병이 없는 것.
    var cutout: Data?

    init() {}

    var style: DrinkStyle {
        get { DrinkStyle(rawValue: styleRaw) ?? .red }
        set { styleRaw = newValue.rawValue }
    }

    var priceUnit: PriceUnit {
        get { PriceUnit(rawValue: priceUnitRaw) ?? .bottle }
        set { priceUnitRaw = newValue.rawValue }
    }

    var priceText: String? { price.map { Format.price($0, unit: priceUnit) } }

    /// 마신 기록 전부. 최근 것부터 놓인다. 하나라도 넣으면 마신 술이 된다.
    var sips: [Sip] {
        get {
            guard !isWish else { return [] }
            let past = pastData.flatMap { try? JSONDecoder().decode([Sip].self, from: $0) } ?? []
            return [Sip(date: drankAt, rating: rating, price: price, unit: priceUnit)] + past
        }
        set {
            let sorted = newValue.sorted { $0.date > $1.date }
            guard let latest = sorted.first else { return }
            isWish = false
            (drankAt, rating, price, priceUnit) = (latest.date, latest.rating, latest.price, latest.unit)
            pastData = sorted.count > 1 ? try? JSONEncoder().encode(Array(sorted.dropFirst())) : nil
        }
    }
}

nonisolated enum Format {
    static func won(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR")))
    }

    static func price(_ value: Int, unit: PriceUnit) -> String {
        unit == .bottle ? "\(won(value))원" : "한 잔 \(won(value))원"
    }

    static func rating(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(1)))
    }

    static func digits(_ text: String, max: Int) -> Int? {
        Int(text.filter { $0.isASCII && $0.isNumber }.prefix(max))
    }

    /// 숫자와 소수점 하나만 남긴다.
    static func decimal(_ text: String) -> String {
        let parts = text.replacingOccurrences(of: ",", with: ".").filter { $0.isASCII && $0.isNumber || $0 == "." }.split(separator: ".", omittingEmptySubsequences: false)
        return parts.count < 2 ? String(parts.first ?? "") : parts[0] + "." + parts.dropFirst().joined()
    }

    static func abv(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(0...1))))%"
    }

    static func date(_ value: Date) -> String {
        value.formatted(.dateTime.year().month().day().locale(Locale(identifier: "ko_KR")))
    }
}

nonisolated enum DrinkSort: String, CaseIterable, Identifiable, Sendable {
    case recent, rating, price
    var id: Self { self }
    var title: String {
        switch self {
        case .recent: "최근순"
        case .rating: "별점 높은순"
        case .price: "가격 높은순"
        }
    }
}

nonisolated enum DrinkFilter: CaseIterable, Identifiable, Sendable {
    case all, wine, whisky, wish
    var id: Self { self }
    var title: String {
        switch self {
        case .all: "전체"
        case .wine: "와인"
        case .whisky: "위스키"
        case .wish: "마시고 싶은 술"
        }
    }

    var emptyText: String {
        switch self {
        case .all: "아직 술이 없어요"
        case .wine: "아직 와인이 없어요"
        case .whisky: "아직 위스키가 없어요"
        case .wish: "마시고 싶은 술을 꽂아 두세요"
        }
    }
}

struct DrinkQuery: Equatable {
    var filter = DrinkFilter.all
    var sort = DrinkSort.recent
    var search = ""

    func includes(_ drink: Drink) -> Bool {
        switch filter {
        case .all: true
        case .wine: drink.style.kind == .wine
        case .whisky: drink.style.kind == .whisky
        case .wish: drink.isWish
        }
    }

    /// keeping은 조건에 안 맞아도 남겨 둘 술.
    func apply(to drinks: [Drink], keeping kept: UUID? = nil) -> [Drink] {
        let words = search.split(separator: " ").map(String.init)
        return drinks
            .filter { drink in
                drink.id == kept
                    || includes(drink) && Self.matches(drink, words)
            }
            .sorted { a, b in
                switch sort {
                case .rating where a.rating != b.rating: a.rating > b.rating
                case .price where a.price != b.price: (a.price ?? -1) > (b.price ?? -1)
                default: (a.drankAt, a.createdAt) > (b.drankAt, b.createdAt)
                }
            }
    }

    private static func matches(_ drink: Drink, _ words: [String]) -> Bool {
        guard !words.isEmpty else { return true }
        let text = haystack(drink)
        return words.allSatisfy(text.localizedStandardContains)
    }

    private static func haystack(_ d: Drink) -> String {
        ([d.name, d.style.fullTitle, d.grape, d.region, d.note, d.vintage.map(String.init) ?? "", d.age.map { "\($0)년" } ?? ""]
            + d.aromas).joined(separator: "\n")
    }
}
