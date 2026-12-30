import Foundation

nonisolated struct LabelLine: Sendable {
    let text: String
    /// 사진 높이에 대한 글자 높이 비율.
    let height: Double
}

nonisolated struct LabelReading: Equatable, Sendable {
    var name: String?
    var style: DrinkStyle?
    var vintage: Int?
    var grape: String?
    var region: String?
    var age: Int?
    var abv: Double?
}

/// 라벨에서 읽은 글자를 규칙으로 해석한다. 숫자는 늘 여기서 나온 값만 믿는다.
nonisolated enum LabelTextParser {
    static func parse(_ lines: [LabelLine], currentYear: Int = Calendar.current.component(.year, from: .now)) -> LabelReading {
        let text = lines.map(\.text).joined(separator: "\n")
        var reading = LabelReading()
        reading.age = age(in: text)
        reading.abv = abv(in: text)
        reading.vintage = vintage(in: text, currentYear: currentYear)
        reading.style = match(styles, in: text)
        reading.grape = match(grapes, in: text)
        reading.region = match(regions, in: text)
        reading.name = name(from: lines)
        return reading
    }

    /// AI가 고른 말과 규칙으로 읽은 숫자를 합친다. AI가 말한 숫자는 라벨에 실제로 찍혀 있을 때만 쓴다.
    static func merge(ai: LabelReading, parsed: LabelReading, lines: [LabelLine]) -> LabelReading {
        let printed = numbers(in: lines.map(\.text).joined(separator: "\n"))
        func grounded(_ value: Double?) -> Double? { value.flatMap { printed.contains($0) ? $0 : nil } }
        return LabelReading(
            name: ai.name ?? parsed.name,
            style: ai.style ?? parsed.style,
            // 규칙이 못 찾은 연도는 설립 연도이거나 라벨에 없는 숫자다.
            vintage: parsed.vintage,
            // 낱말 표에 있으면 한국어 표기가 늘 같도록 표를 먼저 쓴다.
            grape: parsed.grape ?? ai.grape,
            region: parsed.region ?? ai.region,
            age: parsed.age ?? grounded(ai.age.map(Double.init)).map { Int($0) },
            abv: parsed.abv ?? grounded(ai.abv)
        )
    }

    // MARK: 숫자

    static func age(in text: String) -> Int? {
        let patterns = [
            /(?i)\b(\d{1,2})\s*(?:years?|yrs?|y\.?o\.?)\b/.wordBoundaryKind(.simple),
            /(?i)aged\s+(?:for\s+)?(\d{1,2})\b/.wordBoundaryKind(.simple),
            /(?:^|[^\d])(\d{1,2})\s*년/.wordBoundaryKind(.simple),
        ]
        return patterns.lazy.compactMap { text.firstMatch(of: $0).flatMap { Int($0.1) } }.first { (3...80).contains($0) }
    }

    static func abv(in text: String) -> Double? {
        // 곡물이나 오크통 비율과 헷갈리지 않게 vol, alc 옆의 숫자를 먼저 본다.
        let patterns = [
            /(?i)(\d{1,2}(?:[.,]\d{1,2})?)\s*%\s*(?:by\s+)?(?:alc|vol|abv)/,
            /(?i)(?:alc|vol|abv|alcohol|도수)[^\d%]{0,12}(\d{1,2}(?:[.,]\d{1,2})?)\s*%/,
            /(\d{1,2}(?:[.,]\d{1,2})?)\s*%/,
        ]
        return patterns.lazy.flatMap { text.matches(of: $0) }
            .compactMap { Double($0.1.replacingOccurrences(of: ",", with: ".")) }
            .first { (5...75).contains($0) }
    }

    /// 설립 연도(Since 1879 등)는 빼고 남은 연도 중 가장 최근 것.
    static func vintage(in text: String, currentYear: Int) -> Int? {
        let founding = /(?i)(?:since|est\.?|estd\.?|established|founded|depuis|dal|desde|seit|fond\S*)\s*(?:(?:in|en|nel|im)\s+)?\d{4}/
        return text.replacing(founding, with: "")
            .matches(of: /(?:^|[^\d])((?:19|20)\d{2})(?!\d)/)
            .compactMap { Int($0.1) }
            .filter { (1900...currentYear).contains($0) }
            .max()
    }

    static func numbers(in text: String) -> Set<Double> {
        Set(text.matches(of: /\d+(?:[.,]\d+)?/).compactMap { Double($0.output.replacingOccurrences(of: ",", with: ".")) })
    }

    // MARK: 이름

    private static func name(from lines: [LabelLine]) -> String? {
        let words = lines.filter { line in
            line.text.filter(\.isLetter).count >= 3 && line.text.firstMatch(of: /(?i)\d\s*(?:%|ml|cl)|product of|imported|bottled|contains|수입|용량|원산지/) == nil
        }
        guard let tallest = words.map(\.height).max() else { return nil }
        // 가장 큰 글자와 비슷한 크기로 찍힌 줄까지 이름으로 본다.
        let picked = words.filter { $0.height >= tallest * 0.72 }.prefix(3).map(\.text)
        return tidy(picked.joined(separator: " ").replacing("- ", with: "-"))
    }

    /// 전부 대문자로 찍힌 이름을 읽기 좋게 바꾼다.
    static func tidy(_ text: String) -> String {
        let trimmed = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard trimmed.contains(where: \.isLetter), trimmed == trimmed.uppercased(), trimmed != trimmed.lowercased() else { return trimmed }
        let small: Set<String> = ["de", "di", "du", "des", "del", "della", "la", "le", "les", "et", "the", "of", "and"]
        return trimmed.lowercased().split(separator: " ").enumerated().map { index, word in
            index > 0 && small.contains(String(word)) ? String(word) : String(word).capitalized
        }.joined(separator: " ")
    }

    // MARK: 낱말

    private static func match<Value>(_ table: [(String, Value)], in text: String) -> Value? {
        let folded = fold(text)
        return table.first { key, _ in
            // 짧은 낱말이 다른 낱말 속에서 걸리지 않게 앞뒤 경계를 본다.
            folded.ranges(of: key).contains { range in
                let before = range.lowerBound > folded.startIndex ? folded[folded.index(before: range.lowerBound)] : " "
                let after = range.upperBound < folded.endIndex ? folded[range.upperBound] : " "
                return !before.isLetter && (!after.isLetter || !key.last!.isASCII)
            }
        }?.1
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US")).replacing(/\s+/, with: " ").precomposedStringWithCanonicalMapping
    }

    private static let styles: [(String, DrinkStyle)] = [
        // 싱글몰트이기도 한 술이 많아서 더 좁은 종류를 먼저 본다.
        ("sherry cask", .sherryCask), ("sherry casks", .sherryCask), ("sherry oak", .sherryCask), ("셰리 캐스크", .sherryCask), ("쉐리 캐스크", .sherryCask),
        ("japanese whisky", .japanese), ("peated", .peated),
        ("single malt", .singleMalt), ("싱글몰트", .singleMalt), ("싱글 몰트", .singleMalt),
        ("bourbon", .bourbon), ("버번", .bourbon), ("tennessee", .bourbon),
        ("rye whiskey", .rye), ("rye whisky", .rye), ("straight rye", .rye),
        ("blended", .blended), ("블렌디드", .blended),
        ("whisky", .otherWhisky), ("whiskey", .otherWhisky), ("위스키", .otherWhisky),
        ("champagne", .sparkling), ("prosecco", .sparkling), ("cava", .sparkling), ("cremant", .sparkling), ("brut", .sparkling), ("franciacorta", .sparkling),
        ("sauternes", .dessert), ("tokaji", .dessert), ("porto", .port), ("port", .port), ("sherry", .sherry), ("jerez", .sherry), ("manzanilla", .sherry), ("eiswein", .dessert), ("ice wine", .dessert), ("icewine", .dessert),
        ("orange wine", .orange), ("skin contact", .orange), ("qvevri", .orange),
        ("rose", .rose), ("rosado", .rose), ("rosato", .rose), ("로제", .rose),
        ("chardonnay", .white), ("sauvignon blanc", .white), ("riesling", .white), ("pinot grigio", .white), ("pinot gris", .white), ("chablis", .white), ("gewurztraminer", .white), ("chenin blanc", .white), ("albarino", .white), ("viognier", .white), ("semillon", .white), ("sancerre", .white), ("blanc", .white), ("bianco", .white), ("blanco", .white), ("white wine", .white), ("화이트", .white),
        ("cabernet sauvignon", .red), ("cabernet", .red), ("merlot", .red), ("pinot noir", .red), ("syrah", .red), ("shiraz", .red), ("malbec", .red), ("nebbiolo", .red), ("sangiovese", .red), ("tempranillo", .red), ("zinfandel", .red), ("grenache", .red), ("barolo", .red), ("barbaresco", .red), ("chianti", .red), ("brunello", .red), ("amarone", .red), ("rioja", .red), ("rosso", .red), ("tinto", .red), ("rouge", .red), ("red wine", .red), ("레드", .red),
    ]

    private static let grapes: [(String, String)] = [
        ("cabernet sauvignon", "카베르네 소비뇽"), ("cabernet franc", "카베르네 프랑"), ("merlot", "메를로"), ("pinot noir", "피노 누아"),
        ("syrah", "시라"), ("shiraz", "시라즈"), ("malbec", "말벡"), ("nebbiolo", "네비올로"), ("sangiovese", "산지오베제"),
        ("tempranillo", "템프라니요"), ("zinfandel", "진판델"), ("grenache", "그르나슈"), ("garnacha", "가르나차"), ("carmenere", "카르메네르"),
        ("chardonnay", "샤르도네"), ("sauvignon blanc", "소비뇽 블랑"), ("riesling", "리슬링"), ("pinot grigio", "피노 그리지오"),
        ("pinot gris", "피노 그리"), ("chenin blanc", "슈냉 블랑"), ("gewurztraminer", "게뷔르츠트라미너"), ("albarino", "알바리뇨"),
        ("viognier", "비오니에"), ("semillon", "세미용"), ("moscato", "모스카토"),
    ]

    private static let regions: [(String, String)] = [
        ("islay", "아일라"), ("아일라", "아일라"), ("speyside", "스페이사이드"), ("스페이사이드", "스페이사이드"), ("highland", "하이랜드"), ("하이랜드", "하이랜드"),
        ("campbeltown", "캠벨타운"), ("lowland", "로우랜드"), ("isle of skye", "스카이섬"), ("orkney", "오크니"), ("kentucky", "켄터키"), ("tennessee", "테네시"),
        ("barolo", "바롤로"), ("barbaresco", "바르바레스코"), ("piemonte", "피에몬테"), ("chianti classico", "키안티 클라시코"), ("chianti", "키안티"), ("montalcino", "몬탈치노"), ("toscana", "토스카나"), ("veneto", "베네토"),
        ("saint-emilion", "생테밀리옹"), ("saint emilion", "생테밀리옹"), ("pauillac", "포이약"), ("margaux", "마고"), ("medoc", "메독"), ("pomerol", "포므롤"), ("bordeaux", "보르도"),
        ("chablis", "샤블리"), ("meursault", "뫼르소"), ("beaune", "본"), ("bourgogne", "부르고뉴"), ("champagne", "샹파뉴"), ("sancerre", "상세르"), ("chateauneuf-du-pape", "샤토뇌프뒤파프"), ("cotes du rhone", "코트 뒤 론"), ("alsace", "알자스"), ("bandol", "방돌"), ("provence", "프로방스"),
        ("rioja", "리오하"), ("ribera del duero", "리베라 델 두에로"), ("priorat", "프리오라트"), ("mosel", "모젤"), ("rheingau", "라인가우"), ("douro", "도우루"),
        ("napa valley", "나파 밸리"), ("sonoma", "소노마"), ("willamette valley", "윌래밋 밸리"), ("california", "캘리포니아"), ("mendoza", "멘도사"), ("maipo", "마이포"), ("barossa", "바로사"), ("marlborough", "말버러"),
        ("scotland", "스코틀랜드"), ("scotch", "스코틀랜드"), ("ireland", "아일랜드"), ("irish", "아일랜드"), ("japan", "일본"), ("taiwan", "대만"),
    ]
}
