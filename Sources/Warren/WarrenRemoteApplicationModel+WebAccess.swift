import Foundation
import AppKit
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    func startWebFromUI() {
        controlPublicAccess(.enable)
    }
    func stopWeb() {
        controlPublicAccess(.disable)
    }

    func enablePublicAccess(publicHostname: String = "", pathPrefix: String = "") {
        webStatus.publicAccessBusy = true
        webStatus.publicAccessError = nil
        Task {
            defer { webStatus.publicAccessBusy = false }
            do {
                try await publicAccessRequest(
                    .enable,
                    publicHostname: publicHostname,
                    pathPrefix: pathPrefix
                )
            } catch {
                webStatus.publicAccessError = error.localizedDescription
                present(error)
            }
        }
    }

    /// Persists the non-secret Relay route configuration and verifies the
    /// route without changing its enabled intent.
    func testPublicAccess(publicHostname: String, pathPrefix: String) {
        webStatus.publicAccessBusy = true
        webStatus.publicAccessError = nil
        webStatus.publicAccessAuthenticated = false
        Task {
            defer { webStatus.publicAccessBusy = false }
            do {
                try await publicAccessRequest(
                    .test,
                    publicHostname: publicHostname,
                    pathPrefix: pathPrefix
                )
            } catch {
                webStatus.publicAccessError = error.localizedDescription
                present(error)
            }
        }
    }

    /// Disables the Relay route and clears Warren's local route metadata.
    func resetPublicAccess() {
        webStatus.publicAccessBusy = true
        webStatus.publicAccessError = nil
        Task {
            defer { webStatus.publicAccessBusy = false }
            do {
                try await publicAccessRequest(.reset)
                webStatus.publicAccessError = nil
            } catch {
                webStatus.publicAccessError = error.localizedDescription
                present(error)
            }
        }
    }

    enum PublicAccessAction: String {
        case enable
        case test
        case disable
        case reset
        case restart
    }

    func controlPublicAccess(_ action: PublicAccessAction) {
        webStatus.publicAccessBusy = true
        webStatus.publicAccessError = nil
        Task {
            defer { webStatus.publicAccessBusy = false }
            do {
                try await publicAccessRequest(action)
            } catch {
                webStatus.publicAccessError = error.localizedDescription
                present(error)
            }
        }
    }
    func browserURL(for url: URL) -> URL {
        Self.browserURL(
            for: url,
            localURL: webStatus.localURL,
            lanURL: webStatus.lanURL,
            secureURL: webStatus.secureURL,
            daemonToken: webAuthToken
        )
    }

    func openWebURL(_ url: URL) {
        let browserURL = browserURL(for: url)
        NSWorkspace.shared.open(browserURL)
    }
    func copyWebURL(_ url: URL) {
        WarrenCopyFeedback.shared.copy(browserURL(for: url).absoluteString, announcing: "Copied link")
    }
    func copyLocalWebURL() {
        if let url = webStatus.localURL { copyWebURL(url) }
    }
    func copySecureWebURL() {
        Task {
            await refreshTunnelStatus()
            guard let url = webStatus.secureURL else {
                present(NSError(domain: "WarrenRemote", code: 8, userInfo: [
                    NSLocalizedDescriptionKey: "Public Access is not ready. Configure the Relay route in Settings → Public Access, then use Save & Test.",
                ]))
                return
            }
            WarrenCopyFeedback.shared.copy(browserURL(for: url).absoluteString, announcing: "Copied public link")
        }
    }

    /// Relay endpoints authenticate the control WebSocket with a short-lived
    /// capability; that value must never be copied into a public URL fragment.
    /// Only the local daemon path needs a token fragment when explicitly
    /// opening a protected Web URL. Relay capabilities stay in memory.
    var webAuthToken: String {
        guard endpointConfiguration?.type.lowercased() != "relay" else { return "" }
        return endpointConfiguration?.token ?? ""
    }

    /// The viewer page URL for one Warren Browser Session (RFC 0022 §8.2).
    ///
    /// `nil` until an Endpoint is selected, which is the honest answer: a viewer
    /// page is served by the Host that owns the browser, so with no Host there is
    /// nothing to load and the region shows its empty state instead of a web view
    /// pointed at nowhere.
    func browserViewerURL(sessionID: String) -> URL? {
        liveEndpointConfiguration?.browserViewerURL(sessionID: sessionID)
    }

    /// Resolves the browser-open or clipboard URL for a Web address. Local
    /// and LAN daemon endpoints attach the local daemon authentication fragment.
    /// Remote public access endpoints attach credentials only when permitted.
    static func browserURL(
        for url: URL,
        localURL: URL?,
        lanURL: URL?,
        secureURL: URL?,
        daemonToken: String
    ) -> URL {
        if let localURL, canonicalWebURL(url) == canonicalWebURL(localURL) {
            return authenticatedWebURL(url, daemonToken: daemonToken)
        }
        if let lanURL, canonicalWebURL(url) == canonicalWebURL(lanURL) {
            return authenticatedWebURL(url, daemonToken: daemonToken)
        }
        return publicAccessBrowserURL(
            url,
            currentEndpoint: secureURL,
            daemonToken: daemonToken
        )
    }

    /// Returns the URL used only for an explicit browser-open action. Public
    /// Public Access responses stay canonical and credential-free; explicit
    /// browser and clipboard actions add the existing Warren fragment at the
    /// last possible moment so the protected WebSocket can authenticate. This
    /// Local daemon authentication remains a residual browser-history risk and
    /// is never persisted or sent through analytics.
    static func publicAccessBrowserURL(
        _ url: URL,
        currentEndpoint: URL?,
        daemonToken: String
    ) -> URL {
        guard !daemonToken.isEmpty,
              let currentEndpoint,
              canonicalWebURL(url) == canonicalWebURL(currentEndpoint) else {
            return url
        }
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.fragment = nil
        return authenticatedWebURL(components.url ?? url, daemonToken: daemonToken)
    }

    /// Adds the local daemon authentication fragment only to a URL being
    /// opened in a browser. The value is encoded as an RFC3986 fragment field
    /// so base64 tokens containing `+`, `/`, or `=` survive URLSearchParams.
    static func authenticatedWebURL(_ url: URL, daemonToken: String) -> URL {
        guard !daemonToken.isEmpty,
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.percentEncodedFragment = "t=\(percentEncodeFragmentValue(daemonToken))"
        return components.url ?? url
    }

    static func percentEncodeFragmentValue(_ value: String) -> String {
        let allowed = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
        )
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    static func normalizeAuthenticatedWebURL(_ url: URL) -> URL {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let fragment = components.fragment,
              fragment.hasPrefix("t=") else {
            return url
        }
        let token = String(fragment.dropFirst(2))
        var canonical = components
        canonical.fragment = nil
        return authenticatedWebURL(canonical.url ?? url, daemonToken: token)
    }

    static func canonicalWebURL(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return url
        }
        components.fragment = nil
        return components.url ?? url
    }

    func refreshTunnelStatus() async {
        guard let configuration = liveEndpointConfiguration else { return }
        _ = await refreshPublicAccessStatus(configuration: configuration)
    }

    func publicAccessRequest(
        _ action: PublicAccessAction,
        publicHostname: String = "",
        pathPrefix: String = ""
    ) async throws {
        guard let configuration = liveEndpointConfiguration else {
            throw NSError(domain: "WarrenRemote", code: 12, userInfo: [
                NSLocalizedDescriptionKey: "The selected SSH endpoint is still connecting.",
            ])
        }
        if configuration.type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "relay" {
            guard let wire else { throw URLError(.notConnectedToInternet) }
            var params: [String: String] = [:]
            if action == .enable || action == .test {
                if !publicHostname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    params["publicHostname"] = publicHostname
                }
                if !pathPrefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    params["pathPrefix"] = pathPrefix
                }
            }
            let data = try await wire.request("public-access.\(action.rawValue)", params: params)
            applyPublicAccessStatus(from: data)
            return
        }
        let base = configuration.url.hasSuffix("/")
            ? String(configuration.url.dropLast())
            : configuration.url
        guard let url = URL(string: base + "/v1/public-access/" + action.rawValue) else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if action == .enable || action == .test {
            let body = PublicAccessRouteRequest(
                publicHostname: publicHostname.isEmpty ? nil : publicHostname,
                pathPrefix: pathPrefix.isEmpty ? nil : pathPrefix
            )
            request.httpBody = try JSONEncoder().encode(body)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(PublicAccessStatus.self, from: data).error)
                .flatMap { $0 }
                ?? String(data: data, encoding: .utf8)
                ?? "Public Access request failed."
            throw NSError(domain: "WarrenRemote", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: message,
            ])
        }
        applyPublicAccessStatus(from: data)
    }

    func refreshPublicAccessStatus(configuration: WarrenRemoteEndpointConfiguration) async -> Bool {
        if configuration.type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "relay" {
            guard let wire else { return false }
            do {
                let data = try await wire.request("public-access.status")
                applyPublicAccessStatus(from: data)
                return true
            } catch {
                return false
            }
        }
        let base = configuration.url.hasSuffix("/")
            ? String(configuration.url.dropLast())
            : configuration.url
        guard let url = URL(string: base + "/v1/public-access") else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 5
        request.setValue("Bearer \(configuration.token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { return false }
            applyPublicAccessStatus(from: data)
            return true
        } catch {
            return false
        }
    }

    struct PublicAccessRouteRequest: Encodable {
        let publicHostname: String?
        let pathPrefix: String?

        enum CodingKeys: String, CodingKey {
            case publicHostname
            case pathPrefix
        }
    }

    struct PublicAccessStatus: Decodable {
        let relayURL: String?
        let hostID: String?
        let routeID: String?
        let publicHostname: String?
        let pathPrefix: String?
        let authMode: String?
        let enabled: Bool
        let authenticated: Bool?
        let running: Bool
        let publicEndpoint: String?
        let error: String?

        enum CodingKeys: String, CodingKey {
            case relayURL = "relayUrl"
            case hostID = "hostId"
            case routeID = "routeId"
            case publicHostname
            case pathPrefix
            case authMode
            case enabled
            case authenticated
            case running
            case publicEndpoint
            case error
        }
    }

    func applyPublicAccessStatus(from data: Data) {
        guard let response = try? JSONDecoder().decode(PublicAccessStatus.self, from: data) else {
            webStatus.secureURL = nil
            webStatus.tunnelRunning = false
            webStatus.relayURL = nil
            webStatus.relayHostID = nil
            webStatus.routeID = nil
            webStatus.publicHostname = nil
            webStatus.pathPrefix = nil
            webStatus.authMode = nil
            webStatus.publicAccessEnabled = false
            webStatus.publicAccessAuthenticated = false
            return
        }
        webStatus.relayURL = response.relayURL.flatMap(URL.init(string:))
        webStatus.relayHostID = response.hostID
        webStatus.routeID = response.routeID
        webStatus.publicHostname = response.publicHostname
        webStatus.pathPrefix = response.pathPrefix
        webStatus.authMode = response.authMode
        webStatus.publicAccessEnabled = response.enabled
        webStatus.publicAccessAuthenticated = response.authenticated ?? false
        webStatus.publicAccessError = response.error.flatMap { error in
            error.isEmpty ? nil : error
        }
        guard response.running,
              let endpoint = response.publicEndpoint,
              let url = URL(string: endpoint) else {
            webStatus.secureURL = nil
            webStatus.tunnelRunning = false
            return
        }
        webStatus.secureURL = url
        webStatus.tunnelRunning = true
        webStatus.publicAccessAuthenticated = true
    }
}
