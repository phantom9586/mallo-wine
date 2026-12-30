import ImageIO
import SwiftUI

nonisolated struct RGB: Hashable, Sendable {
    var r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    init(_ hex: UInt32) { self.init(r: Double(hex >> 16 & 0xFF) / 255, g: Double(hex >> 8 & 0xFF) / 255, b: Double(hex & 0xFF) / 255) }

    func mix(_ other: RGB, _ t: Double) -> RGB { RGB(r: r + (other.r - r) * t, g: g + (other.g - g) * t, b: b + (other.b - b) * t) }
    func darker(_ t: Double) -> RGB { mix(RGB(0x0B0D14), t) }
    func lighter(_ t: Double) -> RGB { mix(RGB(0xFFF6DF), t) }
    func distance(_ o: RGB) -> Double { (r - o.r) * (r - o.r) + (g - o.g) * (g - o.g) + (b - o.b) * (b - o.b) }
    var brightness: Double { 0.3 * r + 0.59 * g + 0.11 * b }
}

/// 한 칸이 1픽셀인 그림판.
nonisolated struct PixelCanvas: Sendable {
    let width: Int, height: Int
    private(set) var cells: [RGB?]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        cells = Array(repeating: nil, count: width * height)
    }

    subscript(x: Int, y: Int) -> RGB? {
        get { cells[y * width + x] }
        set { if (0..<width).contains(x), (0..<height).contains(y) { cells[y * width + x] = newValue } }
    }

    /// zoom을 주면 한 칸을 그만큼 키운 그림을 만든다.
    func image(zoom: Int = 1) -> CGImage? {
        let w = width * zoom, h = height * zoom
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                guard let c = self[x / zoom, y / zoom] else { continue }
                let i = (y * w + x) * 4
                bytes[i] = UInt8(min(max(c.r, 0), 1) * 255); bytes[i + 1] = UInt8(min(max(c.g, 0), 1) * 255)
                bytes[i + 2] = UInt8(min(max(c.b, 0), 1) * 255); bytes[i + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

nonisolated extension PixelCanvas {
    /// 번들에 든 도트 그림. Aseprite에서 1배로 뽑은 PNG다.
    init(art name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { fatalError("도트 그림이 없음: \(name)") }
        self.init(image, width: image.width, height: image.height)
    }

    /// 그림을 주어진 칸 수로 줄여 읽는다.
    init(_ image: CGImage, width: Int, height: Int) {
        self.init(width: width, height: height)
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.interpolationQuality = .high
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        for i in 0..<width * height where bytes[i * 4 + 3] > 127 {
            self[i % width, i / width] = RGB(r: Double(bytes[i * 4]) / 255, g: Double(bytes[i * 4 + 1]) / 255, b: Double(bytes[i * 4 + 2]) / 255)
        }
    }

    func crop(x: Int, y: Int = 0, width: Int, height: Int) -> PixelCanvas {
        var part = PixelCanvas(width: width, height: height)
        for row in 0..<height { for column in 0..<width { part[column, row] = self[x + column, y + row] } }
        return part
    }

    /// 빈 칸은 건너뛰고 얹는다.
    mutating func stamp(_ other: PixelCanvas, x: Int, y: Int) {
        for row in 0..<other.height { for column in 0..<other.width { if let c = other[column, row] { self[x + column, y + row] = c } } }
    }

    mutating func stamp(_ glyph: PixelGlyph, x: Int, y: Int, color: RGB) {
        for (row, line) in glyph.rows.enumerated() { for (column, mark) in line.enumerated() where mark == "#" { self[x + column, y + row] = color } }
    }

    mutating func fill(x: Int, y: Int, width: Int, height: Int, _ color: RGB) {
        for row in y..<y + height { for column in x..<x + width { self[column, row] = color } }
    }

    func recolored(_ change: (RGB) -> RGB) -> PixelCanvas {
        var copy = self
        for y in 0..<height { for x in 0..<width { if let c = self[x, y] { copy[x, y] = change(c) } } }
        return copy
    }
}

nonisolated enum PixelBottle {
    static let width = 32, height = 80

    private static let glass = PixelCanvas(art: "bottles")
    private static let labelKey = PixelCanvas(art: "bottles-label")
    private static let wineLabels = PixelCanvas(art: "labels-wine")
    private static let whiskyLabels = PixelCanvas(art: "labels-whisky")

    /// label은 라벨 칸을 왼쪽 위부터 채우는 색. 없으면 이름으로 정한 도안을 붙인다.
    static func canvas(style: DrinkStyle, name: String, label: [RGB]? = nil) -> PixelCanvas {
        var bottle = glass.crop(x: frame(style) * width, width: width, height: height)
        let area = labelArea(style), art = label ?? pattern(name: name, style: style, area: area)
        for y in 0..<area.height {
            for x in 0..<area.width {
                // 병이 둥글어서 라벨도 가장자리로 갈수록 어둡다.
                let right = area.width - 1 - x
                let shade = right == 0 ? 0.42 : right <= 2 ? 0.26 : right <= 4 ? 0.12 : x == 0 ? 0.18 : y == area.height - 1 ? 0.12 : 0
                bottle[area.x + x, area.y + y] = art[y * area.width + x].darker(shade)
            }
        }
        return bottle
    }

    static func silhouette(_ style: DrinkStyle, _ color: UInt32 = 0x2E3750) -> PixelCanvas {
        glass.crop(x: frame(style) * width, width: width, height: height).recolored { _ in RGB(color) }
    }

    /// 병 그림이 놓인 순서. 병이 따로 없는 종류는 비슷한 병을 같이 쓴다.
    private static func frame(_ style: DrinkStyle) -> Int {
        switch style {
        case .red: 0
        case .white, .orange: 1
        case .rose: 2
        case .sparkling: 3
        case .dessert, .port, .sherry: 4
        case .singleMalt, .sherryCask, .peated: 5
        case .blended: 6
        case .bourbon: 7
        case .rye: 8
        case .japanese, .otherWhisky: 9
        }
    }

    typealias Area = (x: Int, y: Int, width: Int, height: Int)

    private static let areas: [Area] = (0..<glass.width / width).map { frame in
        var xs: [Int] = [], ys: [Int] = []
        for y in 0..<height { for x in 0..<width where labelKey[frame * width + x, y] != nil { xs.append(x); ys.append(y) } }
        let x = xs.min() ?? 0, y = ys.min() ?? 0
        return (x, y, (xs.max() ?? 0) - x + 1, (ys.max() ?? 0) - y + 1)
    }

    static func labelArea(_ style: DrinkStyle) -> Area { areas[frame(style)] }

    // MARK: 라벨

    /// 사진이 없을 때 쓰는 도안. 같은 이름은 늘 같은 라벨이 나온다.
    private static func pattern(name: String, style: DrinkStyle, area: Area) -> [RGB] {
        // 종이, 잉크, 옅은 잉크
        let papers: [(UInt32, UInt32, UInt32)] = [
            (0xF4ECD6, 0x3A2A2E, 0xB39F84), (0xE9DDBD, 0x5A2430, 0xB08A6A), (0x23283A, 0xF0D48A, 0x7C7A78), (0xF7F3E8, 0x28486B, 0x9FAFB8), (0xD9E2D0, 0x23463A, 0x8FA892),
        ]
        if name.isEmpty { return Array(repeating: RGB(papers[0].0), count: area.width * area.height) }
        let seed = name.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        let (paper, ink, faded) = papers[Int(seed >> 8 % 5)]
        let sheet = style.kind == .wine ? wineLabels : whiskyLabels
        let size = (width: sheet.width / 5, height: sheet.height)
        let left = Int(seed >> 24 % 5) * size.width + (size.width - area.width) / 2, top = (size.height - area.height) / 2
        // 옅은 술 색은 밝은 종이에서 안 보이니 살짝 눌러 쓴다.
        let accent = RGB(style.hex).darker(RGB(paper).brightness > 0.5 ? 0.18 : 0)
        return (0..<area.width * area.height).map { i in
            let x = left + i % area.width, y = top + i / area.width
            guard y >= 0, y < size.height, let c = sheet[x, y] else { return RGB(paper) }
            let roles = [(RGB(0xF4ECD6), RGB(paper)), (RGB(0x3A2A2E), RGB(ink)), (RGB(0xB39F84), RGB(faded)), (RGB(0xD4485C), accent)]
            return roles.min { $0.0.distance(c) < $1.0.distance(c) }!.1
        }
    }

    /// 사진 가운데를 라벨 칸 수로 줄이고 다섯 가지 색으로 정리한다.
    static func label(from data: Data, style: DrinkStyle) -> [RGB]? {
        let area = labelArea(style)
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let photo = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 240,
              ] as CFDictionary)
        else { return nil }
        let cropWidth = Double(min(photo.width, photo.height)) * 0.42, cropHeight = cropWidth * Double(area.height) / Double(area.width)
        let crop = CGRect(x: Double(photo.width) / 2 - cropWidth / 2, y: Double(photo.height) * 0.55 - cropHeight / 2, width: cropWidth, height: cropHeight)
        guard let part = photo.cropping(to: crop.integral) else { return nil }
        return posterize(PixelCanvas(part, width: area.width, height: area.height).cells.map { $0 ?? RGB(0) }, colors: 5)
    }

    /// 비슷한 색끼리 묶고, 줄이면서 흐려진 명암을 다시 벌린다.
    private static func posterize(_ cells: [RGB], colors: Int) -> [RGB] {
        let sorted = cells.sorted { $0.brightness < $1.brightness }
        var centers = (0..<colors).map { sorted[$0 * (sorted.count - 1) / (colors - 1)] }
        var groups = [Int]()
        for _ in 0..<8 {
            groups = cells.map { cell in centers.indices.min { centers[$0].distance(cell) < centers[$1].distance(cell) } ?? 0 }
            for i in centers.indices {
                let members = cells.indices.filter { groups[$0] == i }.map { cells[$0] }
                guard !members.isEmpty else { continue }
                let n = Double(members.count)
                centers[i] = RGB(r: members.map(\.r).reduce(0, +) / n, g: members.map(\.g).reduce(0, +) / n, b: members.map(\.b).reduce(0, +) / n)
            }
        }
        let low = centers.map(\.brightness).min() ?? 0, high = centers.map(\.brightness).max() ?? 1
        let stretched = centers.map { c -> RGB in
            let t = high - low > 0.05 ? (c.brightness - low) / (high - low) : 1
            return t > 0.5 ? c.lighter((t - 0.5) * 0.5) : c.darker((0.5 - t) * 0.6)
        }
        return groups.map { stretched[$0] }
    }
}

