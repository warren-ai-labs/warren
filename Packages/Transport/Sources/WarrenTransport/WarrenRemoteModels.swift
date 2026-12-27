import Foundation
import WarrenDomain

/// Sessions shared by native Relay pairing and the WebSocket client. Besides
/// preserving the HttpOnly refresh cookie, waiting for connectivity avoids
/// turning a short Wi‑Fi handoff into a tight reconnect loop on iOS. A
/// loopback endpoint is the exception: its connectivity is never temporarily
/// unavailable, so a refused connection must fail immediately instead of
/// being suspended until the handshake deadline. The sessions still use
/// Foundation's normal proxy and TLS policy; no certificate or proxy bypass is
/// installed here.
public enum WarrenRemoteNetworking {
    /// Session for Relay and non-loopback endpoints, where the network path can
    /// genuinely disappear for a while (for example a Wi‑Fi handoff).
    public static let session: URLSession = makeSession(waitsForConnectivity: true)

    /// Session for loopback endpoints (the local daemon and SSH tunnels). A
    /// refused loopback connection means the listener is down; waiting for
    /// connectivity would suspend the WebSocket handshake even after the
    /// listener returns, which showed up as a false "Migrating runtime
    /// sessions…" spinner during a Ghostline handoff.
    public static let loopbackSession: URLSession = makeSession(waitsForConnectivity: false)

    /// Hard deadline for the authenticated welcome on the shared session. It
    /// must tolerate DNS, TLS, and proxy negotiation on mobile networks.
    public static let defaultWelcomeTimeout: Duration = .seconds(30)

    /// Hard deadline for the authenticated welcome on a loopback endpoint.
    /// There is no DNS, TLS, or proxy step, so a welcome that has not arrived
    /// within a few seconds means the listener is gone and the caller should
    /// retry rather than keep the startup spinner running.
    public static let loopbackWelcomeTimeout: Duration = .seconds(3)

    /// Returns the session that matches the endpoint's network path.
    public static func session(for configuration: WarrenRemoteEndpointConfiguration) -> URLSession {
        isLoopback(configuration) ? loopbackSession : session
    }

    /// Returns the welcome deadline that matches the endpoint's network path.
    public static func welcomeTimeout(for configuration: WarrenRemoteEndpointConfiguration) -> Duration {
        isLoopback(configuration) ? loopbackWelcomeTimeout : defaultWelcomeTimeout
    }

    /// A Relay endpoint always uses a remote path. Direct and SSH endpoints are
    /// loopback only when their host is local, which also covers the ephemeral
    /// port an SSH tunnel binds on the client machine.
    public static func isLoopback(_ configuration: WarrenRemoteEndpointConfiguration) -> Bool {
        guard !configuration.isRelay,
              let host = URLComponents(string: configuration.url)?.host else {
            return false
        }
        return isLoopbackHost(host)
    }

    public static func isLoopbackHost(_ host: String) -> Bool {
        let normalized = host
            .trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
            .lowercased()
        return normalized == "localhost"
            || normalized == "::1"
            || normalized.hasPrefix("127.")
    }

    private static func makeSession(waitsForConnectivity: Bool) -> URLSession {
        let configuration = URLSessionConfiguration.default
        configuration.waitsForConnectivity = waitsForConnectivity
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 24 * 60 * 60
        configuration.httpShouldSetCookies = true
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpCookieStorage = HTTPCookieStorage.shared
        return URLSession(configuration: configuration)
    }
}

/// The endpoint description used by native clients.
///
/// `type` is kept as a string because the shared endpoint catalog is consumed
/// by the desktop client. A `daemon` endpoint talks to Headless directly; a `relay` endpoint
/// uses the host-scoped Relay WebSocket path and reads its routing identity
/// from `relayHostID`. Callers should load `token` from a Keychain-backed store
/// on mobile instead of persisting it in UserDefaults. The desktop client
/// keeps its historical file-backed token in its own adapter.
public struct WarrenRemoteEndpointConfiguration: Codable, Hashable, Identifiable, Sendable {
    public let name: String
    public let url: String
    public let token: String
    public let ssh: String?
    public let sshRemote: String?
    public let type: String
    /// The Host's own identity as reported by its `/healthz` payload. Direct
    /// routes use it to prove that a discovered address still belongs to the
    /// same Host before promoting it to the active path.
    public let hostID: String?
    /// The Relay's host record id. Relay routes carry it in `/h/{id}/...` and
    /// the Relay rejects the socket unless it matches the capability's
    /// `host_id`. It is a separate identity from `hostID`: Relay assigns it
    /// when the Host enrolls, and only the Relay's exchange/refresh reply can
    /// be treated as authoritative for it.
    public let relayHostID: String?
    public let routeID: String?
    /// Stable native-client identity used when a Relay capability is bound to
    /// a device. It is non-secret and persisted with the endpoint metadata so
    /// reconnects do not manufacture a new Relay client on every socket.
    public let clientID: String?
    public let refreshToken: String?  // OAuth2 refresh token for Relay
    public let directURL: String?
    public let relayURL: String?
    public let routePreference: String? // "auto", "direct", "relay"
    /// When enabled, LAN discovery may promote a healthy direct candidate to
    /// the active route. Discovery and path health remain visible while this
    /// is false; only the active endpoint is kept unchanged.
    public let lanAutoRoutingEnabled: Bool

    /// Returns a copy with a rotated Relay capability. Native clients use
    /// this when restoring a persisted endpoint after an app reinstall.
    public func withTokens(token: String, refreshToken: String?) -> Self {
        Self(name: name, url: url, token: token, ssh: ssh, sshRemote: sshRemote,
             type: type, hostID: hostID, relayHostID: relayHostID, routeID: routeID,
             clientID: clientID, refreshToken: refreshToken,
             directURL: directURL, relayURL: relayURL, routePreference: routePreference,
             lanAutoRoutingEnabled: lanAutoRoutingEnabled)
    }

    public func withActiveRoute(url: String, type: String, token: String) -> Self {
        Self(name: name, url: url, token: token, ssh: ssh, sshRemote: sshRemote,
             type: type, hostID: hostID, relayHostID: relayHostID, routeID: routeID,
             clientID: clientID, refreshToken: refreshToken,
             directURL: directURL, relayURL: relayURL, routePreference: routePreference,
             lanAutoRoutingEnabled: lanAutoRoutingEnabled)
    }

    /// Whether both describe the same Host and route, whatever credentials
    /// they carry. A Relay refresh rewrites the stored tokens while the
    /// connection that rotated them is healthy; treating that as a new
    /// endpoint tore the connection down just after it came back.
    public func hasSameRoute(as other: Self) -> Bool {
        withTokens(token: "", refreshToken: nil) == other.withTokens(token: "", refreshToken: nil)
    }

    public func withClientID(_ clientID: String?) -> Self {
        Self(name: name, url: url, token: token, ssh: ssh, sshRemote: sshRemote,
             type: type, hostID: hostID, relayHostID: relayHostID, routeID: routeID,
             clientID: clientID, refreshToken: refreshToken,
             directURL: directURL, relayURL: relayURL, routePreference: routePreference,
             lanAutoRoutingEnabled: lanAutoRoutingEnabled)
    }

    public func withRouteDetails(
        directURL: String? = nil,
        relayURL: String? = nil,
        routePreference: String? = nil,
        hostID: String? = nil,
        relayHostID: String? = nil,
        lanAutoRoutingEnabled: Bool? = nil
    ) -> Self {
        Self(name: name, url: url, token: token, ssh: ssh, sshRemote: sshRemote,
             type: type, hostID: hostID ?? self.hostID,
             relayHostID: relayHostID ?? self.relayHostID, routeID: routeID,
             clientID: clientID, refreshToken: refreshToken,
             directURL: directURL ?? self.directURL,
             relayURL: relayURL ?? self.relayURL,
             routePreference: routePreference ?? self.routePreference,
             lanAutoRoutingEnabled: lanAutoRoutingEnabled ?? self.lanAutoRoutingEnabled)
    }
    
    public init(
        name: String,
        url: String,
        token: String = "",
        ssh: String? = nil,
        sshRemote: String? = nil,
        type: String = "daemon",
        hostID: String? = nil,
        relayHostID: String? = nil,
        routeID: String? = nil,
        clientID: String? = nil,
        refreshToken: String? = nil,
        directURL: String? = nil,
        relayURL: String? = nil,
        routePreference: String? = nil,
        lanAutoRoutingEnabled: Bool = false
    ) {
        self.name = name
        self.url = url
        self.token = token
        self.ssh = ssh
        self.sshRemote = sshRemote
        self.type = type
        self.hostID = hostID
        self.relayHostID = relayHostID
        self.routeID = routeID
        self.clientID = clientID
        self.refreshToken = refreshToken
        self.directURL = directURL
        self.relayURL = relayURL
        self.routePreference = routePreference
        self.lanAutoRoutingEnabled = lanAutoRoutingEnabled
    }

    public var id: String { name }

    public var isRelay: Bool {
        type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "relay"
    }

    public var effectiveDirectURL: String? {
        // A remote (Bolthole) endpoint's `url` is its relay; Bolthole picks
        // LAN or relay itself, so it exposes no separate routes here.
        if isRemote { return nil }
        return directURL ?? (!isRelay ? url : nil)
    }

    public var effectiveRelayURL: String? {
        if isRemote { return nil }
        return relayURL ?? (isRelay ? url : nil)
    }

    public var hasBothRoutes: Bool {
        effectiveDirectURL != nil && effectiveRelayURL != nil
    }

    /// Converts the configured endpoint to the WebSocket URL exposed by
    /// Headless, either directly or through the host-scoped Relay route.
    public var webSocketURL: URL? {
        guard var components = URLComponents(string: url) else { return nil }
        switch components.scheme?.lowercased() {
        case "http": components.scheme = "ws"
        case "https": components.scheme = "wss"
        case "ws", "wss": break
        default: return nil
        }
        if isRelay {
            guard let hostID = effectiveRelayHostID else { return nil }
            components.path = relayPath(components.path, hostID: hostID, endpoint: "v1/client/connect")
        } else {
            components.path = "/v1/ws"
        }
        components.query = nil
        components.fragment = nil
        return components.url
    }

