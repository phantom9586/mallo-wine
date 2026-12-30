import Foundation
import SwiftData
import Testing
import UIKit
@testable import Sulkkoji

private func lines(_ items: (String, Double)...) -> [LabelLine] {
    items.map { LabelLine(text: $0.0, height: $0.1) }
}

struct LabelTextParserTests {
    @Test func wineLabel() {
        let reading = LabelTextParser.parse(lines(("CASCINA OLMO", 0.06), ("BAROLO", 0.07), ("Denominazione di Origine Controllata", 0.02), ("2019", 0.04), ("Dal 1924", 0.02), ("14,5% vol  750 ml", 0.02)), currentYear: 2026)
        #expect(reading == LabelReading(name: "Cascina Olmo Barolo", style: .red, vintage: 2019, grape: nil, region: "바롤로", age: nil, abv: 14.5))
    }

    @Test func whiskyLabel() {
        let reading = LabelTextParser.parse(lines(("KILMORACH", 0.08), ("AGED 16 YEARS", 0.03), ("Islay Single Malt Scotch Whisky", 0.03), ("43% vol 70cl", 0.02)), currentYear: 2026)
        #expect(reading == LabelReading(name: "Kilmorach", style: .singleMalt, vintage: nil, grape: nil, region: "아일라", age: 16, abv: 43))
    }

    @Test func foundingYearIsNotVintage() {
        #expect(LabelTextParser.vintage(in: "Since 1998", currentYear: 2026) == nil)
        #expect(LabelTextParser.vintage(in: "ESTABLISHED 1985\n2021", currentYear: 2026) == 2021)
        #expect(LabelTextParser.vintage(in: "2099", currentYear: 2026) == nil)
        #expect(LabelTextParser.vintage(in: "L20195531", currentYear: 2026) == nil)
    }

    @Test(arguments: [("12 Years Old", 12), ("18 YO", 18), ("숙성 21년", 21), ("aged for 10", 10)])
    func ages(text: String, expected: Int) {
        #expect(LabelTextParser.age(in: text) == expected)
    }

    @Test func yearIsNotAge() {
        #expect(LabelTextParser.age(in: "2019년") == nil)
    }

    @Test func shortWordsNeedBoundaries() {
        #expect(LabelTextParser.parse(lines(("Portrait Imported", 0.1))).style == nil)
        #expect(LabelTextParser.parse(lines(("Côtes de Provence Rosé", 0.1))).style == .rose)
    }

    @Test func abvIsNotTheGrainShare() {
        #expect(LabelTextParser.abv(in: "70% Corn, 20% Rye, 45% ALC/VOL") == 45)
        #expect(LabelTextParser.abv(in: "50% Sherry Cask\nALC. 46,5%") == 46.5)
        #expect(LabelTextParser.abv(in: "43%") == 43)
    }

    @Test func foreignFoundingYears() {
        #expect(LabelTextParser.vintage(in: "Fondée en 1906", currentYear: 2026) == nil)
        #expect(LabelTextParser.vintage(in: "Fondata nel 1920\n2018", currentYear: 2026) == 2018)
        let label = lines(("Fondée en 1906", 0.1))
        #expect(LabelTextParser.merge(ai: LabelReading(vintage: 1906), parsed: LabelTextParser.parse(label), lines: label).vintage == nil)
    }

    @Test func laterWordStillCounts() {
        #expect(LabelTextParser.parse(lines(("Imported by Seoul", 0.1), ("Tawny Port", 0.1))).style == .port)
    }

    @Test(arguments: [
        ("Single Malt Scotch Whisky\nSherry Oak Cask", DrinkStyle.sherryCask), ("Peated Single Malt", .peated), ("Unpeated Single Malt", .singleMalt),
        ("Single Malt Japanese Whisky", .japanese), ("Fino Sherry", .sherry), ("Qvevri Rkatsiteli", .orange),
    ])
    func narrowerStyleWins(text: String, expected: DrinkStyle) {
        #expect(LabelTextParser.parse(lines((text, 0.1))).style == expected)
    }

