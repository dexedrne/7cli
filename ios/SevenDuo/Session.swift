import Foundation
import Observation

@MainActor @Observable
final class Session {
    let client: Client
    var handle: String?
    var login: Login?
    var starting = false
    var demo = false
    var sharing = false
    var messages: [Message] = []
    var tags: [String: [Tag]] = [:]
    var error: String?
    var status: String?
    var draft = ""
    var reply: Message?
    var query = ""
    var showHelp = false
    var showWho = false
    var confirmLogout = false
    var working = false
    var cursor: String?
    private var accountID = UUID()
    private var mine = Set<String>()
    private var fetching = false
    private var nextTags = Date.distantPast

    init(client: Client = Client(), restore: Bool = true) {
        self.client = client
        if restore {
            do {
                try client.restore()
                handle = client.account?.handle
            } catch { self.error = error.localizedDescription }
        }
    }

    func start() async {
        guard !starting, handle == nil, login == nil else { return }
        starting = true
        defer { starting = false }
        error = nil
        do {
            let data = try await client.hub("cli/start")
            let ticket = try JSONDecoder().decode(Login.self, from: data)
            guard !ticket.code.isEmpty, !ticket.secret.isEmpty else { throw ChatError.malformed }
            login = ticket
        } catch { self.error = error.localizedDescription }
    }

    func poll(_ ticket: Login) async {
        let expiry = Date().addingTimeInterval(Double(min(600, ticket.expiresIn)))
        do {
            while Date() < expiry, login?.id == ticket.id {
                try await Task.sleep(for: .seconds(2))
                let data = try await client.hub("cli/poll", ["code": ticket.code, "secret": ticket.secret])
                try Task.checkCancellation()
                guard login?.id == ticket.id else { return }
                let result = try JSONDecoder().decode(Poll.self, from: data)
                if result.status == "expired" { break }
                if result.status == "ok" {
                    guard let token = result.cliToken, let user = result.handle,
                          !token.isEmpty, !user.isEmpty else { throw ChatError.malformed }
                    try client.setAccount(Account(cliToken: token, handle: user))
                    handle = user
                    login = nil
                    return
                }
            }
            throw ChatError.expired
        } catch {
            guard !Task.isCancelled, login?.id == ticket.id else { return }
            login = nil
            self.error = (error as? ChatError) == .http(404) ? ChatError.expired.localizedDescription : error.localizedDescription
        }
    }

    private func reset() {
        accountID = UUID()
        handle = nil
        demo = false
        sharing = false
        draft = ""
        query = ""
        reply = nil
        messages = []
        mine.removeAll()
        tags = [:]
        error = nil
        status = nil
        working = false
        fetching = false
        showHelp = false
        showWho = false
        cursor = nil
        nextTags = .distantPast
    }

    func logout() async {
        if demo { reset(); return }
        let token = client.account?.cliToken
        do {
            try client.setAccount(nil)
            reset()
            if let token {
                do { try await client.hub("cli/logout", token: token) }
                catch { self.error = "Signed out locally. Couldn’t confirm revocation with 777." }
            }
        } catch { self.error = error.localizedDescription }
    }

    func presence(_ active: Bool) async {
        guard !demo, let token = client.account?.cliToken else { return }
        do {
            try await client.hub(active ? "cli/ping" : "cli/leave", token: token)
        } catch {
            if !Task.isCancelled, handle != nil { self.error = "777 couldn’t confirm the presence change." }
        }
    }

    private func failed(_ issue: Error, polling: Bool = false) {
        if Task.isCancelled { return }
        if issue as? ChatError == .expired {
            reset()
            error = issue.localizedDescription
        } else if polling {
            status = issue.localizedDescription
        } else {
            error = issue.localizedDescription
        }
    }

    func follow() async {
        guard !demo, handle != nil else { return }
        let id = accountID
        while !Task.isCancelled, id == accountID {
            await refresh()
            guard !Task.isCancelled, id == accountID else { return }
            if nextTags < Date.now {
                nextTags = Date.now.addingTimeInterval(60)
                let handles = Set(messages.suffix(100).map(\.handle))
                if !handles.isEmpty,
                   let data = try? await client.hub("api/where", ["handles": Array(handles)]),
                   let locations = try? JSONDecoder().decode(Locations.self, from: data),
                   !Task.isCancelled, id == accountID {
                    tags = locations.where
                }
            }
            try? await Task.sleep(for: .seconds(status == nil ? 4 : 30))
        }
    }

    func refresh(older: Bool = false) async {
        guard !demo, handle != nil, !fetching else { return }
        if older && cursor == nil { error = "No earlier messages available."; return }
        let id = accountID
        fetching = true
        defer { if id == accountID { fetching = false } }
        do {
            let page = try await client.page(before: older ? cursor : nil)
            guard id == accountID, !Task.isCancelled else { return }
            if older || messages.isEmpty { cursor = page.has_more == false ? nil : page.next_cursor }
            var updated = Message.merged(messages, with: page.messages, history: older)
            if !older && updated.count > 500 {
                updated = Array(updated.suffix(500))
                cursor = updated.first?.id
            }
            if messages != updated { messages = updated }
            status = nil
        } catch {
            if id == accountID { failed(error, polling: !older) }
        }
    }