    /// The HTTP URL of the Warren Browser viewer page for one Session.
    ///
    /// The Host token rides in the fragment, exactly as it does for the web
    /// client: a fragment is never sent to a server, so the viewer page can read
    /// it and put it on its own WebSocket without the token appearing in a
    /// request line, a log, or a referrer.
    public func browserViewerURL(sessionID: String) -> URL? {
        guard var components = URLComponents(string: url) else { return nil }
        switch components.scheme?.lowercased() {
        case "ws": components.scheme = "http"
        case "wss": components.scheme = "https"
        case "http", "https": break
        default: return nil
        }
        components.queryItems = [URLQueryItem(name: "session", value: sessionID)]
        if isRelay {
            // A Relay serves the viewer at its host-scoped route and nowhere
            // else. Returning the unscoped path would hand back a URL that
            // 404s, which is worse than returning nil: the region shows its
            // empty state and says the Host is unreachable, instead of loading
            // a web view pointed at a route that does not exist.
            guard let hostID = effectiveRelayHostID else { return nil }
            components.path = relayPath(components.path, hostID: hostID, endpoint: "v1/browser/view")
        } else {
            components.path = "/v1/browser/view"
        }
        components.fragment = "t=\(token)"
        return components.url
    }
    public var relaySessionRefreshURL: URL? {
        relaySessionURL(endpoint: "v1/session/refresh")
    }

    /// The host-scoped endpoint used to register an ActivityKit push token.
    /// Registration is separate from the WebSocket so Relay can deliver a
    /// Live Activity update while this client and its app process are asleep.
    public var relayLiveActivityRegistrationURL: URL? {
        relaySessionURL(endpoint: "v1/live-activities")
    }

    /// The Relay host record id used to build host-scoped Relay routes. A direct
    /// route has no Relay identity at all, so this stays `nil` rather than
    /// exposing the Host's own id.
    public var effectiveRelayHostID: String? {
        guard isRelay else { return nil }
        return normalized(relayHostID)
    }

    private func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty || trimmed.contains("/") || trimmed.contains("\\") ? nil : trimmed
    }

    private func relaySessionURL(endpoint: String) -> URL? {
        guard isRelay,
              let hostID = effectiveRelayHostID,
              var components = URLComponents(string: url) else { return nil }
        switch components.scheme?.lowercased() {
        case "ws": components.scheme = "http"
        case "wss": components.scheme = "https"
        case "http", "https": break
        default: return nil
        }
        components.path = relayPath(components.path, hostID: hostID, endpoint: endpoint)
        components.query = nil
        components.fragment = nil
        return components.url
    }

    private func relayPath(_ existingPath: String, hostID: String, endpoint: String) -> String {
        let prefix = existingPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let hostPath = "/h/\(hostID)/\(endpoint)"
        return prefix.isEmpty ? hostPath : "/\(prefix)\(hostPath)"
    }

    private enum CodingKeys: String, CodingKey {
        case name, url, token, ssh, sshRemote, type
        case hostID = "host_id"
        case relayHostID = "relay_host_id"
        case routeID = "route_id"
        case clientID = "client_id"
        case refreshToken = "refresh_token"
        case directURL = "direct_url"
        case relayURL = "relay_url"
        case routePreference = "route_preference"
        case lanAutoRoutingEnabled = "lan_auto_routing_enabled"
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            name: try values.decode(String.self, forKey: .name),
            url: try values.decode(String.self, forKey: .url),
            token: try values.decodeIfPresent(String.self, forKey: .token) ?? "",
            ssh: try values.decodeIfPresent(String.self, forKey: .ssh),
            sshRemote: try values.decodeIfPresent(String.self, forKey: .sshRemote),
            type: try values.decodeIfPresent(String.self, forKey: .type) ?? "daemon",
            hostID: try values.decodeIfPresent(String.self, forKey: .hostID),
            relayHostID: try values.decodeIfPresent(String.self, forKey: .relayHostID),
            routeID: try values.decodeIfPresent(String.self, forKey: .routeID),
            clientID: try values.decodeIfPresent(String.self, forKey: .clientID),
            refreshToken: try values.decodeIfPresent(String.self, forKey: .refreshToken),
            directURL: try values.decodeIfPresent(String.self, forKey: .directURL),
            relayURL: try values.decodeIfPresent(String.self, forKey: .relayURL),
            routePreference: try values.decodeIfPresent(String.self, forKey: .routePreference),
            lanAutoRoutingEnabled: try values.decodeIfPresent(Bool.self, forKey: .lanAutoRoutingEnabled) ?? false
        )
    }
}

/// The result of exchanging a shareable Relay pairing ticket. The access
/// capability is intentionally short-lived and belongs in memory/Keychain;
/// Relay remains the authority for refresh rotation. The ticket itself stays
/// valid for the Relay's configured sharing window so multiple devices can
/// exchange the same QR/link.
public struct WarrenRelaySessionExchange: Codable, Equatable, Hashable, Sendable {
    public let hostID: String
    public let accessToken: String
    public let refreshToken: String?
    public let expiresIn: Int?
    /// The name the Host last reported to Relay. Older Relays leave it out.
    public let hostName: String?

    public init(
        hostID: String,
        accessToken: String,
        refreshToken: String? = nil,
        expiresIn: Int? = nil,
        hostName: String? = nil
    ) {
        self.hostID = hostID
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.hostName = hostName
    }

    private enum CodingKeys: String, CodingKey {
        case hostID = "host_id"
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case hostName = "host_name"
    }
}

public struct WarrenRelayPairing: Codable, Equatable, Hashable, Sendable {
    public let relayURL: String
    /// Opaque client-facing invite ID. The link never exposes the Host ID; the
    /// Relay resolves the invite during exchange and returns the scoped Host
    /// identity in the response.
    public let inviteID: String

    public init(relayURL: String, inviteID: String) {
        self.relayURL = relayURL
        self.inviteID = inviteID
    }
}

public enum WarrenRelayPairingError: Error, Equatable, Sendable, LocalizedError {
    case invalidURL
    case missingInviteID
    case unsupportedScheme
    case exchangeFailed(String)
    case invalidExchangeResponse
    /// Relay no longer accepts the invite: it expired, or the Host made a new
    /// one or reset its pairing.
    case inviteExpired
    case rateLimited

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "The Relay pairing link is invalid."
        case .missingInviteID: return "The Relay pairing link does not identify an invite."
        case .unsupportedScheme: return "Relay pairing requires an HTTP(S) link."
        case .exchangeFailed(let message): return "Relay pairing failed: \(message)"
        case .invalidExchangeResponse: return "Relay returned an invalid pairing response."
        case .inviteExpired: return "This pairing code is no longer valid. Show a new one on your computer and scan it again."
        case .rateLimited: return "Too many pairing attempts. Wait a minute and try again."
        }
    }
}

/// QR/paste pairing support lives in Transport so iOS and future native
/// clients share the same URL parsing and HTTPS exchange rules.
public enum WarrenRelayPairingClient {
    public static func parse(_ url: URL) throws -> WarrenRelayPairing {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              components.host != nil else {
            throw WarrenRelayPairingError.invalidURL
        }
        guard ["http", "https", "ws", "wss"].contains(scheme) else {
            throw WarrenRelayPairingError.unsupportedScheme
        }

        // Relay pairing links are opaque: /<optional-prefix>/invite/<invite-id>/.
        let path = components.path
        let pathParts = path.split(separator: "/", omittingEmptySubsequences: true)
        guard let markerIndex = pathParts.lastIndex(where: { $0 == "invite" }),
              markerIndex + 1 < pathParts.count,
              markerIndex + 2 == pathParts.count else {
            throw WarrenRelayPairingError.missingInviteID
        }
        let inviteID = String(pathParts[markerIndex + 1])
        guard Self.validInviteID(inviteID) else {
            throw WarrenRelayPairingError.missingInviteID
        }

        var relay = components
        relay.scheme = scheme == "ws" ? "http" : (scheme == "wss" ? "https" : scheme)
        let prefixParts = pathParts[..<markerIndex]
        relay.path = prefixParts.isEmpty ? "" : "/" + prefixParts.joined(separator: "/")
        relay.query = nil
        relay.fragment = nil
        guard let relayURL = relay.url, relayURL.host != nil else {
            throw WarrenRelayPairingError.invalidURL
        }
        return WarrenRelayPairing(
            relayURL: relayURL.absoluteString,
            inviteID: inviteID
        )
    }

    private static func validInviteID(_ value: String) -> Bool {
        let bytes = Array(value.utf8)
        guard !bytes.isEmpty, bytes.count <= 128 else { return false }
        return bytes.allSatisfy { byte in
            (byte >= 48 && byte <= 57)
                || (byte >= 65 && byte <= 90)
                || (byte >= 97 && byte <= 122)
                || byte == 45
                || byte == 95
        }
    }

    public static func exchange(
        _ pairing: WarrenRelayPairing,
        urlSession: URLSession = WarrenRemoteNetworking.session,
        clientID: String? = nil
    ) async throws -> WarrenRelaySessionExchange {
        guard var components = URLComponents(string: pairing.relayURL),
              let scheme = components.scheme?.lowercased(),
              components.host != nil else {
            throw WarrenRelayPairingError.invalidURL
        }
        switch scheme {
        case "ws": components.scheme = "http"
        case "wss": components.scheme = "https"
        case "http", "https": break
        default: throw WarrenRelayPairingError.unsupportedScheme
        }
        let prefix = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard Self.validInviteID(pairing.inviteID) else {
            throw WarrenRelayPairingError.missingInviteID
        }
        let path = "/invite/\(pairing.inviteID)/v1/session/exchange"
        components.path = prefix.isEmpty ? path : "/\(prefix)\(path)"
        components.query = nil
        components.fragment = nil
        guard let url = components.url else { throw WarrenRelayPairingError.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The invite travels in the path. Relay decodes this body strictly, so
        // repeating it here fails the exchange with "invalid request".
        var body: [String: String] = [:]
        if let clientID, !clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            body["client_id"] = clientID
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw WarrenRelayPairingError.exchangeFailed("invalid server response")
        }
        guard (200..<300).contains(http.statusCode) else {
            switch http.statusCode {
            case 401, 404, 410: throw WarrenRelayPairingError.inviteExpired
            case 429: throw WarrenRelayPairingError.rateLimited
            default: break
            }
            let detail = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WarrenRelayPairingError.exchangeFailed(detail?.isEmpty == false ? detail! : "HTTP \(http.statusCode)")
        }
        guard let value = try? JSONDecoder().decode(WarrenRelaySessionExchange.self, from: data),
              !value.hostID.isEmpty,
              !value.accessToken.isEmpty else {
            throw WarrenRelayPairingError.invalidExchangeResponse
        }
        return value
    }
}

/// A Host resource snapshot. IDs intentionally remain strings: a remote Host
/// may use IDs from a future implementation that are not UUIDs.
public struct WarrenRemoteRoster: Codable, Equatable, Hashable, Sendable {
    public struct Host: Codable, Equatable, Hashable, Sendable {
        public let id: String
        public let name: String
        public let user: String?
        public let os: String?
        public let version: String?

        public init(id: String, name: String, user: String? = nil, os: String? = nil, version: String? = nil) {
            self.id = id
            self.name = name
            self.user = user
            self.os = os
            self.version = version
        }
    }

