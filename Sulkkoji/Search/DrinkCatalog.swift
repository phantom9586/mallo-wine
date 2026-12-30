import Foundation

/// 앱에 넣어 둔 술 목록의 한 줄.
nonisolated struct CatalogDrink: Identifiable, Sendable {
    let id: Int
    let style: DrinkStyle
    let name: String
    let english: String
    let region: String
    var grape = ""
    var age: Int?
    /// 띄어쓰기와 악센트를 없앤 검색용 글.
    let key: String
}

/// 이름으로 찾는 술 목록. 인터넷 없이 폰 안에서 찾는다.
nonisolated enum DrinkCatalog {
    static let all: [CatalogDrink] = {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "txt"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return parse(text)
    }()

    /// '# 종류' 아래로 한 줄에 하나씩: 이름|영어 이름|지역|품종 또는 숙성 연수|다르게 부르는 말
    static func parse(_ text: String) -> [CatalogDrink] {
        var style = DrinkStyle.red, drinks: [CatalogDrink] = []
        for line in text.split(separator: "\n") {
            if line.hasPrefix("# ") {
                style = DrinkStyle(rawValue: String(line.dropFirst(2))) ?? style
                continue
            }
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 3 else { continue }
            let extra = parts.count > 3 ? parts[3] : ""
            drinks.append(CatalogDrink(
                id: drinks.count, style: style, name: parts[0], english: parts[1], region: parts[2],
                grape: style.kind == .wine ? extra : "", age: style.kind == .whisky ? Int(extra) : nil,
                key: fold((parts + [style.fullTitle]).joined(separator: " "))
            ))
        }
        return drinks
    }

    /// 친 낱말이 모두 들어 있는 술. 이름이 그 말로 시작하면 먼저 보여준다.
    static func search(_ query: String, in drinks: [CatalogDrink] = all) -> [CatalogDrink] {
        let words = query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }.filter { !$0.isEmpty }
        guard let first = words.first else { return drinks }
        let found = drinks.filter { drink in words.allSatisfy(drink.key.contains) }
        return found.filter { $0.key.hasPrefix(first) } + found.filter { !$0.key.hasPrefix(first) }
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .precomposedStringWithCanonicalMapping.filter { $0.isLetter || $0.isNumber }
    }
}
