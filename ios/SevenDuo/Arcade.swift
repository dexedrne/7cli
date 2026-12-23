import Foundation

enum Arcade: String, Identifiable, CaseIterable {
    case games, glow, saloon, radtap, radzombies, radpayne, shitbox, spidertag

    var id: Self { self }
    var title: String {
        switch self {
        case .games: "Arcade"
        case .glow: "Glowbug"
        case .saloon: "SALOON"
        case .radtap: "RADTAP"
        case .radzombies: "RadZombies"
        case .radpayne: "RadPayne"
        case .shitbox: "SHITBOX"
        case .spidertag: "SPIDERTAG"
        }
    }

    var url: URL? {
        switch self {
        case .games, .glow: nil
        case .saloon: URL(string: "https://saloon.cards/")
        default: URL(string: "https://\(rawValue).vyvanse.beer/")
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
    let level: Int
    let walls: Set<Int>
    let total: Int
    private(set) var position: Position
    private var history: [(Position, Direction)] = []
    var moves: Int { history.count }
    var cleared: Bool { position.lights.isEmpty }
    var save: String { String(level) + "/" + history.map { String($0.1.rawValue) }.joined() }

    init(level: Int = 0) {
        self.level = Self.boards.indices.contains(level) ? level : 0
        let cells = Array(Self.boards[self.level].filter { $0 != "/" })
        walls = Set(cells.indices.filter { cells[$0] == "#" })
        position = Position(bug: cells.firstIndex(of: "@")!, lights: Set(cells.indices.filter { cells[$0] == "*" }))
        total = position.lights.count
    }

    init(saved: String) {
        let parts = saved.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2, let level = Int(parts[0]), Self.boards.indices.contains(level) else {
            self.init()
            return
        }
        self.init(level: level)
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
