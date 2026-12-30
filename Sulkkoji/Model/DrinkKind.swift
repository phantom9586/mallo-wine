import SwiftUI

nonisolated enum DrinkKind: String, CaseIterable, Identifiable, Sendable {
    case wine, whisky

    var id: Self { self }
    var title: String { self == .wine ? "와인" : "위스키" }
    var styles: [DrinkStyle] { DrinkStyle.allCases.filter { $0.kind == self } }
}

nonisolated enum DrinkStyle: String, CaseIterable, Identifiable, Sendable {
    case red, white, rose, sparkling, orange, dessert, port, sherry
    case singleMalt, blended, sherryCask, peated, bourbon, rye, japanese, otherWhisky

    var id: Self { self }

    var kind: DrinkKind {
        switch self {
        case .red, .white, .rose, .sparkling, .orange, .dessert, .port, .sherry: .wine
        case .singleMalt, .blended, .sherryCask, .peated, .bourbon, .rye, .japanese, .otherWhisky: .whisky
        }
    }

    var title: String {
        switch self {
        case .red: "레드"
        case .white: "화이트"
        case .rose: "로제"
        case .sparkling: "스파클링"
        case .orange: "오렌지"
        case .dessert: "디저트"
        case .port: "포트"
        case .sherry: "셰리"
        case .singleMalt: "싱글몰트"
        case .blended: "블렌디드"
        case .sherryCask: "셰리 캐스크"
        case .peated: "피트"
        case .bourbon: "버번"
        case .rye: "라이"
        case .japanese: "재패니즈"
        case .otherWhisky: "기타"
        }
    }

    /// 목록 밖에서 단독으로 쓰는 이름.
    var fullTitle: String {
        switch self {
        case .red, .white, .rose, .sparkling, .orange, .dessert, .port, .sherry: "\(title) 와인"
        case .singleMalt, .blended, .sherryCask, .peated, .rye, .japanese: "\(title) 위스키"
        case .bourbon: "버번"
        case .otherWhisky: "위스키"
        }
    }

    /// 앱에 나오는 색은 전부 여기서 온다. 배경 위에서 3:1 이상을 지킨다.
    var hex: UInt32 {
        switch self {
        case .red: 0xD4485C
        case .white: 0xE3C766
        case .rose: 0xF0948A
        case .sparkling: 0xEBDCA0
        case .orange: 0xE8904A
        case .dessert: 0xD99A3D
        case .port: 0xC2475E
        case .sherry: 0xD08A4A
        case .singleMalt: 0xD98A3A
        case .blended: 0xE2A552
        case .sherryCask: 0xC4593F
        case .peated: 0xE07A3E
        case .bourbon: 0xC8702F
        case .rye: 0xCF8148
        case .japanese: 0xE0A060
        case .otherWhisky: 0xD98A3A
        }
    }

    var color: Color { Color(hex: hex) }

    var tasteAxes: [TasteAxis] {
        switch self {
        case .red, .rose, .orange, .port: [.sweetness, .acidity, .tannin, .body]
        case .white, .sparkling, .dessert, .sherry: [.sweetness, .acidity, .body]
        case .singleMalt, .blended, .sherryCask, .peated, .bourbon, .rye, .japanese, .otherWhisky: [.maltSweetness, .peat, .spice, .body, .finish]
        }
    }

    var aromaGroups: [AromaGroup] { kind == .wine ? AromaGroup.wine : AromaGroup.whisky }
}

nonisolated enum TasteAxis: String, Identifiable, Sendable {
    case sweetness, acidity, tannin, body, maltSweetness, peat, spice, finish

    var id: Self { self }

    var title: String {
        switch self {
        case .sweetness: "당도"
        case .acidity: "산도"
        case .tannin: "타닌"
        case .body: "바디"
        case .maltSweetness: "단맛"
        case .peat: "피트"
        case .spice: "스파이스"
        case .finish: "여운"
        }
    }

    /// 1단계부터 5단계까지, 고른 값을 말로 보여준다.
    var words: [String] {
        switch self {
        case .sweetness: ["아주 드라이", "드라이", "살짝 달콤", "달콤", "아주 달콤"]
        case .acidity: ["아주 낮음", "낮음", "적당함", "새콤함", "아주 새콤"]
        case .tannin: ["매끈함", "부드러움", "적당함", "떫음", "아주 떫음"]
        case .body: ["아주 가벼움", "가벼움", "중간", "묵직함", "아주 묵직"]
        case .maltSweetness: ["거의 없음", "옅음", "적당함", "진함", "아주 진함"]
        case .peat: ["거의 없음", "은은함", "적당함", "강함", "아주 강함"]
        case .spice: ["순함", "은은함", "적당함", "알싸함", "얼얼함"]
        case .finish: ["아주 짧음", "짧음", "적당함", "긺", "아주 긺"]
        }
    }
}

nonisolated struct AromaGroup: Identifiable, Sendable {
    let title: String
    let aromas: [String]
    var id: String { title }

    static let wine = [
        AromaGroup(title: "과일", aromas: ["체리", "딸기", "블랙커런트", "자두", "사과", "시트러스", "복숭아", "열대과일"]),
        AromaGroup(title: "꽃", aromas: ["장미", "제비꽃", "흰 꽃"]),
        AromaGroup(title: "향신료", aromas: ["후추", "감초", "계피"]),
        AromaGroup(title: "오크", aromas: ["바닐라", "토스트", "초콜릿", "커피"]),
        AromaGroup(title: "흙", aromas: ["버섯", "가죽", "담배", "젖은 흙", "미네랄"]),
    ]

    static let whisky = [
        AromaGroup(title: "달콤함", aromas: ["바닐라", "꿀", "캐러멜", "초콜릿"]),
        AromaGroup(title: "과일", aromas: ["셰리", "건포도", "사과", "시트러스"]),
        AromaGroup(title: "견과와 오크", aromas: ["아몬드", "호두", "참나무", "토스트", "계피"]),
        AromaGroup(title: "연기", aromas: ["모닥불", "재", "훈제", "가죽"]),
        AromaGroup(title: "바다", aromas: ["소금", "해초", "요오드"]),
    ]
}
