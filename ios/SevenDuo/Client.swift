import Foundation
import Security

enum SecureAccount {
    private static var key: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "quest.dexedrne.sevenduo",
         kSecAttrAccount as String: "777"]
    }

    static func read() throws -> Account? {
        var request = key
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = value as? Data else { throw ChatError.storage }
        return try JSONDecoder().decode(Account.self, from: data)
    }

    static func save(_ account: Account?) throws {
        guard let account else {
            let status = SecItemDelete(key as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw ChatError.storage }
            return
        }
        let attributes: [String: Any] = [
            kSecValueData as String: try JSONEncoder().encode(account),
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        var status = SecItemUpdate(key as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(key.merging(attributes) { _, new in new } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw ChatError.storage }
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class Client {
    private let transport: URLSession
    private var bearer: (token: String, expiry: Date)?
    private var sessionID = UUID()
    private var renewing: Task<String, Error>?
    private(set) var account: Account?
    private let persist: (Account?) throws -> Void

    init(config: URLSessionConfiguration = .ephemeral, persist: @escaping (Account?) throws -> Void = SecureAccount.save) {
        config.urlCache = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 12
        transport = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        self.persist = persist
    }

    func restore() throws { account = try SecureAccount.read() }

    func setAccount(_ value: Account?) throws {
        try persist(value)
        sessionID = UUID()
        renewing?.cancel()
        renewing = nil
        bearer = nil
        account = value
    }

    private func request(_ url: URL, _ body: [String: Any]?, _ token: String?) async throws -> Data {
        var req = URLRequest(url: url)
        req.setValue("7cli/0.3.3 (iOS)", forHTTPHeaderField: "User-Agent")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token { req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, response) = try await transport.data(for: req)
        guard let code = (response as? HTTPURLResponse)?.statusCode else { throw ChatError.malformed }
        guard 200..<300 ~= code else { throw ChatError.http(code) }
        return data
    }

    @discardableResult
    func hub(_ path: String, _ body: [String: Any] = [:], token: String? = nil) async throws -> Data {
        let url = URL(string: "https://sevensevenseven.net")!.appending(path: path)
        return try await request(url, body, token)
    }

    private func access() async throws -> String {
        guard let current = account else { throw ChatError.expired }
        if let bearer, bearer.expiry.timeIntervalSinceNow > 60 { return bearer.token }
        if let renewing { return try await renewing.value }
        let task = Task<String, Error> {
            defer { if !Task.isCancelled { renewing = nil } }
            do {
                // Presence is managed separately, never as a side effect of refreshing a token.
                let data = try await hub("cli/token", ["silent": true], token: current.cliToken)
                try Task.checkCancellation()
                let grant = try JSONDecoder().decode(Grant.self, from: data)
                guard !grant.token.isEmpty else { throw ChatError.malformed }
                if let rotated = grant.cliToken, rotated != current.cliToken, !rotated.isEmpty {
                    let replacement = Account(cliToken: rotated, handle: current.handle)
                    try persist(replacement)
                    account = replacement
                }
                let expiry = grant.until.map { Date(timeIntervalSince1970: $0 / 1000) }
                bearer = (grant.token, expiry ?? Date().addingTimeInterval(240))
                return grant.token
            } catch ChatError.http(401) {
                try Task.checkCancellation()
                try persist(nil)
                account = nil
                throw ChatError.expired
            }
        }
        renewing = task
        return try await task.value
    }

    @discardableResult
    func chat(body: [String: Any]? = nil, before: String? = nil, reactionID: String? = nil) async throws -> Data {
        var url = URL(string: "https://www.remilia.net/api/v1/global-chat/messages")!
        if let reactionID {
            guard !reactionID.isEmpty, reactionID.allSatisfy({ $0.isASCII && $0.isNumber }) else {
                throw ChatError.malformed
            }
            url.append(path: reactionID + "/reactions")
        } else if body == nil {
            url.append(queryItems: [URLQueryItem(name: "limit", value: "50")])
            if let before { url.append(queryItems: [URLQueryItem(name: "before", value: before)]) }
        }
        let id = sessionID
        for attempt in 0...1 {
            guard id == sessionID else { throw CancellationError() }
            let token = try await access()
            try Task.checkCancellation()
            guard id == sessionID else { throw CancellationError() }
            do {
                return try await request(url, body, token)
            } catch ChatError.http(401) where attempt == 0 {
                if bearer?.token == token { bearer = nil }
            }
        }
        throw ChatError.expired
    }

    func page(before: String? = nil) async throws -> Page {
        let data = try await chat(before: before)
        struct Wrapper: Decodable { let data: Page }
        if let wrapper = try? JSONDecoder().decode(Wrapper.self, from: data) { return wrapper.data }
        return try JSONDecoder().decode(Page.self, from: data)
    }
}
