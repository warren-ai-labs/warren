import Foundation
import AppKit
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    /// Fetches usage stats for the trailing `days` window, optionally scoped to
    /// one detail day.
    ///
    /// Each call replaces the previous result rather than merging: the panel
    /// shows one range at a time, and a stale range blended into a new one
    /// would produce totals that match neither. A response whose generation is
    /// no longer current is dropped, so a range change made while a load is in
    /// flight still ends with the figures the picker describes.
    func loadUsageStats(days: Int, selectedDay: String? = nil, force: Bool = false) {
        guard let wire else {
            usageState = .failed("Not connected to a Host.")
            return
        }
        let request = WarrenUsageStatsRequest.window(days: days, selectedDay: selectedDay)

        if !force, usageLoadedKey == request.cacheKey, let loadedAt = usageLoadedAt,
           Date().timeIntervalSince(loadedAt) < Self.usageCacheLifetime {
            return
        }

        usageRequestGeneration += 1
        let generation = usageRequestGeneration
        usageState = .loading

        Task { @MainActor [weak self] in
            do {
                let response: WarrenUsageStatsResponse = try await wire.request(
                    "usage.stats",
                    params: request.parameters
                )
                guard let self, self.usageRequestGeneration == generation else { return }
                self.usageStats = response.model
                self.usageState = .loaded
                self.usageLoadedKey = request.cacheKey
                self.usageLoadedAt = Date()
            } catch {
                guard let self, self.usageRequestGeneration == generation else { return }
                self.usageState = .failed(error.localizedDescription)
            }
        }
    }

    /// Explicitly replaces the Host's derived Usage tables from retained Agent
    /// history. The Host leaves the canonical journal and all other databases
    /// untouched; the settings surface asks for confirmation before calling.
    func rebuildUsageData(
        completion: @escaping (Result<WarrenUsageRebuildSummary, Error>) -> Void = { _ in }
    ) {
        guard let wire else {
            let error = NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Not connected to a Host.",
            ])
            completion(.failure(error))
            return
        }
        Task { @MainActor [weak self] in
            do {
                // Historical transcript scans are Host-owned background work;
                // the transport applies the method's no-timeout policy so a
                // healthy rebuild cannot look like a failure after 15 seconds.
                let response: WarrenUsageRebuildResponse = try await wire.request("usage.rebuild")
                completion(.success(response.model))
            } catch {
                self?.present(error)
                completion(.failure(error))
            }
        }
    }

    func loadSettings() {
        guard !settingsLoaded, let wire else { return }
        settingsLoaded = true
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("settings.get")
                self?.applySettingsResponse(data)
            } catch {
                // Settings are not critical; the picker keeps its default.
            }
        }
    }

    func applySettingsResponse(_ data: Data) {
        guard let result = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }
        if let kind = result["defaultRuntime"] as? String, defaultRuntime != kind {
            defaultRuntime = kind
        }
        if let enabled = result["autoOpenShell"] as? Bool, autoOpenShell != enabled {
            autoOpenShell = enabled
        }
        if let enabled = result["autoStartAI"] as? Bool, autoStartAI != enabled {
            autoStartAI = enabled
        }
        if let baseURL = result["openaiBaseURL"] as? String, openAIBaseURL != baseURL {
            openAIBaseURL = baseURL
        }
        if let model = result["openaiModel"] as? String, openAIModel != model {
            openAIModel = model
        }
        if let enabled = result["openaiTitleEnabled"] as? Bool, openAITitleEnabled != enabled {
            openAITitleEnabled = enabled
        }
        if let provider = result["titleProvider"] as? String, titleProvider != provider {
            titleProvider = provider
        }
        if let relay = result["relay"] as? [String: Any] {
            let nextRelay = Self.relaySettings(from: relay)
            if relaySettings != nextRelay {
                relaySettings = nextRelay
            }
            loadRelayDevices()
        }
        if let pairing = result["pairing"] as? [String: Any] {
            let nextPairing = Self.lanPairing(from: pairing)
            if lanPairing != nextPairing {
                lanPairing = nextPairing
            }
        }
    }

    static func relaySettings(from value: [String: Any]) -> WarrenDesktopRelaySettings {
        WarrenDesktopRelaySettings(
            enabled: value["enabled"] as? Bool ?? false,
            relayURL: (value["url"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            hostID: (value["hostID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            routeID: (value["routeID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            relayKeyID: (value["relayKeyID"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            relayPublicKey: (value["relayKey"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            lastError: (value["lastError"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    static func lanPairing(from value: [String: Any]) -> WarrenDesktopLANPairing {
        let expiresIn: Int
        if let number = value["expiresIn"] as? NSNumber {
            expiresIn = number.intValue
        } else if let integer = value["expiresIn"] as? Int {
            expiresIn = integer
        } else {
            expiresIn = 0
        }
        return WarrenDesktopLANPairing(
            enabled: value["enabled"] as? Bool ?? false,
            pin: (value["pin"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            expiresAt: parseISO8601Date(value["expiresAt"] as? String),
            expiresIn: max(0, expiresIn)
        )
    }

    func setDefaultRuntime(_ kind: String) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("settings.put", params: ["defaultRuntime": kind])
                self?.defaultRuntime = kind
            } catch {
                self?.present(error)
            }
        }
    }

    func setAutoOpenShell(_ enabled: Bool) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("settings.put", params: ["autoOpenShell": enabled ? "true" : "false"])
                self?.autoOpenShell = enabled
            } catch {
                self?.present(error)
            }
        }
    }

    func setAutoStartAI(_ enabled: Bool) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("settings.put", params: ["autoStartAI": enabled ? "true" : "false"])
                self?.autoStartAI = enabled
            } catch {
                self?.present(error)
            }
        }
    }

    func enableLANPairing(
        completion: @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void = { _ in }
    ) {
        updateLANPairing(method: "pairing.enable", completion: completion)
    }

    func disableLANPairing(
        completion: @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void = { _ in }
    ) {
        updateLANPairing(method: "pairing.disable", completion: completion)
    }

    func refreshLANPairing(
        completion: @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void = { _ in }
    ) {
        updateLANPairing(method: "pairing.status", completion: completion)
    }

    func updateLANPairing(
        method: String,
        completion: @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void
    ) {
        guard let wire else {
            let error = NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])
            completion(.failure(error))
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request(method)
                guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    throw NSError(domain: "WarrenRemote", code: 14, userInfo: [
                        NSLocalizedDescriptionKey: "The daemon returned an invalid LAN pairing status.",
                    ])
                }
                let pairing = Self.lanPairing(from: value)
                self?.lanPairing = pairing
                completion(.success(pairing))
            } catch {
                self?.present(error)
                completion(.failure(error))
            }
        }
    }

    func setOpenAISetting(_ key: String, _ value: String) {
        guard ["openaiBaseURL", "openaiModel", "openaiKey", "openaiTitleEnabled", "titleProvider"].contains(key),
              let wire else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("settings.put", params: [key: value])
                guard let self else { return }
                switch key {
                case "openaiBaseURL": self.openAIBaseURL = value
                case "openaiModel": self.openAIModel = value
                case "openaiTitleEnabled": self.openAITitleEnabled = value == "true"
                case "titleProvider": self.titleProvider = value
                default: break // The API key is intentionally never retained by clients.
                }
            } catch {
                self?.present(error)
            }
        }
    }

    func loadRelayDevices() {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            // Only attempt to load devices if Relay is configured (URL + Host ID).
            guard let relaySettings = self?.relaySettings,
                  relaySettings.isEnrolled else {
                self?.relayDevices = []
                return
            }
            do {
                let data = try await wire.request("relay.devices.list")
                guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let values = object["devices"] as? [[String: Any]] else { return }
                self?.relayDevices = values.compactMap { value in
                    guard let id = value["id"] as? String else { return nil }
                    let created = Self.parseISO8601Date(value["created_at"] as? String)
                    let lastSeen = Self.parseISO8601Date(value["last_seen_at"] as? String) ?? created
                    return WarrenDesktopRelayDevice(id: id, clientID: value["client_id"] as? String ?? "", createdAt: created, lastSeenAt: lastSeen)
                }
            } catch { self?.present(error) }
        }
    }

    func revokeRelayDevice(_ deviceID: String, completion: @escaping (Result<Void, Error>) -> Void = { _ in }) {
        guard let wire else { completion(.failure(NSError(domain: "WarrenRemote", code: 1, userInfo: [NSLocalizedDescriptionKey: "The selected daemon is not connected."]))); return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("relay.devices.revoke", params: ["deviceID": deviceID])
                self?.relayDevices.removeAll { $0.id == deviceID }
                completion(.success(()))
            } catch { self?.present(error); completion(.failure(error)) }
        }
    }

    /// Clears local Relay enrollment and stops the connector. The Host record
    /// on Relay is intentionally not revoked; that operation requires a Relay
    /// administrator token and remains an explicit Relay management action.
    /// Turns the enrolled Relay on or off. Enrollment is kept either way: the
    /// switch is the tunnel's lifecycle, not the Host's membership.
    func setRelayEnabled(
        _ enabled: Bool,
        completion: @escaping (Result<Void, Error>) -> Void = { _ in }
    ) {
        guard let wire else {
            let error = NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])
            completion(.failure(error))
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request(
                    "relay.enabled",
                    params: ["enabled": enabled ? "true" : "false"]
                )
                self?.applySettingsResponse(data)
                completion(.success(()))
            } catch {
                self?.present(error)
                completion(.failure(error))
            }
        }
    }

    // MARK: - Remote access (serverless relay)

    /// Reads the Host's serverless remote access state. Failures are recorded on
    /// the projection rather than presented: this runs whenever the page opens
    /// and after every action, and an old daemon without the API is a state to
    /// show, not a dialog to dismiss.
    func loadRemoteAccess() {
        guard let wire else {
            remoteAccess = WarrenDesktopRemoteAccess()
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("remote.status")
                guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return
                }
                self?.remoteAccess = Self.remoteAccess(from: value)
            } catch {
                self?.remoteAccess.lastError = error.localizedDescription
            }
        }
        settleRemoteAccess()
    }

    /// Delays between `remote.status` reads while the relay may still be dialing.
    /// `remote.enable` answers with a snapshot taken before the dial finishes, so
    /// the single read that follows an action can report "connecting" and leave
    /// the page there until it is opened again.
    static let remoteAccessSettleDelays: [Duration] = [
        .milliseconds(300), .milliseconds(700), .milliseconds(1500), .milliseconds(2500),
    ]

    /// Whether another `remote.status` read could still change what the page shows.
    static func remoteAccessIsSettling(_ projection: WarrenDesktopRemoteAccess) -> Bool {
        projection.enabled && projection.state.lowercased() == "connecting"
    }

    /// Re-reads `remote.status` until the Host stops reporting a dial in flight,
    /// for at most `remoteAccessSettleDelays`. Bounded on purpose: a Host whose
    /// relay stays unreachable keeps its own state, and the page stops asking.
    func settleRemoteAccess() {
        guard let wire else { return }
        remoteAccessSettleGeneration &+= 1
        let generation = remoteAccessSettleGeneration
        Task { @MainActor [weak self] in
            for delay in Self.remoteAccessSettleDelays {
                guard let self, generation == self.remoteAccessSettleGeneration else { return }
                guard Self.remoteAccessIsSettling(self.remoteAccess) else { return }
                try? await Task.sleep(for: delay)
                guard generation == self.remoteAccessSettleGeneration else { return }
                do {
                    let data = try await wire.request("remote.status")
                    guard generation == self.remoteAccessSettleGeneration else { return }
                    guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                        return
                    }
                    self.remoteAccess = Self.remoteAccess(from: value)
                } catch {
                    return
                }
            }
        }
    }

    func setRemoteAccessEnabled(_ enabled: Bool) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request(enabled ? "remote.enable" : "remote.disable")
                if let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    self?.remoteAccess = Self.remoteAccess(from: value)
                }
            } catch {
                self?.present(error)
            }
            self?.loadRemoteAccess()
        }
    }

    /// Moves serverless remote access to another relay and turns it on:
    /// "default" for the build's relay, or a relay URL the Host should carry.
    func setRemoteRelay(_ relayURL: String) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("remote.enable", params: ["relayUrl": relayURL])
                if let value = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    self?.remoteAccess = Self.remoteAccess(from: value)
                }
            } catch {
                self?.present(error)
            }
            self?.loadRemoteAccess()
        }
    }

    func createRemoteShare(
        completion: @escaping (Result<WarrenDesktopRemoteShare, Error>) -> Void
    ) {
        guard let wire else {
            completion(.failure(NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])))
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("remote.share")
                guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let link = value["link"] as? String,
                      let url = URL(string: link) else {
                    throw NSError(domain: "WarrenRemote", code: 14, userInfo: [
                        NSLocalizedDescriptionKey: "The daemon returned no share link.",
                    ])
                }
                let share = WarrenDesktopRemoteShare(
                    url: url,
                    webURL: (value["webLink"] as? String).flatMap(URL.init(string:)),
                    expiresAt: Self.remoteShareExpiry(value),
                    expiresIn: (value["expiresIn"] as? NSNumber)?.intValue ?? 0
                )
                self?.remoteShare = share
                completion(.success(share))
            } catch {
                completion(.failure(error))
            }
        }
    }

    func rotateRemoteCode(completion: @escaping (Result<Void, Error>) -> Void) {
        guard let wire else {
            completion(.failure(NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])))
            return
        }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("remote.rotate")
                self?.remoteShare = nil
                completion(.success(()))
            } catch {
                completion(.failure(error))
            }
            self?.loadRemoteAccess()
        }
    }

    static func remoteAccess(from value: [String: Any]) -> WarrenDesktopRemoteAccess {
        var projection = WarrenDesktopRemoteAccess()
        projection.enabled = value["enabled"] as? Bool ?? false
        projection.connected = value["connected"] as? Bool ?? false
        projection.state = (value["state"] as? String ?? "disabled")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        projection.relayURL = (value["relayURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        projection.relaySource = (value["relaySource"] as? String ?? "default")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        projection.configuredRelayURL = (value["configuredRelayURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        projection.defaultRelayURL = (value["defaultRelayURL"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        projection.devices = (value["devices"] as? NSNumber)?.intValue ?? 0
        projection.lastError = (value["lastError"] as? String ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return projection
    }

    static func remoteShareExpiry(_ value: [String: Any]) -> Date? {
        guard let raw = value["expiresAt"] as? String else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: raw) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: raw)
    }

    func resetRelay(completion: @escaping (Result<Void, Error>) -> Void = { _ in }) {
        guard let configuration = endpointConfiguration else {
            let error = NSError(domain: "WarrenRemote", code: 12, userInfo: [
                NSLocalizedDescriptionKey: "No daemon endpoint is selected.",
            ])
            completion(.failure(error))
            return
        }
        guard configuration.type.lowercased() != "relay" else {
            let error = NSError(domain: "WarrenRemote", code: 400, userInfo: [
                NSLocalizedDescriptionKey: "Relay enrollment must be reset from the Host daemon, not a Relay endpoint.",
            ])
            completion(.failure(error))
            return
        }
        guard let wire else {
            let error = NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])
            completion(.failure(error))
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("relay.reset")
                self?.settingsLoaded = true
                self?.applySettingsResponse(data)
                self?.relaySettings = WarrenDesktopRelaySettings()
                self?.clearPublicAccessAfterRelayReset()
                completion(.success(()))
            } catch {
                self?.present(error)
                completion(.failure(error))
            }
        }
    }

    /// Asks the selected Host daemon to create a reusable client-facing Relay
    /// invite. The daemon keeps the Host Secret and pairing code internal; the
    /// Desktop receives only an opaque URL suitable for copying or QR display.
    func createRelayInvite(
        completion: @escaping (Result<WarrenDesktopRelayInvite, Error>) -> Void = { _ in }
    ) {
        guard let configuration = endpointConfiguration else {
            completion(.failure(NSError(domain: "WarrenRemote", code: 12, userInfo: [
                NSLocalizedDescriptionKey: "No daemon endpoint is selected.",
            ])))
            return
        }
        guard configuration.type.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() != "relay" else {
            completion(.failure(NSError(domain: "WarrenRemote", code: 400, userInfo: [
                NSLocalizedDescriptionKey: "Create a pairing link from the Host daemon, not a Relay endpoint.",
            ])))
            return
        }
        guard let wire else {
            completion(.failure(NSError(domain: "WarrenRemote", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "The selected daemon is not connected.",
            ])))
            return
        }
        Task { @MainActor [weak self] in
            do {
                let data = try await wire.request("relay.pairing")
                guard let value = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let rawURL = value["pairing_url"] as? String,
                      let url = URL(string: rawURL),
                      (url.scheme?.lowercased() == "http" || url.scheme?.lowercased() == "https"),
                      url.host != nil else {
                    throw NSError(domain: "WarrenRemote", code: 13, userInfo: [
                        NSLocalizedDescriptionKey: "Relay returned an invalid pairing link.",
                    ])
                }
                let expiresIn: Int
                if let number = value["expires_in"] as? NSNumber {
                    expiresIn = number.intValue
                } else {
                    expiresIn = 0
                }
                let expiresAt = Self.parseISO8601Date(value["expires_at"] as? String)
                completion(.success(WarrenDesktopRelayInvite(url: url, expiresAt: expiresAt, expiresIn: expiresIn)))
            } catch {
                self?.present(error)
                completion(.failure(error))
            }
        }
    }

    // ISO8601DateFormatter is safe to share across threads once configured.
    nonisolated(unsafe) private static let fractionalISO8601DateFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    nonisolated(unsafe) private static let iso8601DateFormatterWithoutFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    nonisolated(unsafe) private static let iso8601DateCache: NSCache<NSString, NSDate> = {
        let cache = NSCache<NSString, NSDate>()
        cache.countLimit = 1024
        return cache
    }()

    /// Relay and daemon timestamps are RFC 3339 values with optional
    /// fractional seconds. Keep one parser so every remote date accepts both
    /// forms and malformed values remain explicitly unknown to the caller.
    nonisolated static func parseISO8601Date(_ rawValue: String?) -> Date? {
        guard let value = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        let key = value as NSString
        if let cached = iso8601DateCache.object(forKey: key) {
            return cached as Date
        }
        guard let parsed = fractionalISO8601DateFormatter.date(from: value)
            ?? iso8601DateFormatterWithoutFractionalSeconds.date(from: value) else {
            return nil
        }
        iso8601DateCache.setObject(parsed as NSDate, forKey: key)
        return parsed
    }

    func clearPublicAccessAfterRelayReset() {
        webStatus.relayURL = nil
        webStatus.relayHostID = nil
        webStatus.routeID = nil
        webStatus.publicHostname = nil
        webStatus.pathPrefix = nil
        webStatus.authMode = nil
        webStatus.secureURL = nil
        webStatus.publicAccessEnabled = false
        webStatus.publicAccessAuthenticated = false
        webStatus.tunnelRunning = false
        webStatus.publicAccessError = nil
    }

    /// Asks the selected local Headless daemon to claim a Host identity using a
    /// short-lived Relay enrollment key. The daemon owns the Host credential;
    /// Desktop only forwards the URL and bootstrap key.
    func enrollRelay(
        relayURL: String,
        enrollmentKey: String,
        completion: @escaping (Result<Void, Error>) -> Void = { _ in }
    ) {
        guard let configuration = endpointConfiguration else {
            let error = NSError(domain: "WarrenRemote", code: 12, userInfo: [
                NSLocalizedDescriptionKey: "No daemon endpoint is selected.",
            ])
            completion(.failure(error))
            return
        }
        guard configuration.type.lowercased() != "relay" else {
            let error = NSError(domain: "WarrenRemote", code: 400, userInfo: [
                NSLocalizedDescriptionKey: "Relay enrollment must be started from the Host daemon, not a Relay endpoint.",
            ])
            completion(.failure(error))
            return
        }
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try await self.relayEnrollmentRequest(
                    configuration: configuration,
                    relayURL: relayURL,
                    enrollmentKey: enrollmentKey
                )
                self.settingsLoaded = false
                self.loadSettings()
                completion(.success(()))
            } catch {
                self.present(error)
                completion(.failure(error))
            }
        }
    }

    func testOpenAITitle(
        baseURL: String,
        model: String,
        apiKey: String?
    ) async throws {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        var params = [
            "openaiBaseURL": baseURL,
            "openaiModel": model,
        ]
        let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !key.isEmpty {
            params["openaiKey"] = key
        }
        _ = try await wire.request("settings.testOpenAI", params: params)
    }

    func testCloudflareTitle() async throws {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        _ = try await wire.request("settings.testOpenAI", params: ["titleProvider": "cloudflare"])
    }

    func relayEnrollmentRequest(
        configuration: WarrenRemoteEndpointConfiguration,
        relayURL: String,
        enrollmentKey: String
    ) async throws {
        let base = configuration.url.hasSuffix("/")
            ? String(configuration.url.dropLast())
            : configuration.url
        guard let url = URL(string: base + "/v1/relay/join") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(configuration.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(RelayEnrollmentRequest(
            relayURL: relayURL,
            enrollmentKey: enrollmentKey
        ))
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? "Relay enrollment failed."
            throw NSError(domain: "WarrenRemote", code: http.statusCode, userInfo: [
                NSLocalizedDescriptionKey: message,
            ])
        }
    }

    struct RelayEnrollmentRequest: Encodable {
        let relayURL: String
        let enrollmentKey: String

        enum CodingKeys: String, CodingKey {
            case relayURL = "relayUrl"
            case enrollmentKey
        }
    }

}