    @Test func koreanTableWinsOverAI() {
        let label = lines(("Barolo", 0.1))
        let merged = LabelTextParser.merge(ai: LabelReading(name: "Barolo", region: "Barolo"), parsed: LabelTextParser.parse(label), lines: label)
        #expect(merged.region == "바롤로")
    }

    @Test func hyphenatedNameIsJoined() {
        #expect(LabelTextParser.parse(lines(("Château", 0.1), ("Belair-", 0.1), ("Monfort", 0.1))).name == "Château Belair-Monfort")
    }

    @Test func inventedNumbersAreDropped() {
        let label = lines(("Kilmorach", 0.1), ("16", 0.05))
        let merged = LabelTextParser.merge(ai: LabelReading(name: "Kilmorach 16", vintage: 2004, age: 16, abv: 43), parsed: LabelTextParser.parse(label), lines: label)
        #expect(merged.age == 16)
        #expect(merged.vintage == nil)
        #expect(merged.abv == nil)
    }
}

@MainActor
struct RecordDraftTests {
    @Test func labelDoesNotOverwriteWhatIWrote() {
        let draft = RecordDraft()
        draft.binding(\.name, .name).wrappedValue = "내가 쓴 이름"
        draft.apply(LabelReading(name: "Label Name", style: .white, vintage: 2020))
        #expect(draft.name == "내가 쓴 이름")
        #expect(draft.vintage == 2020)
        #expect(draft.fromLabel == [.style, .vintage])
        draft.binding(\.vintage, .vintage).wrappedValue = 2021
        #expect(draft.fromLabel == [.style])
    }

    @Test func roundTripAndHiddenValuesAreCleared() {
        let draft = RecordDraft()
        draft.name = "  바롤로 "
        draft.tastes = [.tannin: 4, .body: 3]
        draft.aromas = ["체리", "바닐라"]
        draft.vintage = 2019
        let drink = Drink()
        draft.write(to: drink)
        #expect(drink.name == "바롤로")
        #expect(drink.tastes == ["tannin": 4, "body": 3])
        #expect(drink.aromas == ["체리", "바닐라"])

        let edit = RecordDraft(drink)
        edit.style = .bourbon
        edit.write(to: drink)
        #expect(drink.vintage == nil)
        #expect(drink.tastes == ["body": 3])
        #expect(drink.aromas == ["바닐라"])
    }

    private func jpeg(_ color: UIColor) -> Data {
        let size = CGSize(width: 60, height: 80)
        return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 1) { color.setFill(); $0.fill(CGRect(origin: .zero, size: size)) }
    }

    @Test func cannotSaveUntilPhotoIsReady() async {
        let draft = RecordDraft()
        draft.name = "바롤로"
        let data = jpeg(.red)
        let task = draft.loadPhoto { data }
        #expect(!draft.canSave)
        await task.value
        #expect(draft.canSave)
        #expect(draft.photo != nil)
    }

    @Test func removedPhotoDoesNotComeBack() async {
        let draft = RecordDraft()
        let data = jpeg(.red)
        let task = draft.loadPhoto { try? await Task.sleep(for: .milliseconds(50)); return data }
        draft.removePhoto()
        await task.value
        #expect(draft.photo == nil)
        #expect(!draft.isLoadingPhoto)
    }

    @Test func lateOldPhotoDoesNotReplaceTheNewOne() async {
        let draft = RecordDraft()
        let old = jpeg(.red), new = jpeg(.blue)
        let slow = draft.loadPhoto { try? await Task.sleep(for: .milliseconds(300)); return old }
        let fast = draft.loadPhoto { new }
        await fast.value
        let kept = draft.photo
        await slow.value
        #expect(kept != nil && draft.photo == kept)
    }

    @Test func brokenPhotoIsReported() async {
        let draft = RecordDraft()
        await draft.loadPhoto { Data() }.value
        #expect(draft.photoFailed && draft.photo == nil && !draft.isLoadingPhoto)
    }

    @Test func onlyRealChangesAskBeforeClosing() {
        let new = RecordDraft(isWish: true)
        #expect(!new.hasChanges)
        new.binding(\.name, .name).wrappedValue = "내가 적은 술"
        #expect(new.hasChanges)

        let drink = Drink()
        drink.name = "바롤로"
        drink.price = 89000
        let edit = RecordDraft(drink)
        #expect(!edit.hasChanges)
        edit.price = 90000
        #expect(edit.hasChanges)
        edit.price = 89000
        #expect(!edit.hasChanges)
    }

    @Test func nameIsRequired() {
        let draft = RecordDraft()
        draft.name = "  "
        #expect(!draft.canSave)
    }
}