    public struct Task: Codable, Equatable, Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let source: String?
        public let externalID: String?
        public let url: String?
        public let creationRequestID: String?
        public let creationRequestHash: String?
        public let pinned: Bool
        public let order: Int
        public let createdAt: String?

        public init(
            id: String,
            name: String,
            source: String? = nil,
            externalID: String? = nil,
            url: String? = nil,
            creationRequestID: String? = nil,
            creationRequestHash: String? = nil,
            pinned: Bool = false,
            order: Int = 0,
            createdAt: String? = nil
        ) {
            self.id = id
            self.name = name
            self.source = source
            self.externalID = externalID
            self.url = url
            self.creationRequestID = creationRequestID
            self.creationRequestHash = creationRequestHash
            self.pinned = pinned
            self.order = order
            self.createdAt = createdAt
        }

        private enum CodingKeys: String, CodingKey {
            case id, name, source
            case externalID = "externalID"
            case url
            case creationRequestID = "creationRequestId"
            case creationRequestHash = "creationRequestHash"
            case pinned, order, createdAt
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            name = try values.decodeIfPresent(String.self, forKey: .name) ?? id
            source = try values.decodeIfPresent(String.self, forKey: .source)
            externalID = try values.decodeIfPresent(String.self, forKey: .externalID)
            url = try values.decodeIfPresent(String.self, forKey: .url)
            creationRequestID = try values.decodeIfPresent(String.self, forKey: .creationRequestID)
            creationRequestHash = try values.decodeIfPresent(String.self, forKey: .creationRequestHash)
            pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
            order = try values.decodeIfPresent(Int.self, forKey: .order) ?? 0
            createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        }
    }

    public struct Project: Codable, Equatable, Hashable, Sendable, Identifiable {
        public let id: String
        public let name: String
        public let path: String
        public let setupScript: String?
        public let autoImportGitWorktrees: Bool
        public let pinned: Bool
        public let order: Int
        public let activeSince: String?

        public init(
            id: String,
            name: String,
            path: String,
            setupScript: String? = nil,
            autoImportGitWorktrees: Bool = false,
            pinned: Bool = false,
            order: Int = 0,
            activeSince: String? = nil
        ) {
            self.id = id
            self.name = name
            self.path = path
            self.setupScript = setupScript
            self.autoImportGitWorktrees = autoImportGitWorktrees
            self.pinned = pinned
            self.order = order
            self.activeSince = activeSince
        }

        private enum CodingKeys: String, CodingKey {
            case id, name, path, setupScript, autoImportGitWorktrees, pinned, order, activeSince
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            name = try values.decodeIfPresent(String.self, forKey: .name) ?? id
            path = try values.decodeIfPresent(String.self, forKey: .path) ?? ""
            setupScript = try values.decodeIfPresent(String.self, forKey: .setupScript)
            autoImportGitWorktrees = try values.decodeIfPresent(Bool.self, forKey: .autoImportGitWorktrees) ?? false
            pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
            order = try values.decodeIfPresent(Int.self, forKey: .order) ?? 0
            activeSince = try values.decodeIfPresent(String.self, forKey: .activeSince)
        }
    }

    public struct Workspace: Codable, Equatable, Hashable, Sendable, Identifiable {
        public let id: String
        public let projectID: String
        public let taskID: String?
        public let name: String
        public let path: String
        public let branch: String?
        public let kind: String?
        public let managedWorktree: Bool
        public let worktreeLocked: Bool
        public let pinned: Bool
        public let order: Int
        public let mergeState: String?
        public let createdAt: String?
        public let lastActivityAt: String?

        public init(
            id: String,
            projectID: String,
            taskID: String? = nil,
            name: String,
            path: String,
            branch: String? = nil,
            kind: String? = nil,
            managedWorktree: Bool = false,
            worktreeLocked: Bool = false,
            pinned: Bool = false,
            order: Int = 0,
            mergeState: String? = nil,
            createdAt: String? = nil,
            lastActivityAt: String? = nil
        ) {
            self.id = id
            self.projectID = projectID
            self.taskID = taskID
            self.name = name
            self.path = path
            self.branch = branch
            self.kind = kind
            self.managedWorktree = managedWorktree
            self.worktreeLocked = worktreeLocked
            self.pinned = pinned
            self.order = order
            self.mergeState = mergeState
            self.createdAt = createdAt
            self.lastActivityAt = lastActivityAt
        }

        private enum CodingKeys: String, CodingKey {
            case id
            case projectID = "project"
            case taskID = "task"
            case name, path, branch, kind, managedWorktree, worktreeLocked, pinned, order, mergeState
            case createdAt, lastActivityAt
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            projectID = try values.decodeIfPresent(String.self, forKey: .projectID) ?? ""
            taskID = try values.decodeIfPresent(String.self, forKey: .taskID)
            name = try values.decodeIfPresent(String.self, forKey: .name) ?? id
            path = try values.decodeIfPresent(String.self, forKey: .path) ?? ""
            branch = try values.decodeIfPresent(String.self, forKey: .branch)
            kind = try values.decodeIfPresent(String.self, forKey: .kind)
            managedWorktree = try values.decodeIfPresent(Bool.self, forKey: .managedWorktree) ?? false
            worktreeLocked = try values.decodeIfPresent(Bool.self, forKey: .worktreeLocked) ?? false
            pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
            order = try values.decodeIfPresent(Int.self, forKey: .order) ?? 0
            mergeState = try values.decodeIfPresent(String.self, forKey: .mergeState)
            createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
            lastActivityAt = try values.decodeIfPresent(String.self, forKey: .lastActivityAt)
        }
    }

    /// One whole-screen arrangement of running Sessions. The Host owns it, so any
    /// client reads the same shape and several arrangements can coexist in one
    /// Workspace. Pane order is preorder leaf order.
    ///
    /// The wire shape is flat: a leaf carries `paneId`/`sessionId`, a split
    /// carries `axis`/`ratio`/`first`/`second`. `paneId` is optional on the way
    /// in because pane identity belongs to the Host, which assigns one for a
    /// pane a client is creating.
    public indirect enum PaneNode: Codable, Equatable, Hashable, Sendable {
        case leaf(paneID: String?, sessionID: String)
        case split(axis: String, ratio: Double, first: PaneNode, second: PaneNode)

        public var paneID: String? {
            switch self {
            case .leaf(let paneID, _): return paneID
            case .split: return nil
            }
        }

        public var sessionID: String? {
            switch self {
            case .leaf(_, let sessionID): return sessionID
            case .split: return nil
            }
        }

        /// Leaves in preorder: the order a client renders and numbers panes in.
        public var leaves: [PaneNode] {
            switch self {
            case .leaf: return [self]
            case .split(_, _, let first, let second): return first.leaves + second.leaves
            }
        }

        public var paneCount: Int { leaves.count }

        /// The number of splits, which is what the group mark draws.
        public var splitCount: Int {
            switch self {
            case .leaf: return 0
            case .split(_, _, let first, let second): return 1 + first.splitCount + second.splitCount
            }
        }

        public func paneIndex(forSession sessionID: String) -> Int? {
            leaves.firstIndex { $0.sessionID == sessionID }.map { $0 + 1 }
        }

        enum CodingKeys: String, CodingKey {
            case paneId, sessionId, axis, ratio, first, second
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            if let axis = try values.decodeIfPresent(String.self, forKey: .axis), !axis.isEmpty {
                self = .split(
                    axis: axis,
                    ratio: try values.decodeIfPresent(Double.self, forKey: .ratio) ?? 0.5,
                    first: try values.decode(PaneNode.self, forKey: .first),
                    second: try values.decode(PaneNode.self, forKey: .second)
                )
                return
            }
            let sessionID = try values.decodeIfPresent(String.self, forKey: .sessionId) ?? ""
            self = .leaf(
                paneID: try values.decodeIfPresent(String.self, forKey: .paneId),
                sessionID: sessionID
            )
        }

        public func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .leaf(let paneID, let sessionID):
                try values.encodeIfPresent(paneID, forKey: .paneId)
                try values.encode(sessionID, forKey: .sessionId)
            case .split(let axis, let ratio, let firstChild, let secondChild):
                try values.encode(axis, forKey: .axis)
                try values.encode(ratio, forKey: .ratio)
                try values.encode(firstChild, forKey: .first)
                try values.encode(secondChild, forKey: .second)
            }
        }

        /// Replaces one session's pane, keeping pane identity and geometry, which
        /// is what a client does before it offers a local edit.
        public func replacingSession(_ sessionID: String, with replacement: String) -> PaneNode? {
            switch self {
            case .leaf(let paneID, let existing):
                guard existing == sessionID else { return nil }
                return .leaf(paneID: paneID, sessionID: replacement)
            case .split(let axis, let ratio, let first, let second):
                if let updated = first.replacingSession(sessionID, with: replacement) {
                    return .split(axis: axis, ratio: ratio, first: updated, second: second)
                }
                if let updated = second.replacingSession(sessionID, with: replacement) {
                    return .split(axis: axis, ratio: ratio, first: first, second: updated)
                }
                return nil
            }
        }
    }

    public struct PaneGroup: Codable, Equatable, Hashable, Sendable, Identifiable {
        public let id: String
        public let workspace: String?
        public let name: String?
        public let order: Int
        public let tree: PaneNode
        /// The compare-and-swap token for `pane-group.update`. A rename or a
        /// reorder is not a tree change and leaves it alone.
        public let revision: UInt64
        public let createdAt: String?
        public let updatedAt: String?

        public init(
            id: String,
            workspace: String? = nil,
            name: String? = nil,
            order: Int = 0,
            tree: PaneNode,
            revision: UInt64 = 0,
            createdAt: String? = nil,
            updatedAt: String? = nil
        ) {
            self.id = id
            self.workspace = workspace
            self.name = name
            self.order = order
            self.tree = tree
            self.revision = revision
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }

        private enum CodingKeys: String, CodingKey {
            case id, workspace, name, order, tree, revision, createdAt, updatedAt
        }

        /// The Host omits an empty name, a zero order, and a zero revision, so
        /// every optional-shaped field is decoded with a default rather than
        /// required. A delta upsert is a partial record in the same way a
        /// Session upsert is.
        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            workspace = try values.decodeIfPresent(String.self, forKey: .workspace)
            name = try values.decodeIfPresent(String.self, forKey: .name)
            order = try values.decodeIfPresent(Int.self, forKey: .order) ?? 0
            tree = try values.decode(PaneNode.self, forKey: .tree)
            revision = try values.decodeIfPresent(UInt64.self, forKey: .revision) ?? 0
            createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
            updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt)
        }

        /// The Workspace that owns the arrangement.
        public var ownerID: String { workspace ?? "" }

        public var paneCount: Int { tree.paneCount }

        public func paneIndex(forSession sessionID: String) -> Int? {
            tree.paneIndex(forSession: sessionID)
        }
    }

    /// A Host-owned terminal session. Every Session belongs to a Workspace.
    public struct Session: Codable, Equatable, Hashable, Sendable, Identifiable {
        public let id: String
        public let workspaceID: String?
        public let title: String
        public let customTitle: String?
        /// The Host's one-line account of the last completed turn, when it
        /// asked a model for one. Absent on a Host with no title endpoint.
        public let resultSentence: String?
        /// Whether the Host can name this Session from its conversation on
        /// request now. Absent on a Host that cannot, which is also what an
        /// older Host reports.
        public let titleRegeneratable: Bool?
        public let kind: String
        public let agentProvider: String?
        public let agentHandler: String?
        public let command: String?
        public var commandLine: String?
        public var process: String?
        public var directory: String?
        public var shell: ShellMetadata?
        public let runtime: String?
        public let runtimeKind: String?
        public let lifecycle: String
        public let epoch: UInt64?
        public let sequence: UInt64?
        public let pinned: Bool
        public let agentSessionID: String?
        public let agentExecutionID: String?
        public let transcriptPath: String?
        public let agentStatus: WarrenRemoteAgentStatus?
        public let programStatus: WarrenRemoteProgramStatus?
        public let agentTurn: WarrenRemoteAgentTurn?
        /// Effective optional capabilities for this Session. `nil` means an
        /// older Host omitted the field; an empty array is an explicit
        /// capability denial.
        public let agentCapabilities: [String]?
        public let createdAt: String?
        public let endedAt: String?
        /// Why an ended Session's runtime ended. Absent on a running Session and
        /// on a Host that predates the field, which reads as `unknown`.
        public let endReason: String?
        /// The ended Session whose Agent conversation this one continued. It is
        /// what lets a client keep one Tab for a conversation across a resume.
        public let resumedFrom: String?

        public init(
            id: String,
            workspaceID: String? = nil,
            title: String = "",
            customTitle: String? = nil,
            resultSentence: String? = nil,
            titleRegeneratable: Bool? = nil,
            kind: String = "shell",
            agentProvider: String? = nil,
            agentHandler: String? = nil,
            command: String? = nil,
            commandLine: String? = nil,
            process: String? = nil,
            directory: String? = nil,
            shell: ShellMetadata? = nil,
            runtime: String? = nil,
            runtimeKind: String? = nil,
            lifecycle: String = "running",
            epoch: UInt64? = nil,
            sequence: UInt64? = nil,
            pinned: Bool = false,
            agentSessionID: String? = nil,
            agentExecutionID: String? = nil,
            transcriptPath: String? = nil,
            agentStatus: WarrenRemoteAgentStatus? = nil,
            programStatus: WarrenRemoteProgramStatus? = nil,
            agentTurn: WarrenRemoteAgentTurn? = nil,
            agentCapabilities: [String]? = nil,
            createdAt: String? = nil,
            endedAt: String? = nil,
            endReason: String? = nil,
            resumedFrom: String? = nil
        ) {
            self.id = id
            self.workspaceID = workspaceID
            self.title = title
            self.customTitle = customTitle
            self.resultSentence = resultSentence
            self.titleRegeneratable = titleRegeneratable
            self.kind = kind
            self.agentProvider = agentProvider
            self.agentHandler = agentHandler
            self.command = command
            self.commandLine = commandLine
            self.process = process
            self.directory = directory
            self.shell = shell
            self.runtime = runtime
            self.runtimeKind = runtimeKind
            self.lifecycle = lifecycle
            self.epoch = epoch
            self.sequence = sequence
            self.pinned = pinned
            self.agentSessionID = agentSessionID
            self.agentExecutionID = agentExecutionID
            self.transcriptPath = transcriptPath
            self.agentStatus = agentStatus
            self.programStatus = programStatus
            self.agentTurn = agentTurn
            self.agentCapabilities = agentCapabilities
            self.createdAt = createdAt
            self.endedAt = endedAt
            self.endReason = endReason
            self.resumedFrom = resumedFrom
        }

        public var displayTitle: String {
            let custom = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return custom.isEmpty ? title : custom
        }

        public var isRunning: Bool { lifecycle == "running" }

        /// Agent activity belongs only to Sessions backed by a Warren Agent.
        /// Dedicated Agent Sessions identify their provider by kind, while a
        /// shell can become Agent-backed after Warren records its binding.
        /// An ACP Session: an Agent driven over the Agent Client Protocol
        /// with no terminal. Its only surface is the Conversation view.
        public var isConversation: Bool {
            runtimeKind?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "acp"
                || agentHandler?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "acp"
        }

        public var isAgentBacked: Bool {
            if let agentProvider,
               !agentProvider.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               !["shell", "custom"].contains(agentProvider.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
                return true
            }
            if let agentSessionID,
               !agentSessionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            if let agentHandler,
               !agentHandler.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            switch kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "codex", "claude", "claude-code", "antigravity", "agy", "opencode", "open-code", "pi", "qoder", "trae":
                return true
            default:
                break
            }
            if let cmd = command?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                let firstWord = cmd.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? cmd
                switch firstWord {
                case "codex", "claude", "claude-code", "opencode", "open-code", "pi", "qoder", "agy", "antigravity", "trae", "trae-cli":
                    return true
                default:
                    break
                }
            }
            if let proc = process?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                let firstWord = proc.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? proc
                switch firstWord {
                case "codex", "claude", "claude-code", "opencode", "open-code", "pi", "qoder", "agy", "antigravity", "trae", "trae-cli":
                    return true
                default:
                    break
                }
            }
            return false
        }

        public func supportsAgentCapability(_ capability: String) -> Bool {
            guard let agentCapabilities else {
                // Compatibility with Hosts predating Session-level fields is
                // handled by the connection-level capability handshake.
                return true
            }
            return agentCapabilities.contains(capability)
        }

        private enum CodingKeys: String, CodingKey {
            case id
            case workspaceID = "workspace"
            case title, customTitle, resultSentence, titleRegeneratable, kind, agentProvider, agentHandler, command, commandLine, process, directory, shell, runtime, runtimeKind
            case lifecycle, epoch, sequence, pinned
            case agentSessionID = "agentSessionId"
            case agentExecutionID = "agentExecutionId"
            case transcriptPath, agentStatus, programStatus, agentTurn, agentCapabilities, createdAt, endedAt
            case endReason, resumedFrom
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            id = try values.decode(String.self, forKey: .id)
            workspaceID = try values.decodeIfPresent(String.self, forKey: .workspaceID)
            title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
            customTitle = try values.decodeIfPresent(String.self, forKey: .customTitle)
            resultSentence = try values.decodeIfPresent(String.self, forKey: .resultSentence)
            titleRegeneratable = try values.decodeIfPresent(Bool.self, forKey: .titleRegeneratable)
            kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? "shell"
            agentProvider = try values.decodeIfPresent(String.self, forKey: .agentProvider)
            agentHandler = try values.decodeIfPresent(String.self, forKey: .agentHandler)
            command = try values.decodeIfPresent(String.self, forKey: .command)
            commandLine = try values.decodeIfPresent(String.self, forKey: .commandLine)
            process = try values.decodeIfPresent(String.self, forKey: .process)
            directory = try values.decodeIfPresent(String.self, forKey: .directory)
            shell = try values.decodeIfPresent(ShellMetadata.self, forKey: .shell)
            runtime = try values.decodeIfPresent(String.self, forKey: .runtime)
            runtimeKind = try values.decodeIfPresent(String.self, forKey: .runtimeKind)
            lifecycle = try values.decodeIfPresent(String.self, forKey: .lifecycle) ?? "running"
            epoch = try values.decodeIfPresent(UInt64.self, forKey: .epoch)
            sequence = try values.decodeIfPresent(UInt64.self, forKey: .sequence)
            pinned = try values.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
            agentSessionID = try values.decodeIfPresent(String.self, forKey: .agentSessionID)
            agentExecutionID = try values.decodeIfPresent(String.self, forKey: .agentExecutionID)
            transcriptPath = try values.decodeIfPresent(String.self, forKey: .transcriptPath)
            agentStatus = try values.decodeIfPresent(WarrenRemoteAgentStatus.self, forKey: .agentStatus)
            programStatus = try values.decodeIfPresent(WarrenRemoteProgramStatus.self, forKey: .programStatus)
            agentTurn = try values.decodeIfPresent(WarrenRemoteAgentTurn.self, forKey: .agentTurn)
            agentCapabilities = try values.decodeIfPresent([String].self, forKey: .agentCapabilities)
            createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
            endedAt = try values.decodeIfPresent(String.self, forKey: .endedAt)
            endReason = try values.decodeIfPresent(String.self, forKey: .endReason)
            resumedFrom = try values.decodeIfPresent(String.self, forKey: .resumedFrom)
        }
    }

    public struct WorktreeCandidate: Codable, Equatable, Hashable, Sendable {
        public let path: String
        public let name: String
        public let branch: String?
        public let locked: Bool
        public let imported: Bool
        public let workspaceID: String?

        public init(path: String, name: String, branch: String? = nil, locked: Bool = false, imported: Bool = false, workspaceID: String? = nil) {
            self.path = path
            self.name = name
            self.branch = branch
            self.locked = locked
            self.imported = imported
            self.workspaceID = workspaceID
        }

        private enum CodingKeys: String, CodingKey {
            case path, name, branch, locked, imported
            case workspaceID = "workspace"
        }
    }

    public struct EntityChanges<Value: Codable & Sendable>: Codable, Equatable, Hashable, Sendable where Value: Equatable & Hashable {
        public let upsert: [Value]
        public let remove: [String]
        public let order: [String]?

        public init(upsert: [Value] = [], remove: [String] = [], order: [String]? = nil) {
            self.upsert = upsert
            self.remove = remove
            self.order = order
        }

        private enum CodingKeys: String, CodingKey { case upsert, remove, order }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            upsert = try values.decodeIfPresent([Value].self, forKey: .upsert) ?? []
            remove = try values.decodeIfPresent([String].self, forKey: .remove) ?? []
            order = try values.decodeIfPresent([String].self, forKey: .order)
        }

        public func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(upsert, forKey: .upsert)
            try values.encode(remove, forKey: .remove)
            try values.encodeIfPresent(order, forKey: .order)
        }
    }

    /// The OSC 133 semantic prompt state of a shell Session. Every field is
    /// reported live by the Host and is never persisted. A `nil` Session
    /// `shell` means the shell never emitted a marker, so no part of the state
    /// is known.
    public struct ShellMetadata: Codable, Equatable, Hashable, Sendable {
        public let atPrompt: Bool
        public let runningCommand: String?
        public let startedAt: String?
        public let lastCommand: String?
        public let lastExitCode: Int?
        public let lastExitAt: String?
        public let lastDurationMs: Int64?

        public init(
            atPrompt: Bool = false,
            runningCommand: String? = nil,
            startedAt: String? = nil,
            lastCommand: String? = nil,
            lastExitCode: Int? = nil,
            lastExitAt: String? = nil,
            lastDurationMs: Int64? = nil
        ) {
            self.atPrompt = atPrompt
            self.runningCommand = runningCommand
            self.startedAt = startedAt
            self.lastCommand = lastCommand
            self.lastExitCode = lastExitCode
            self.lastExitAt = lastExitAt
            self.lastDurationMs = lastDurationMs
        }
    }

    /// One Session's high-frequency foreground metadata, projected separately
    /// so a directory change does not retransmit the whole Session entity.
    public struct SessionMetadata: Codable, Equatable, Hashable, Sendable {
        public let id: String
        public let process: String?
        public let commandLine: String?
        public let directory: String?
        public let shell: ShellMetadata?

        public init(
            id: String,
            process: String? = nil,
            commandLine: String? = nil,
            directory: String? = nil,
            shell: ShellMetadata? = nil
        ) {
            self.id = id
            self.process = process
            self.commandLine = commandLine
            self.directory = directory
            self.shell = shell
        }
    }

    /// Upsert-only metadata diff. An omitted field means empty, not unchanged.
    public struct SessionMetadataChanges: Codable, Equatable, Hashable, Sendable {
        public let upsert: [SessionMetadata]

        public init(upsert: [SessionMetadata] = []) {
            self.upsert = upsert
        }

        private enum CodingKeys: String, CodingKey {
            case upsert
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            upsert = try values.decodeIfPresent([SessionMetadata].self, forKey: .upsert) ?? []
        }

        public func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(upsert, forKey: .upsert)
        }
    }

    public struct Delta: Codable, Equatable, Hashable, Sendable {
        public let baseRevision: UInt64
        public let revision: UInt64
        public let host: Host?
        public let tasks: EntityChanges<Task>?
        public let projects: EntityChanges<Project>?
        public let workspaces: EntityChanges<Workspace>?
        public let paneGroups: EntityChanges<PaneGroup>?
        public let sessions: EntityChanges<Session>?
        public let sessionMetadata: SessionMetadataChanges?

        public init(
            baseRevision: UInt64,
            revision: UInt64,
            host: Host? = nil,
            tasks: EntityChanges<Task>? = nil,
            projects: EntityChanges<Project>? = nil,
            workspaces: EntityChanges<Workspace>? = nil,
            paneGroups: EntityChanges<PaneGroup>? = nil,
            sessions: EntityChanges<Session>? = nil,
            sessionMetadata: SessionMetadataChanges? = nil
        ) {
            self.baseRevision = baseRevision
            self.revision = revision
            self.host = host
            self.tasks = tasks
            self.projects = projects
            self.workspaces = workspaces
            self.paneGroups = paneGroups
            self.sessions = sessions
            self.sessionMetadata = sessionMetadata
        }

        private enum CodingKeys: String, CodingKey {
            case baseRevision, revision, host, tasks, projects, workspaces
            case paneGroups
            case sessions
            case sessionMetadata
        }

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            baseRevision = try values.decode(UInt64.self, forKey: .baseRevision)
            revision = try values.decode(UInt64.self, forKey: .revision)
            host = try values.decodeIfPresent(Host.self, forKey: .host)
            tasks = try values.decodeIfPresent(EntityChanges<Task>.self, forKey: .tasks)
            projects = try values.decodeIfPresent(EntityChanges<Project>.self, forKey: .projects)
            workspaces = try values.decodeIfPresent(EntityChanges<Workspace>.self, forKey: .workspaces)
            paneGroups = try values.decodeIfPresent(EntityChanges<PaneGroup>.self, forKey: .paneGroups)
            sessions = try values.decodeIfPresent(EntityChanges<Session>.self, forKey: .sessions)
            sessionMetadata = try values.decodeIfPresent(SessionMetadataChanges.self, forKey: .sessionMetadata)
        }

        public func encode(to encoder: Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encode(baseRevision, forKey: .baseRevision)
            try values.encode(revision, forKey: .revision)
            try values.encodeIfPresent(host, forKey: .host)
            try values.encodeIfPresent(tasks, forKey: .tasks)
            try values.encodeIfPresent(projects, forKey: .projects)
            try values.encodeIfPresent(workspaces, forKey: .workspaces)
            try values.encodeIfPresent(paneGroups, forKey: .paneGroups)
            try values.encodeIfPresent(sessions, forKey: .sessions)
            try values.encodeIfPresent(sessionMetadata, forKey: .sessionMetadata)
        }
    }

    public struct StreamMessage: Decodable, Sendable {
        public let type: String
        public let state: WarrenRemoteRoster?
        public let delta: Delta?

        public init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            type = try values.decode(String.self, forKey: .type)
            state = try values.decodeIfPresent(WarrenRemoteRoster.self, forKey: .state)
            delta = type == "roster.delta" ? try Delta(from: decoder) : nil
        }

        private enum CodingKeys: String, CodingKey {
            case type = "t"
            case state
        }
    }

    public let schema: Int?
    public let revision: UInt64?
    public let host: Host
    public let tasks: [Task]
    public let projects: [Project]
    public let workspaces: [Workspace]
    public let paneGroups: [PaneGroup]
    public let sessions: [Session]

    public init(
        schema: Int? = nil,
        revision: UInt64? = nil,
        host: Host,
        tasks: [Task] = [],
        projects: [Project] = [],
        workspaces: [Workspace] = [],
        paneGroups: [PaneGroup] = [],
        sessions: [Session] = []
    ) {
        self.schema = schema
        self.revision = revision
        self.host = host
        self.tasks = tasks
        self.projects = projects
        self.workspaces = workspaces
        self.paneGroups = paneGroups
        self.sessions = sessions
    }

    private enum CodingKeys: String, CodingKey {
        case schema, revision, host, tasks, projects, workspaces, paneGroups, sessions
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schema = try values.decodeIfPresent(Int.self, forKey: .schema)
        revision = try values.decodeIfPresent(UInt64.self, forKey: .revision)
        host = try values.decode(Host.self, forKey: .host)
        tasks = try values.decodeIfPresent([Task].self, forKey: .tasks) ?? []
        projects = try values.decodeIfPresent([Project].self, forKey: .projects) ?? []
        workspaces = try values.decodeIfPresent([Workspace].self, forKey: .workspaces) ?? []
        paneGroups = try values.decodeIfPresent([PaneGroup].self, forKey: .paneGroups) ?? []
        sessions = try values.decodeIfPresent([Session].self, forKey: .sessions) ?? []
    }

    public func applying(_ delta: Delta) -> WarrenRemoteRoster? {
        guard let revision, revision == delta.baseRevision, delta.revision > delta.baseRevision else {
            return nil
        }
        return WarrenRemoteRoster(
            schema: schema,
            revision: delta.revision,
            host: delta.host ?? host,
            tasks: Self.applying(tasks, changes: delta.tasks, id: \.id),
            projects: Self.applying(projects, changes: delta.projects, id: \.id),
            workspaces: Self.applying(workspaces, changes: delta.workspaces, id: \.id),
            paneGroups: Self.applying(paneGroups, changes: delta.paneGroups, id: \.id),
            sessions: Self.applying(
                Self.applyingMetadata(sessions, changes: delta.sessionMetadata),
                changes: delta.sessions,
                id: \.id
            )
        )
    }

    // Metadata travels separately from the Session entity, so it is applied
    // first and then any entity upsert overrides it with the full record.
    private static func applyingMetadata(
        _ current: [Session],
        changes: SessionMetadataChanges?
    ) -> [Session] {
        guard let changes, !changes.upsert.isEmpty else { return current }
        var byID: [String: SessionMetadata] = [:]
        for change in changes.upsert {
            byID[change.id] = change
        }
        return current.map { session in
            guard let change = byID[session.id] else { return session }
            var updated = session
            updated.process = change.process
            updated.commandLine = change.commandLine
            updated.directory = change.directory
            updated.shell = change.shell
            return updated
        }
    }

    private static func applying<Value: Codable & Sendable & Equatable>(
        _ current: [Value],
        changes: EntityChanges<Value>?,
        id: (Value) -> String
    ) -> [Value] {
        guard let changes else { return current }
        var byID = Dictionary(uniqueKeysWithValues: current.map { (id($0), $0) })
        for value in changes.upsert { byID[id(value)] = value }
        for valueID in changes.remove { byID.removeValue(forKey: valueID) }

        var result: [Value] = []
        var emitted = Set<String>()
        if let order = changes.order {
            for valueID in order {
                guard let value = byID[valueID], emitted.insert(valueID).inserted else { continue }
                result.append(value)
            }
        }
        for value in current {
            let valueID = id(value)
            guard let latest = byID[valueID], emitted.insert(valueID).inserted else { continue }
            result.append(latest)
        }
        for value in changes.upsert {
            let valueID = id(value)
            guard let latest = byID[valueID], emitted.insert(valueID).inserted else { continue }
            result.append(latest)
        }
        return result
    }
}

