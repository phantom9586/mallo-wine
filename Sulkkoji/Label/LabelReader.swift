import CoreGraphics
import FoundationModels
import UIKit
import Vision

/// 사진에서 라벨을 읽는다. 전부 폰 안에서 처리한다.
nonisolated enum LabelReader {
    struct FirstPass: Sendable {
        let lines: [LabelLine]
        let reading: LabelReading
    }

    /// 글자만 읽어 규칙으로 해석한다. 금방 끝난다.
    @concurrent static func firstPass(_ image: CGImage) async -> FirstPass {
        let lines = await recognizeText(in: image)
        return FirstPass(lines: lines, reading: LabelTextParser.parse(lines))
    }

    /// 온디바이스 AI로 다듬는다. 쓸 수 없으면 nil.
    @concurrent static func refine(_ first: FirstPass, image: CGImage) async -> LabelReading? {
        guard !first.lines.isEmpty, case .available = SystemLanguageModel.default.availability,
              let guess = try? await ask(image, lines: first.lines)
        else { return nil }
        return LabelTextParser.merge(ai: guess.reading, parsed: first.reading, lines: first.lines)
    }

    /// 글자 인식 모델은 앱을 켜고 처음 쓸 때 불러오는 데 오래 걸린다. 카메라가 열려 있는 동안 미리 불러 둔다.
    @concurrent static func warmUp() async {
        let size = CGSize(width: 400, height: 120)
        let sample = UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            ("Barolo 2019" as NSString).draw(at: CGPoint(x: 20, y: 30), withAttributes: [.font: UIFont.systemFont(ofSize: 48)])
        }
        if case .available = SystemLanguageModel.default.availability { LanguageModelSession().prewarm() }
        if let image = sample.cgImage { _ = await recognizeText(in: image) }
    }

    static func recognizeText(in image: CGImage) async -> [LabelLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-US", "fr-FR", "it-IT", "es-ES", "de-DE", "ko-KR"].map(Locale.Language.init(identifier:))
        let observations = (try? await request.perform(on: image)) ?? []
        return observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first, text.confidence > 0.3 else { return nil }
            return LabelLine(text: text.string, height: observation.boundingBox.height)
        }
    }

    private static func ask(_ image: CGImage, lines: [LabelLine]) async throws -> LabelGuess {
        let session = LanguageModelSession(instructions: """
            You read wine and whisky bottle labels for a tasting journal. \
            Use only what is printed on the label. Leave a field empty when the label does not say it. Never guess.
            """)
        let text = lines.map(\.text).joined(separator: "\n")
        return try await session.respond(generating: LabelGuess.self, options: GenerationOptions(temperature: 0)) {
            "Text recognized on the label:\n\(text)"
            Attachment(image)
        }.content
    }
}

@Generable
nonisolated struct LabelGuess {
    @Guide(description: "Producer and product name as printed, in normal capitalization. No vintage year, volume or alcohol. Example: Lagavulin 16, Vietti Barolo Castiglione")
    var name: String
    @Guide(description: "What is in the bottle")
    var style: LabelStyle
    @Guide(description: "Harvest year of a wine. Never the founding year of the producer")
    var vintage: Int?
    @Guide(description: "Grape variety printed on the label, written in Korean")
    var grape: String?
    @Guide(description: "Region or appellation printed on the label, written in Korean")
    var region: String?
    @Guide(description: "Age statement of a whisky in years")
    var age: Int?
    @Guide(description: "Alcohol by volume in percent")
    var abv: Double?

    var reading: LabelReading {
        func text(_ value: String?) -> String? {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        return LabelReading(
            name: text(name).map(LabelTextParser.tidy), style: style.drinkStyle, vintage: vintage,
            grape: text(grape), region: text(region), age: age, abv: abv
        )
    }
}

@Generable
nonisolated enum LabelStyle {
    case redWine, whiteWine, roseWine, sparklingWine, orangeWine, dessertWine, portWine, sherryWine
    case singleMaltWhisky, blendedWhisky, sherryCaskWhisky, peatedWhisky, bourbon, ryeWhiskey, japaneseWhisky, otherWhisky
    case unclear

    var drinkStyle: DrinkStyle? {
        switch self {
        case .redWine: .red
        case .whiteWine: .white
        case .roseWine: .rose
        case .sparklingWine: .sparkling
        case .orangeWine: .orange
        case .dessertWine: .dessert
        case .portWine: .port
        case .sherryWine: .sherry
        case .singleMaltWhisky: .singleMalt
        case .blendedWhisky: .blended
        case .sherryCaskWhisky: .sherryCask
        case .peatedWhisky: .peated
        case .bourbon: .bourbon
        case .ryeWhiskey: .rye
        case .japaneseWhisky: .japanese
        case .otherWhisky: .otherWhisky
        case .unclear: nil
        }
    }
}