    func reacted(_ emoji: String, to message: Message) -> Bool {
        message.reactions.first(where: { $0.emoji == emoji })?.is_reacted ?? mine.contains(message.id + " " + emoji)
    }

    func react(_ emoji: String, to message: Message) async {
        guard !working else { return }
        if demo { error = "Preview only. No reaction sent."; return }
        let id = accountID
        working = true
        defer { if id == accountID { working = false } }
        let on = !reacted(emoji, to: message)
        do {
            try await client.chat(body: ["emoji": emoji, "is_reacted": on], reactionID: message.id)
            guard id == accountID else { return }
            let key = message.id + " " + emoji
            if on { mine.insert(key) } else { mine.remove(key) }
            if sharing, let token = client.account?.cliToken {
                _ = try? await client.hub("cli/react", ["id": message.id, "emoji": emoji, "on": on], token: token)
            }
            await refresh()
        } catch { if id == accountID { failed(error) } }
    }

    func submit() async {
        let line = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !working, !line.isEmpty, handle != nil else { return }
        error = nil
        let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
        let command = parts[0].lowercased()
        var rest = parts.count > 1 ? String(parts[1]) : ""
        var target = reply
        var body = line
        switch command {
        case "/help": showHelp = true
        case "/who": showWho = true
        case "/find": query = rest
        case "/older": await refresh(older: true)
        case "/logout": confirmLogout = true
        case "/presence":
            guard !demo, ["on", "off"].contains(rest) else { error = "Use /presence on or /presence off after sign-in."; return }
            sharing = rest == "on"
        default:
            if ["/r", "/reply", "/react"].contains(command) {
                if rest.hasPrefix("~") {
                    let args = rest.dropFirst().split(maxSplits: 1, whereSeparator: \.isWhitespace)
                    guard let name = args.first else { error = "Enter a handle."; return }
                    target = messages.last { $0.handle == name.lowercased() }
                    rest = args.count > 1 ? String(args[1]) : ""
                } else { target = target ?? messages.last }
                guard let target else { error = "No matching message loaded."; return }
                if command == "/react" {
                    let choices = Reaction.choices
                    if let n = Int(rest), (1...choices.count).contains(n) { rest = choices[n - 1] }
                    guard choices.contains(rest) else { error = "Use /react [~user] 1–5"; return }
                    await react(rest, to: target)
                    if error == nil, draft.trimmingCharacters(in: .whitespacesAndNewlines) == line { draft = "" }
                    return
                }
                if rest.isEmpty { reply = target; draft = ""; return }
                body = rest
            }
            let id = accountID
            working = true
            defer { if id == accountID { working = false } }
            do {
                var payload: [String: Any] = ["text": try outgoingText(body)]
                guard !demo else { error = "Preview only. No message sent."; return }
                if let target { payload["reply_to_id"] = target.id }
                try await client.chat(body: payload)
                guard id == accountID else { return }
                if draft.trimmingCharacters(in: .whitespacesAndNewlines) == line { draft = ""; reply = nil }
                query = ""
                await refresh()
            } catch { if id == accountID { failed(error) } }
            return
        }
        if draft.trimmingCharacters(in: .whitespacesAndNewlines) == line { draft = "" }
    }

    func preview() {
        guard handle == nil, login == nil, !starting else { return }
        let sample = """
        [{"id":"1","author":{"handle":"ribbon"},"text":"gm everybody"},
        {"id":"2","author":{"handle":"canal"},"text":"anyone playing saloon?"},
        {"id":"3","author":{"handle":"iris"},"text":"i have 3 chips left","reply_to_id":2},
        {"id":"4","author":{"handle":"canal"},"text":"plenty"},
        {"id":"5","author":{"handle":"cobalt"},"text":"going for wave 20 if anyone wants in","reactions":[{"emoji":"🔥","count":3}]},
        {"id":"6","author":{"handle":"ribbon"},"text":"give me a sec"},
        {"id":"7","author":{"handle":"guest"},"text":"playing on the train rn"},
        {"id":"8","author":{"handle":"iris"},"text":"what stop?","reply_to_id":"7"},
        {"id":"9","author":{"handle":"guest"},"text":"just passed canal"},
        {"id":"10","author":{"handle":"cobalt"},"text":"wave 19..."},
        {"id":"11","author":{"handle":"ribbon"},"text":"DON’T MOVE"},
        {"id":"12","author":{"handle":"cobalt"},"text":"made it","reactions":[{"emoji":"😹","count":2},{"emoji":"🤍","count":4}]},
        {"id":"13","author":{"handle":"canal"},"text":"table is still open btw"},
        {"id":"14","author":{"handle":"iris"},"text":"still got those 3 chips","reply_to_id":"13"},
        {"id":"15","author":{"handle":"ribbon"},"text":"deal me in"}]
        """
        do {
            messages = try JSONDecoder().decode([Message].self, from: Data(sample.utf8))
            tags = ["guest": [Tag(tag: "7CLI", colour: "#63de83")],
                    "cobalt": [Tag(tag: "RADZ", colour: "#ff7f98")],
                    "canal": [Tag(tag: "SALOON", colour: "#ffc86a")]]
            demo = true
            error = nil
            handle = "guest"
        } catch { self.error = error.localizedDescription }
    }
}