// Top-level aliases keep call sites concise while retaining the roster's
// explicit hierarchy in its Codable representation.
public typealias WarrenRemoteHost = WarrenRemoteRoster.Host
public typealias WarrenRemoteTask = WarrenRemoteRoster.Task
public typealias WarrenRemoteProject = WarrenRemoteRoster.Project
public typealias WarrenRemoteWorkspace = WarrenRemoteRoster.Workspace
public typealias WarrenRemoteSession = WarrenRemoteRoster.Session

/// Result returned by `workspace.create`. The Host embeds the created
/// workspace fields at the top level together with the side-effect flags.
public struct WarrenRemoteWorkspaceCreateResult: Codable, Equatable, Hashable, Sendable {
    public let workspace: WarrenRemoteRoster.Workspace
    public let created: Bool
    public let gitWorktree: Bool

    public init(
        workspace: WarrenRemoteRoster.Workspace,
        created: Bool = false,
        gitWorktree: Bool = false
    ) {
        self.workspace = workspace
        self.created = created
        self.gitWorktree = gitWorktree
    }

    public init(from decoder: Decoder) throws {
        workspace = try WarrenRemoteRoster.Workspace(from: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        created = try values.decodeIfPresent(Bool.self, forKey: .created) ?? false
        gitWorktree = try values.decodeIfPresent(Bool.self, forKey: .gitWorktree) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        try workspace.encode(to: encoder)
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(created, forKey: .created)
        try values.encode(gitWorktree, forKey: .gitWorktree)
    }

    private enum CodingKeys: String, CodingKey {
        case created
        case gitWorktree = "gitWorktree"
    }
}

/// A JSON value used for provider-specific Agent tool input without leaking
/// `Any` through a Sendable API.
public enum WarrenRemoteJSONValue: Codable, Equatable, Hashable, Sendable {
    case null
    case boolean(Bool)
    case number(Double)
    case string(String)
    case array([WarrenRemoteJSONValue])
    case object([String: WarrenRemoteJSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .boolean(value); return }
        if let value = try? container.decode(Double.self) { self = .number(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([WarrenRemoteJSONValue].self) { self = .array(value); return }
        self = .object(try container.decode([String: WarrenRemoteJSONValue].self))
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .boolean(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }

    public func clipped(limit: Int = 4096) -> WarrenRemoteJSONValue {
        guard limit > 0 else { return self }
        switch self {
        case .string(let str):
            if str.count > limit {
                let index = str.index(str.startIndex, offsetBy: limit)
                return .string(String(str[..<index]) + "…")
            }
            return self
        case .array(let arr):
            return .array(arr.map { $0.clipped(limit: limit) })
        case .object(let obj):
            return .object(obj.mapValues { $0.clipped(limit: limit) })
        default:
            return self
        }
    }
}

public enum WarrenRemoteAgentActivity: String, Codable, CaseIterable, Sendable {
    case ready, working, blocked, failed, exited
    case unknown

    public init(rawValue: String) {
        switch rawValue {
        case "ready": self = .ready
        case "working": self = .working
        case "blocked": self = .blocked
        case "failed": self = .failed
        case "exited": self = .exited
        default: self = .unknown
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self.init(rawValue: value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue == "unknown" ? "unknown" : rawValue)
    }
}

public enum WarrenRemoteAgentAttentionKind: String, Codable, CaseIterable, Sendable {
    case input, approval
    case unknown

    public init(rawValue: String) {
        switch rawValue {
        case "input": self = .input
        case "approval": self = .approval
        default: self = .unknown
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self.init(rawValue: value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue == "unknown" ? "unknown" : rawValue)
    }
}

public struct WarrenRemoteAgentAttention: Codable, Equatable, Hashable, Sendable {
    public let kind: WarrenRemoteAgentAttentionKind
    public let reason: String
    public let requestID: String?
    public let since: String?

    public init(kind: WarrenRemoteAgentAttentionKind, reason: String, requestID: String? = nil, since: String? = nil) {
        self.kind = kind
        self.reason = reason
        self.requestID = requestID
        self.since = since
    }

    private enum CodingKeys: String, CodingKey {
        case kind, reason
        case requestID = "requestId"
        case since
    }
}

public struct WarrenRemoteAgentStatus: Codable, Equatable, Hashable, Sendable {
    public let activity: WarrenRemoteAgentActivity
    public let attention: WarrenRemoteAgentAttention?

    public init(activity: WarrenRemoteAgentActivity, attention: WarrenRemoteAgentAttention? = nil) {
        self.activity = activity
        self.attention = attention
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        activity = WarrenRemoteAgentActivity(
            rawValue: try values.decodeIfPresent(String.self, forKey: .activity) ?? "unknown"
        )
        attention = try values.decodeIfPresent(WarrenRemoteAgentAttention.self, forKey: .attention)
    }

    private enum CodingKeys: String, CodingKey { case activity, attention }
}

/// State a program self-reports under the Program Status Protocol (OSC 7501).
/// This describes the program in the terminal, not the Warren Session.
public enum WarrenRemoteProgramStatusState: String, Codable, CaseIterable, Sendable {
    case idle, working, done, blocked, error
    case unknown

    public init(rawValue: String) {
        switch rawValue {
        case "idle": self = .idle
        case "working": self = .working
        case "done": self = .done
        case "blocked": self = .blocked
        case "error": self = .error
        default: self = .unknown
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self.init(rawValue: value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue == "unknown" ? "unknown" : rawValue)
    }
}

/// One OSC 7501 record. Records form a tree by id; the root record has an
/// empty id.
public struct WarrenRemoteProgramStatusRecord: Codable, Equatable, Hashable, Sendable {
    public let id: String?
    public let state: WarrenRemoteProgramStatusState
    public let kind: String?
    public let app: String?
    public let title: String?
    public let message: String?
    public let progress: Int?

    public init(
        id: String? = nil,
        state: WarrenRemoteProgramStatusState,
        kind: String? = nil,
        app: String? = nil,
        title: String? = nil,
        message: String? = nil,
        progress: Int? = nil
    ) {
        self.id = id
        self.state = state
        self.kind = kind
        self.app = app
        self.title = title
        self.message = message
        self.progress = progress
    }
}

/// The live OSC 7501 projection of a Session's terminal. The top-level fields
/// summarize the record a client should surface first; `records` carries every
/// record for a client that renders the full set. It is never persisted.
public struct WarrenRemoteProgramStatus: Codable, Equatable, Hashable, Sendable {
    public let state: WarrenRemoteProgramStatusState
    public let kind: String?
    public let app: String?
    /// The root record's own label, which the protocol says is normally the
    /// window title. Separate from the summary, which may be a child record.
    public let title: String?
    public let message: String?
    public let progress: Int?
    public let records: [WarrenRemoteProgramStatusRecord]?

    public init(
        state: WarrenRemoteProgramStatusState,
        kind: String? = nil,
        app: String? = nil,
        title: String? = nil,
        message: String? = nil,
        progress: Int? = nil,
        records: [WarrenRemoteProgramStatusRecord]? = nil
    ) {
        self.state = state
        self.kind = kind
        self.app = app
        self.title = title
        self.message = message
        self.progress = progress
        self.records = records
    }
}

public enum WarrenRemoteAgentTurnStatus: String, Codable, Sendable {
    case idle, started, completed, failed, interrupted, cancelled, aborted
    case unknown

    public init(rawValue: String) {
        switch rawValue {
        case "idle": self = .idle
        case "started": self = .started
        case "completed": self = .completed
        case "failed": self = .failed
        case "interrupted": self = .interrupted
        case "cancelled": self = .cancelled
        case "aborted": self = .aborted
        default: self = .unknown
        }
    }

    public init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self.init(rawValue: value)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue == "unknown" ? "unknown" : rawValue)
    }
}

/// Capabilities understood by the Agent View transport. These values mirror
/// Headless's wire constants and intentionally remain plain strings so a
/// newer Host can add capabilities without making decoding fail.
public enum WarrenRemoteAgentCapability {
    public static let timeline = "agent-timeline-v1"
    public static let interactions = "agent-interactions-v1"
    public static let interrupt = "agent-interrupt-v1"
    public static let attachments = "agent-attachments-v1"
    public static let goals = "agent-goals-v1"
    /// The Session's agent publishes selectors (model, mode) in
    /// `config.updated` and accepts `agent.config.set`.
    public static let config = "agent-config-v1"
    /// One connection keeps an Agent stream for every Session it subscribes
    /// to. Connection-level, and opt-in: a client that assumes each subscribe
    /// replaces the last must not advertise it.
    public static let streams = "agent-streams-v1"
}

public enum WarrenRemoteCapability {
    /// Lets the client prove liveness all the way to the Host. A protocol-level
    /// WebSocket ping is answered by whatever terminates the socket — over
    /// Relay that is Relay itself — so without this a client can report a
    /// healthy connection while the Host is unreachable.
    public static let appHeartbeat = "app-heartbeat-v1"
    /// A user message echoed by the provider carries the commandId that sent it
    /// in `causedBy`. Host-wide rather than per-Session. Without it the only
    /// available correlation is comparing message text, which cannot tell two
    /// identical prompts apart.
    public static let agentCausation = "agent-causation-v1"
    /// The client acknowledges received terminal output with `session.ack`, so
    /// the Host keeps a bounded amount in flight instead of queueing whatever
    /// the PTY produces behind a slow link.
    public static let outputAck = "output-ack-v1"
    /// The Host reports the PTY grid at exact output positions: `attached`
    /// carries the size at its anchor and `resized` names the sequence from
    /// which output is produced for a new size. Only a client that lays its
    /// grid out from these reports may advertise it.
    public static let terminalSize = "terminal-size-v1"
}

public extension WarrenRemoteAgentEvent {
    /// Role and content as the canonical wire carries them. The canonical
    /// decoder leaves both in `payload`, while a projected row hoists them, so
    /// echo reconciliation reads either shape rather than requiring callers to
    /// project first.
    var canonicalRole: String {
        if let role, !role.isEmpty { return role.lowercased() }
        if case .string(let value)? = payload?["role"] { return value.lowercased() }
        return ""
    }

    var canonicalContent: String {
        if let content, !content.isEmpty { return content }
        if case .string(let value)? = payload?["content"] { return value }
        return ""
    }

    /// A completed user message, which is the only row an outgoing message can
    /// be reconciled against. A streaming delta is not yet the final text.
    var isEchoedUserMessage: Bool {
        guard canonicalRole == "user"
            || type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "user" else { return false }
        return type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "message.delta"
    }
}

/// Whether an echoed transcript line is the message that was sent.
///
/// A provider never lengthens user text, so a longer echo is a different
/// message: accepting a plain prefix in that direction would let "run" claim the
/// echo of "run the tests". Clipping is the one legitimate shortening and the
/// Host marks it with a trailing ellipsis.
public func agentEchoMatches(sent: String, echoed: String) -> Bool {
    let left = sent.trimmingCharacters(in: .whitespacesAndNewlines)
    let right = echoed.trimmingCharacters(in: .whitespacesAndNewlines)
    if right.isEmpty { return false }
    if left == right { return true }
    if right.hasSuffix("…") {
        let clipped = String(right.dropLast())
        return !clipped.isEmpty && left.hasPrefix(clipped)
    }
    return left.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        == right.split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
}

public struct WarrenRemoteAgentAttachmentRef: Codable, Equatable, Hashable, Sendable {
    public let attachmentID: String
    public let name: String?
    public let mime: String?
    public let size: Int64?

    public init(attachmentID: String, name: String? = nil, mime: String? = nil, size: Int64? = nil) {
        self.attachmentID = attachmentID
        self.name = name
        self.mime = mime
        self.size = size
    }

    private enum CodingKeys: String, CodingKey {
        case attachmentID = "attachmentId"
        case name, mime, size
    }
}








public struct WarrenRemoteAgentAttachmentPrepareResult: Codable, Equatable, Sendable {
    public let attachmentID: String
    public let uploadID: String
    public let chunkSize: Int
    public let expiresAt: String

    public init(
        attachmentID: String,
        uploadID: String,
        chunkSize: Int,
        expiresAt: String
    ) {
        self.attachmentID = attachmentID
        self.uploadID = uploadID
        self.chunkSize = chunkSize
        self.expiresAt = expiresAt
    }

    private enum CodingKeys: String, CodingKey {
        case attachmentID = "attachmentId"
        case uploadID = "uploadId"
        case chunkSize, expiresAt
    }
}




public struct WarrenRemoteAgentAttachmentResult: Codable, Equatable, Sendable {
    public let accepted: Bool
    public let attachmentID: String?
    public let uploadID: String?
    public let state: String?
    public let received: Int64?
    public let error: String?

    public init(
        accepted: Bool,
        attachmentID: String? = nil,
        uploadID: String? = nil,
        state: String? = nil,
        received: Int64? = nil,
        error: String? = nil
    ) {
        self.accepted = accepted
        self.attachmentID = attachmentID
        self.uploadID = uploadID
        self.state = state
        self.received = received
        self.error = error
    }

    private enum CodingKeys: String, CodingKey {
        case accepted
        case attachmentID = "attachmentId"
        case uploadID = "uploadId"
        case state, received, error
    }
}

public struct WarrenRemoteAgentTurn: Codable, Equatable, Hashable, Sendable {
    public let id: UInt64
    public let status: WarrenRemoteAgentTurnStatus

    public init(id: UInt64, status: WarrenRemoteAgentTurnStatus) {
        self.id = id
        self.status = status
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UInt64.self, forKey: .id)
        status = WarrenRemoteAgentTurnStatus(rawValue: try values.decode(String.self, forKey: .status))
    }

    private enum CodingKeys: String, CodingKey { case id, status }
}

public struct WarrenRemoteAgentUsage: Codable, Equatable, Hashable, Sendable {
    public let inputTokens: Int64?
    public let cacheCreationInputTokens: Int64?
    public let cacheReadInputTokens: Int64?
    public let outputTokens: Int64?
    public let reasoningOutputTokens: Int64?
    public let totalTokens: Int64?

    public init(
        inputTokens: Int64? = nil,
        cacheCreationInputTokens: Int64? = nil,
        cacheReadInputTokens: Int64? = nil,
        outputTokens: Int64? = nil,
        reasoningOutputTokens: Int64? = nil,
        totalTokens: Int64? = nil
    ) {
        self.inputTokens = inputTokens
        self.cacheCreationInputTokens = cacheCreationInputTokens
        self.cacheReadInputTokens = cacheReadInputTokens
        self.outputTokens = outputTokens
        self.reasoningOutputTokens = reasoningOutputTokens
        self.totalTokens = totalTokens
    }
}

public struct WarrenRemoteAgentEventOrigin: Codable, Equatable, Hashable, Sendable {
    public let kind: String
    public let provider: String?
    public let driver: String?
    public let channel: String?
    public let confidence: String

    public init(kind: String, provider: String? = nil, driver: String? = nil, channel: String? = nil, confidence: String = "observed") {
        self.kind = kind
        self.provider = provider
        self.driver = driver
        self.channel = channel
        self.confidence = confidence
    }
}

public struct WarrenRemoteAgentEvent: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let sequence: UInt64
    public let eventID: String
    public let streamID: String?
    public let executionID: String?
    public let turnID: String?
    public let turn: UInt64?
    public let id: String
    public let provider: String
    public let type: String
    public let role: String?
    public let content: String?
    public let contentDelta: Bool
    public let model: String?
    public let stopReason: String?
    public let toolName: String?
    public let toolInput: WarrenRemoteJSONValue?
    public let toolStatus: String?
    public let callID: String?
    public let output: String?
    public let files: [String]?
    public let error: String?
    public let usage: WarrenRemoteAgentUsage?
    public let durationMs: Int64?
    public let sidechain: Bool
    public let timestamp: String?
    public let occurredAt: String?
    public let recordedAt: String?
    public let causedBy: String?
    public let origin: WarrenRemoteAgentEventOrigin?
    /// Optional structured payload used by RFC 0010 timeline events. Keeping
    /// this as a JSON value lets older clients decode and advance sequence
    /// numbers without understanding newly introduced event types.
    public let payload: [String: WarrenRemoteJSONValue]?

    public init(
        sequence: UInt64,
        eventID: String = "",
        streamID: String? = nil,
        executionID: String? = nil,
        turnID: String? = nil,
        turn: UInt64? = nil,
        id: String = "",
        provider: String = "",
        type: String,
        role: String? = nil,
        content: String? = nil,
        contentDelta: Bool = false,
        model: String? = nil,
        stopReason: String? = nil,
        toolName: String? = nil,
        toolInput: WarrenRemoteJSONValue? = nil,
        toolStatus: String? = nil,
        callID: String? = nil,
        output: String? = nil,
        files: [String]? = nil,
        error: String? = nil,
        usage: WarrenRemoteAgentUsage? = nil,
        durationMs: Int64? = nil,
        sidechain: Bool = false,
        timestamp: String? = nil,
        occurredAt: String? = nil,
        recordedAt: String? = nil,
        causedBy: String? = nil,
        origin: WarrenRemoteAgentEventOrigin? = nil,
        payload: [String: WarrenRemoteJSONValue]? = nil
    ) {
        self.sequence = sequence
        self.eventID = eventID.isEmpty ? id : eventID
        self.streamID = streamID
        self.executionID = executionID
        self.turnID = turnID
        self.turn = turn
        self.id = id
        self.provider = provider
        self.type = type
        self.role = role
        self.content = content
        self.contentDelta = contentDelta
        self.model = model
        self.stopReason = stopReason
        self.toolName = toolName
        self.toolInput = toolInput
        self.toolStatus = toolStatus
        self.callID = callID
        self.output = output
        self.files = files
        self.error = error
        self.usage = usage
        self.durationMs = durationMs
        self.sidechain = sidechain
        self.timestamp = timestamp
        self.occurredAt = occurredAt ?? timestamp
        self.recordedAt = recordedAt
        self.causedBy = causedBy
        self.origin = origin
        self.payload = payload
    }

    public var stableID: String {
        !eventID.isEmpty ? eventID : (id.isEmpty ? "seq-\(sequence)" : id)
    }

    public var identifiableID: String { "\(sequence)-\(stableID)" }
    public var rawID: String { id }

    private enum CodingKeys: String, CodingKey {
        case sequence
        case eventID = "eventId"
        case streamID = "streamId"
        case executionID = "executionId"
        case turnID = "turnId"
        case type, occurredAt, recordedAt, causedBy, origin, payload
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sequence = try values.decode(UInt64.self, forKey: .sequence)
        eventID = try values.decode(String.self, forKey: .eventID)
        streamID = try values.decode(String.self, forKey: .streamID)
        executionID = try values.decode(String.self, forKey: .executionID)
        type = try values.decode(String.self, forKey: .type)
        let decodedOccurredAt = try values.decode(String.self, forKey: .occurredAt)
        let decodedRecordedAt = try values.decode(String.self, forKey: .recordedAt)
        let decodedOrigin = try values.decode(WarrenRemoteAgentEventOrigin.self, forKey: .origin)
        let decodedPayload = try values.decode([String: WarrenRemoteJSONValue].self, forKey: .payload)
        guard sequence > 0, !eventID.isEmpty, streamID?.isEmpty == false, executionID?.isEmpty == false else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid canonical event identity"))
        }
        id = eventID
        origin = decodedOrigin
        provider = decodedOrigin.provider ?? ""
        role = nil
        content = nil
        contentDelta = false
        model = nil
        stopReason = nil
        toolName = nil
        toolInput = nil
        toolStatus = nil
        callID = nil
        output = nil
        files = nil
        error = nil
        usage = nil
        durationMs = nil
        sidechain = false
        timestamp = nil
        occurredAt = decodedOccurredAt
        recordedAt = decodedRecordedAt
        causedBy = try values.decodeIfPresent(String.self, forKey: .causedBy)
        turnID = try values.decodeIfPresent(String.self, forKey: .turnID)
        turn = turnID.flatMap(UInt64.init)
        payload = decodedPayload
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(sequence, forKey: .sequence)
        let canonicalEventID = eventID.isEmpty ? stableID : eventID
        let canonicalStreamID = streamID ?? "local"
        try values.encode(canonicalEventID, forKey: .eventID)
        try values.encode(canonicalStreamID, forKey: .streamID)
        try values.encode(executionID ?? canonicalStreamID, forKey: .executionID)
        try values.encode(type, forKey: .type)
        try values.encode(occurredAt ?? timestamp ?? "", forKey: .occurredAt)
        try values.encode(recordedAt ?? occurredAt ?? timestamp ?? "", forKey: .recordedAt)
        try values.encode(origin ?? WarrenRemoteAgentEventOrigin(kind: "client", confidence: "derived"), forKey: .origin)
        try values.encode(payload ?? [:], forKey: .payload)
        try values.encodeIfPresent(causedBy, forKey: .causedBy)
        try values.encodeIfPresent(turnID ?? turn.map(String.init), forKey: .turnID)
    }
}

public extension WarrenRemoteAgentEvent {
    var idForSwiftUI: String { identifiableID }
}


/// Host-owned execution metadata returned by the canonical Agent API. The
/// provider conversation reference is intentionally opaque to clients.
public struct WarrenRemoteAgentExecution: Codable, Equatable, Sendable {
    public let id: String
    public let streamID: String
    public let provider: String
    public let driver: String
    public let state: String
    public let status: WarrenRemoteAgentStatus
    public let activeTurn: WarrenRemoteAgentTurn?
    public let headSequence: UInt64

