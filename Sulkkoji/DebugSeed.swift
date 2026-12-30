#if DEBUG
import SwiftData
import UIKit

/// 시뮬레이터 확인용 데이터. SEED_COUNT가 있을 때만 메모리에 만들고 저장소는 건드리지 않는다.
/// SEED_PHOTOS는 0.jpg, 1.jpg … 와 오려 둔 0.heic … 가 든 폴더.
enum DebugSeed {
    static func container() -> ModelContainer? {
        let env = ProcessInfo.processInfo.environment
        guard let count = env["SEED_COUNT"].flatMap(Int.init),
              let container = try? ModelContainer(for: Drink.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        else { return nil }

        for i in 0..<count {
            let sample = samples[i % samples.count]
            let drink = Drink()
            drink.name = sample.name
            drink.style = sample.style
            drink.rating = sample.rating
            drink.price = sample.price
            drink.priceUnit = sample.unit
            drink.note = sample.note
            drink.vintage = sample.vintage
            drink.age = sample.age
            drink.abv = sample.abv
            drink.region = sample.region
            drink.grape = sample.grape
            drink.drankAt = Calendar.current.date(byAdding: .day, value: -i * 4, to: .now)!
            drink.isWish = sample.isWish
            if sample.repeats > 0 {
                drink.sips += (1...sample.repeats).map { n in
                    Sip(date: drink.drankAt.addingTimeInterval(-86400 * 40 * Double(n)), rating: max(sample.rating - Double(n) * 0.5, 0.5), price: sample.price.map { $0 - n * 2000 }, unit: sample.unit)
                }
            }
            if !sample.isWish {
                for (n, axis) in sample.style.tasteAxes.enumerated() { drink.tastes[axis.rawValue] = [2, 4, 3, 5, 4][n] }
                drink.aromas = sample.style.aromaGroups.compactMap(\.aromas.first)
            }
            if let folder = env["SEED_PHOTOS"], sample.hasPhoto,
               let data = FileManager.default.contents(atPath: "\(folder)/\(i % samples.count).jpg"), let image = UIImage(data: data) {
                drink.photo = data
                drink.photoAspect = image.size.width / image.size.height
                let size = CGSize(width: 520, height: 520 / drink.photoAspect)
                drink.thumbnail = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }())
                    .jpegData(withCompressionQuality: 0.8) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            }
            // 시뮬레이터는 배경을 못 지워서 미리 오려 둔 그림을 쓴다.
            if let folder = env["SEED_PHOTOS"] { drink.cutout = FileManager.default.contents(atPath: "\(folder)/\(i % samples.count).heic") }
            container.mainContext.insert(drink)
        }
        return container
    }

    private struct Sample {
        var name: String, style: DrinkStyle, rating: Double, price: Int?, unit = PriceUnit.bottle, note = ""
        var vintage: Int?, age: Int?, abv: Double?, region = "", grape = "", hasPhoto = true, repeats = 0, isWish = false
    }

    private static let samples = [
        Sample(name: "야마자키 12년", style: .singleMalt, rating: 4.5, price: 32000, unit: .glass, note: "복숭아랑 꿀. 끝에 향나무 향이 살짝 남는다.", age: 12, abv: 43, region: "일본"),
        Sample(name: "샤블리 레 클로", style: .white, rating: 4, price: 52000, note: "굴이랑 완벽했음", vintage: 2022, region: "부르고뉴", grape: "샤르도네", hasPhoto: false, repeats: 11),
        Sample(name: "뵈브 클리코 옐로 라벨", style: .sparkling, rating: 4.5, price: 79000, region: "샹파뉴", repeats: 5),
        Sample(name: "야마자키 18년", style: .singleMalt, rating: 0, price: 1290000, age: 18, region: "일본", isWish: true),
        Sample(name: "버팔로 트레이스", style: .bourbon, rating: 3.5, price: 58000, abv: 45, region: "켄터키"),
        Sample(name: "탈리스커 10년", style: .singleMalt, rating: 5, price: 69000, note: "바닷바람에 후추. 비 오는 날에 또 생각난다.", age: 10, abv: 45.8, region: "스카이섬", repeats: 2),
        Sample(name: "바롤로 카스틸리오네", style: .red, rating: 4, price: 89000, note: "말린 장미랑 체리. 한 시간 지나니까 훨씬 부드러워졌다.", vintage: 2019, region: "피에몬테", grape: "네비올로", hasPhoto: false),
        Sample(name: "모엣 샹동 그랑 빈티지 로제", style: .sparkling, rating: 0, price: 135000, vintage: 2002, region: "샹파뉴", isWish: true),
        Sample(name: "Château Belair-Monfort Saint-Émilion Grand Cru Classé Réserve de la Famille", style: .red, rating: 2.5, price: 145000, vintage: 2015, region: "생테밀리옹", hasPhoto: false),
    ]
}
#endif
