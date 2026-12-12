import Bolthole
import Foundation
import WarrenDomain
import WarrenProtocol

public enum WarrenRemoteClientError: Error, Equatable, Sendable, LocalizedError {
    case invalidEndpoint
    /// A Relay route cannot be opened because the endpoint has no Relay host
    /// record id, which only a fresh pairing can supply.
    case relayIdentityMissing
    case alreadyStarted
    case notConnected
    case closed
    case authenticationFailed(String)
    /// Relay accepted this client but the Host is not there. Distinct from an
    /// authentication failure: the credentials are fine, so refreshing them
    /// would be wasted work, and the copy already reads as a finished sentence.
    case hostOffline(detail: String)
    case requestFailed(String)
    case requestFailedWithCode(code: String, message: String, details: [String: WarrenRemoteJSONValue]?)
    case incompatibleProtocol(expected: String, received: String)
    case upgradeRequired(String)
    case unsupportedTerminalStateFormat(String)
    case messageTooLarge(kind: String, actual: Int, limit: Int)
    case invalidResponse
    case requestTimedOut(String)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            return "The Warren Host endpoint is invalid."
        case .relayIdentityMissing:
            return "This Host's Relay route has no pairing identity left. Pair it again from a fresh QR code or Link."
        case .alreadyStarted:
            return "The Warren remote client is already started."
        case .notConnected:
            return "The Warren remote client is not connected."
        case .closed:
            return "The Warren remote connection is closed."
        case .authenticationFailed(let message):
            return "Warren Host authentication failed: \(message)"
        case .hostOffline(let detail):
            return detail
        case .requestFailed(let message):
            return "Warren Host request failed: \(message)"
        case .requestFailedWithCode(let code, let message, _):
            return "Warren Host request failed [\(code)]: \(message)"
        case .incompatibleProtocol(let expected, let received):
            return "Warren Host protocol mismatch (expected \(expected), received \(received))."
        case .upgradeRequired(let message):
            return "Warren Host upgrade required: \(message)"
        case .unsupportedTerminalStateFormat(let format):
            return "Warren Host sent an unsupported terminal state format: \(format)."
        case .messageTooLarge(let kind, let actual, let limit):
            return "Warren Host sent an oversized \(kind) message (\(actual) bytes; limit \(limit))."
        case .invalidResponse:
            return "Warren Host returned an invalid response."
        case .requestTimedOut(let method):
            return "Warren Host request timed out: \(method)."
        }
    }
}

/// One recovery position retained by a native client. `sequence` is the next
/// PTY byte the renderer needs, not the last byte it rendered.
public struct WarrenRemoteRecoveryAnchor: Hashable, Sendable {
    public let epoch: UInt64
    public let sequence: UInt64

    public init(epoch: UInt64, sequence: UInt64) {
        self.epoch = epoch
        self.sequence = sequence
    }
}

private enum WarrenRemoteSocketEvent: Sendable {
    case welcome(version: String, capabilities: [String])
    case roster(WarrenRemoteRoster)
    case rosterDelta(WarrenRemoteRoster.Delta)
    case output(WarrenRemoteOutputFrame)
    case atomicState(WarrenRemoteAtomicState)
    case browserFrame(WarrenRemoteBrowserFrame)
    case anchor(WarrenRemoteOutputAnchor)
    case terminalResized(WarrenRemoteTerminalResize)
    case agentEvents(streamID: String, executionID: String, events: [WarrenRemoteAgentEvent])
    case recoveryFailed(sessionID: String, reason: String)
    case focusTaken(sessionID: String, attachmentID: String?)
    case focusGranted(sessionID: String, attachmentID: String?)
    case inputRejected(sessionID: String?, attachmentID: String?, message: String)
    case maintenance(message: String?)
    case disconnected(reason: String)
}

