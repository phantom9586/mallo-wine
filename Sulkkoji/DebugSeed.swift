#if DEBUG
import SwiftData
import UIKit

/// 시뮬레이터 확인용 데이터. SEED_COUNT가 있을 때만 메모리에 만들고 저장소는 건드리지 않는다.
/// SEED_PHOTOS는 0.jpg, 1.jpg … 가 든 폴더.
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
            container.mainContext.insert(drink)
        }
        return container
    }

    private struct Sample {
        var name: String, style: DrinkStyle, rating: Double, price: Int?, unit = PriceUnit.bottle, note = ""
        var vintage: Int?, age: Int?, abv: Double?, region = "", grape = "", hasPhoto = true, repeats = 0, isWish = false
    }

    private static let samples = [
        Sample(name: "Cascina Olmo Barolo", style: .red, rating: 4.5, price: 89000, note: "말린 장미랑 체리. 한 시간 지나니까 훨씬 부드러워졌다. 다음엔 미리 열어둘 것.", vintage: 2019, region: "피에몬테", grape: "네비올로"),
        Sample(name: "Kilmorach 16", style: .singleMalt, rating: 5, price: 24000, unit: .glass, note: "모닥불 연기 뒤로 꿀이 온다.", age: 16, abv: 43, region: "아일라", repeats: 2),
        Sample(name: "샤블리 레 클로", style: .white, rating: 4, price: 52000, note: "굴이랑 완벽했음", vintage: 2022, region: "부르고뉴", grape: "샤르도네", hasPhoto: false, repeats: 11),
        Sample(name: "Mas Sorel Rosé", style: .rose, rating: 0, price: 34000, vintage: 2023, region: "방돌", isWish: true),
        Sample(name: "Old Hollow Bourbon", style: .bourbon, rating: 3, price: 68000, abv: 45, region: "켄터키"),
        Sample(name: "Maison Verrine Brut", style: .sparkling, rating: 4.5, price: 79000, region: "샹파뉴", hasPhoto: false, repeats: 5),
        Sample(name: "고요 싱글몰트 12년", style: .singleMalt, rating: 4, price: 16000, unit: .glass, age: 12, abv: 46, hasPhoto: false),
        Sample(name: "Château Belair-Monfort Saint-Émilion Grand Cru Classé Réserve de la Famille", style: .red, rating: 2.5, price: 145000, vintage: 2015, region: "생테밀리옹"),
        Sample(name: "토카이 아쑤 5 푸토뇨시", style: .dessert, rating: 0, price: nil, vintage: 2017, hasPhoto: false, isWish: true),
    ]
}
#endif