@MainActor
struct SipTests {
    private func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: 800_000_000 + n * 86400) }

    @Test func newestSipIsOnTheCard() {
        let drink = Drink()
        (drink.drankAt, drink.rating, drink.price) = (day(0), 3, 50000)
        #expect(drink.sips.count == 1)
        drink.sips.insert(Sip(date: day(10), rating: 4.5, price: 48000), at: 0)
        drink.sips.insert(Sip(date: day(5), rating: 2, price: 9000, unit: .glass), at: 0)
        #expect(drink.sips.map(\.rating) == [4.5, 2, 3])
        #expect(drink.rating == 4.5 && drink.price == 48000 && drink.drankAt == day(10))
        #expect(drink.sips[1].unit == .glass)

        drink.sips.remove(at: 0)
        #expect(drink.rating == 2 && drink.priceUnit == .glass)
        drink.sips.remove(at: 0)
        #expect(drink.sips == [Sip(date: day(0), rating: 3, price: 50000)] && drink.pastData == nil)
        drink.sips.remove(at: 0)
        #expect(drink.sips.count == 1)
    }

    @Test func wishBecomesADrinkWithTheFirstSip() {
        let drink = Drink()
        drink.isWish = true
        #expect(drink.sips.isEmpty)
        drink.sips.insert(Sip(date: day(1), rating: 4), at: 0)
        #expect(!drink.isWish && drink.sips.count == 1 && drink.rating == 4)
    }

    @Test func wishKeepsNoRatingOrTaste() {
        let draft = RecordDraft(isWish: true)
        draft.name = "바롤로"
        draft.rating = 4
        draft.price = 89000
        draft.tastes = [.body: 3]
        draft.aromas = ["체리"]
        let drink = Drink()
        draft.write(to: drink)
        #expect(drink.isWish && drink.rating == 0 && drink.tastes.isEmpty && drink.aromas.isEmpty)
        #expect(drink.price == 89000)
    }

    @Test func editingKeepsPastSipsAndTheirOrder() {
        let drink = Drink()
        drink.name = "바롤로"
        drink.sips = [Sip(date: day(10), rating: 4), Sip(date: day(5), rating: 3)]
        let draft = RecordDraft(drink)
        #expect(draft.sipCount == 2)
        draft.drankAt = day(1)
        draft.write(to: drink)
        #expect(drink.sips.map(\.rating) == [3, 4])
    }

    @Test func editingANoteLeavesPastSipsUntouched() {
        let drink = Drink()
        drink.name = "바롤로"
        drink.pastData = Data("읽을 수 없는 값".utf8)
        let draft = RecordDraft(drink)
        draft.note = "메모"
        draft.write(to: drink)
        #expect(drink.note == "메모" && drink.pastData == Data("읽을 수 없는 값".utf8))
    }

    @Test func survivesSaving() throws {
        let container = try ModelContainer(for: Drink.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let drink = Drink()
        drink.sips = [Sip(date: day(10), rating: 4), Sip(date: day(5), rating: 3, price: 100)]
        container.mainContext.insert(drink)
        try container.mainContext.save()
        let saved = try #require(try ModelContext(container).fetch(FetchDescriptor<Drink>()).first)
        #expect(saved.sips == drink.sips)
    }
}

@MainActor
struct DrinkQueryTests {
    private func drink(_ name: String, _ style: DrinkStyle, rating: Double, price: Int?, daysAgo: Double, region: String = "") -> Drink {
        let d = Drink()
        d.name = name; d.style = style; d.rating = rating; d.price = price; d.region = region
        d.drankAt = Date(timeIntervalSinceReferenceDate: 800_000_000 - daysAgo * 86400)
        return d
    }