nonisolated extension PixelCanvas {
    /// 아직 안 마신 술. 색이 빠지고 밤 벽에 스며든다.
    var ghost: PixelCanvas { recolored { RGB(0x20273A).mix(RGB(0x8490B0), $0.brightness) } }
}

/// 카드 왼쪽 위 딱지에 적는 것.
nonisolated struct CardMark: Hashable, Sendable {
    var rating = 0.0
    var count = 1
    var isWish = false

    var polish: CardPolish {
        switch count {
        case ..<2: .plain
        case 2..<5: .copper
        case 5..<10: .silver
        default: .prism
        }
    }
}

/// 많이 마실수록 카드가 화려해진다. 2번부터 구리, 5번부터 은 모서리, 10번부터 무지개 테두리.
nonisolated enum CardPolish: Int, Comparable, Sendable {
    case plain, copper, silver, prism
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// 술 한 병이 그려진 카드.
nonisolated enum PixelCard {
    static let width = 80, height = 112
    /// 카드 안에서 병이 서 있는 자리.
    static let bottle = (x: 24, y: 19)

    private static let scenes = PixelCanvas(art: "scenes")
    private static let frames = PixelCanvas(art: "frame")
    private static let tones = [RGB(0x2C1F3D), RGB(0x4F2D54), RGB(0x8A3F5F), RGB(0xC9646A), RGB(0xF0A27C)]

    static func canvas(style: DrinkStyle, name: String, label: [RGB]?, mark: CardMark) -> PixelCanvas {
        var card = PixelCanvas(width: width, height: height)
        let ramp = style.sceneRamp.map { RGB($0) }
        card.stamp(scenes.crop(x: style.kind == .wine ? 0 : 70, width: 70, height: 102).recolored { c in
            ramp[tones.indices.min { tones[$0].distance(c) < tones[$1].distance(c) } ?? 0]
        }, x: 5, y: 5)
        // 병 밑 그림자
        card.fill(x: bottle.x + 3, y: bottle.y + 79, width: 28, height: 2, ramp[0].darker(0.5))
        card.stamp(PixelBottle.canvas(style: style, name: name, label: label), x: bottle.x, y: bottle.y)
        if mark.isWish { card = card.ghost }
        card.stamp(border(mark), x: 0, y: 0)
        return card
    }

    /// 가운데가 빈 테두리와 별점 딱지. 사진 위에 얹는다.
    static func border(_ mark: CardMark) -> PixelCanvas {
        let isGold = mark.rating == 5
        var card = frames.crop(x: isGold ? width : 0, width: width, height: height)
        if mark.isWish { card = card.ghost }
        polish(&card, mark.polish)
        var glyphs: [(glyph: PixelGlyph, gap: Int)] = []
        if mark.isWish { glyphs.append((.smallHeart, 0)) }
        if mark.rating > 0 { glyphs += [(.smallStar, 0), (.number(Format.rating(mark.rating)), 2)] }
        if mark.count > 1 { glyphs.append((.number("×\(mark.count)"), glyphs.isEmpty ? 0 : 5)) }
        guard !glyphs.isEmpty else { return card }

        let ink = RGB(0x2A2230), length = glyphs.reduce(5) { $0 + $1.gap + $1.glyph.columns }
        card.fill(x: 5, y: 5, width: length, height: 11, isGold ? RGB(0xDCB856) : mark.isWish ? RGB(0xA9B2CB) : RGB(0xF4ECD6))
        card.fill(x: 5, y: 16, width: length, height: 1, ink)
        card.fill(x: 5 + length, y: 5, width: 1, height: 12, ink)
        var x = 7
        for (glyph, gap) in glyphs {
            card.stamp(glyph, x: x + gap, y: 7, color: ink)
            x += gap + glyph.columns
        }
        return card
    }

    /// 테두리의 명암은 두고 색만 바꾼다. 어두운 바깥선은 건드리지 않는다.
    private static func polish(_ card: inout PixelCanvas, _ polish: CardPolish) {
        guard polish != .plain else { return }
        for y in 0..<height {
            for x in 0..<width {
                guard let c = card[x, y], c.brightness > 0.3 else { continue }
                if polish == .prism {
                    let hue = Double((x + y) / 4 * 4 % 96) / 96
                    // 세 원색을 사인파로 엇갈려 파스텔 무지개를 만든다.
                    func wave(_ shift: Double) -> Double { 0.76 + 0.22 * cos((hue + shift) * 2 * .pi) }
                    card[x, y] = RGB(r: wave(0), g: wave(-1.0 / 3), b: wave(1.0 / 3)).darker((1 - c.brightness) * 0.75)
                } else {
                    let reach = min(x, width - 1 - x) + min(y, height - 1 - y)
                    guard reach <= 17 else { continue }
                    let metal = polish == .copper ? RGB(0xE59A66) : RGB(0xD5DEEE)
                    card[x, y] = reach == 17 ? RGB(0x2A2230) : metal.darker((1 - c.brightness) * 0.75)
                }
            }
        }
    }
}

nonisolated extension DrinkStyle {
    /// 카드 배경의 다섯 단계 색. 병 색과 겹치지 않게 골랐다.
    var sceneRamp: [UInt32] {
        switch self {
        case .red: [0x2C1F3D, 0x4F2D54, 0x8A3F5F, 0xC9646A, 0xF0A27C]
        case .white: [0x1C3344, 0x2A5A66, 0x43837F, 0x78B49C, 0xD3E3B4]
        case .rose: [0x2F2450, 0x503C78, 0x7C62A0, 0xAE92C6, 0xE6D0E0]
        case .sparkling: [0x161C3A, 0x26305C, 0x43508A, 0x7F86B5, 0xE8D79A]
        case .orange: [0x173238, 0x1F4E50, 0x357A6C, 0x74AC84, 0xF0D6A0]
        case .dessert: [0x173238, 0x1F4E50, 0x357A6C, 0x74AC84, 0xD5DBA0]
        case .port: [0x1F2148, 0x35386E, 0x5A5C98, 0x9896C0, 0xE6CFD6]
        case .sherry: [0x152E33, 0x1F4A4C, 0x34726A, 0x72A588, 0xE4D9A0]
        case .singleMalt: [0x131B36, 0x1E2F54, 0x2F527C, 0x5D88A6, 0xC8DCCB]
        case .blended: [0x14262A, 0x1E4140, 0x33665A, 0x6A9879, 0xCFDBA6]
        case .sherryCask: [0x1B2A33, 0x27434A, 0x3F6A68, 0x7FA08A, 0xE6D2A8]
        case .peated: [0x141A33, 0x232B52, 0x3D4878, 0x6C78A6, 0xE2C4AC]
        case .bourbon: [0x231F3C, 0x3B3560, 0x625A8C, 0x9C8FB0, 0xF0D0A8]
        case .rye: [0x1B2630, 0x2B434C, 0x4C6C6A, 0x8AA88C, 0xE3DD9C]
        case .japanese: [0x2A2347, 0x453A68, 0x6F5F92, 0xA894B8, 0xF0CFC4]
        case .otherWhisky: [0x211A33, 0x3A2B52, 0x5E4679, 0x9678A0, 0xE0C2B4]
        }
    }
}