    public init(
        id: String,
        streamID: String,
        provider: String = "",
        driver: String = "",
        state: String = "",
        status: WarrenRemoteAgentStatus = WarrenRemoteAgentStatus(activity: .unknown),
        activeTurn: WarrenRemoteAgentTurn? = nil,
        headSequence: UInt64 = 0
    ) {
        self.id = id
        self.streamID = streamID
        self.provider = provider
        self.driver = driver
        self.state = state
        self.status = status
        self.activeTurn = activeTurn
        self.headSequence = headSequence
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case streamID = "streamId"
        case provider, driver, state, status
        case activeTurn
        case headSequence
    }
}

public struct WarrenRemoteAgentProjectionCheckpoint: Codable, Equatable, Sendable {
    public let sequence: UInt64
    public let state: [String: WarrenRemoteJSONValue]

    public init(sequence: UInt64, state: [String: WarrenRemoteJSONValue] = [:]) {
        self.sequence = sequence
        self.state = state
    }
}

public struct WarrenRemoteAgentEventsHistoryResult: Codable, Equatable, Sendable {
    public let streamID: String
    public let executionID: String?
    public let events: [WarrenRemoteAgentEvent]
    public let nextAfterSequence: UInt64?
    public let headSequence: UInt64
    public let hasMore: Bool
    public let retainedFromSequence: UInt64?
    /// The latest selectors, plan, and context older than the page, so a
    /// page of recent history still knows the Session's current state.
    /// They belong to the conversation projection, not to the page's range.
    public let stateEvents: [WarrenRemoteAgentEvent]