    private var all: [Drink] {
        [drink("바롤로", .red, rating: 4.5, price: 89000, daysAgo: 3, region: "피에몬테"),
         drink("Château X", .white, rating: 3, price: nil, daysAgo: 1),
         drink("라가불린", .singleMalt, rating: 5, price: 20000, daysAgo: 2, region: "아일라")]
    }

    @Test func sorting() {
        #expect(DrinkQuery().apply(to: all).map(\.name) == ["Château X", "라가불린", "바롤로"])
        #expect(DrinkQuery(sort: .rating).apply(to: all).map(\.name) == ["라가불린", "바롤로", "Château X"])
        #expect(DrinkQuery(sort: .price).apply(to: all).map(\.name) == ["바롤로", "라가불린", "Château X"])
    }

    @Test func filterAndSearch() {
        #expect(DrinkQuery(filter: .whisky).apply(to: all).map(\.name) == ["라가불린"])
        #expect(DrinkQuery(search: "chateau").apply(to: all).map(\.name) == ["Château X"])
        #expect(DrinkQuery(search: "레드 피에몬테").apply(to: all).map(\.name) == ["바롤로"])
        #expect(DrinkQuery(filter: .wine, search: "아일라").apply(to: all).isEmpty)
    }

    @Test func wishes() {
        let drinks = all
        drinks[1].isWish = true
        #expect(DrinkQuery(filter: .wish).apply(to: drinks).map(\.name) == ["Château X"])
        #expect(DrinkQuery(filter: .wine).apply(to: drinks).count == 2)
        // 꺼내 놓은 술은 조건에서 벗어나도 남는다.
        #expect(DrinkQuery(filter: .wish).apply(to: drinks, keeping: drinks[0].id).count == 2)
    }
}

struct CatalogTests {
    private func names(_ query: String) -> [String] { DrinkCatalog.search(query).map(\.name) }

    @Test func everyLineIsReadable() {
        #expect(DrinkCatalog.all.count > 250)
        #expect(Set(DrinkCatalog.all.map(\.name)).count == DrinkCatalog.all.count)
        #expect(Set(DrinkCatalog.all.map(\.style)) == Set(DrinkStyle.allCases))
        for drink in DrinkCatalog.all {
            #expect(!drink.name.isEmpty && !drink.english.isEmpty)
            // 이름에 적힌 숙성 연수와 따로 적은 값이 같아야 한다.
            if drink.style.kind == .whisky, let printed = drink.name.firstMatch(of: /(\d+)년/) { #expect(drink.age == Int(printed.1), "\(drink.name)") }
        }
    }

    @Test func findsHoweverItIsTyped() {
        #expect(names("탈리스커10").first == "탈리스커 10년")
        #expect(names("talisker 10") == ["탈리스커 10년"])
        #expect(names("chateau margaux") == ["샤토 마고"])
        #expect(names("맥켈란 18") == ["맥캘란 18년 셰리 오크"])
        #expect(names("아일라 16") == ["라가불린 16년"])
        #expect(names("싱글몰트 라가불린").count == 2)
        #expect(names("쉐리 맥켈란").count == 2)
        #expect(names("세상에 없는 술").isEmpty)
        #expect(names("  ").count == DrinkCatalog.all.count)
    }
}

@MainActor
struct CatalogDraftTests {
    @Test func pickedDrinkFillsTheFormAndSurvivesTheLabel() throws {
        let picked = try #require(DrinkCatalog.search("라가불린 16").first)
        let draft = RecordDraft(picked, isWish: true)
        #expect(draft.canSave && draft.isWish && draft.style == .peated && draft.age == 16 && draft.region == "아일라")
        draft.apply(LabelReading(name: "Lagavulin", abv: 43))
        #expect(draft.name == "라가불린 16년" && draft.abv == 43)
    }
}

struct FormatAndMathTests {
    @Test(arguments: [("43", "43"), ("43..", "43."), ("43%", "43"), ("-5", "5"), ("43,5", "43.5"), ("4.3.2", "4.32"), ("", "")])
    func decimals(typed: String, kept: String) {
        #expect(Format.decimal(typed) == kept)
    }

