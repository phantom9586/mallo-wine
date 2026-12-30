import SwiftUI

/// 글자로 적은 도트 그림. '#' 칸만 칠한다.
nonisolated struct PixelGlyph: Shape, Sendable {
    let rows: [String]
    var columns: Int { rows.first?.count ?? 0 }

    init(_ art: String) { rows = art.split(separator: "\n").map(String.init) }
    init(rows: [String]) { self.rows = rows }

    func path(in rect: CGRect) -> Path {
        let cell = min(rect.width / CGFloat(max(columns, 1)), rect.height / CGFloat(max(rows.count, 1)))
        var path = Path()
        for (y, row) in rows.enumerated() {
            var start: Int?
            for (x, mark) in (row + ".").enumerated() {
                if mark == "#" {
                    start = start ?? x
                } else if let from = start {
                    path.addRect(CGRect(x: rect.minX + CGFloat(from) * cell, y: rect.minY + CGFloat(y) * cell, width: CGFloat(x - from) * cell, height: cell))
                    start = nil
                }
            }
        }
        return path
    }
}

struct PixelIcon: View {
    let glyph: PixelGlyph
    /// 도트 한 칸의 크기.
    var dot: CGFloat = 2

    init(_ glyph: PixelGlyph, dot: CGFloat = 2) {
        self.glyph = glyph
        self.dot = dot
    }

    var body: some View {
        glyph.frame(width: CGFloat(glyph.columns) * dot, height: CGFloat(glyph.rows.count) * dot)
            .accessibilityHidden(true)
    }
}

/// 별점처럼 짧은 숫자.
struct PixelNumber: View {
    let text: String
    var dot: CGFloat = 1

    init(_ text: String, dot: CGFloat = 1) {
        self.text = text
        self.dot = dot
    }

    var body: some View { PixelIcon(.number(text), dot: dot) }
}

/// 모서리를 계단처럼 깎은 네모.
nonisolated struct PixelBox: Shape, Sendable {
    var step: CGFloat = 2

    func path(in r: CGRect) -> Path {
        let s = step
        var path = Path()
        path.addLines([
            CGPoint(x: r.minX + 2 * s, y: r.minY), CGPoint(x: r.maxX - 2 * s, y: r.minY),
            CGPoint(x: r.maxX - 2 * s, y: r.minY + s), CGPoint(x: r.maxX - s, y: r.minY + s),
            CGPoint(x: r.maxX - s, y: r.minY + 2 * s), CGPoint(x: r.maxX, y: r.minY + 2 * s),
            CGPoint(x: r.maxX, y: r.maxY - 2 * s), CGPoint(x: r.maxX - s, y: r.maxY - 2 * s),
            CGPoint(x: r.maxX - s, y: r.maxY - s), CGPoint(x: r.maxX - 2 * s, y: r.maxY - s),
            CGPoint(x: r.maxX - 2 * s, y: r.maxY), CGPoint(x: r.minX + 2 * s, y: r.maxY),
            CGPoint(x: r.minX + 2 * s, y: r.maxY - s), CGPoint(x: r.minX + s, y: r.maxY - s),
            CGPoint(x: r.minX + s, y: r.maxY - 2 * s), CGPoint(x: r.minX, y: r.maxY - 2 * s),
            CGPoint(x: r.minX, y: r.minY + 2 * s), CGPoint(x: r.minX + s, y: r.minY + 2 * s),
            CGPoint(x: r.minX + s, y: r.minY + s), CGPoint(x: r.minX + 2 * s, y: r.minY + s),
        ])
        path.closeSubpath()
        return path
    }
}

/// 누르면 아래 턱만큼 쑥 들어가는 버튼.
struct PixelButtonStyle: ButtonStyle {
    var isPrimary = false

    func makeBody(configuration: Configuration) -> some View {
        PixelKey(isPrimary: isPrimary, isPressed: configuration.isPressed) { configuration.label }
    }
}