    public init(
        streamID: String,
        executionID: String? = nil,
        events: [WarrenRemoteAgentEvent] = [],
        nextAfterSequence: UInt64? = nil,
        headSequence: UInt64 = 0,
        hasMore: Bool = false,
        retainedFromSequence: UInt64? = nil,
        stateEvents: [WarrenRemoteAgentEvent] = []
    ) {
        self.streamID = streamID
        self.executionID = executionID
        self.events = events
        self.nextAfterSequence = nextAfterSequence
        self.headSequence = headSequence
        self.hasMore = hasMore
        self.retainedFromSequence = retainedFromSequence
        self.stateEvents = stateEvents
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        streamID = try container.decode(String.self, forKey: .streamID)
        executionID = try container.decodeIfPresent(String.self, forKey: .executionID)
        events = try container.decodeIfPresent([WarrenRemoteAgentEvent].self, forKey: .events) ?? []
        nextAfterSequence = try container.decodeIfPresent(UInt64.self, forKey: .nextAfterSequence)
        headSequence = try container.decodeIfPresent(UInt64.self, forKey: .headSequence) ?? 0
        hasMore = try container.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
        retainedFromSequence = try container.decodeIfPresent(UInt64.self, forKey: .retainedFromSequence)
        stateEvents = try container.decodeIfPresent([WarrenRemoteAgentEvent].self, forKey: .stateEvents) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case streamID = "streamId"
        case executionID = "executionId"
        case events
        case nextAfterSequence
        case headSequence
        case hasMore
        case retainedFromSequence
        case stateEvents
    }
}

public struct WarrenRemoteAgentEventsSubscriptionResult: Codable, Equatable, Sendable {
    public let streamID: String
    public let executionID: String?
    public let checkpoint: WarrenRemoteAgentProjectionCheckpoint
    public let events: [WarrenRemoteAgentEvent]
    public let live: Bool
    /// Additive pagination metadata. Older Hosts omit these fields; the
    /// zero/false defaults preserve their original one-shot semantics.
    public let nextAfterSequence: UInt64?
    public let headSequence: UInt64
    public let hasMore: Bool
    public let retainedFromSequence: UInt64?
    /// See `WarrenRemoteAgentEventsHistoryResult.stateEvents`.
    public let stateEvents: [WarrenRemoteAgentEvent]

