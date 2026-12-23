import Foundation

enum Arcade: String, Identifiable, CaseIterable {
    case games, draw, glow, daily, layer, saloon, radtap, radzombies, radops, radpayne, shitbox, spidertag
    case bitcorn, bitcornsurvivors, retardio, solscape

    var id: Self { self }
    var title: String {
        switch self {
        case .games: "Arcade"
        case .draw: "Seven Draw"
        case .radops: "RadOps"
        case .bitcorn: "Bitcorn"
        case .bitcornsurvivors: "Bitcorn Survivors"
        case .retardio: "Retardio Survivors"
        case .solscape: "Solscape Survivors"
        case .glow: "Glowbug"
        case .daily: "Daily Glow"
        case .layer: "Layer 777"
        case .saloon: "SALOON"
        case .radtap: "RADTAP"
        case .radzombies: "RadZombies"
        case .radpayne: "RadPayne"
        case .shitbox: "SHITBOX"
        case .spidertag: "SPIDERTAG"
        }
    }

    static func allowsLayerNavigation(_ url: URL) -> Bool {
        guard url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil || url.port == 443, let host = url.host?.lowercased() else { return false }
        return host == layer.url?.host || host == "www.remilia.net" || host == "remilia.net"
    }

    var url: URL? {
        switch self {
        case .games, .draw, .glow, .daily: nil
        case .layer: URL(string: "https://remilia.sevensevenseven.net/")
        case .bitcorn: URL(string: "https://bitcorn.lol/")
        case .bitcornsurvivors: URL(string: "https://bitcorn.survivors.lol/")
        case .retardio, .solscape: URL(string: "https://\(rawValue).survivors.lol/")
        case .saloon: URL(string: "https://saloon.cards/")
        default: URL(string: "https://\(rawValue).vyvanse.beer/")
        }
    }
}

struct LayerLayout {
    let game: CGRect
    let chat: CGRect

    init(_ size: CGSize, division: CGRect?) {
        let panels = Panels(size, division: division, preference: .terminal)
        if division != nil {
            game = panels.first
            chat = panels.second
        } else if size.width >= 600 {
            let width = min(410, max(280, (size.width * 0.4).rounded()))
            game = CGRect(x: 0, y: 0, width: size.width - width - 1, height: size.height)
            chat = CGRect(x: size.width - width, y: 0, width: width, height: size.height)
        } else {
            game = panels.first
            chat = .zero
        }
    }
}

struct GameRoom: Identifiable {
    let id: URL

    init?(_ game: Arcade, code: String) {
        guard [.saloon, .spidertag, .radops, .radzombies].contains(game),
              code.wholeMatch(of: /[A-HJKMNP-Za-hjkmnp-z2-9]{5}/) != nil,
              let base = game.url else { return nil }
        var query = [URLQueryItem(name: "room", value: code.uppercased())]
        if game == .spidertag { query.insert(URLQueryItem(name: "tag", value: nil), at: 0) }
        id = base.appending(queryItems: query)
    }
}

struct SevenDraw {
    enum Result { case hit, miss, tie }
    private let deck: [Int]
    private(set) var index = 0
    private(set) var hits = 0
    private(set) var misses = 0
    private(set) var result: Result?

    init(deck: [Int] = Array(0..<52).shuffled()) {
        self.deck = deck
    }

    var card: Int { deck[index] }
    var previous: Int? { index > 0 ? deck[index - 1] : nil }
    var won: Bool { hits == 7 }
    var finished: Bool { won || misses == 2 }

    mutating func call(higher: Bool) {
        guard !finished, index + 1 < deck.count else { return }
        let rank = card % 13
        index += 1
        if rank == card % 13 {
            result = .tie
        } else if (card % 13 > rank) == higher {
            result = .hit
            hits += 1
        } else {
            result = .miss
            misses += 1
        }
    }
}

struct GlowRun {
    enum Direction: Int, CaseIterable { case left, up, down, right }
    struct Position: Hashable {
        var bug: Int
        var lights: Set<Int>
    }