/// 글자가 든 큰 버튼. 화면마다 가장 중요한 동작 하나에만 쓴다.
struct PixelTextButtonStyle: ButtonStyle {
    var isPrimary = true

    func makeBody(configuration: Configuration) -> some View {
        PixelKey(isPrimary: isPrimary, isPressed: configuration.isPressed) {
            configuration.label
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
    }
}

private struct PixelKey<Label: View>: View {
    let isPrimary: Bool
    let isPressed: Bool
    @ViewBuilder let label: Label
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let face: Color = !isEnabled ? .raised : isPrimary ? .labelPaper : .lifted
        let edge: Color = isEnabled && isPrimary ? .paperEdge : .cellarDark
        label
            .foregroundStyle(!isEnabled ? Color.mutedInk : isPrimary ? .cellarDark : .labelPaper)
            .background { PixelBox().fill(face) }
            .offset(y: isPressed || !isEnabled ? 4 : 0)
            .padding(.bottom, 4)
            .background { PixelBox().fill(edge).padding(.top, 4) }
            .contentShape(.rect)
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed) { _, pressed in pressed }
    }
}

/// 도트 아이콘 하나짜리 네모 버튼.
struct PixelIconButton: View {
    let title: String
    let glyph: PixelGlyph
    let action: () -> Void

    init(_ title: String, _ glyph: PixelGlyph, action: @escaping () -> Void) {
        self.title = title
        self.glyph = glyph
        self.action = action
    }

    var body: some View {
        Button(action: action) { PixelIcon(glyph).frame(width: 44, height: 44) }
            .buttonStyle(PixelButtonStyle())
            .accessibilityLabel(title)
    }
}

/// 스크롤한 내용이 버튼과 겹치지 않게 받치는 짙은 띠.
struct BarBackground: View {
    /// 띠가 맞닿은 화면 끝.
    let edge: VerticalEdge

    var body: some View {
        Color.cellarDark
            .overlay(alignment: edge == .top ? .bottom : .top) { Color.lifted.frame(height: 3) }
            .ignoresSafeArea(edges: edge == .top ? .top : .bottom)
    }
}

extension View {
    func pixelPanel(_ fill: Color = .raised) -> some View {
        background { PixelBox().fill(fill) }
    }
}