    public init(
        streamID: String,
        executionID: String? = nil,
        checkpoint: WarrenRemoteAgentProjectionCheckpoint,
        events: [WarrenRemoteAgentEvent] = [],
        live: Bool = false,
        nextAfterSequence: UInt64? = nil,
        headSequence: UInt64 = 0,
        hasMore: Bool = false,
        retainedFromSequence: UInt64? = nil,
        stateEvents: [WarrenRemoteAgentEvent] = []
    ) {
        self.streamID = streamID
        self.executionID = executionID
        self.checkpoint = checkpoint
        self.events = events
        self.live = live
        self.nextAfterSequence = nextAfterSequence
        self.headSequence = headSequence
        self.hasMore = hasMore
        self.retainedFromSequence = retainedFromSequence
        self.stateEvents = stateEvents
    }

    private enum CodingKeys: String, CodingKey {
        case streamID = "streamId"
        case executionID = "executionId"
        case checkpoint, events, live
        case nextAfterSequence
        case headSequence
        case hasMore
        case retainedFromSequence = "retainedFromSequence"
        case stateEvents
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        streamID = try values.decode(String.self, forKey: .streamID)
        executionID = try values.decodeIfPresent(String.self, forKey: .executionID)
        checkpoint = try values.decode(WarrenRemoteAgentProjectionCheckpoint.self, forKey: .checkpoint)
        events = try values.decodeIfPresent([WarrenRemoteAgentEvent].self, forKey: .events) ?? []
        live = try values.decodeIfPresent(Bool.self, forKey: .live) ?? false
        nextAfterSequence = try values.decodeIfPresent(UInt64.self, forKey: .nextAfterSequence)
        headSequence = try values.decodeIfPresent(UInt64.self, forKey: .headSequence) ?? 0
        hasMore = try values.decodeIfPresent(Bool.self, forKey: .hasMore) ?? false
        retainedFromSequence = try values.decodeIfPresent(UInt64.self, forKey: .retainedFromSequence)
        stateEvents = try values.decodeIfPresent([WarrenRemoteAgentEvent].self, forKey: .stateEvents) ?? []
    }
}

public struct WarrenRemoteAgentCommandReceipt: Codable, Equatable, Sendable {
    public let commandID: String
    public let accepted: Bool

