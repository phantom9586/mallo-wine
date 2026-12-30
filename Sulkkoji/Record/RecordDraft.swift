import SwiftUI

/// 기록 화면에서 편집 중인 값. 저장을 눌러야 Drink로 옮겨진다.
@Observable
final class RecordDraft {
    enum Field: Hashable { case name, style, vintage, grape, region, age, abv }

    var name = ""
    var style = DrinkStyle.red
    var rating = 0.0
    var price: Int?
    var priceUnit = PriceUnit.bottle
    var note = ""
    var drankAt = Date.now
    var isWish = false
    /// 고치는 술을 지금까지 마신 횟수.
    let sipCount: Int
    var vintage: Int?
    var grape = ""
    var region = ""
    var age: Int?
    var abv: Double?
    var tastes: [TasteAxis: Int] = [:]
    var aromas: Set<String> = []

    private(set) var photo: Data?
    private(set) var thumbnail: Data?
    private(set) var photoAspect = 0.75

    /// 고른 사진을 불러와 줄이는 중. 이때 저장하면 사진이 빠진다.
    private(set) var isLoadingPhoto = false
    private(set) var photoFailed = false
    private var photoTask: Task<Void, Never>?

    private(set) var isReadingLabel = false
    /// 라벨 읽기가 끝났는데 채울 게 없었을 때.
    private(set) var labelWasUnreadable = false
    /// 라벨에서 온 뒤 아직 사람이 고치지 않은 칸.
    private(set) var fromLabel: Set<Field> = []
    /// 사람이 직접 쓴 칸. 라벨 값이 덮어쓰지 않는다.
    private var edited: Set<Field> = []

    private var readingCount = 0

    /// 저장하지 않고 닫을 때 견줄 처음 값.
    private var original = Content()

    init(isWish: Bool = false) {
        self.isWish = isWish
        sipCount = 1
        original = content
    }

    /// 목록에서 고른 술. 나중에 라벨을 찍어도 고른 값이 남는다.
    init(_ drink: CatalogDrink, isWish: Bool) {
        self.isWish = isWish
        sipCount = 1
        (name, style, region, grape, age) = (drink.name, drink.style, drink.region, drink.grape, drink.age)
        markFilledFields()
        original = content
    }

    init(_ drink: Drink) {
        sipCount = max(drink.sips.count, 1)
        isWish = drink.isWish
        name = drink.name
        style = drink.style
        rating = drink.rating
        price = drink.price
        priceUnit = drink.priceUnit
        note = drink.note
        drankAt = drink.drankAt
        vintage = drink.vintage
        grape = drink.grape
        region = drink.region
        age = drink.age
        abv = drink.abv
        tastes = Dictionary(uniqueKeysWithValues: drink.tastes.compactMap { key, value in TasteAxis(rawValue: key).map { ($0, value) } })
        aromas = Set(drink.aromas)
        photo = drink.photo
        thumbnail = drink.thumbnail
        photoAspect = drink.photoAspect
        markFilledFields()
        original = content
    }

    /// 채워져 있는 칸은 사람이 쓴 것으로 본다.
    private func markFilledFields() {
        if !name.isEmpty { edited.insert(.name) }
        edited.insert(.style)
        if vintage != nil { edited.insert(.vintage) }
        if !grape.isEmpty { edited.insert(.grape) }
        if !region.isEmpty { edited.insert(.region) }
        if age != nil { edited.insert(.age) }
        if abv != nil { edited.insert(.abv) }
    }

    /// 사람이 고칠 수 있는 값 전부.
    private struct Content: Equatable {
        var name = "", style = DrinkStyle.red, rating = 0.0, price: Int?, priceUnit = PriceUnit.bottle, note = "", drankAt = Date.distantPast, isWish = false
        var vintage: Int?, grape = "", region = "", age: Int?, abv: Double?, tastes: [TasteAxis: Int] = [:], aromas: Set<String> = [], thumbnail: Data?
    }

    private var content: Content {
        Content(name: name, style: style, rating: rating, price: price, priceUnit: priceUnit, note: note, drankAt: drankAt, isWish: isWish,
                vintage: vintage, grape: grape, region: region, age: age, abv: abv, tastes: tastes, aromas: aromas, thumbnail: thumbnail)
    }

    /// 저장하지 않고 닫으면 잃는 것이 있는지.
    var hasChanges: Bool { isLoadingPhoto || content != original }

