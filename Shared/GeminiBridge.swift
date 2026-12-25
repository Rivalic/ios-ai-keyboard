import Foundation

enum BridgeMode: String, Codable, CaseIterable {
    case demo, paid
    var label: String { self == .demo ? "Free demo • fictional text only" : "Paid Gemini API project" }
}

/// Endpoints and credentials are inseparable. Decoded data is validated even if
/// it came from Keychain: Codable must not bypass the validating initializer.
struct BridgeConfiguration: Codable, Equatable {
    let endpoint: URL
    let token: String
    let mode: BridgeMode
    enum CodingKeys: String, CodingKey { case endpoint, token, mode }
    enum Invalid: Error { case setup }

    static func validatedEndpoint(_ address: String) -> URL? {
        // Only the bridge route; ASCII DNS host with no userinfo, query,
        // fragment, port, encoded path, backslash or whitespace ambiguity.
        let pattern = #"^https://(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?/api/write$"#
        guard address.utf8.count <= 300, address.utf8.allSatisfy({ $0 >= 33 && $0 <= 126 }),
              address.range(of: pattern, options: .regularExpression) != nil,
              let components = URLComponents(string: address), let host = components.host,
              host.utf8.count <= 253, let url = components.url, url.absoluteString == address
        else { return nil }
        return url
    }

    init?(address: String, token: String, mode: BridgeMode) {
        guard let endpoint = Self.validatedEndpoint(address),
              token.utf8.count == 43, token.utf8.allSatisfy({
                  (65...90).contains($0) || (97...122).contains($0) ||
                    (48...57).contains($0) || $0 == 45 || $0 == 95
              }) else { return nil }
        self.endpoint = endpoint; self.token = token; self.mode = mode
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let valid = try Self(address: c.decode(String.self, forKey: .endpoint),
                                   token: c.decode(String.self, forKey: .token),
                                   mode: c.decode(BridgeMode.self, forKey: .mode))
        else { throw Invalid.setup }
        self = valid
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(endpoint.absoluteString, forKey: .endpoint)
        try c.encode(token, forKey: .token)
        try c.encode(mode, forKey: .mode)
    }
}

struct BridgeTransfer: Codable {
    static let pasteType = "com.rivalic.aikeyboard.bridge-setup-v1"
    static let lifetime: TimeInterval = 60
    let version: Int
    let expires: Date
    let configuration: BridgeConfiguration

    init(_ config: BridgeConfiguration, now: Date = Date()) {
        version = 1; expires = now.addingTimeInterval(Self.lifetime); configuration = config
    }
    func valid(at now: Date = Date()) -> Bool {
        version == 1 && expires > now && expires.timeIntervalSince(now) <= Self.lifetime
    }
    static func read(_ data: Data, now: Date = Date()) -> Self? {
        guard data.count <= 1024, let value = try? JSONDecoder().decode(Self.self, from: data),
              value.valid(at: now) else { return nil }
        return value
    }
}