    @Test func prices() {
        #expect(Format.price(89000, unit: .bottle) == "89,000원")
        #expect(Format.price(18000, unit: .glass) == "한 잔 18,000원")
        #expect(Format.digits("1,234원", max: 9) == 1234)
        #expect(Format.digits("", max: 9) == nil)
    }

    @Test func stars() {
        #expect(StarMath.rating(at: 2, size: 40, spacing: 10) == 0)
        #expect(StarMath.rating(at: 15, size: 40, spacing: 10) == 0.5)
        #expect(StarMath.rating(at: 35, size: 40, spacing: 10) == 1)
        #expect(StarMath.rating(at: 500, size: 40, spacing: 10) == 5)
        #expect(StarMath.fillWidth(rating: 2.5, size: 40, spacing: 10) == 120)
        #expect(StarMath.fillWidth(rating: 5, size: 40, spacing: 10) == 250)
    }

    @Test func shelfRowsFillTheScreen() {
        #expect(Shelves.rows(count: 4, columns: 3, atLeast: 1) == [[0, 1, 2], [3, 4, 5]])
        #expect(Shelves.rows(count: 0, columns: 3, atLeast: 2).count == 2)
        #expect(Shelves.rows(count: 3, columns: 3, atLeast: 1).count == 1)
    }
}

struct PixelTests {
    @Test func everyStyleHasABottleWithALabel() {
        for style in DrinkStyle.allCases {
            let area = PixelBottle.labelArea(style)
            #expect(area.width >= 14 && area.height >= 14, "\(style)")
            let bottle = PixelBottle.canvas(style: style, name: "바롤로")
            #expect(bottle[PixelBottle.width / 2, PixelBottle.height - 3] != nil, "\(style)")
        }
    }

    @Test func everyStyleHasItsOwnSymbol() {
        let symbols = DrinkStyle.allCases.map { PixelCanvas(PixelArt.symbol($0), width: 24, height: 24).cells }
        #expect(symbols.allSatisfy { $0.contains { $0 != nil } })
        #expect(Set(symbols).count == DrinkStyle.allCases.count)
    }

    @Test func sameNameAlwaysGetsTheSameLabel() {
        let a = PixelBottle.canvas(style: .red, name: "바롤로"), b = PixelBottle.canvas(style: .red, name: "바롤로")
        #expect(a.cells == b.cells)
        let others = ["샤블리", "라가불린", "토카이", "카바"].map { PixelBottle.canvas(style: .red, name: $0).cells }
        #expect(others.contains { $0 != a.cells })
    }

    @Test func photoColorsReachTheLabel() throws {
        let size = CGSize(width: 300, height: 400)
        let blue = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 1) { UIColor.blue.setFill(); $0.fill(CGRect(origin: .zero, size: size)) }
        let label = try #require(PixelBottle.label(from: blue, style: .red))
        let area = PixelBottle.labelArea(.red)
        #expect(label.count == area.width * area.height)
        #expect(label.allSatisfy { $0.b > $0.r && $0.b > $0.g })
        #expect(PixelBottle.label(from: Data(), style: .red) == nil)
    }

    @Test func fiveStarsGetTheGoldFrame() {
        func edge(_ rating: Double) -> RGB? { PixelCard.canvas(style: .red, name: "a", label: nil, mark: CardMark(rating: rating))[2, 60] }
        #expect(edge(5) != edge(4.5))
        #expect(edge(4.5) == edge(0))
    }

    @Test(arguments: [(1, CardPolish.plain), (2, .copper), (4, .copper), (5, .silver), (9, .silver), (10, .prism), (120, .prism)])
    func cardsGetFancier(count: Int, polish: CardPolish) {
        #expect(CardMark(count: count).polish == polish)
    }

