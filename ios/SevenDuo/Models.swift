import Foundation
import CoreGraphics

struct Login: Decodable, Identifiable {
    let code: String
    let secret: String
    let expiresIn: Int
    var id: String { code }

    // Never take a sign-in host from a response.
    var browserURL: URL {
        URL(string: "https://sevensevenseven.net/cli/auth")!
            .appending(queryItems: [.init(name: "code", value: code)])
    }
}

struct Account: Codable, Equatable {
    let cliToken: String
    let handle: String
}

struct Poll: Decodable {
    let status: String
    let cliToken: String?
    let handle: String?
}

struct Grant: Decodable {
    let token: String
    let until: Double?
    let cliToken: String?
}

struct Tag: Decodable, Hashable {
    let tag: String?
    let colour: String?
}

struct Locations: Decodable {
    let `where`: [String: [Tag]]
}

struct Author: Decodable, Equatable {
    let handle: String?
    let username: String?
}

struct Reaction: Decodable, Equatable {
    let emoji: String
    let count: Int
    let is_reacted: Bool?
    static let choices = ["😹", "🤍", "👍", "😮", "🔥"]
}

struct Media: Decodable, Equatable {
    let url: String?
    let thumbnail_url: String?
    let kind: String?

    var link: URL? {
        guard let raw = url ?? thumbnail_url,
              let result = URL(string: raw, relativeTo: URL(string: "https://www.remilia.net/"))?.absoluteURL,
              result.scheme == "https", result.host != nil,
              result.user == nil, result.password == nil else { return nil }
        return result
    }
}

struct Message: Decodable, Identifiable, Equatable {
    let id: String
    let handle: String
    let text: String
    let date: Date?
    let reply: String?
    let reactions: [Reaction]
    let media: [Media]

    enum Keys: CodingKey { case id, author, text, created_at, reply_to_id, reactions, media }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        func identifier(_ key: Keys) -> String? {
            if let string = try? box.decode(String.self, forKey: key) { return string }
            return (try? box.decode(UInt64.self, forKey: key)).map { String($0) }
        }
        guard let messageID = identifier(.id), !messageID.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .id, in: box, debugDescription: "Missing message ID")
        }
        id = messageID
        let author = try box.decodeIfPresent(Author.self, forKey: .author)
        handle = (author?.handle ?? author?.username ?? "unknown").lowercased()
        text = try box.decodeIfPresent(String.self, forKey: .text) ?? ""
        reply = identifier(.reply_to_id)
        reactions = (try box.decodeIfPresent([Reaction].self, forKey: .reactions) ?? []).filter { $0.count > 0 }
        media = try box.decodeIfPresent([Media].self, forKey: .media) ?? []
        let timestamp = try? box.decode(String.self, forKey: .created_at)
        if let number = (try? box.decode(Double.self, forKey: .created_at)) ?? timestamp.flatMap(Double.init) {
            date = Date(timeIntervalSince1970: number > 1e12 ? number / 1000 : number)
        } else if let timestamp {
            date = (try? Date(timestamp, strategy: .iso8601)) ??
                (try? Date(timestamp, strategy: .iso8601.time(includingFractionalSeconds: true)))
        } else {
            date = nil
        }
    }

    static func ordered(_ lhs: String, _ rhs: String) -> Bool {
        (lhs.count, lhs) < (rhs.count, rhs)
    }

    static func merged(_ old: [Message], with page: [Message], history: Bool = false) -> [Message] {
        var byID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        // Remove deleted messages only inside the server's most recent window.
        if !history, let first = page.map(\.id).min(by: ordered) {
            byID = byID.filter { ordered($0.key, first) }
        }
        for message in page { byID[message.id] = message }
        return byID.values.sorted { ordered($0.id, $1.id) }
    }
}

struct Page: Decodable {
    let messages: [Message]
    let has_more: Bool?
    let next_cursor: String?

    enum Keys: CodingKey { case messages, has_more, next_cursor }

    init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: Keys.self)
        messages = try box.decode([Message].self, forKey: .messages)
        has_more = try box.decodeIfPresent(Bool.self, forKey: .has_more)
        next_cursor = (try? box.decode(String.self, forKey: .next_cursor)) ??
            (try? box.decode(UInt64.self, forKey: .next_cursor)).map(String.init)
    }
}

enum ChatError: LocalizedError, Equatable {
    case http(Int), expired, storage, command, malformed

    var errorDescription: String? {
        switch self {
        case .expired: "Sign-in expired. Please sign in again."
        case .storage: "Unlock the phone to use your saved sign-in."
        case .http(403): "Access denied. Check your connection or account permissions."
        case .http(429): "Too many requests. Please wait a moment."
        case .http(let status): "Server returned \(status). Try again shortly."
        case .command: "Unknown command. Type /help to see available commands."
        case .malformed: "Unexpected response from the server."
        }
    }
}

func outgoingText(_ input: String) throws -> String {
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.hasPrefix("/") else { return trimmed }
    let pieces = trimmed.split(maxSplits: 1, whereSeparator: \.isWhitespace)
    let rest = pieces.count > 1 ? String(pieces[1]) : ""
    switch pieces[0].lowercased() {
    case "/flip": return "flips a coin: " + (Bool.random() ? "heads" : "tails")
    case "/roll":
        let max = min(1_000_000, Swift.max(2, Int(rest) ?? 100))
        return "rolls \(Int.random(in: 1...max)) (1-\(max))"
    case "/shrug": return (rest.isEmpty ? "" : rest + " ") + "¯\\_(ツ)_/¯"
    default: throw ChatError.command
    }
}

enum Mode: String, CaseIterable { case auto = "Auto", terminal = "Terminal", flex = "Flex", book = "Book" }

struct Panels {
    let mode: Mode
    let first: CGRect
    let second: CGRect

    init(_ size: CGSize, division: CGRect?, preference: Mode) {
        let bounds = CGRect(origin: .zero, size: size)
        var split = division
        var layout = preference
        if let division {
            layout = division.width > division.height ? .flex : .book
        } else if preference == .auto {
            layout = size.width >= 760 ? .book : .terminal
        }
        if layout == .book && (size.width >= 540 || division != nil) {
            let middle = size.width * (preference == .auto ? 0.60 : 0.5)
            split = split ?? CGRect(x: middle - 1, y: 0, width: 2, height: size.height)
            if let split {
                first = CGRect(x: 0, y: 0, width: max(0, split.minX), height: size.height)
                second = CGRect(x: split.maxX, y: 0, width: max(0, size.width - split.maxX), height: size.height)
                mode = layout
                return
            }
        }
        if layout == .flex {
            let gap = split ?? CGRect(x: 0, y: size.height / 2 - 20, width: size.width, height: 40)
            if gap.minY >= 100 && size.height - gap.maxY >= 58 {
                first = CGRect(x: 0, y: 0, width: size.width, height: gap.minY)
                second = CGRect(x: 0, y: gap.maxY, width: size.width, height: size.height - gap.maxY)
                mode = .flex
                return
            }
            if gap.minY >= 100 {
                first = CGRect(x: 0, y: 0, width: size.width, height: min(size.height, gap.minY))
                second = .zero
                mode = .terminal
                return
            }
        }
        first = bounds
        second = .zero
        mode = .terminal
    }
}