/// Owns one authenticated URLSession WebSocket and all request continuations
/// for that connection. A new instance is created for every reconnect; this
/// prevents a response from an old socket from completing a request on a new
/// socket.
private actor WarrenRemoteSocket {
    private static let requestTimeout: Duration = .seconds(15)
    /// Host-owned maintenance operations may scan unbounded local history.
    /// They remain correlated with the response but must not be failed by the
    /// short interactive RPC deadline.
    /// A handoff brief may wait minutes for the source Agent to write it, and
    /// a draft waits for a new terminal Agent to draw its prompt. The Host
    /// bounds both.
    private static let requestsWithoutTimeout: Set<String> = [
        "usage.rebuild", "session.handoff.brief", "session.draft",
    ]
    static let defaultHeartbeatInterval: Duration = .seconds(20)
    /// Received output acknowledged at once, without waiting for the delay.
    static let outputAckBytes = 32 * 1024
    /// Longest wait before a small amount of received output is acknowledged.
    static let outputAckDelay: Duration = .milliseconds(50)
    /// How long an app-level ping may go unanswered. Generous relative to the
    /// interval because the Host answers control frames one at a time per
    /// stream, so a slow request can legitimately delay a pong.
    static let defaultHeartbeatTimeout: Duration = .seconds(10)
    /// How long a probe triggered by wake, a network change, or a return to the
    /// foreground may go unanswered. Long enough for a Relay round trip on a
    /// slow mobile link, short enough that a half-open socket is replaced
    /// before the user starts typing into it.
    static let defaultProbeTimeout: Duration = .seconds(5)
    /// Bounds for the probe sent on return to the foreground. The deadline is
    /// a multiple of the round trips this socket has actually measured, so a
    /// dead LAN socket is replaced in half a second instead of five, while a
    /// slow Relay link still gets room to answer. A false failure costs one
    /// ordinary reconnect, which over a slow Relay is several round trips, so
    /// the ceiling grows to two measured round trips when those are slower
    /// than it, up to the ordinary probe timeout.
    static let resumeProbeFloor: Duration = .milliseconds(500)
    static let resumeProbeCeiling: Duration = .milliseconds(1500)
    private static let resumeProbeRoundTrips = 4
    private static let roundTripSampleLimit = 4
    private let terminalStateFormats: Set<String>
    /// Hard deadline for the authenticated welcome. Mobile networks may spend
    /// several seconds on DNS, TLS, and proxy negotiation before it arrives,
    /// so the default stays generous; loopback callers pass a shorter deadline
    /// because a vanished listener should be retried promptly.
    private let welcomeTimeout: Duration

    let events: AsyncThrowingStream<WarrenRemoteSocketEvent, Error>

    private let adapter: any WarrenWebSocketTaskAdapter
    private let codec: WarrenWireCodec
    private var continuation: AsyncThrowingStream<WarrenRemoteSocketEvent, Error>.Continuation?
    private var receiveTask: Task<Void, Never>?
    private var welcomeContinuation: CheckedContinuation<String, Error>?
    private var welcomeResult: Result<String, WarrenRemoteClientError>?
    private var requests: [String: CheckedContinuation<Data, Error>] = [:]
    private var requestTimeoutTasks: [String: Task<Void, Never>] = [:]
    private var heartbeatTask: Task<Void, Never>?
    private var isClosed = false
    private var welcomeHostID: String?
    private var welcomeAccessScopeID: String?
    /// Taken from the welcome so the heartbeat decision stays local to the
    /// socket that negotiated it.
    private var supportsAppHeartbeat = false
    /// output-ack-v1: received terminal output is acknowledged per Session.
    private var supportsOutputAck = false
    private var outputAcks: [String: PendingOutputAck] = [:]
    private var outputAckFlushTask: Task<Void, Never>?
    private var heartbeatSequence = 0
    private var pendingHeartbeatID: String?
    /// The latest app ping and when it left, kept apart from
    /// `pendingHeartbeatID` because any inbound frame clears that one.
    private var lastHeartbeatSent: (id: String, at: ContinuousClock.Instant)?
    /// The id a doubt probe is waiting for. Set only by `probeNow`, so ordinary
    /// inbound frames (including stale ones buffered while the app was
    /// suspended) cannot satisfy it; only this ping's pong can.
    private var strictProbeID: String?
    private var recentRoundTrips: [Duration] = []
    private var protocolPingInFlight = false
    private var livenessDeadline: ContinuousClock.Instant?
    private var livenessDeadlineTask: Task<Void, Never>?
    private let probeTimeout: Duration
    private let heartbeatInterval: Duration
    private let heartbeatTimeout: Duration

    init(
        adapter: any WarrenWebSocketTaskAdapter,
        codec: WarrenWireCodec = WarrenWireCodec(),
        terminalStateFormats: Set<String>,
        welcomeTimeout: Duration = WarrenRemoteNetworking.defaultWelcomeTimeout,
        probeTimeout: Duration = WarrenRemoteSocket.defaultProbeTimeout,
        heartbeatInterval: Duration = WarrenRemoteSocket.defaultHeartbeatInterval,
        heartbeatTimeout: Duration = WarrenRemoteSocket.defaultHeartbeatTimeout
    ) {
        self.adapter = adapter
        self.codec = codec
        self.terminalStateFormats = terminalStateFormats
        self.welcomeTimeout = welcomeTimeout
        self.probeTimeout = probeTimeout
        self.heartbeatInterval = heartbeatInterval
        self.heartbeatTimeout = heartbeatTimeout
        // A peer can stream terminal bytes and Agent deltas faster than a
        // suspended iOS consumer can drain them. Bound the socket queue so a
        // stalled scene cannot retain an unbounded transcript; the model's
        // sequence/anchor recovery repairs any dropped tail after resume.
        let pair = AsyncThrowingStream<WarrenRemoteSocketEvent, Error>.makeStream(
            bufferingPolicy: .bufferingNewest(2048)
        )
        self.events = pair.stream
        self.continuation = pair.continuation
    }

    static func adapter(
        url: URL,
        session: URLSession,
        maximumMessageSize: Int,
        onOpen: (@Sendable () -> Void)? = nil
    ) -> any WarrenWebSocketTaskAdapter {
        let task = session.webSocketTask(with: url)
        task.maximumMessageSize = maximumMessageSize
        if let onOpen { task.delegate = WarrenWebSocketOpenObserver(onOpen: onOpen) }
        return URLSessionWebSocketTaskAdapter(task: task)
    }

    func connect(
        token: String,
        isRelay: Bool = false,
        clientID: String? = nil,
        capabilities: [String] = [
            "roster-delta",
            "pane-groups-v1",
            WarrenRemoteAgentCapability.timeline,
            WarrenRemoteAgentCapability.interactions,
            WarrenRemoteAgentCapability.interrupt,
            WarrenRemoteAgentCapability.attachments,
            WarrenRemoteAgentCapability.goals,
            WarrenRemoteAgentCapability.config,
            WarrenRemoteCapability.appHeartbeat,
            WarrenRemoteCapability.agentCausation,
        ]
    ) async throws -> String {
        guard !isClosed else { throw WarrenRemoteClientError.closed }
        await adapter.resume()
        receiveTask = Task { [weak self] in await self?.receiveLoop() }

        var auth: [String: Any] = [
            "t": "auth",
            "version": WarrenRemoteClient.protocolVersion,
            "capabilities": capabilities,
            "terminalStateFormats": terminalStateFormats.sorted(),
        ]
        if isRelay {
            auth["access_token"] = token
            if let clientID, !clientID.isEmpty { auth["client_id"] = clientID }
        } else {
            auth["token"] = token
        }
        let authPayload = Self.json(auth)
        let authByteCount = authPayload.utf8.count
        guard authByteCount <= WarrenRemoteClient.maximumJSONMessageBytes else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "JSON auth",
                actual: authByteCount,
                limit: WarrenRemoteClient.maximumJSONMessageBytes
            )
        }
        // URLSession's async send can remain suspended while a daemon is
        // replacing its listener during a Ghostline handoff. Run it as an
        // unstructured task so the welcome timeout below remains a hard
        // deadline even when the adapter does not promptly observe task
        // cancellation. `fail` closes the adapter on either send failure or
        // timeout, allowing the outer connection loop to create a fresh
        // socket and retry.
        let authSendTask = Task { [weak self] in
            do {
                try await self?.adapter.send(.text(authPayload))
            } catch {
                guard !Task.isCancelled else { return }
                await self?.fail(error)
            }
        }
        defer { authSendTask.cancel() }

        do {
            return try await withTaskCancellationHandler(operation: {
                try await withThrowingTaskGroup(of: String.self) { group in
                    group.addTask { try await self.waitForWelcome() }
                    group.addTask {
                        try await Task.sleep(for: self.welcomeTimeout)
                        throw WarrenRemoteClientError.requestTimedOut("welcome")
                    }
                    let value = try await group.next()!
                    group.cancelAll()
                    return value
                }
            }, onCancel: {
                Task { await self.close() }
            })
        } catch {
            fail(error)
            throw error
        }
    }

    func replicaIdentity() -> (hostID: String, accessScopeID: String)? {
        guard let welcomeHostID, let welcomeAccessScopeID,
              !welcomeHostID.isEmpty, !welcomeAccessScopeID.isEmpty else { return nil }
        return (welcomeHostID, welcomeAccessScopeID)
    }

    /// Keeps otherwise quiet LAN/relay connections alive, and proves the Host is
    /// answering rather than merely that the socket is open.
    ///
    /// The protocol-level ping only reaches whatever terminates the WebSocket,
    /// which over Relay is Relay itself; on its own it reports a healthy
    /// connection while the Host is unreachable. When the Host negotiated
    /// app-heartbeat-v1 an application ping is sent too, and only an inbound
    /// frame satisfies the probe. The protocol ping stays as the check for the
    /// client↔Relay hop and as the only liveness signal from an older Host.
    func startHeartbeat() {
        guard heartbeatTask == nil, !isClosed else { return }
        let interval = heartbeatInterval
        let timeout = heartbeatTimeout
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: interval)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                await self?.probe(within: timeout)
            }
        }
    }

    /// Probes the transport now instead of waiting out the remaining heartbeat
    /// interval. A Mac that just woke from sleep, or a client whose network
    /// changed underneath it, usually holds a socket that still looks alive
    /// until the first write fails; discovering that immediately turns a
    /// minutes-long silent stall into a normal reconnect.
    ///
    /// The deadline is shorter than the periodic one because the caller already
    /// has a reason to doubt the socket.
    ///
    /// When the Host negotiated app-heartbeat-v1 this is a strict probe: a
    /// fresh app ping is sent and only its own pong satisfies the deadline. The
    /// socket may still be holding frames buffered before the app was
    /// suspended, so treating any inbound frame as proof would let a dead
    /// socket pass (the Session page streams terminal output, which does exactly
    /// that). Without app-heartbeat-v1 the protocol pong / inbound activity
    /// remains the only signal, as before.
    func probeNow(within timeout: Duration? = nil) {
        probe(within: timeout ?? probeTimeout, strict: true)
    }

    /// The deadline for a probe after the app was away: a few of the slowest
    /// recent round trips, bounded. Without a measurement (a Host with no app
    /// heartbeat, or a socket younger than one heartbeat) the ceiling applies.
    var resumeProbeTimeout: Duration {
        guard let slowest = recentRoundTrips.max() else { return Self.resumeProbeCeiling }
        let scaled = slowest * Self.resumeProbeRoundTrips
        let ceiling = min(max(Self.resumeProbeCeiling, slowest * 2), Self.defaultProbeTimeout)
        return min(max(scaled, Self.resumeProbeFloor), ceiling)
    }

    private func recordPong(id: String?) {
        guard let id, let sent = lastHeartbeatSent, sent.id == id else { return }
        lastHeartbeatSent = nil
        recentRoundTrips.append(ContinuousClock.now - sent.at)
        if recentRoundTrips.count > Self.roundTripSampleLimit {
            recentRoundTrips.removeFirst(recentRoundTrips.count - Self.roundTripSampleLimit)
        }
        // A strict probe is only satisfied here, by its own pong. For a periodic
        // heartbeat this is a no-op after `noteInboundActivity` already cleared.
        clearLivenessDeadline()
    }

    /// Arms one deadline that covers both pings. Neither send is awaited here:
    /// on a half-open socket a protocol ping's pong never arrives and its
    /// completion only fires once TCP gives up, minutes later. Waiting for it
    /// before arming the deadline left the connection looking healthy for that
    /// whole time.
    private func probe(within timeout: Duration, strict: Bool = false) {
        guard !isClosed else { return }
        armLivenessDeadline(at: .now + timeout)
        sendProtocolPing()
        sendApplicationHeartbeat(strict: strict)
    }

    /// Acknowledges terminal output as it arrives off the socket. The Host
    /// holds output back once about one round trip of it is unacknowledged,
    /// so acks are sent promptly: every `outputAckBytes`, or after
    /// `outputAckDelay` for a trickle. They are fire-and-forget and need no
    /// response; a lost one is superseded by the next.
    private func noteOutputReceived(sessionID: String, epoch: UInt64, sequence: UInt64, byteCount: Int) {
        guard supportsOutputAck, !isClosed, byteCount > 0 else { return }
        let end = sequence &+ UInt64(byteCount)
        var pending = outputAcks[sessionID] ?? PendingOutputAck(epoch: epoch, sequence: end, unsentBytes: 0)
        if pending.epoch != epoch || end > pending.sequence {
            pending.epoch = epoch
            pending.sequence = end
        }
        pending.unsentBytes += byteCount
        outputAcks[sessionID] = pending
        if pending.unsentBytes >= Self.outputAckBytes {
            sendOutputAck(sessionID: sessionID)
        } else if outputAckFlushTask == nil {
            outputAckFlushTask = Task { [weak self] in
                try? await Task.sleep(for: Self.outputAckDelay)
                await self?.flushOutputAcks()
            }
        }
    }

    private func flushOutputAcks() {
        outputAckFlushTask = nil
        for sessionID in outputAcks.keys {
            sendOutputAck(sessionID: sessionID)
        }
    }

    private func sendOutputAck(sessionID: String) {
        guard var pending = outputAcks[sessionID], pending.unsentBytes > 0, !isClosed else { return }
        pending.unsentBytes = 0
        outputAcks[sessionID] = pending
        let text = Self.json([
            "t": "request",
            "method": "session.ack",
            "params": ["id": sessionID, "epoch": pending.epoch, "sequence": pending.sequence],
        ])
        let adapter = adapter
        Task { [weak self] in
            do {
                try await adapter.send(.text(text))
            } catch {
                await self?.fail(error)
            }
        }
    }

    private func sendProtocolPing() {
        guard !protocolPingInFlight else { return }
        protocolPingInFlight = true
        let adapter = adapter
        Task { [weak self] in
            do {
                try await adapter.ping()
                await self?.protocolPingAnswered()
            } catch {
                await self?.fail(error)
            }
        }
    }

    private func protocolPingAnswered() {
        protocolPingInFlight = false
        // An older Host has no application pong, so the protocol pong is the
        // only proof available. With app-heartbeat-v1 it only proves Relay.
        guard !supportsAppHeartbeat else { return }
        clearLivenessDeadline()
    }

    /// Sends one app-level ping, keeping at most a single probe outstanding.
    ///
    /// A strict (doubt) probe sends a fresh ping even when an older one is still
    /// pending: a pong for a ping sent before the app was suspended may itself
    /// be a stale buffered frame, so it cannot prove the Host is reachable now.
    private func sendApplicationHeartbeat(strict: Bool = false) {
        guard supportsAppHeartbeat, !isClosed else { return }
        guard strict || pendingHeartbeatID == nil else { return }
        heartbeatSequence += 1
        let id = "ios-ping-\(heartbeatSequence)"
        pendingHeartbeatID = id
        lastHeartbeatSent = (id, .now)
        if strict { strictProbeID = id }
        let adapter = adapter
        Task { [weak self] in
            do {
                try await adapter.send(.text(#"{"t":"ping","id":"\#(id)"}"#))
            } catch {
                await self?.fail(error)
            }
        }
    }

    /// Keeps the earliest deadline, so a periodic heartbeat cannot postpone a
    /// shorter probe that is already running.
    private func armLivenessDeadline(at deadline: ContinuousClock.Instant) {
        if let current = livenessDeadline, current <= deadline { return }
        livenessDeadline = deadline
        livenessDeadlineTask?.cancel()
        livenessDeadlineTask = Task { [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard !Task.isCancelled else { return }
            await self?.failUnansweredProbe(deadline)
        }
    }

    private func failUnansweredProbe(_ deadline: ContinuousClock.Instant) {
        guard livenessDeadline == deadline, !isClosed else { return }
        let message = supportsAppHeartbeat
            ? "The Host stopped answering heartbeats."
            : "The connection stopped responding."
        fail(WarrenRemoteClientError.requestFailed(message))
    }

    private func clearLivenessDeadline() {
        pendingHeartbeatID = nil
        strictProbeID = nil
        livenessDeadline = nil
        livenessDeadlineTask?.cancel()
        livenessDeadlineTask = nil
    }

    /// A periodic heartbeat accepts any inbound frame: the Host answers control
    /// requests one at a time per stream, so a slow request can delay a pong
    /// behind streaming output and closing a healthy socket would be wrong.
    ///
    /// A strict (doubt) probe does not: frames buffered while the app was
    /// suspended are delivered right after resume and would otherwise satisfy
    /// the probe even though the socket is dead. Only the matching pong clears
    /// that deadline, in `recordPong`.
    private func noteInboundActivity() {
        guard strictProbeID == nil else { return }
        guard pendingHeartbeatID != nil || livenessDeadline != nil else { return }
        clearLivenessDeadline()
    }

    private func waitForWelcome() async throws -> String {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                if let welcomeResult {
                    self.welcomeResult = nil
                    continuation.resume(with: welcomeResult)
                    return
                }
                welcomeContinuation = continuation
                if isClosed {
                    welcomeContinuation = nil
                    continuation.resume(throwing: WarrenRemoteClientError.closed)
                }
            }
        }, onCancel: {
            Task { await self.cancelWelcomeWait() }
        })
    }

    private func cancelWelcomeWait() {
        guard let welcomeContinuation else { return }
        self.welcomeContinuation = nil
        welcomeContinuation.resume(throwing: CancellationError())
    }

    func request(_ method: String, params: [String: String]) async throws -> Data {
        var jsonParams: [String: String] = [:]
        for (key, value) in params { jsonParams[key] = value }
        let data = (try? JSONSerialization.data(withJSONObject: jsonParams)) ?? Data("{}".utf8)
        return try await request(method, paramsData: data)
    }

    func request(_ method: String, paramsData: Data) async throws -> Data {
        return try await request(
            method,
            paramsData: paramsData,
            timeout: Self.requestsWithoutTimeout.contains(method) ? nil : Self.requestTimeout
        )
    }

    private func request(
        _ method: String,
        paramsData: Data,
        timeout: Duration?
    ) async throws -> Data {
        guard !isClosed else { throw WarrenRemoteClientError.closed }
        guard paramsData.count <= WarrenRemoteClient.maximumJSONMessageBytes else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "JSON request parameters",
                actual: paramsData.count,
                limit: WarrenRemoteClient.maximumJSONMessageBytes
            )
        }
        let id = UUID().uuidString.lowercased()
        let text = Self.json([
            "t": "request",
            "id": id,
            "method": method,
            "params": (try? JSONSerialization.jsonObject(with: paramsData)) ?? [:],
        ])
        let textByteCount = text.utf8.count
        guard textByteCount <= WarrenRemoteClient.maximumJSONMessageBytes else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "JSON request",
                actual: textByteCount,
                limit: WarrenRemoteClient.maximumJSONMessageBytes
            )
        }
        return try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                requests[id] = continuation
                if let timeout {
                    requestTimeoutTasks[id] = Task { [weak self] in
                        try? await Task.sleep(for: timeout)
                        guard !Task.isCancelled else { return }
                        await self?.failRequest(id, error: WarrenRemoteClientError.requestTimedOut(method))
                    }
                }
                Task { [weak self] in
                    do {
                        try await self?.adapter.send(.text(text))
                    } catch {
                        await self?.fail(error)
                    }
                }
                if Task.isCancelled {
                    failRequest(id, error: WarrenRemoteClientError.closed)
                }
            }
        }, onCancel: {
            Task { await self.failRequest(id, error: WarrenRemoteClientError.closed) }
        })
    }

    func sendBinary(_ bytes: [UInt8]) async throws {
        guard !isClosed else { throw WarrenRemoteClientError.closed }
        guard bytes.count <= codec.maximumEnvelopeBytes else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "DENB",
                actual: bytes.count,
                limit: codec.maximumEnvelopeBytes
            )
        }
        do {
            try await adapter.send(.binary(bytes))
        } catch {
            fail(error)
            throw error
        }
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        receiveTask?.cancel()
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        livenessDeadlineTask?.cancel()
        livenessDeadlineTask = nil
        livenessDeadline = nil
        pendingHeartbeatID = nil
        strictProbeID = nil
        requestTimeoutTasks.values.forEach { $0.cancel() }
        requestTimeoutTasks.removeAll()
        welcomeContinuation?.resume(throwing: WarrenRemoteClientError.closed)
        welcomeContinuation = nil
        welcomeResult = nil
        requests.values.forEach { $0.resume(throwing: WarrenRemoteClientError.closed) }
        requests.removeAll()
        continuation?.finish()
        continuation = nil
        Task { await adapter.cancel() }
    }

    private func fail(_ error: Error) {
        guard !isClosed else { return }
        isClosed = true
        receiveTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        livenessDeadlineTask?.cancel()
        livenessDeadlineTask = nil
        livenessDeadline = nil
        pendingHeartbeatID = nil
        strictProbeID = nil
        requestTimeoutTasks.values.forEach { $0.cancel() }
        requestTimeoutTasks.removeAll()
        welcomeContinuation?.resume(throwing: error)
        welcomeContinuation = nil
        requests.values.forEach { $0.resume(throwing: error) }
        requests.removeAll()
        continuation?.finish(throwing: error)
        continuation = nil
        Task { await adapter.cancel() }
    }

    private func failRequest(_ id: String, error: Error) {
        requestTimeoutTasks.removeValue(forKey: id)?.cancel()
        requests.removeValue(forKey: id)?.resume(throwing: error)
    }

    private func receiveLoop() async {
        do {
            while !Task.isCancelled, !isClosed {
                let message = try await adapter.receive()
                noteInboundActivity()
                switch message {
                case .binary(let bytes):
                    guard bytes.count <= codec.maximumEnvelopeBytes else {
                        throw WarrenRemoteClientError.messageTooLarge(
                            kind: "DENB",
                            actual: bytes.count,
                            limit: codec.maximumEnvelopeBytes
                        )
                    }
                    let decoded = try codec.decodeFrame(bytes)
                    switch decoded {
                    case .output(let frame):
                        guard let sessionID = UUID(uuidString: frame.header.sessionID.description) else {
                            throw WarrenRemoteClientError.invalidResponse
                        }
                        let outputSessionID = sessionID.uuidString.lowercased()
                        _ = continuation?.yield(.output(WarrenRemoteOutputFrame(
                            sessionID: outputSessionID,
                            epoch: frame.header.epoch,
                            sequence: frame.header.sequence,
                            payload: frame.payload
                        )))
                        noteOutputReceived(
                            sessionID: outputSessionID,
                            epoch: frame.header.epoch,
                            sequence: frame.header.sequence,
                            byteCount: frame.payload.count
                        )
                    case .atomicState(let frame):
                        guard let sessionID = UUID(uuidString: frame.header.sessionID.description) else {
                            throw WarrenRemoteClientError.invalidResponse
                        }
                        guard terminalStateFormats.contains(frame.header.format) else {
                            throw WarrenRemoteClientError.unsupportedTerminalStateFormat(frame.header.format)
                        }
                        _ = continuation?.yield(.atomicState(WarrenRemoteAtomicState(
                            sessionID: sessionID.uuidString.lowercased(),
                            epoch: frame.header.epoch,
                            sequence: frame.header.sequence,
                            format: frame.header.format,
                            payload: frame.payload
                        )))
                    case .browserFrame(let frame):
                        // The format is not re-checked here: decodeBrowserFrame
                        // refuses a frame whose encoding it does not know, so a
                        // second guard would be unreachable and would suggest
                        // this boundary owns a rule the codec already enforces.
                        guard let sessionID = UUID(uuidString: frame.header.sessionID.description) else {
                            throw WarrenRemoteClientError.invalidResponse
                        }
                        _ = continuation?.yield(.browserFrame(WarrenRemoteBrowserFrame(
                            sessionID: sessionID.uuidString.lowercased(),
                            epoch: frame.header.epoch,
                            sequence: frame.header.sequence,
                            format: frame.header.format,
                            payload: frame.payload
                        )))
                    case .input:
                        throw WarrenRemoteClientError.invalidResponse
                    }
                case .text(let text):
                    let byteCount = text.utf8.count
                    guard byteCount <= WarrenRemoteClient.maximumJSONMessageBytes else {
                        throw WarrenRemoteClientError.messageTooLarge(
                            kind: "JSON",
                            actual: byteCount,
                            limit: WarrenRemoteClient.maximumJSONMessageBytes
                        )
                    }
                    try await handleText(Data(text.utf8))
                }
            }
        } catch {
            guard !Task.isCancelled, !isClosed else { return }
            _ = continuation?.yield(.disconnected(reason: error.localizedDescription))
            fail(error)
        }
    }

    private func handleText(_ data: Data) async throws {
        guard data.count <= WarrenRemoteClient.maximumJSONMessageBytes else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "JSON",
                actual: data.count,
                limit: WarrenRemoteClient.maximumJSONMessageBytes
            )
        }
        if let message = try? WarrenThreadJSONCodec.decoder.decode(WarrenRemoteRoster.StreamMessage.self, from: data) {
            if message.type == "roster", let state = message.state {
                _ = continuation?.yield(.roster(state))
                return
            }
            if message.type == "roster.delta", let delta = message.delta {
                _ = continuation?.yield(.rosterDelta(delta))
                return
            }
        }

        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["t"] as? String else {
            return
        }
        // Heartbeats are transport bookkeeping and never reach the model.
        if type == "pong" {
            recordPong(id: object["id"] as? String)
            return
        }
        switch type {
        case "welcome":
            let version = object["version"] as? String ?? "unknown"
            guard WarrenRemoteClient.compatibleProtocolVersion(version, with: WarrenRemoteClient.protocolVersion) else {
                let error = WarrenRemoteClientError.incompatibleProtocol(expected: WarrenRemoteClient.protocolVersion, received: version)
                if let welcomeContinuation {
                    self.welcomeContinuation = nil
                    welcomeContinuation.resume(throwing: error)
                } else {
                    welcomeResult = .failure(error)
                }
                throw error
            }
            guard let host = object["host"] as? [String: Any],
                  let hostID = host["id"] as? String, !hostID.isEmpty,
                  let accessScopeID = object["accessScopeId"] as? String,
                  !accessScopeID.isEmpty else {
                let error = WarrenRemoteClientError.invalidResponse
                if let welcomeContinuation {
                    self.welcomeContinuation = nil
                    welcomeContinuation.resume(throwing: error)
                } else {
                    welcomeResult = .failure(error)
                }
                throw error
            }
            welcomeHostID = hostID
            welcomeAccessScopeID = accessScopeID
            if let welcomeContinuation {
                self.welcomeContinuation = nil
                welcomeContinuation.resume(returning: version)
            } else {
                welcomeResult = .success(version)
            }
            let capabilities = (object["capabilities"] as? [String]) ?? []
            supportsAppHeartbeat = capabilities.contains(WarrenRemoteCapability.appHeartbeat)
            supportsOutputAck = capabilities.contains(WarrenRemoteCapability.outputAck)
            _ = continuation?.yield(.welcome(version: version, capabilities: capabilities))
        case "response":
            // A refused DENB input frame is answered without a request id: the
            // frame never had one. Attribute it to its Session instead of
            // dropping an anonymous error.
            if object["ok"] as? Bool == false, object["code"] as? String == "input_rejected" {
                _ = continuation?.yield(.inputRejected(
                    sessionID: object["session"] as? String,
                    attachmentID: object["attachmentId"] as? String,
                    message: object["error"] as? String ?? "Input rejected"
                ))
                return
            }
            guard let id = object["id"] as? String else { return }
            if object["ok"] as? Bool == true {
                let value = object["result"] ?? NSNull()
                let encoded = (try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed]))
                    ?? Data("null".utf8)
                requestTimeoutTasks.removeValue(forKey: id)?.cancel()
                requests.removeValue(forKey: id)?.resume(returning: encoded)
            } else {
                let message = object["error"] as? String ?? "Remote request failed"
                let code = object["code"] as? String
                let details: [String: WarrenRemoteJSONValue]? = {
                    guard let raw = object["details"],
                          JSONSerialization.isValidJSONObject(raw),
                          let data = try? JSONSerialization.data(withJSONObject: raw) else { return nil }
                    return try? WarrenThreadJSONCodec.decoder.decode([String: WarrenRemoteJSONValue].self, from: data)
                }()
                requestTimeoutTasks.removeValue(forKey: id)?.cancel()
                if let code, !code.isEmpty {
                    requests.removeValue(forKey: id)?.resume(throwing: WarrenRemoteClientError.requestFailedWithCode(code: code, message: message, details: details))
                } else {
                    requests.removeValue(forKey: id)?.resume(throwing: WarrenRemoteClientError.requestFailed(message))
                }
            }
        case "error":
            // Headless uses `error`; Relay's upgrade boundary uses `message`.
            // Preserve the server's reason so a rejected ticket, offline Host,
            // or expired capability is actionable in the mobile connection
            // banner instead of collapsing everything into one generic error.
            let message = object["error"] as? String
                ?? object["message"] as? String
                ?? "Remote authentication failed"
            let error: WarrenRemoteClientError
            if object["code"] as? String == "host_offline" {
                // Relay already waited ~15s for the Host before saying this, so
                // it is a fact about the Host rather than a transport hiccup.
                // Carrying the name and last-seen time through means the client
                // can show a sentence instead of a code.
                error = .hostOffline(detail: Self.hostOfflineDetail(from: object))
            } else if message.hasPrefix("incompatible protocol version:") || message.hasPrefix("upgrade required:") {
                error = .upgradeRequired(message)
            } else {
                error = .authenticationFailed(message)
            }
            if let welcomeContinuation {
                self.welcomeContinuation = nil
                welcomeContinuation.resume(throwing: error)
            } else {
                welcomeResult = .failure(error)
            }
            throw error
        case "attached", "synced":
            guard let sessionID = object["session"] as? String,
                  let epoch = Self.uint64(object["epoch"]),
                  let sequence = Self.uint64(object["sequence"]) else { return }
            let reanchor = object["reanchor"] as? Bool ?? (type == "attached")
            _ = continuation?.yield(.anchor(WarrenRemoteOutputAnchor(
                sessionID: sessionID,
                epoch: epoch,
                sequence: sequence,
                reanchor: type == "synced" ? false : reanchor,
                synced: type == "synced",
                grid: type == "attached" ? Self.grid(object) : nil
            )))
        case "resized":
            guard let sessionID = object["session"] as? String,
                  let epoch = Self.uint64(object["epoch"]),
                  let sequence = Self.uint64(object["sequence"]),
                  let grid = Self.grid(object) else { return }
            _ = continuation?.yield(.terminalResized(WarrenRemoteTerminalResize(
                sessionID: sessionID,
                epoch: epoch,
                sequence: sequence,
                grid: grid
            )))
        case "agent.events":
            guard let streamID = object["streamId"] as? String,
                  let executionID = object["executionId"] as? String,
                  let rawEvents = object["events"] as? [Any],
                  !streamID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !executionID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WarrenRemoteClientError.invalidResponse
            }
            guard data.count <= WarrenRemoteClient.maximumAgentEventBatchBytes else {
                throw WarrenRemoteClientError.messageTooLarge(
                    kind: "Agent event batch",
                    actual: data.count,
                    limit: WarrenRemoteClient.maximumAgentEventBatchBytes
                )
            }
            guard rawEvents.count <= WarrenRemoteClient.maximumAgentEventCount else {
                throw WarrenRemoteClientError.messageTooLarge(
                    kind: "Agent event batch",
                    actual: rawEvents.count,
                    limit: WarrenRemoteClient.maximumAgentEventCount
                )
            }
            // Canonical event decoding is strict: a malformed row invalidates
            // the batch because sequence continuity is part of the contract.
            let events: [WarrenRemoteAgentEvent]
            do {
                events = try rawEvents.map { value in
                    guard JSONSerialization.isValidJSONObject(value) else {
                        throw WarrenRemoteClientError.invalidResponse
                    }
                    let encoded = try JSONSerialization.data(withJSONObject: value)
                    guard encoded.count <= WarrenRemoteClient.maximumAgentEventBytes else {
                        throw WarrenRemoteClientError.messageTooLarge(
                            kind: "Agent event",
                            actual: encoded.count,
                            limit: WarrenRemoteClient.maximumAgentEventBytes
                        )
                    }
                    return try WarrenThreadJSONCodec.decoder.decode(WarrenRemoteAgentEvent.self, from: encoded)
                }
            } catch let error as WarrenRemoteClientError {
                if case .messageTooLarge = error { throw error }
                throw WarrenRemoteClientError.invalidResponse
            } catch {
                // A malformed batch cannot be sequence-repaired safely. Fail
                // the socket so the connection loop closes this replica and
                // reconnects through the normal bounded history handshake.
                throw WarrenRemoteClientError.invalidResponse
            }
            _ = continuation?.yield(.agentEvents(
                streamID: streamID,
                executionID: executionID,
                events: events
            ))
        case "recoveryFailed":
            guard let sessionID = object["session"] as? String else { return }
            _ = continuation?.yield(.recoveryFailed(
                sessionID: sessionID,
                reason: object["reason"] as? String ?? "recovery failed"
            ))
        case "focusTaken":
            guard let sessionID = object["session"] as? String else { return }
            _ = continuation?.yield(.focusTaken(
                sessionID: sessionID,
                attachmentID: object["attachmentId"] as? String
            ))
        case "focusGranted":
            guard let sessionID = object["session"] as? String else { return }
            _ = continuation?.yield(.focusGranted(
                sessionID: sessionID,
                attachmentID: object["attachmentId"] as? String
            ))
        case "maintenance":
            _ = continuation?.yield(.maintenance(message: object["message"] as? String))
        default:
            break
        }
    }

    private static func grid(_ object: [String: Any]) -> WarrenRemoteTerminalGrid? {
        guard let columns = uint64(object["cols"]), let rows = uint64(object["rows"]),
              columns <= UInt64(UInt16.max), rows <= UInt64(UInt16.max) else { return nil }
        return WarrenRemoteTerminalGrid(columns: Int(columns), rows: Int(rows))
    }

    private static func uint64(_ value: Any?) -> UInt64? {
        switch value {
        case let value as NSNumber: return value.uint64Value
        case let value as String: return UInt64(value)
        default: return nil
        }
    }

    private static func json(_ value: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
        return String(decoding: data, as: UTF8.self)
    }

    /// Relay's `host_offline` error frame carries `host_name` and
    /// `last_seen_at`; both are optional, so the copy degrades one step at a
    /// time rather than falling back to the raw code.
    private static func hostOfflineDetail(from object: [String: Any]) -> String {
        let lastSeen = (object["last_seen_at"] as? String).flatMap(warrenParseRelayTimestamp)
        return warrenHostOfflineDetail(hostName: object["host_name"] as? String, lastSeenAt: lastSeen)
    }
}