    public init(commandID: String, accepted: Bool) {
        self.commandID = commandID
        self.accepted = accepted
    }

    private enum CodingKeys: String, CodingKey {
        case commandID = "commandId"
        case accepted
    }
}



public struct WarrenRemoteOutputFrame: Hashable, Sendable {
    public let sessionID: String
    public let epoch: UInt64
    public let sequence: UInt64
    public let payload: Data

    public init(sessionID: String, epoch: UInt64, sequence: UInt64, payload: Data) {
        self.sessionID = sessionID
        self.epoch = epoch
        self.sequence = sequence
        self.payload = payload
    }
}

public struct WarrenRemoteAtomicState: Hashable, Sendable {
    public let sessionID: String
    public let epoch: UInt64
    public let sequence: UInt64
    public let format: String
    public let payload: Data

    public init(sessionID: String, epoch: UInt64, sequence: UInt64, format: String, payload: Data) {
        self.sessionID = sessionID
        self.epoch = epoch
        self.sequence = sequence
        self.format = format
        self.payload = payload
    }
}

/// One screencast frame of a Warren Browser Session (RFC 0022). The payload is
/// an encoded still image, not terminal bytes.
public struct WarrenRemoteBrowserFrame: Hashable, Sendable {
    public let sessionID: String
    public let epoch: UInt64
    public let sequence: UInt64
    public let format: String
    public let payload: Data

    public init(sessionID: String, epoch: UInt64, sequence: UInt64, format: String, payload: Data) {
        self.sessionID = sessionID
        self.epoch = epoch
        self.sequence = sequence
        self.format = format
        self.payload = payload
    }
}

public struct WarrenRemoteOutputAnchor: Hashable, Sendable {
    public let sessionID: String
    public let epoch: UInt64
    public let sequence: UInt64
    public let reanchor: Bool
    public let synced: Bool
    /// The PTY grid at an `attached` anchor, when the Host negotiated
    /// `terminal-size-v1` and knows it. Nil means the size is unknown.
    public let grid: WarrenRemoteTerminalGrid?

    public init(
        sessionID: String,
        epoch: UInt64,
        sequence: UInt64,
        reanchor: Bool,
        synced: Bool,
        grid: WarrenRemoteTerminalGrid? = nil
    ) {
        self.sessionID = sessionID
        self.epoch = epoch
        self.sequence = sequence
        self.reanchor = reanchor
        self.synced = synced
        self.grid = grid
    }
}

/// A PTY grid size reported by the Host.
public struct WarrenRemoteTerminalGrid: Hashable, Sendable {
    public let columns: Int
    public let rows: Int

    public init?(columns: Int, rows: Int) {
        guard columns > 0, rows > 0 else { return nil }
        self.columns = columns
        self.rows = rows
    }
}

/// Output from `(epoch, sequence)` on was produced for `grid`.
public struct WarrenRemoteTerminalResize: Hashable, Sendable {
    public let sessionID: String
    public let epoch: UInt64
    public let sequence: UInt64
    public let grid: WarrenRemoteTerminalGrid

    public init(sessionID: String, epoch: UInt64, sequence: UInt64, grid: WarrenRemoteTerminalGrid) {
        self.sessionID = sessionID
        self.epoch = epoch
        self.sequence = sequence
        self.grid = grid
    }
}

public struct WarrenRemoteFocusResult: Codable, Equatable, Sendable {
    public let focused: Bool
    public let resized: Bool

    public init(focused: Bool, resized: Bool = false) {
        self.focused = focused
        self.resized = resized
    }
}

public struct WarrenRemoteSubscriptionResult: Codable, Equatable, Sendable {
    public let subscribed: Bool
    public let attachmentID: String

    public init(subscribed: Bool, attachmentID: String) {
        self.subscribed = subscribed
        self.attachmentID = attachmentID
    }

    private enum CodingKeys: String, CodingKey {
        case subscribed
        case attachmentID = "attachmentId"
    }
}

/// Live protocol events emitted by `WarrenRemoteClient`.
public enum WarrenRemoteEvent: Sendable {
    case connection(WarrenRemoteConnectionState)
    case welcome(version: String)
    case roster(WarrenRemoteRoster)
    case rosterDelta(WarrenRemoteRoster.Delta)
    case output(WarrenRemoteOutputFrame)
    case atomicState(WarrenRemoteAtomicState)
    case browserFrame(WarrenRemoteBrowserFrame)
    case anchor(WarrenRemoteOutputAnchor)
    /// The PTY grid changes at an output position. It can arrive before the
    /// output that precedes it; apply it by sequence, never on arrival.
    case terminalResized(WarrenRemoteTerminalResize)
    case agentEvents(streamID: String, executionID: String, events: [WarrenRemoteAgentEvent])
    /// The Host acknowledged a terminal subscription and then could not produce
    /// its recovery payload, so no `attached`/`synced` markers follow. The
    /// client must cancel its staged recovery and subscribe again.
    case recoveryFailed(sessionID: String, reason: String)
    /// Another peer took this Session's input control lease. Input this client
    /// sends from now on is refused until it claims the lease again.
    case focusTaken(sessionID: String, attachmentID: String?)
    /// The Host returned this Session's input control lease to this client
    /// because the peer that had taken it disconnected.
    case focusGranted(sessionID: String, attachmentID: String?)
    /// A DENB input frame was refused. The frame carries no request id, so the
    /// Host names the Session and attachment it was aimed at.
    case inputRejected(sessionID: String?, attachmentID: String?, message: String)
    case maintenance(message: String?)
    case disconnected(reason: String)
    /// Relay answered, but the Host is not there. Separate from `disconnected`
    /// because it is a fact about the Host rather than a transport flap: the
    /// client keeps retrying, while the UI may say so immediately instead of
    /// waiting out a grace period.
    case hostAbsent(detail: String)
    /// The Host or Relay refused this client's credentials and they could not
    /// be renewed: the device was removed, the Host reset its pairing, or the
    /// Relay revoked the refresh family. Retrying cannot help, so a client
    /// created with `stopsWhenCredentialsRejected` has stopped; only pairing
    /// again recovers.
    case credentialsRejected(detail: String)
}

public enum WarrenRemoteConnectionState: String, Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case reconnecting
    case stopped
}