nonisolated extension PixelGlyph {
    static let star = PixelGlyph("""
    .....#.....
    .....#.....
    ....###....
    ....###....
    ###########
    .#########.
    ..#######..
    ..#######..
    .####.####.
    .###...###.
    .#.......#.
    """)
    static let smallStar = PixelGlyph("""
    ...#...
    ...#...
    #######
    .#####.
    ..###..
    .##.##.
    .#...#.
    """)
    static let smallHeart = PixelGlyph("""
    .##.##.
    #######
    #######
    #######
    .#####.
    ..###..
    ...#...
    """)
    /// 카드가 꽂힌 상자.
    static let rack = PixelGlyph("""
    ....########....
    ....#......#....
    .####......####.
    .#..#......#..#.
    .#..#......#..#.
    .#..#......#..#.
    .#..#......#..#.
    ################
    ################
    ................
    ################
    ################
    ################
    """)
    /// 병이 놓인 선반.
    static let shelf = PixelGlyph("""
    ..#.....#.....#.
    ..#.....#.....#.
    .###...###...###
    .###...###...###
    .###...###...###
    .###...###...###
    .###...###...###
    ................
    ################
    ################
    ..##........##..
    ..##........##..
    ..#..........#..
    """)
    static let plus = PixelGlyph("""
    ....##....
    ....##....
    ....##....
    ....##....
    ##########
    ##########
    ....##....
    ....##....
    ....##....
    ....##....
    """)
    static let search = PixelGlyph("""
    ..#####.....
    .#######....
    ##.....##...
    ##.....##...
    ##.....##...
    ##.....##...
    ##.....##...
    .#######....
    ..#######...
    .......###..
    ........###.
    .........##.
    """)
    static let sort = PixelGlyph("""
    ..##........
    .####...##..
    ######..##..
    ..##....##..
    ..##....##..
    ..##....##..
    ..##....##..
    ..##....##..
    ..##....##..
    ..##..######
    ..##...####.
    ........##..
    """)
    static let close = PixelGlyph("""
    ##......##
    ###....###
    .###..###.
    ..######..
    ...####...
    ...####...
    ..######..
    .###..###.
    ###....###
    ##......##
    """)
    static let back = PixelGlyph("""
    ....##......
    ...###......
    ..###.......
    .###########
    ############
    .###########
    ..###.......
    ...###......
    ....##......
    """)
    static let edit = PixelGlyph("""
    ........##..
    .......####.
    ......######
    .....##.###.
    ....####.#..
    ...######...
    ..######....
    .######.....
    .#####......
    ##.##.......
    ####........
    ###.........
    """)
    static let trash = PixelGlyph("""
    ....####....
    ############
    ############
    ............
    .##########.
    .##.####.##.
    .##.####.##.
    .##.####.##.
    .##.####.##.
    .##.####.##.
    .##########.
    ..########..
    """)
    static let camera = PixelGlyph("""
    ....####....
    ...######...
    ############
    ############
    ####....####
    ###..##..###
    ###.####.###
    ###..##..###
    ####....####
    ############
    ############
    """)
    static let photo = PixelGlyph("""
    ############
    ##........##
    ##.##.....##
    ##.##..#..##
    ##....###.##
    ##.#.#######
    ############
    ############
    ############
    """)
    static let chevron = PixelGlyph("""
    ##......##
    ###....###
    .###..###.
    ..######..
    ...####...
    ....##....
    """)
    static let torch = PixelGlyph("""
    ......##..
    .....###..
    ....###...
    ...###....
    ..#######.
    .#######..
    ....###...
    ...###....
    ..###.....
    ..##......
    """)
    static let scan = PixelGlyph("""
    ###..###
    #......#
    #.####.#
    ........
    ..####..
    #......#
    #......#
    ###..###
    """)
    /// 앱 이름 "술꽂이".
    static let wordmark: PixelGlyph = {
        var grid = Array(repeating: Array(repeating: Character("."), count: 63), count: 22)
        // x, y, 너비, 높이
        let strokes: [(Int, Int, Int, Int)] = [
            // 술
            (9, 0, 2, 2), (8, 2, 4, 1), (6, 3, 3, 1), (11, 3, 3, 1), (4, 4, 3, 1), (13, 4, 3, 1), (2, 5, 3, 2), (15, 5, 3, 2),
            (0, 8, 20, 2), (9, 10, 2, 3),
            (3, 14, 14, 2), (15, 16, 2, 1), (3, 17, 14, 2), (3, 19, 2, 1), (3, 20, 14, 2),
            // 꽂
            (23, 0, 8, 2), (29, 2, 2, 5), (34, 0, 8, 2), (40, 2, 2, 5),
            (32, 7, 2, 3), (23, 10, 20, 2),
            (26, 13, 14, 2), (32, 15, 2, 2), (31, 17, 4, 1), (29, 18, 3, 1), (34, 18, 3, 1), (27, 19, 3, 1), (36, 19, 3, 1), (25, 20, 3, 2), (38, 20, 3, 2),
            // 이
            (48, 4, 6, 2), (46, 6, 2, 9), (54, 6, 2, 9), (48, 15, 6, 2), (60, 0, 2, 22),
        ]
        for (x, y, w, h) in strokes {
            for row in y..<(y + h) { for column in x..<(x + w) { grid[row][column] = "#" } }
        }
        return PixelGlyph(rows: grid.map { String($0) })
    }()

    static func number(_ text: String) -> PixelGlyph {
        var rows = Array(repeating: "", count: 7)
        for character in text {
            guard let digit = digits[character] else { continue }
            for i in 0..<7 { rows[i] += (rows[i].isEmpty ? "" : ".") + digit[i] }
        }
        return PixelGlyph(rows: rows)
    }

    private static let digits: [Character: [String]] = [
        "0": [".###.", "##.##", "##.##", "##.##", "##.##", "##.##", ".###."],
        "1": [".##.", "###.", ".##.", ".##.", ".##.", ".##.", "####"],
        "2": [".###.", "##.##", "...##", "..##.", ".##..", "##...", "#####"],
        "3": ["####.", "...##", "...##", ".###.", "...##", "...##", "####."],
        "4": ["...##", "..###", ".####", "##.##", "#####", "...##", "...##"],
        "5": ["#####", "##...", "####.", "...##", "...##", "##.##", ".###."],
        "6": [".###.", "##...", "####.", "##.##", "##.##", "##.##", ".###."],
        "7": ["#####", "...##", "..##.", "..##.", ".##..", ".##..", ".##.."],
        "8": [".###.", "##.##", "##.##", ".###.", "##.##", "##.##", ".###."],
        "9": [".###.", "##.##", "##.##", "##.##", ".####", "...##", ".###."],
        ".": ["..", "..", "..", "..", "..", "##", "##"],
        "×": [".....", "##.##", ".###.", "..#..", ".###.", "##.##", "....."],
    ]
}