/// Cross-platform client for the `warren-headless` Host WebSocket API.
///
/// The client owns connection/reconnect state and emits typed events. SwiftUI
/// or AppKit consumers should observe `events()` and keep their own rendering
/// state; no WebSocket or renderer object needs to cross into a View.
public actor WarrenRemoteClient {
    public static let replayTerminalStateFormat = "ghostline-vt-replay-v1"
    public static let snapshotTerminalStateFormat = "ghostty-vt-snapshot-v1"
    /// The only screencast still-image format a Browser Session may emit
    /// (RFC 0022). It is checked separately from `terminalStateFormats` because
    /// a browser frame is never a terminal snapshot.
    public static let browserFrameFormat = "browser-frame-jpeg-v1"
    public static let protocolVersion = "4.0"
    /// Control JSON is deliberately smaller than the largest binary DENB
    /// snapshot. These limits are enforced before JSON decoding and again at
    /// the Agent event boundary so a malformed peer cannot grow one batch or
    /// one event without bound.
    public static let maximumJSONMessageBytes = 8 * 1024 * 1024
    public static let maximumAgentEventBatchBytes = 8 * 1024 * 1024
    public static let maximumAgentEventCount = 512
    public static let maximumAgentEventBytes = 1 * 1024 * 1024

    private struct Subscription: Sendable {
        let size: TerminalSize?
        let claimControl: Bool
        let attachmentID: String?
        let generation: UInt64
    }

    private let configuration: WarrenRemoteEndpointConfiguration
    private let urlSession: URLSession
    /// The Bolthole client of a remote endpoint. It outlives individual
    /// sockets so the encrypted session, and the LAN-or-relay path it found,
    /// is reused across reconnects.
    private var boltholeClient: BoltholeClient?
    /// Hard deadline for the authenticated welcome on this endpoint. Loopback
    /// endpoints retry faster because they have no DNS, TLS, or proxy step.
    private let welcomeTimeout: Duration
    private var accessToken: String
    private let advertisedCapabilities: [String]
    private var refreshToken: String?  // OAuth2-style refresh token for Relay
    private let refreshTokenHandler: (@Sendable (String) -> Void)?
    private let tokenUpdateHandler: (@Sendable (String, String?) -> Void)?
    /// Reports the Relay's authoritative host record id when the stored
    /// endpoint disagrees with it. The owner rewrites the endpoint and
    /// restarts, because the socket URL was already built from the stale id.
    private let relayHostIDCorrectionHandler: (@Sendable (String) -> Void)?
    private var relayIdentityCorrectionRequested = false
    /// Stop, rather than retry forever, once the Host or Relay has refused the
    /// credentials and they cannot be renewed. A phone opts in so it can ask
    /// for a new pairing instead of reconnecting against a closed door.
    private let stopsWhenCredentialsRejected: Bool
    /// Native pairing supplies a stable device identity so Relay capabilities
    /// remain bound to the same client across reconnects. Keeping this
    /// optional preserves compatibility with older capabilities that have no
    /// client_id claim.
    private let clientID: String?
    /// Scripted adapters consumed in order, one per connection attempt. A queue
    /// rather than a single value so a test can drive a reconnect, which is the
    /// only point where retained subscription intent is replayed.
    private var injectedTasks: [any WarrenWebSocketTaskAdapter] = []
    private let codec: WarrenWireCodec
    private let terminalStateFormats: Set<String>
    private let eventStream: AsyncStream<WarrenRemoteEvent>
    private var eventContinuation: AsyncStream<WarrenRemoteEvent>.Continuation?
    private var connectionTask: Task<Void, Never>?
    private var socket: WarrenRemoteSocket?
    private var running = false
    private var connectionState: WarrenRemoteConnectionState = .stopped
    private var rosterStorage: WarrenRemoteRoster?
    private var hostIdentity: (hostID: String, accessScopeID: String)?
    private var negotiatedCapabilities: Set<String> = []
    private var anchors: [String: WarrenRemoteRecoveryAnchor] = [:]
    /// Subscriptions survive a socket replacement. They are deliberately
    /// separate from recovery anchors: the latter advance with every frame,
    /// while this table records the user's current visibility intent.
    private var subscriptions: [String: Subscription] = [:]
    private var subscriptionGeneration: UInt64 = 0
    /// The single Session whose control lease this client currently holds.
    ///
    /// `Subscription.claimControl` records what one `session.subscribe` asked
    /// for and never expires, so every Session that was ever selected keeps a
    /// historical claim. Replaying those on reconnect made the Host apply a
    /// focus handoff and a PTY resize per retained surface, which is both a
    /// visible reflow and a burst of contention on the Host. Focus is the
    /// authoritative lease transition, so track it separately and restore only
    /// the claim that is still live.
    private var controlSessionID: String?
    /// The sleep between connection attempts, held so an environment change can
    /// end it early.
    private var backoffWaitTask: Task<Void, Never>?
    private var backoffResumeRequested = false
    /// Receives the steps of each connection attempt (credential refresh, TCP
    /// and TLS open, failures, backoff) so a slow reconnect can be attributed
    /// to one of them. Connection states alone cannot tell them apart.
    private var connectionPhaseObserver: (@Sendable (String) -> Void)?
    private var probeTimeout: Duration = WarrenRemoteSocket.defaultProbeTimeout
    private var heartbeatInterval: Duration = WarrenRemoteSocket.defaultHeartbeatInterval
    private var heartbeatTimeout: Duration = WarrenRemoteSocket.defaultHeartbeatTimeout
    private var reconnectDelay: @Sendable (Int) -> Int = { attempt in
        WarrenRemoteClient.reconnectDelayMilliseconds(attempt: attempt)
    }

    public init(
        configuration: WarrenRemoteEndpointConfiguration,
        urlSession: URLSession? = nil,
        codec: WarrenWireCodec = WarrenWireCodec(),
        terminalStateFormats: [String] = [WarrenRemoteClient.replayTerminalStateFormat],
        clientID: String? = nil,
        additionalCapabilities: [String] = [],
        refreshTokenHandler: (@Sendable (String) -> Void)? = nil,
        tokenUpdateHandler: (@Sendable (String, String?) -> Void)? = nil,
        relayHostIDCorrectionHandler: (@Sendable (String) -> Void)? = nil,
        stopsWhenCredentialsRejected: Bool = false
    ) {
        self.configuration = configuration
        self.urlSession = urlSession ?? WarrenRemoteNetworking.session(for: configuration)
        self.welcomeTimeout = WarrenRemoteNetworking.welcomeTimeout(for: configuration)
        self.accessToken = configuration.token
        // Extract refresh_token from endpoint metadata if available
        self.refreshToken = configuration.refreshToken
        self.refreshTokenHandler = refreshTokenHandler
        self.tokenUpdateHandler = tokenUpdateHandler
        self.relayHostIDCorrectionHandler = relayHostIDCorrectionHandler
        self.stopsWhenCredentialsRejected = stopsWhenCredentialsRejected
        self.advertisedCapabilities = [
            "roster-delta",
            "pane-groups-v1",
            WarrenRemoteAgentCapability.timeline,
            WarrenRemoteAgentCapability.interactions,
            WarrenRemoteAgentCapability.interrupt,
            WarrenRemoteAgentCapability.attachments,
            WarrenRemoteAgentCapability.goals,
            WarrenRemoteAgentCapability.config,
            WarrenRemoteCapability.appHeartbeat,
            WarrenRemoteCapability.agentCausation,
            WarrenRemoteCapability.outputAck,
        ] + additionalCapabilities
        self.clientID = clientID ?? configuration.clientID
        self.codec = codec
        self.terminalStateFormats = Set(terminalStateFormats.filter { !$0.isEmpty })
        let pair = AsyncStream<WarrenRemoteEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(4096)
        )
        self.eventStream = pair.stream
        self.eventContinuation = pair.continuation
    }

    /// Injection initializer for scripted WebSocket and protocol tests.
    public init(
        configuration: WarrenRemoteEndpointConfiguration,
        task: any WarrenWebSocketTaskAdapter,
        codec: WarrenWireCodec = WarrenWireCodec(),
        capabilities: [String] = ["roster-delta", "pane-groups-v1"],
        terminalStateFormats: [String] = [WarrenRemoteClient.replayTerminalStateFormat],
        urlSession: URLSession? = nil,
        clientID: String? = nil,
        refreshTokenHandler: (@Sendable (String) -> Void)? = nil,
        tokenUpdateHandler: (@Sendable (String, String?) -> Void)? = nil,
        relayHostIDCorrectionHandler: (@Sendable (String) -> Void)? = nil,
        stopsWhenCredentialsRejected: Bool = false
    ) {
        self.init(
            configuration: configuration,
            tasks: [task],
            codec: codec,
            capabilities: capabilities,
            terminalStateFormats: terminalStateFormats,
            urlSession: urlSession,
            clientID: clientID,
            refreshTokenHandler: refreshTokenHandler,
            tokenUpdateHandler: tokenUpdateHandler,
            relayHostIDCorrectionHandler: relayHostIDCorrectionHandler,
            stopsWhenCredentialsRejected: stopsWhenCredentialsRejected
        )
    }

    /// Injection initializer that scripts several connection attempts. Each
    /// adapter serves one attempt, so a test can observe what the client replays
    /// onto the replacement socket.
    public init(
        configuration: WarrenRemoteEndpointConfiguration,
        tasks: [any WarrenWebSocketTaskAdapter],
        codec: WarrenWireCodec = WarrenWireCodec(),
        capabilities: [String] = ["roster-delta", "pane-groups-v1"],
        terminalStateFormats: [String] = [WarrenRemoteClient.replayTerminalStateFormat],
        urlSession: URLSession? = nil,
        clientID: String? = nil,
        refreshTokenHandler: (@Sendable (String) -> Void)? = nil,
        tokenUpdateHandler: (@Sendable (String, String?) -> Void)? = nil,
        relayHostIDCorrectionHandler: (@Sendable (String) -> Void)? = nil,
        stopsWhenCredentialsRejected: Bool = false
    ) {
        self.configuration = configuration
        self.urlSession = urlSession ?? WarrenRemoteNetworking.session(for: configuration)
        self.welcomeTimeout = WarrenRemoteNetworking.welcomeTimeout(for: configuration)
        self.accessToken = configuration.token
        self.refreshToken = configuration.refreshToken
        self.refreshTokenHandler = refreshTokenHandler
        self.tokenUpdateHandler = tokenUpdateHandler
        self.relayHostIDCorrectionHandler = relayHostIDCorrectionHandler
        self.stopsWhenCredentialsRejected = stopsWhenCredentialsRejected
        self.advertisedCapabilities = capabilities
        self.clientID = clientID ?? configuration.clientID
        self.injectedTasks = tasks
        self.codec = codec
        self.terminalStateFormats = Set(terminalStateFormats.filter { !$0.isEmpty })
        let pair = AsyncStream<WarrenRemoteEvent>.makeStream(
            bufferingPolicy: .bufferingNewest(4096)
        )
        self.eventStream = pair.stream
        self.eventContinuation = pair.continuation
    }

    public nonisolated func events() -> AsyncStream<WarrenRemoteEvent> { eventStream }

    /// Shortens the liveness and backoff timings so tests do not wait them out.
    func overrideTimingForTesting(
        probeTimeout: Duration? = nil,
        heartbeatInterval: Duration? = nil,
        heartbeatTimeout: Duration? = nil,
        reconnectDelay: (@Sendable (Int) -> Int)? = nil
    ) {
        if let probeTimeout { self.probeTimeout = probeTimeout }
        if let heartbeatInterval { self.heartbeatInterval = heartbeatInterval }
        if let heartbeatTimeout { self.heartbeatTimeout = heartbeatTimeout }
        if let reconnectDelay { self.reconnectDelay = reconnectDelay }
    }

    public func observeConnectionPhases(_ observer: @escaping @Sendable (String) -> Void) {
        connectionPhaseObserver = observer
    }

    private func notePhase(_ phase: String) {
        connectionPhaseObserver?(phase)
    }

    public func start() {
        guard !running else { return }
        running = true
        setConnectionState(.connecting)
        connectionTask = Task { [weak self] in await self?.runConnectionLoop() }
    }

    public func stop() {
        running = false
        connectionTask?.cancel()
        connectionTask = nil
        if let boltholeClient {
            self.boltholeClient = nil
            Task { await boltholeClient.close() }
        }
        backoffWaitTask?.cancel()
        backoffWaitTask = nil
        let socket = socket
        self.socket = nil
        Task { await socket?.close() }
        setConnectionState(.stopped)
    }

    /// Creates (once) the Bolthole client for a remote endpoint. Nil when the
    /// endpoint's connect code is missing or malformed.
    private func remoteBoltholeClient() -> BoltholeClient? {
        if let boltholeClient { return boltholeClient }
        guard let connectionString = configuration.remoteConnectionString else { return nil }
        var options = BoltholeClient.Options()
        options.mode = configuration.remoteMode
        options.name = clientID
        guard let client = try? BoltholeClient(connectionString, options: options) else { return nil }
        boltholeClient = client
        return client
    }

    public func reconnectNow() {
        guard running else { return }
        let socket = socket
        self.socket = nil
        Task { await socket?.close() }
        setConnectionState(.reconnecting)
        resumeBackoff()
    }

    /// Verifies the current socket instead of waiting out the remaining
    /// heartbeat interval. Callers use this when the environment changed under
    /// the connection (wake from sleep, network change, window reactivated): a
    /// healthy socket answers and nothing else happens, a dead one fails now
    /// and the connection loop reconnects.
    ///
    /// With no socket the loop is waiting out a backoff delay that was computed
    /// before the environment changed. That wait is cut short: the change is a
    /// new opportunity, not the next failure in the old sequence.
    ///
    /// `timeout` overrides the probe deadline for a caller that knows how
    /// likely the socket is to be dead.
    public func probeConnection(timeout: Duration? = nil) async {
        guard running else { return }
        guard let socket else {
            resumeBackoff()
            return
        }
        await socket.probeNow(within: timeout)
    }

    /// The longest a resume probe waits before failing the socket. Callers
    /// that must act on the probe's verdict wait this long at most.
    public static let resumeProbeCeiling = WarrenRemoteSocket.resumeProbeCeiling

    /// Probes the socket after the app was suspended, with a deadline scaled
    /// to the round trips this socket has measured instead of the fixed
    /// wake-up deadline. A socket that survived answers in one round trip and
    /// is kept; a dead one is replaced as soon as that is evident.
    ///
    /// When the Host supports app-heartbeat-v1 this is a strict probe: frames
    /// already buffered when the app returns (terminal output on a Session
    /// page, roster deltas elsewhere) must not count as an answer, because a
    /// dead socket still delivers them. Only the pong for the ping this probe
    /// sends proves the Host is reachable.
    public func probeConnectionAfterResume() async {
        guard running else { return }
        guard let socket else {
            resumeBackoff()
            return
        }
        let timeout = await socket.resumeProbeTimeout
        await socket.probeNow(within: timeout)
    }

    /// Ends a pending backoff wait and restarts the delay sequence. A request
    /// that arrives while an attempt is in flight is kept, so a failure of that
    /// attempt retries at once instead of sleeping.
    private func resumeBackoff() {
        backoffResumeRequested = true
        backoffWaitTask?.cancel()
    }

    public func state() -> WarrenRemoteConnectionState { connectionState }
    public func roster() -> WarrenRemoteRoster? { rosterStorage }
    public func replicaNamespace() -> (hostID: String, accessScopeID: String)? { hostIdentity }
    public func recoveryAnchor(for sessionID: String) -> WarrenRemoteRecoveryAnchor? { anchors[sessionID] }

    /// Capabilities returned by the latest authenticated Host welcome. A
    /// reconnect replaces this set; callers should hide controls while the
    /// connection is negotiating rather than assuming a previous Host's
    /// capabilities still apply.
    public func capabilities() -> Set<String> { negotiatedCapabilities }

    public func supportsCapability(_ capability: String) -> Bool {
        negotiatedCapabilities.contains(capability)
    }

    public func request(_ method: String, params: [String: String] = [:]) async throws -> Data {
        guard let socket else { throw WarrenRemoteClientError.notConnected }
        return try await request(on: socket, method: method, params: params)
    }

    /// JSON-shaped request parameters for structured Agent View operations.
    /// The string overload above remains source-compatible with existing
    /// terminal calls.
    public func request(_ method: String, jsonParams: [String: Any] = [:]) async throws -> Data {
        guard let socket else { throw WarrenRemoteClientError.notConnected }
        let data = (try? JSONSerialization.data(withJSONObject: jsonParams)) ?? Data("{}".utf8)
        return try await request(on: socket, method: method, paramsData: data)
    }

    public func request<Value: Decodable>(
        _ method: String,
        params: [String: String] = [:],
        decoding type: Value.Type = Value.self
    ) async throws -> Value {
        let data = try await request(method, params: params)
        return try decode(data, as: type)
    }

    public func request<Value: Decodable>(
        _ method: String,
        jsonParams: [String: Any] = [:],
        decoding type: Value.Type = Value.self
    ) async throws -> Value {
        let data = try await request(method, jsonParams: jsonParams)
        return try decode(data, as: type)
    }

    /// Registers an ActivityKit push token with the Relay. This HTTP call is
    /// intentionally independent from the WebSocket connection: iOS may
    /// suspend the app immediately after the Activity is created.
    @discardableResult
    public func registerLiveActivityPushToken(sessionID: String, token: String) async throws -> Bool {
        guard configuration.isRelay else { throw WarrenRemoteClientError.invalidEndpoint }
        let data = try JSONSerialization.data(withJSONObject: [
            "session_id": sessionID,
            "push_token": token,
        ])
        let response = try await relayLiveActivityRequest(
            method: "POST",
            body: data,
            retryAfterRefresh: true
        )
        guard let value = try? JSONSerialization.jsonObject(with: response) as? [String: Any],
              value["registered"] as? Bool == true else {
            throw WarrenRemoteClientError.invalidResponse
        }
        return true
    }

    /// Removes a previously registered ActivityKit token. A best-effort
    /// caller may ignore failures when the Relay is already offline.
    @discardableResult
    public func unregisterLiveActivityPushToken(sessionID: String, token: String) async throws -> Bool {
        guard configuration.isRelay else { throw WarrenRemoteClientError.invalidEndpoint }
        let data = try JSONSerialization.data(withJSONObject: [
            "session_id": sessionID,
            "push_token": token,
        ])
        let response = try await relayLiveActivityRequest(
            method: "DELETE",
            body: data,
            retryAfterRefresh: true
        )
        guard let value = try? JSONSerialization.jsonObject(with: response) as? [String: Any] else {
            throw WarrenRemoteClientError.invalidResponse
        }
        return value["unregistered"] as? Bool == true
    }

    private func relayLiveActivityRequest(
        method: String,
        body: Data,
        retryAfterRefresh: Bool
    ) async throws -> Data {
        guard let url = configuration.relayLiveActivityRegistrationURL else {
            throw WarrenRemoteClientError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 15
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw WarrenRemoteClientError.invalidResponse
        }
        if http.statusCode == 401, retryAfterRefresh,
           await refreshRelayAccessToken() == .rotated {
            return try await relayLiveActivityRequest(
                method: method,
                body: body,
                retryAfterRefresh: false
            )
        }
        guard (200..<300).contains(http.statusCode) else {
            let detail = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let message = detail?.isEmpty == false ? detail! : "HTTP \(http.statusCode)"
            throw WarrenRemoteClientError.requestFailed("Relay live activity request failed: \(message)")
        }
        return data
    }

    /// Creates a Host-owned session in a workspace. The Host requires the
    /// workspace and rejects a request without one.
    @discardableResult
    public func createSession(
        workspaceID: String? = nil,
        command: String? = nil,
        kind: String? = nil,
        agentHandler: String? = nil,
        title: String? = nil,
        runtimeKind: String? = nil
    ) async throws -> WarrenRemoteSession {
        var params: [String: String] = [:]
        if let workspaceID, !workspaceID.isEmpty { params["workspace"] = workspaceID }
        if let command { params["command"] = command }
        if let kind { params["kind"] = kind }
        if let agentHandler { params["agentHandler"] = agentHandler }
        if let title { params["title"] = title }
        if let runtimeKind { params["runtimeKind"] = runtimeKind }
        return try await request("session.create", params: params, decoding: WarrenRemoteSession.self)
    }

    /// Replaces a chat (ACP) Session with a terminal Session that resumes the
    /// same provider conversation (RFC 0023 §6.12). `command` is the
    /// provider's terminal command without resume arguments; nil uses the
    /// provider's executable.
    public func handoffSession(sessionID: String, command: String? = nil) async throws -> WarrenRemoteSession {
        var params: [String: String] = ["id": sessionID]
        if let command, !command.isEmpty { params["command"] = command }
        return try await request("session.handoff", params: params, decoding: WarrenRemoteSession.self)
    }

    @discardableResult
    public func deleteSession(sessionID: String) async throws -> Bool {
        let result = try await request(
            "session.delete",
            params: ["id": sessionID],
            decoding: [String: Bool].self
        )
        return result["deleted"] ?? false
    }

    @discardableResult
    public func createWorkspace(
        projectID: String,
        branch: String,
        name: String? = nil,
        path: String? = nil
    ) async throws -> WarrenRemoteWorkspaceCreateResult {
        var params = ["project": projectID, "branch": branch]
        if let name { params["name"] = name }
        if let path { params["path"] = path }
        return try await request("workspace.create", params: params, decoding: WarrenRemoteWorkspaceCreateResult.self)
    }

    @discardableResult
    public func renameWorkspace(workspaceID: String, name: String) async throws -> Bool {
        let result = try await request(
            "workspace.rename",
            params: ["id": workspaceID, "name": name],
            decoding: [String: Bool].self
        )
        return result["renamed"] ?? false
    }

    @discardableResult
    public func deleteWorkspace(
        workspaceID: String,
        force: Bool = false,
        removeWorktree: Bool = false
    ) async throws -> Bool {
        let result = try await request(
            "workspace.remove",
            params: [
                "id": workspaceID,
                "force": force ? "true" : "false",
                "remove_worktree": removeWorktree ? "true" : "false",
            ],
            decoding: [String: Bool].self
        )
        return result["removed"] ?? false
    }

    private func request(
        on socket: WarrenRemoteSocket,
        method: String,
        params: [String: String]
    ) async throws -> Data {
        try await socket.request(method, params: params)
    }

    private func request(
        on socket: WarrenRemoteSocket,
        method: String,
        paramsData: Data
    ) async throws -> Data {
        try await socket.request(method, paramsData: paramsData)
    }

    private func request<Value: Decodable>(
        _ method: String,
        jsonData: Data,
        decoding type: Value.Type
    ) async throws -> Value {
        guard let socket else { throw WarrenRemoteClientError.notConnected }
        let data = try await request(on: socket, method: method, paramsData: jsonData)
        return try decode(data, as: type)
    }

    private func decode<Value: Decodable>(_ data: Data, as type: Value.Type) throws -> Value {
        do {
            return try WarrenThreadJSONCodec.decoder.decode(Value.self, from: data)
        } catch {
            throw WarrenRemoteClientError.invalidResponse
        }
    }

    private func jsonObject<Value: Encodable>(_ value: Value) -> Data {
        guard let data = try? WarrenThreadJSONCodec.encoder.encode(value),
              (try? JSONSerialization.jsonObject(with: data)) != nil else {
            return Data("{}".utf8)
        }
        return data
    }

    @discardableResult
    public func subscribe(
        sessionID: String,
        size: TerminalSize? = nil,
        anchor: WarrenRemoteRecoveryAnchor? = nil,
        claimControl: Bool = false
    ) async throws -> WarrenRemoteSubscriptionResult {
        let result = try await subscribe(
            sessionID: sessionID,
            size: size,
            anchor: anchor,
            claimControl: claimControl,
            record: true
        )
        return result
    }

    private func subscribe(
        sessionID: String,
        size: TerminalSize?,
        anchor: WarrenRemoteRecoveryAnchor?,
        claimControl: Bool,
        record: Bool,
        socket: WarrenRemoteSocket? = nil
    ) async throws -> WarrenRemoteSubscriptionResult {
        var params = ["id": sessionID, "claim": claimControl ? "true" : "false"]
        if let size {
            params["cols"] = String(size.columns)
            params["rows"] = String(size.rows)
        }
        if let anchor {
            params["epoch"] = String(anchor.epoch)
            params["sequence"] = String(anchor.sequence)
        }
        if record {
            // Record intent before the request starts. A Session can be
            // selected while the socket is reconnecting; retaining that
            // intent lets the next socket restore it automatically.
            subscriptionGeneration &+= 1
            subscriptions[sessionID] = Subscription(
                size: size,
                claimControl: claimControl,
                attachmentID: nil,
                generation: subscriptionGeneration
            )
            if claimControl {
                controlSessionID = sessionID
            } else if controlSessionID == sessionID {
                controlSessionID = nil
            }
        }
        let intentGeneration = subscriptions[sessionID]?.generation
        let data: Data
        if let socket { data = try await request(on: socket, method: "session.subscribe", params: params) }
        else { data = try await request("session.subscribe", params: params) }
        let result = try decode(data, as: WarrenRemoteSubscriptionResult.self)
        // A restore request may complete after the UI unsubscribed the
        // Session. Do not resurrect that intent (or its attachment) on a
        // late response; only update an intent that still has the same token.
        if let intentGeneration,
           subscriptions[sessionID]?.generation == intentGeneration {
            subscriptions[sessionID] = Subscription(
                size: size,
                claimControl: claimControl,
                attachmentID: result.attachmentID,
                generation: intentGeneration
            )
        }
        return result
    }

    @discardableResult
    public func unsubscribe(sessionID: String) async throws -> Bool {
        // Remove the local visibility intent before waiting for the Host. If
        // the socket is already down there is no request to send, but a later
        // reconnect must still not resurrect a Session the user left.
        subscriptionGeneration &+= 1
        subscriptions.removeValue(forKey: sessionID)
        if controlSessionID == sessionID {
            controlSessionID = nil
        }
        let result = try await request(
            "session.unsubscribe",
            params: ["id": sessionID],
            decoding: [String: Bool].self
        )
        return result["unsubscribed"] ?? false
    }

    @discardableResult
    public func focus(
        sessionID: String,
        focused: Bool = true,
        size: TerminalSize? = nil,
        agentOnly: Bool = false
    ) async throws -> WarrenRemoteFocusResult {
        var params = ["id": sessionID, "focused": focused ? "true" : "false"]
        if agentOnly { params["agent"] = "true" }
        if focused, let size {
            params["cols"] = String(size.columns)
            params["rows"] = String(size.rows)
        }
        // An Agent-only focus is acknowledged without taking the terminal PTY
        // lease, so it must not change which subscription a reconnect reclaims.
        // A release is recorded before the request: if it fails in transit the
        // Host drops the lease when the socket does, and reclaiming it on the
        // next socket would resize a runtime this client no longer drives.
        if !agentOnly, !focused, controlSessionID == sessionID {
            controlSessionID = nil
        }
        let result = try await request(
            "session.focus",
            params: params,
            decoding: WarrenRemoteFocusResult.self
        )
        if !agentOnly, focused, result.focused {
            controlSessionID = sessionID
            if let size { recordSubscribedSize(size, for: sessionID) }
        }
        return result
    }

    /// Keeps the recorded viewport aligned with the last size this client asked
    /// the Host to apply. A reconnect replays it with the control claim, so a
    /// stale value would revert the runtime to an earlier geometry.
    private func recordSubscribedSize(_ size: TerminalSize, for sessionID: String) {
        guard let current = subscriptions[sessionID], current.size != size else { return }
        subscriptions[sessionID] = Subscription(
            size: size,
            claimControl: current.claimControl,
            attachmentID: current.attachmentID,
            generation: current.generation
        )
    }

    /// Promotes the existing terminal subscription to the focused control
    /// lease. Agent-only surfaces use this just-in-time before an interrupt;
    /// the protocol has no control-only attach alias.
    @discardableResult
    public func claimControl(sessionID: String) async throws -> Bool {
        let result = try await focus(sessionID: sessionID, focused: true, agentOnly: true)
        return result.focused
    }

    @discardableResult
    public func resize(sessionID: String, size: TerminalSize) async throws -> Bool {
        let result = try await request(
            "session.resize",
            params: [
                "id": sessionID,
                "cols": String(size.columns),
                "rows": String(size.rows),
            ],
            decoding: [String: Bool].self
        )
        let resized = result["resized"] ?? false
        if resized { recordSubscribedSize(size, for: sessionID) }
        return resized
    }

    /// Sends one DENB input frame. The Host accepts it only while this client
    /// owns the focused control lease for the subscribed session.
    public func sendInput(sessionID: String, payload: Data) async throws {
        guard let socket else { throw WarrenRemoteClientError.notConnected }
        guard let subscription = subscriptions[sessionID],
              let attachmentID = subscription.attachmentID,
              let sessionUUID = UUID(uuidString: sessionID),
              let attachmentUUID = UUID(uuidString: attachmentID) else {
            throw WarrenRemoteClientError.requestFailed("terminal subscription is required before input")
        }
        guard let metadata = InputMetadata(
            sessionID: TerminalSessionID(rawValue: sessionUUID),
            attachmentID: TerminalAttachmentID(rawValue: attachmentUUID),
            payloadLength: payload.count
        ) else {
            throw WarrenRemoteClientError.invalidResponse
        }
        let bytes = try codec.encodeInput(metadata: metadata, payload: payload)
        try await socket.sendBinary(bytes)
    }

    @discardableResult
    public func prepareAgentAttachment(
        executionID: String,
        commandID: String,
        name: String,
        mime: String,
        size: Int64,
        sha256: String? = nil,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentAttachmentPrepareResult {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["name"] = name
        params["mime"] = mime
        params["size"] = size
        if let sha256 { params["sha256"] = sha256 }
        return try await request(
            "agent.attachment.prepare",
            jsonParams: params,
            decoding: WarrenRemoteAgentAttachmentPrepareResult.self
        )
    }

    @discardableResult
    public func uploadAgentAttachmentChunk(
        executionID: String,
        commandID: String,
        uploadID: String,
        chunk: UInt64,
        length: Int,
        sha256: String? = nil,
        data: String,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentAttachmentResult {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["uploadId"] = uploadID
        params["chunk"] = chunk
        params["length"] = length
        if let sha256 { params["sha256"] = sha256 }
        params["data"] = data
        return try await request(
            "agent.attachment.chunk",
            jsonParams: params,
            decoding: WarrenRemoteAgentAttachmentResult.self
        )
    }

    @discardableResult
    public func completeAgentAttachment(
        executionID: String,
        commandID: String,
        uploadID: String,
        length: Int64,
        sha256: String? = nil,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentAttachmentResult {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["uploadId"] = uploadID
        params["length"] = length
        if let sha256 { params["sha256"] = sha256 }
        return try await request(
            "agent.attachment.complete",
            jsonParams: params,
            decoding: WarrenRemoteAgentAttachmentResult.self
        )
    }

    @discardableResult
    public func abortAgentAttachment(
        executionID: String,
        commandID: String,
        uploadID: String,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentAttachmentResult {
        let params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        ).merging(["uploadId": uploadID]) { _, new in new }
        return try await request(
            "agent.attachment.abort",
            jsonParams: params,
            decoding: WarrenRemoteAgentAttachmentResult.self
        )
    }

    // MARK: - Canonical Agent API

    private static func validateAgentEventBatch(
        _ events: [WarrenRemoteAgentEvent]
    ) throws {
        guard events.count <= maximumAgentEventCount else {
            throw WarrenRemoteClientError.messageTooLarge(
                kind: "Agent event batch",
                actual: events.count,
                limit: maximumAgentEventCount
            )
        }
        for event in events {
            guard let encoded = try? WarrenThreadJSONCodec.encoder.encode(event) else {
                throw WarrenRemoteClientError.invalidResponse
            }
            guard encoded.count <= maximumAgentEventBytes else {
                throw WarrenRemoteClientError.messageTooLarge(
                    kind: "Agent event",
                    actual: encoded.count,
                    limit: maximumAgentEventBytes
                )
            }
        }
    }

    public func agentExecution(
        executionID: String
    ) async throws -> WarrenRemoteAgentExecution {
        try await request(
            "agent.execution.get",
            jsonParams: ["executionId": executionID],
            decoding: WarrenRemoteAgentExecution.self
        )
    }

    public func agentEventsHistory(
        streamID: String,
        afterSequence: UInt64? = nil,
        beforeSequence: UInt64? = nil,
        limit: Int = 200
    ) async throws -> WarrenRemoteAgentEventsHistoryResult {
        var params: [String: Any] = ["streamId": streamID, "limit": limit]
        if let afterSequence { params["afterSequence"] = afterSequence }
        if let beforeSequence { params["beforeSequence"] = beforeSequence }
        let result: WarrenRemoteAgentEventsHistoryResult = try await request(
            "agent.events.history",
            jsonParams: params,
            decoding: WarrenRemoteAgentEventsHistoryResult.self
        )
        try Self.validateAgentEventBatch(result.events)
        return result
    }

    public func subscribeAgentEvents(
        streamID: String,
        afterSequence: UInt64 = 0,
        limit: Int = 200
    ) async throws -> WarrenRemoteAgentEventsSubscriptionResult {
        let result: WarrenRemoteAgentEventsSubscriptionResult = try await request(
            "agent.events.subscribe",
            jsonParams: [
                "streamId": streamID,
                "afterSequence": afterSequence,
                "limit": limit,
            ],
            decoding: WarrenRemoteAgentEventsSubscriptionResult.self
        )
        try Self.validateAgentEventBatch(result.events)
        return result
    }

    public func resumeAgentExecution(
        executionID: String,
        commandID: String,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        try await request(
            "agent.execution.resume",
            jsonParams: canonicalCommandParams(
                commandID: commandID,
                executionID: executionID,
                expectedVersion: expectedVersion,
                leaseID: leaseID
            ),
            decoding: WarrenRemoteAgentCommandReceipt.self
        )
    }

    public func startAgentTurn(
        executionID: String,
        commandID: String,
        text: String,
        attachments: [WarrenRemoteAgentAttachmentRef] = [],
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["text"] = text
        if !attachments.isEmpty { params["attachments"] = jsonCompatible(attachments) }
        return try await request("agent.turn.start", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    public func steerAgentTurn(
        executionID: String,
        commandID: String,
        turnID: String,
        text: String,
        attachments: [WarrenRemoteAgentAttachmentRef] = [],
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["turnId"] = turnID
        params["text"] = text
        if !attachments.isEmpty { params["attachments"] = jsonCompatible(attachments) }
        return try await request("agent.turn.steer", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    public func cancelAgentTurn(
        executionID: String,
        commandID: String,
        turnID: String,
        reason: String? = nil,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["turnId"] = turnID
        if let reason, !reason.isEmpty { params["reason"] = reason }
        return try await request("agent.turn.cancel", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    public func resolveAgentInteraction(
        executionID: String,
        commandID: String,
        interactionID: String,
        version: UInt64,
        resolution: [String: WarrenRemoteJSONValue],
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["interactionId"] = interactionID
        params["version"] = version
        params["resolution"] = jsonCompatible(resolution)
        return try await request("agent.interaction.resolve", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    public func setAgentGoal(
        executionID: String,
        commandID: String,
        objective: String,
        status: String? = nil,
        tokenBudget: Int64? = nil,
        replaceExisting: Bool = false,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: expectedVersion,
            leaseID: leaseID
        )
        params["objective"] = objective
        if let status, !status.isEmpty { params["status"] = status }
        if let tokenBudget { params["tokenBudget"] = tokenBudget }
        if replaceExisting { params["replaceExisting"] = true }
        return try await request("agent.goal.set", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    /// Changes one agent selector published in `config.updated`
    /// (RFC 0023 §6.11).
    public func setAgentConfig(
        executionID: String,
        commandID: String,
        configID: String,
        value: String
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        var params = canonicalCommandParams(
            commandID: commandID,
            executionID: executionID,
            expectedVersion: nil,
            leaseID: nil
        )
        params["configId"] = configID
        params["value"] = value
        return try await request("agent.config.set", jsonParams: params, decoding: WarrenRemoteAgentCommandReceipt.self)
    }

    public func clearAgentGoal(
        executionID: String,
        commandID: String,
        expectedVersion: UInt64? = nil,
        leaseID: String? = nil
    ) async throws -> WarrenRemoteAgentCommandReceipt {
        return try await request(
            "agent.goal.clear",
            jsonParams: canonicalCommandParams(
                commandID: commandID,
                executionID: executionID,
                expectedVersion: expectedVersion,
                leaseID: leaseID
            ),
            decoding: WarrenRemoteAgentCommandReceipt.self
        )
    }

    private func canonicalCommandParams(
        commandID: String,
        executionID: String,
        expectedVersion: UInt64?,
        leaseID: String?
    ) -> [String: Any] {
        var params: [String: Any] = [
            "commandId": commandID,
            "executionId": executionID,
        ]
        if let expectedVersion { params["expectedVersion"] = expectedVersion }
        if let leaseID, !leaseID.isEmpty { params["leaseId"] = leaseID }
        return params
    }

    private func jsonCompatible<Value: Encodable>(_ value: Value) -> Any {
        guard let data = try? WarrenThreadJSONCodec.encoder.encode(value),
              let object = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            return NSNull()
        }
        return object
    }

    /// How long a connection must survive before a later drop is treated as a
    /// fresh problem rather than a continuation of the previous one. Without it,
    /// a handshake that succeeds and immediately dies would loop at the minimum
    /// delay forever and read as constant reconnecting.
    ///
    /// Mirrors `relayStableConnection` in the Host's Relay connector. A welcome
    /// round trip takes about 1.3 s on a slow link, so anything well above that
    /// distinguishes "connected and healthy" from "connected and instantly
    /// dead"; the value stays below a minute so a phone that genuinely flaps
    /// every half minute does not escalate into 30 s retry delays.
    public static let connectionStabilityWindow: Duration = .seconds(30)

    /// A deterministic exponential backoff shared by mobile and desktop
    /// clients. The first retry waits 500 ms and the delay caps at 30 s.
    ///
    /// `random` supplies the jitter factor and is injectable for tests. Jitter
    /// is not cosmetic: every client that lost the same Relay computes the same
    /// unjittered delay, so they all redial in the same instant and arrive as a
    /// spike. Mirrors `reconnectDelay` in `Web/src/connection.js` and
    /// `BackoffDelay` in the Host connector, which both apply ±20%.
    public static func reconnectDelayMilliseconds(
        attempt: Int,
        random: () -> Double = { Double.random(in: 0..<1) }
    ) -> Int {
        let bounded = min(max(attempt, 0), 6)
        let base = min(30_000, 500 * (1 << bounded))
        return Int((Double(base) * (0.8 + random() * 0.4)).rounded())
    }

    public static func compatibleProtocolVersion(_ lhs: String, with rhs: String) -> Bool {
        lhs == rhs
    }

    private func runConnectionLoop() async {
        var attempt = 0
        var isFirstAttempt = true
        backoffResumeRequested = false
        while running, !Task.isCancelled {
            guard let url = configuration.webSocketURL else {
                setConnectionState(.disconnected)
                // A Relay route without its host record id cannot be built at
                // all; say so instead of reporting a generic invalid URL.
                let error: WarrenRemoteClientError = configuration.isRelay
                    ? .relayIdentityMissing
                    : .invalidEndpoint
                emit(.disconnected(reason: error.localizedDescription))
                return
            }
            if configuration.isRelay,
               Self.relayAccessTokenNeedsRefresh(accessToken, now: Date()) {
                notePhase("token")
                notePhase(await refreshRelayAccessToken() == .rotated ? "token-ok" : "token-failed")
                if relayIdentityCorrectionRequested {
                    setConnectionState(.disconnected)
                    return
                }
            }
            setConnectionState(isFirstAttempt ? .connecting : .reconnecting)
            isFirstAttempt = false
            let adapter: any WarrenWebSocketTaskAdapter
            if !injectedTasks.isEmpty {
                adapter = injectedTasks.removeFirst()
            } else if configuration.isRemote {
                guard let client = remoteBoltholeClient() else {
                    setConnectionState(.disconnected)
                    emit(.disconnected(reason: WarrenRemoteClientError.invalidEndpoint.localizedDescription))
                    return
                }
                adapter = WarrenBoltholeWebSocketAdapter(client: client)
            } else {
                let observer = connectionPhaseObserver
                adapter = WarrenRemoteSocket.adapter(
                    url: url,
                    session: urlSession,
                    maximumMessageSize: max(codec.maximumEnvelopeBytes, Self.maximumJSONMessageBytes),
                    onOpen: observer.map(Self.openReporter)
                )
            }
            notePhase("dial")
            let socket = WarrenRemoteSocket(
                adapter: adapter,
                codec: codec,
                terminalStateFormats: terminalStateFormats,
                welcomeTimeout: welcomeTimeout,
                probeTimeout: probeTimeout,
                heartbeatInterval: heartbeatInterval,
                heartbeatTimeout: heartbeatTimeout
            )
            self.socket = socket
            negotiatedCapabilities = []
            let connectionStartedAt = ContinuousClock.now
            var refreshedAfterAuthenticationFailure = false
            var credentialsRejected = false
            do {
                let version = try await socket.connect(
                    token: accessToken,
                    isRelay: configuration.isRelay,
                    clientID: clientID,
                    capabilities: advertisedCapabilities
                )
                hostIdentity = await socket.replicaIdentity()
                setConnectionState(.connected)
                await socket.startHeartbeat()
                _ = version
                // Restore retained subscriptions concurrently with draining
                // `socket.events` so `.welcome`, initial `.roster`, and the
                // active session's recovery frames are never blocked behind
                // background subscriptions or dropped by the bounded stream.
                let restoreTask = Task {
                    await self.restoreSubscriptions(on: socket)
                }
                defer { restoreTask.cancel() }
                for try await event in socket.events {
                    guard running, !Task.isCancelled else { return }
                    if case .disconnected(let reason) = event {
                        notePhase("dropped")
                        emit(.disconnected(reason: reason))
                        break
                    }
                    await consume(event, from: socket)
                }
            } catch {
                guard running, !Task.isCancelled else { return }
                notePhase("failed(\(Self.phaseLabel(for: error)))")
                if let error = error as? WarrenRemoteClientError,
                   error.requiresClientUpgrade {
                    if self.socket === socket { self.socket = nil }
                    await socket.close()
                    running = false
                    setConnectionState(.disconnected)
                    emit(.disconnected(reason: error.localizedDescription))
                    return
                }
                // Relay access capabilities are intentionally short-lived. A
                // failed auth after a foreground resume is recoverable when
                // the shared URLSession still owns the HttpOnly refresh cookie;
                // rotate once before surfacing a reconnect error.
                if configuration.isRelay,
                   Self.isAuthenticationFailure(error) {
                    notePhase("token")
                    let refresh = await refreshRelayAccessToken()
                    refreshedAfterAuthenticationFailure = refresh == .rotated
                    credentialsRejected = refresh == .rejected && Self.isCredentialRejection(error)
                    notePhase(refreshedAfterAuthenticationFailure ? "token-ok" : "token-failed")
                    if relayIdentityCorrectionRequested {
                        // The stored Relay identity disagreed with the Relay's own
                        // record. The owner rewrites the endpoint and restarts this
                        // client, so surface a plain disconnect rather than an
                        // authentication error for a configuration already being
                        // repaired.
                        if self.socket === socket { self.socket = nil }
                        await socket.close()
                        setConnectionState(.disconnected)
                        return
                    }
                }
                if !configuration.isRelay, Self.isCredentialRejection(error) {
                    // A direct Host has no refresh step: its scoped token is
                    // either valid or revoked.
                    credentialsRejected = true
                }
                if credentialsRejected, stopsWhenCredentialsRejected {
                    if self.socket === socket { self.socket = nil }
                    await socket.close()
                    running = false
                    setConnectionState(.disconnected)
                    emit(.credentialsRejected(detail: error.localizedDescription))
                    return
                }
                if case .hostOffline(let detail) = error as? WarrenRemoteClientError {
                    // Relay is reachable and this client is authorized; the
                    // Host is simply away. Keep retrying, but let the UI say so
                    // without waiting out a grace period.
                    emit(.hostAbsent(detail: detail))
                } else if !refreshedAfterAuthenticationFailure {
                    emit(.disconnected(reason: error.localizedDescription))
                }
            }
            if self.socket === socket { self.socket = nil }
            await socket.close()
            guard running, !Task.isCancelled else { return }
            if refreshedAfterAuthenticationFailure {
                attempt = 0
                setConnectionState(.reconnecting)
                continue
            }
            // A socket that remained connected through the stability window is
            // considered healthy, so a later drop starts a fresh sequence.
            if ContinuousClock.now - connectionStartedAt >= Self.connectionStabilityWindow {
                attempt = 0
            }
            setConnectionState(.reconnecting)
            if backoffResumeRequested {
                backoffResumeRequested = false
                attempt = 0
                continue
            }
            let delay = reconnectDelay(attempt)
            attempt += 1
            notePhase("backoff(\(delay)ms)")
            let wait = Task { _ = try? await Task.sleep(for: .milliseconds(delay)) }
            backoffWaitTask = wait
            await wait.value
            backoffWaitTask = nil
            if backoffResumeRequested {
                backoffResumeRequested = false
                attempt = 0
            }
        }
    }

    private static func openReporter(
        _ observe: @escaping @Sendable (String) -> Void
    ) -> @Sendable () -> Void {
        { observe("open") }
    }

    /// A short, log-safe name for why an attempt ended. Error descriptions can
    /// carry URLs and Host names, so only the kind is kept.
    private static func phaseLabel(for error: Error) -> String {
        if let error = error as? WarrenRemoteClientError {
            switch error {
            case .authenticationFailed: return "auth"
            case .hostOffline: return "host-offline"
            case .requestTimedOut(let method): return "timeout-\(method)"
            case .closed: return "closed"
            default: return "client"
            }
        }
        let nsError = error as NSError
        return "\(nsError.domain == NSURLErrorDomain ? "url" : nsError.domain)\(nsError.code)"
    }

    /// Both Relay and the Host answer a refused credential with exactly
    /// `unauthorized`. Other pre-welcome errors, such as a rate limit, are
    /// worth retrying.
    static func isCredentialRejection(_ error: Error) -> Bool {
        guard case .authenticationFailed(let message) = error as? WarrenRemoteClientError else {
            return false
        }
        return message.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "unauthorized"
    }

    private static func isAuthenticationFailure(_ error: Error) -> Bool {
        guard let remoteError = error as? WarrenRemoteClientError else { return false }
        if case .authenticationFailed = remoteError { return true }
        return false
    }

    private func refreshRelayAccessToken() async -> RelayRefreshOutcome {
        guard configuration.isRelay,
              let url = configuration.relaySessionRefreshURL else { return .unreachable }

        // A stored refresh token is the preferred credential. The cookie the
        // Relay sets during an exchange is the legacy fallback for clients that
        // never received one, so it is only tried when the token request could
        // not reach the Relay at all; a rejection applies to the family and
        // would be answered the same way.
        if let token = refreshToken, !token.isEmpty {
            switch await rotateRelaySession(at: url, refreshToken: token) {
            case .rotated: return .rotated
            case .rejected: return .rejected
            case .unreachable: break
            }
            // The token itself was never judged, so a refused cookie says
            // nothing about it.
            return await rotateRelaySession(at: url, refreshToken: nil) == .rotated ? .rotated : .unreachable
        }
        return await rotateRelaySession(at: url, refreshToken: nil)
    }

    private enum RelayRefreshOutcome { case rotated, rejected, unreachable }

    /// How long before its expiry a Relay access capability is replaced
    /// instead of presented.
    static let relayAccessRefreshMargin: TimeInterval = 60

    /// Whether the access capability must be rotated before dialing. Relay
    /// capabilities live for minutes, so a phone returning after a longer
    /// absence would otherwise spend a whole TLS and WebSocket handshake on a
    /// refusal before refreshing and dialing again. The capability is
    /// `base64url(claims).signature`; only its `exp` claim is read. A token
    /// whose claims cannot be read is presented as before and Relay decides.
    static func relayAccessTokenNeedsRefresh(_ token: String, now: Date) -> Bool {
        guard !token.isEmpty else { return true }
        guard let encoded = token.split(separator: ".", omittingEmptySubsequences: false).first else {
            return false
        }
        var base64 = encoded
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)
        guard let data = Data(base64Encoded: base64),
              let claims = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let expiry = (claims["exp"] as? NSNumber)?.doubleValue else {
            return false
        }
        return expiry - relayAccessRefreshMargin <= now.timeIntervalSince1970
    }

    /// Posts one refresh request to the host-scoped Relay endpoint. A `nil`
    /// refresh token sends no body, which makes Foundation attach the stored
    /// HttpOnly cookie instead.
    private func rotateRelaySession(
        at url: URL,
        refreshToken token: String?
    ) async -> RelayRefreshOutcome {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token {
            let body: [String: String] = ["refresh_token": token]
            guard let encoded = try? JSONSerialization.data(withJSONObject: body) else {
                return .unreachable
            }
            request.httpBody = encoded
        }
        do {
            let (data, response) = try await urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unreachable }
            guard (200..<300).contains(http.statusCode) else { return .rejected }
            let value = try WarrenThreadJSONCodec.decoder.decode(WarrenRelaySessionExchange.self, from: data)
            return adoptRelaySession(value) ? .rotated : .rejected
        } catch {
            return .unreachable
        }
    }

    /// Adopts a rotated Relay capability. Relay is the authority for its own
    /// host record id, so a disagreement means the stored endpoint carries the
    /// wrong identity (older catalogs kept the Host's LAN id in `hostID`). The
    /// rotated tokens are persisted either way: the previous refresh token is
    /// single-use, and dropping its replacement would revoke the family on the
    /// next attempt. Correction itself is reported to the owner, which rewrites
    /// the endpoint and reconnects; this socket cannot recover because its URL
    /// was already built from the stale id.
    private func adoptRelaySession(_ value: WarrenRelaySessionExchange) -> Bool {
        let authoritative = value.hostID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.accessToken.isEmpty, !authoritative.isEmpty else { return false }
        accessToken = value.accessToken
        if let next = value.refreshToken, !next.isEmpty {
            refreshToken = next
            refreshTokenHandler?(next)
            tokenUpdateHandler?(value.accessToken, next)
        } else {
            tokenUpdateHandler?(value.accessToken, nil)
        }
        guard authoritative.caseInsensitiveCompare(configuration.effectiveRelayHostID ?? "") != .orderedSame else {
            return true
        }
        relayIdentityCorrectionRequested = true
        relayHostIDCorrectionHandler?(authoritative)
        return false
    }

    private func consume(_ event: WarrenRemoteSocketEvent, from socket: WarrenRemoteSocket) async {
        switch event {
        case .welcome(let version, let capabilities):
            negotiatedCapabilities = Set(capabilities)
            emit(.welcome(version: version))
        case .roster(let roster):
            if let currentRevision = rosterStorage?.revision,
               let nextRevision = roster.revision,
               nextRevision < currentRevision {
                return
            }
            rosterStorage = roster
            emit(.roster(roster))
        case .rosterDelta(let delta):
            if let current = rosterStorage, let next = current.applying(delta) {
                rosterStorage = next
                emit(.rosterDelta(delta))
                emit(.roster(next))
            } else {
                do {
                    let data = try await socket.request("roster", params: [:])
                    let next = try WarrenThreadJSONCodec.decoder.decode(WarrenRemoteRoster.self, from: data)
                    rosterStorage = next
                    emit(.roster(next))
                } catch {
                    emit(.disconnected(reason: error.localizedDescription))
                }
            }
        case .output(let frame):
            let sequenceResult = frame.sequence.addingReportingOverflow(UInt64(frame.payload.count))
            guard !sequenceResult.overflow else {
                emit(.disconnected(reason: WarrenRemoteClientError.invalidResponse.localizedDescription))
                await socket.close()
                return
            }
            updateOutputAnchor(
                sessionID: frame.sessionID,
                epoch: frame.epoch,
                sequence: frame.sequence,
                endSequence: sequenceResult.partialValue
            )
            emit(.output(frame))
        case .atomicState(let state):
            updateAnchor(sessionID: state.sessionID, epoch: state.epoch, sequence: state.sequence)
            emit(.atomicState(state))
        // A screencast sequence is a frame counter, not a PTY byte position, so
        // it must not touch the terminal recovery anchor.
        case .browserFrame(let frame):
            emit(.browserFrame(frame))
        case .anchor(let anchor):
            updateAnchor(sessionID: anchor.sessionID, epoch: anchor.epoch, sequence: anchor.sequence)
            emit(.anchor(anchor))
        case .terminalResized(let resize):
            emit(.terminalResized(resize))
        case .agentEvents(let streamID, let executionID, let events):
            emit(.agentEvents(streamID: streamID, executionID: executionID, events: events))
        case .recoveryFailed(let sessionID, let reason):
            emit(.recoveryFailed(sessionID: sessionID, reason: reason))
        case .focusTaken(let sessionID, let attachmentID):
            emit(.focusTaken(sessionID: sessionID, attachmentID: attachmentID))
        case .focusGranted(let sessionID, let attachmentID):
            emit(.focusGranted(sessionID: sessionID, attachmentID: attachmentID))
        case .inputRejected(let sessionID, let attachmentID, let message):
            emit(.inputRejected(sessionID: sessionID, attachmentID: attachmentID, message: message))
        case .maintenance(let message): emit(.maintenance(message: message))
        case .disconnected(let reason): emit(.disconnected(reason: reason))
        }
    }

    private func updateAnchor(sessionID: String, epoch: UInt64, sequence: UInt64) {
        guard let current = anchors[sessionID] else {
            anchors[sessionID] = WarrenRemoteRecoveryAnchor(epoch: epoch, sequence: sequence)
            return
        }
        guard epoch > current.epoch || (epoch == current.epoch && sequence > current.sequence) else {
            return
        }
        anchors[sessionID] = WarrenRemoteRecoveryAnchor(epoch: epoch, sequence: sequence)
    }

    private func updateOutputAnchor(
        sessionID: String,
        epoch: UInt64,
        sequence: UInt64,
        endSequence: UInt64
    ) {
        guard let current = anchors[sessionID] else {
            anchors[sessionID] = WarrenRemoteRecoveryAnchor(epoch: epoch, sequence: endSequence)
            return
        }
        guard epoch >= current.epoch else { return }
        // A frame that starts after the last contiguous byte indicates a
        // recovery gap. Keep the older anchor so the next subscription asks
        // the Host for an atomic checkpoint instead of skipping the gap.
        if epoch == current.epoch, sequence > current.sequence { return }
        guard endSequence > current.sequence || epoch > current.epoch else { return }
        anchors[sessionID] = WarrenRemoteRecoveryAnchor(epoch: epoch, sequence: endSequence)
    }

    private func restoreSubscriptions(on socket: WarrenRemoteSocket) async {
        // Snapshot the dictionary so an unsubscribe/selection change made by
        // the UI while recovery requests are in flight does not mutate the
        // collection being iterated. The final request still uses the socket
        // captured for this connection and cannot affect a newer socket.
        let pending = subscriptions
        // The Session holding the control lease goes first and alone: it is
        // the one on screen, and its input is refused until its attachment is
        // back. The rest only restore visibility and the Host serves each
        // subscribe independently, so they share one round trip instead of
        // taking one each.
        let controlID = controlSessionID
        if let controlID, let control = pending[controlID] {
            await restoreSubscription(sessionID: controlID, subscription: control, on: socket)
        }
        await withTaskGroup(of: Void.self) { group in
            for (sessionID, subscription) in pending where sessionID != controlID {
                group.addTask {
                    await self.restoreSubscription(sessionID: sessionID, subscription: subscription, on: socket)
                }
            }
        }
    }

    private func restoreSubscription(
        sessionID: String,
        subscription: Subscription,
        on socket: WarrenRemoteSocket
    ) async {
        guard running, self.socket === socket else { return }
        guard let current = subscriptions[sessionID],
              current.size == subscription.size,
              current.claimControl == subscription.claimControl,
              current.generation == subscription.generation else { return }
        // Restore visibility for every retained Session, but reclaim the
        // control lease only for the one that still holds it. A passive
        // restore also drops the viewport: the Host applies a size only
        // together with a claim, and sending one per Session would hand the
        // shared runtime a queue of conflicting SIGWINCHes.
        let claimsControl = sessionID == controlSessionID
        let size = claimsControl ? subscription.size : nil
        let anchor = anchors[sessionID]
        do {
            _ = try await subscribe(
                sessionID: sessionID,
                size: size,
                anchor: anchor,
                claimControl: claimsControl,
                record: false,
                socket: socket
            )
        } catch {
            // A Host may evict an old ring or cursor after a restart. In
            // that case the anchor is only a hint; retry without it so
            // protocol 4 can deliver a fresh atomic checkpoint. Other
            // failures (for example an ended Session) retain the intent
            // for a later roster/reconnect without issuing a second
            // request immediately.
            if anchor != nil,
               Self.isRecoveryAnchorFailure(error),
               running,
               self.socket === socket,
               subscriptions[sessionID]?.generation == subscription.generation {
                _ = try? await subscribe(
                    sessionID: sessionID,
                    size: size,
                    anchor: nil,
                    claimControl: claimsControl,
                    record: false,
                    socket: socket
                )
            }
        }
    }

    private static func isRecoveryAnchorFailure(_ error: Error) -> Bool {
        guard case let WarrenRemoteClientError.requestFailed(message) = error else {
            if case let WarrenRemoteClientError.requestFailedWithCode(_, message, _) = error {
                let value = message.lowercased()
                return value.contains("anchor")
                    || value.contains("cursor")
                    || value.contains("epoch")
                    || value.contains("sequence")
                    || value.contains("recovery")
            }
            return false
        }
        let value = message.lowercased()
        return value.contains("anchor")
            || value.contains("cursor")
            || value.contains("epoch")
            || value.contains("sequence")
            || value.contains("recovery")
    }

    private func setConnectionState(_ state: WarrenRemoteConnectionState) {
        guard connectionState != state else { return }
        connectionState = state
        emit(.connection(state))
    }

    private func emit(_ event: WarrenRemoteEvent) {
        _ = eventContinuation?.yield(event)
    }
}

private struct PendingOutputAck {
    var epoch: UInt64
    var sequence: UInt64
    var unsentBytes: Int
}