    static let boards = [
        "*..*../....#./.#.#../@....*/....../....#.",
        "*.*..#/...#.#/..*#../....@./....../.#....",
        "@....*/....../...#../.*..#./#...../#..*..",
        "##..#./#..#../....*./*##@../...#../.....*",
        "...*.*/.#*.../.....#/....../..#.@./.#.#..",
        "..**#*/.#..../..#.../...#../.#..#*/..@...",
        "*...../..*.../.@.#../#...#./...##./..*.*.",
        "..#*../....../.*..../#.*.../..#..#/#..@.*",
        ".#..##/...*../#.*.../...#../*@.#../*.....",
        "...*../....##/....../...**@/##..../*.....",
        "#...*@/....../..*#../.#.##./...#*./..##.*",
        "*...../#..#../....../.#.*../.@..../.*#**.",
        "*.##../.@..../.....*/.....*/...*##/.#*.#.",
        "*##.../...##@/#...../....**/##*#../...#*.",
        "....*#/##..../....*./*##..@/*..##./*#....",
        "*...#./.*..../.#..*./...#../..#.*#/.@*...",
        ".##..*/...#../#...**/.*#.##/@..#.*/#.....",
        ".*..#./....#./....#*/#*..../#.#*.*/*.#.@#",
        "*@...#/....**/###..*/#*...#/.....#/*#....",
        ".#*.../*#.@../.....*/#*.*.#/..##../*...#.",
        "..*.../.#...*/..*.##/...#*./@...#./.*#..*",
        "*.#.../..#.../.@..../#..*#*/*..##./.#.**#",
        ".....*/.*##**/##*..#/#.#.../.....*/.@...#",
        "..#..*/..*.##/...#../#..*../*...#*/...@*.",
    ]
    static var today: Int { Int(Date.now.timeIntervalSince1970 / 86400) }
    let day: Int?
    let level: Int
    let walls: Set<Int>
    let total: Int
    private(set) var position: Position
    private var history: [(Position, Direction)] = []
    var moves: Int { history.count }
    var cleared: Bool { position.lights.isEmpty }
    var save: String { String(day ?? level) + "/" + history.map { String($0.1.rawValue) }.joined() }

    init(level: Int = 0, day: Int? = nil) {
        self.day = day
        let index = day.map { ($0 % Self.boards.count) * 7 % Self.boards.count } ?? level
        self.level = Self.boards.indices.contains(index) ? index : 0
        var cells = Array(Self.boards[self.level].filter { $0 != "/" })
        // Cycle through all eight grid symmetries without changing the optimal route length.
        if let day {
            let variant = (day / Self.boards.count) % 8
            if variant >= 4 { cells = (0..<36).map { cells[$0 / 6 * 6 + 5 - $0 % 6] } }
            for _ in 0..<(variant & 3) {
                cells = (0..<36).map { cells[(5 - $0 % 6) * 6 + $0 / 6] }
            }
        }
        walls = Set(cells.indices.filter { cells[$0] == "#" })
        position = Position(bug: cells.firstIndex(of: "@")!, lights: Set(cells.indices.filter { cells[$0] == "*" }))
        total = position.lights.count
    }

    init(saved: String, day: Int? = nil) {
        let parts = saved.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        let id = parts.first.flatMap { Int($0) }
        self.init(level: id ?? 0, day: day)
        guard parts.count == 2, id == (day ?? level) else { return }
        for digit in parts[1] {
            guard let n = digit.wholeNumberValue, let direction = Direction(rawValue: n) else { break }
            slide(direction)
        }
    }

    private func destination(_ from: Position, _ direction: Direction) -> Position {
        var next = from
        while true {
            let i = next.bug
            let target: Int
            switch direction {
            case .left: target = i % 6 == 0 ? -1 : i - 1
            case .right: target = i % 6 == 5 ? -1 : i + 1
            case .up: target = i - 6
            case .down: target = i + 6
            }
            guard (0..<36).contains(target), !walls.contains(target) else { return next }
            next.bug = target
            next.lights.remove(target)
        }
    }

    mutating func slide(_ direction: Direction) {
        guard !cleared else { return }
        let next = destination(position, direction)
        guard next != position else { return }
        history.append((position, direction))
        position = next
    }

    mutating func undo() {
        if let previous = history.popLast() { position = previous.0 }
    }

    // Breadth-first search gives both par and a helpful next move after a detour.
    func solution() -> [Direction] {
        var queue: [(Position, [Direction])] = [(position, [])]
        var seen: Set = [position]
        var i = 0
        while i < queue.count {
            let (state, path) = queue[i]
            if state.lights.isEmpty { return path }
            for direction in Direction.allCases {
                let next = destination(state, direction)
                if seen.insert(next).inserted { queue.append((next, path + [direction])) }
            }
            i += 1
        }
        return []
    }
}

struct GlowStreak: Codable {
    var lastDay: Int?
    var count = 0
    var best = 0

    mutating func finish(day: Int, moves: Int) {
        if lastDay == day {
            best = min(best, moves)
        } else if lastDay == nil || day > (lastDay ?? day) {
            count = lastDay == day - 1 ? count + 1 : 1
            lastDay = day
            best = moves
        }
    }

    func current(on day: Int) -> Int {
        lastDay == day || lastDay == day - 1 ? count : 0
    }
}