/// 색이 여럿인 작은 그림. 글자마다 색이 정해져 있다.
enum PixelPicture {
    private static let colors: [Character: RGB] = [
        "g": RGB(0xDCE6F0), "r": RGB(0xC2334D), "d": RGB(0x8A1F3A), "h": RGB(0xF07A86),
        "a": RGB(0xE08A2C), "b": RGB(0xA85A1C), "y": RGB(0xF7BE62), "i": RGB(0xF6FBFF), "s": RGB(0xB9D3E6),
        "G": RGB(0x3F9A5B), "D": RGB(0x23683F), "p": RGB(0xF4ECD6), "w": RGB(0x9A6238),
    ]

    private static func draw(_ art: String) -> CGImage {
        let rows = art.split(separator: "\n")
        var canvas = PixelCanvas(width: rows[0].count, height: rows.count)
        for (y, row) in rows.enumerated() { for (x, mark) in row.enumerated() { canvas[x, y] = colors[mark] } }
        return canvas.image()!
    }

    static let bottles = draw("""
    ...rr.........
    ...rr.........
    ...GD....ww...
    ...GD....ww...
    ...GD....yb...
    ..GGDD..yaab..
    .GGGGDDyaaaab.
    .GGGGDDyaaaab.
    .ppppppyppppb.
    .prrppppprrpp.
    .ppppppyppppb.
    .GGGGDDyaaaab.
    .GGGGDDyaaaab.
    .GGGGDDyaaaab.
    """)
    static let wineGlass = draw("""
    ..gggggggggg..
    ..g........g..
    ..g........g..
    ..grrrrrrrdg..
    ..grhrrrrrdg..
    ..grhrrrrrdg..
    ...grrrrrdg...
    ....grrrdg....
    .....gggg.....
    ......gg......
    ......gg......
    ......gg......
    .....gggg.....
    ...gggggggg...
    """)
    static let tumbler = draw("""
    g............g
    g............g
    g...iiiii....g
    g...issssi...g
    gaaaissssiaabg
    gayaissssiaabg
    gayaiiiiiiaabg
    gayaaaaaaaaabg
    gaaaaaaaaaaabg
    gaaaaaaaaaabbg
    gggggggggggggg
    .gggggggggggg.
    """)
    static let heart = draw("""
    ..rrr...rrr..
    .rhhrr.rrrrr.
    rhhrrrrrrrrrd
    rhrrrrrrrrrrd
    rrrrrrrrrrrrd
    rrrrrrrrrrrdd
    .rrrrrrrrrdd.
    ..rrrrrrrdd..
    ...rrrrrdd...
    ....rrrdd....
    .....rdd.....
    ......d......
    """)
}