    @Test func everyPolishLooksDifferent() {
        let borders = [1, 2, 5, 10].map { PixelCard.border(CardMark(rating: 4, count: $0)) }
        #expect(Set(borders.map { $0[3, 108] }).count == 4)
        // 모서리에서 먼 테두리는 무지개만 바꾼다.
        #expect(borders[0][2, 60] == borders[2][2, 60] && borders[0][2, 60] != borders[3][2, 60])
    }

    @Test func longestTagStaysInsideTheCard() {
        let border = PixelCard.border(CardMark(rating: 4.5, count: 999)), plain = PixelCard.border(CardMark())
        #expect((5..<17).allSatisfy { border[PixelCard.width - 2, $0] != nil })
        #expect(plain[40, 60] == nil && border[40, 60] == nil)
    }

    @Test func rackFitsEveryPhone() {
        for size in [CGSize(width: 375, height: 560), CGSize(width: 390, height: 640), CGSize(width: 440, height: 760)] {
            let layout = RackLayout(size: size)
            #expect((layout.dot * 3).rounded() == layout.dot * 3)
            #expect(layout.cardWidth < size.width)
            #expect(layout.cardTop + layout.cardHeight <= layout.rackTop + layout.sunk + 0.5)
        }
    }
}

struct BottleCutoutTests {
    /// 목 너비 60, 몸통 너비 200, 높이 700짜리 병.
    private func bottle(neck: Double = 60, turned degrees: Double = 0, hand: Bool = false, top: Double = 100) -> [CGPoint] {
        var points: [CGPoint] = []
        for y in stride(from: 0.0, to: 700, by: 4) {
            let half = y < 220 ? neck / 2 : 100
            for x in stride(from: -half, to: hand && (400..<520).contains(y) ? 260 : half, by: 4) { points.append(CGPoint(x: x, y: y)) }
        }
        let place = CGAffineTransform(rotationAngle: degrees * .pi / 180).concatenating(CGAffineTransform(translationX: 500, y: top))
        return points.map { $0.applying(place) }
    }
    private let size = CGSize(width: 1000, height: 1000)

    @Test func uprightBottle() throws {
        let found = try #require(BottleOutline(points: bottle(), in: size))
        #expect(abs(found.angle) < 0.02)
        #expect(abs(found.box.width - 200) < 14)
        #expect(abs(found.box.height - 700) < 12)
    }

    @Test func tiltedBottleInAHandIsStraightened() throws {
        let found = try #require(BottleOutline(points: bottle(turned: 18, hand: true), in: size))
        #expect(abs(found.angle + 18 * .pi / 180) < 0.03)
        #expect(abs(found.box.width - 200) < 20)
    }

    @Test(arguments: [-38.0, -30, 27, 35]) func steepTiltsAreStraightened(degrees: Double) throws {
        let found = try #require(BottleOutline(points: bottle(neck: 40, turned: degrees, top: 200), in: size))
        #expect(abs(found.angle + degrees * .pi / 180) < 0.03)
        #expect(abs(found.box.height - 700) < 20)
    }

    @Test func boxesAndCutOffBottlesAreLeftOut() {
        #expect(BottleOutline(points: bottle(neck: 200), in: size) == nil)
        #expect(BottleOutline(points: bottle(top: 0), in: size) == nil)
        #expect(BottleOutline(points: [], in: size) == nil)
    }

    @Test func newPhotoMakesANewCutout() {
        let drink = Drink()
        drink.thumbnail = Data([1])
        drink.cutout = Data([2])
        let same = RecordDraft(drink)
        same.write(to: drink)
        #expect(drink.cutout == Data([2]))
        let changed = RecordDraft(drink)
        changed.removePhoto()
        changed.write(to: drink)
        #expect(drink.cutout == nil)
    }

    @Test func dailyshotSearchKeepsTheWholeName() {
        #expect(DailyshotButton.search(" 탈리스커 10년 ").absoluteString.removingPercentEncoding == "https://dailyshot.co/m/search/result?q=탈리스커 10년")
        #expect(DailyshotButton.search("A&B").absoluteString.hasSuffix("q=A%26B"))
    }
}