    var canSave: Bool { !isLoadingPhoto && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// 사람이 고친 것으로 기록하는 바인딩.
    func binding<Value>(_ keyPath: ReferenceWritableKeyPath<RecordDraft, Value>, _ field: Field) -> Binding<Value> {
        Binding {
            self[keyPath: keyPath]
        } set: { value in
            self[keyPath: keyPath] = value
            self.edited.insert(field)
            self.fromLabel.remove(field)
        }
    }

    /// 사진을 불러와 넣고 라벨을 읽는다. 새로 부르면 앞서 하던 것은 버린다.
    @discardableResult
    func loadPhoto(_ load: @escaping () async -> Data?) -> Task<Void, Never> {
        cancelPhotoWork()
        isLoadingPhoto = true
        let task = Task {
            var processed: ProcessedPhoto?
            if let data = await load() { processed = await ProcessedPhoto.make(from: data) }
            guard !Task.isCancelled else { return }
            isLoadingPhoto = false
            guard let processed else { photoFailed = true; return }
            setPhoto(processed)
            await readLabel(processed.image)
        }
        photoTask = task
        return task
    }

    func cancelPhotoWork() {
        photoTask?.cancel()
        readingCount += 1
        isLoadingPhoto = false
        isReadingLabel = false
        photoFailed = false
        labelWasUnreadable = false
    }

    private func setPhoto(_ processed: ProcessedPhoto) {
        photo = processed.full
        thumbnail = processed.thumbnail
        photoAspect = processed.aspect
    }

    func removePhoto() {
        cancelPhotoWork()
        photo = nil
        thumbnail = nil
        photoAspect = 0.75
    }

    private func readLabel(_ image: CGImage) async {
        readingCount += 1
        let current = readingCount
        isReadingLabel = true
        labelWasUnreadable = false
        let first = await LabelReader.firstPass(image)
        // 읽는 사이 사진을 바꿨으면 옛 결과는 버린다.
        guard current == readingCount else { return }
        withAnimation(.smooth(duration: 0.45)) { apply(first.reading) }
        let refined = await LabelReader.refine(first, image: image)
        guard current == readingCount else { return }
        withAnimation(.smooth(duration: 0.45)) {
            if let refined { apply(refined) }
            isReadingLabel = false
            labelWasUnreadable = fromLabel.isEmpty
        }
    }

    func apply(_ reading: LabelReading) {
        func fill<Value>(_ field: Field, _ keyPath: ReferenceWritableKeyPath<RecordDraft, Value>, _ value: Value?) {
            guard let value, !edited.contains(field) else { return }
            self[keyPath: keyPath] = value
            fromLabel.insert(field)
        }
        fill(.name, \.name, reading.name)
        fill(.style, \.style, reading.style)
        fill(.region, \.region, reading.region)
        if style.kind == .wine {
            fill(.vintage, \.vintage, reading.vintage.map(Optional.some))
            fill(.grape, \.grape, reading.grape)
        } else {
            fill(.age, \.age, reading.age.map(Optional.some))
            fill(.abv, \.abv, reading.abv.map(Optional.some))
        }
    }

    func write(to drink: Drink) {
        let isWine = style.kind == .wine
        let axes = Set(style.tasteAxes)
        let known = Set(style.aromaGroups.flatMap(\.aromas))
        drink.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        drink.style = style
        let isMoved = drink.drankAt != drankAt
        drink.isWish = isWish
        drink.rating = isWish ? 0 : rating
        drink.price = price
        drink.priceUnit = priceUnit
        drink.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        drink.drankAt = drankAt
        drink.region = region.trimmingCharacters(in: .whitespacesAndNewlines)
        // 종류를 바꾸기 전에 적은, 지금 화면에 안 보이는 값은 남기지 않는다.
        drink.vintage = isWine ? vintage : nil
        drink.grape = isWine ? grape.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        drink.age = isWine ? nil : age
        drink.abv = isWine ? nil : abv
        drink.tastes = Dictionary(uniqueKeysWithValues: tastes.filter { !isWish && axes.contains($0.key) && $0.value > 0 }.map { ($0.key.rawValue, $0.value) })
        drink.aromas = style.aromaGroups.flatMap(\.aromas).filter { !isWish && aromas.contains($0) && known.contains($0) }
        // 사진이 바뀌면 병도 새로 오린다.
        if drink.thumbnail != thumbnail { drink.cutout = nil }
        drink.photo = photo
        drink.thumbnail = thumbnail
        drink.photoAspect = photoAspect
        // 날짜를 지난 기록보다 앞으로 고쳤으면 순서를 다시 잡는다.
        if !isWish, isMoved { drink.sips = drink.sips }
    }
}
