import Foundation

/// Minimal transport surface required to bootstrap and catch up a canonical
/// Agent event stream. Implemented by `WarrenRemoteClient` and mockable in
/// unit tests without bringing up a WebSocket.
public protocol WarrenAgentStreamTransport: AnyObject, Sendable {
    func subscribeAgentEvents(
        streamID: String,
        afterSequence: UInt64,
        limit: Int
    ) async throws -> WarrenRemoteAgentEventsSubscriptionResult

    func agentEventsHistory(
        streamID: String,
        afterSequence: UInt64?,
        beforeSequence: UInt64?,
        limit: Int
    ) async throws -> WarrenRemoteAgentEventsHistoryResult
}

extension WarrenRemoteClient: WarrenAgentStreamTransport {}

/// Parsed `history_boundary` error payload emitted by the Host when a client's
/// local cursor falls before the Host's retained journal window.
public struct WarrenAgentHistoryBoundary: Equatable, Sendable {
    public let retainedFromSequence: UInt64
    public let headSequence: UInt64
    public let checkpointSequence: UInt64
    public let state: [String: WarrenRemoteJSONValue]

    public init(
        retainedFromSequence: UInt64,
        headSequence: UInt64,
        checkpointSequence: UInt64,
        state: [String: WarrenRemoteJSONValue] = [:]
    ) {
        self.retainedFromSequence = retainedFromSequence
        self.headSequence = headSequence
        self.checkpointSequence = checkpointSequence
        self.state = state
    }

    /// Safe `afterSequence` cursor to resume catch-up after installing this
    /// boundary (guards against `UInt64` underflow when `retainedFromSequence == 0`).
    public var resumeAfterSequence: UInt64 {
        retainedFromSequence > 0 ? retainedFromSequence - 1 : checkpointSequence
    }

    public static func parse(from error: Error) -> WarrenAgentHistoryBoundary? {
        guard case let WarrenRemoteClientError.requestFailedWithCode(code, _, details) = error,
              code == "history_boundary",
              let details else { return nil }
        func number(_ value: WarrenRemoteJSONValue?) -> UInt64 {
            switch value {
            case .number(let value) where value >= 0: return UInt64(value)
            case .string(let value): return UInt64(value) ?? 0
            default: return 0
            }
        }
        let state: [String: WarrenRemoteJSONValue] = {
            guard case let .object(value) = details["checkpoint"] else { return [:] }
            return value
        }()
        let retained = number(details["retainedFromSequence"])
        let head = number(details["headSequence"])
        let checkpoint = number(details["checkpointSequence"])
        guard retained > 0 || head > 0 || checkpoint > 0 else { return nil }
        return WarrenAgentHistoryBoundary(
            retainedFromSequence: retained,
            headSequence: head,
            checkpointSequence: checkpoint,
            state: state
        )
    }
}

extension WarrenAgentEventStore {
    public func installHistoryBoundary(
        _ boundary: WarrenAgentHistoryBoundary,
        namespace: Namespace,
        streamID: String
    ) throws -> SyncState {
        try installHistoryBoundary(
            namespace: namespace,
            streamID: streamID,
            retainedFromSequence: boundary.retainedFromSequence,
            headSequence: boundary.headSequence,
            checkpointSequence: boundary.checkpointSequence,
            checkpoint: boundary.state
        )
    }
}

/// Pure, platform-agnostic decision rules shared by macOS Desktop and iOS for
/// canonical Agent event stream bootstrap, gap recovery, and error handling.
public enum WarrenAgentStreamSyncPolicy {
    public enum EmptyHistoryPageDecision: Equatable, Sendable {
        /// Host confirmed no events exist beyond `afterSequence`; converge local
        /// head metadata silently without notifying the user.
        case reconcileAtHostHead(headSequence: UInt64, retainedFromSequence: UInt64?)
        /// Host head moved behind the client's local cursor; clear the stale
        /// local replica and re-fetch from zero if `headSequence > 0`.
        case resetAndRestartFromZero(headSequence: UInt64)
        /// Host pruned prefix moved ahead of `afterSequence`; install the new
        /// retention boundary and resume at `retainedFromSequence - 1`.
        case installBoundary(retainedFromSequence: UInt64, headSequence: UInt64)
        /// Host reported `headSequence > afterSequence` yet returned empty;
        /// wait briefly and retry before resetting.
        case retryAfterDelay(nanoseconds: UInt64)
        /// Repeated retries and a clean reset still produced an empty page while
        /// a gap remained.
        case failIntegrity
    }

    public static let maxEmptyGapRetries = 2
    public static let maxTransientRetryAttempts = 5

    public static func retryDelaySeconds(attempt: Int) -> TimeInterval {
        min(4.0, 0.5 * pow(2.0, Double(max(0, attempt - 1))))
    }

    /// True when the Host's stream head is behind the local cached cursor
    /// (for example after a Host journal reset/restart), meaning the local
    /// replica should be cleared and re-subscribed silently.
    public static func shouldResetLocalStream(
        requestedAfter: UInt64,
        localHighestSequence: UInt64,
        responseHeadSequence: UInt64,
        responseEventsEmpty: Bool
    ) -> Bool {
        (requestedAfter > 0 && responseHeadSequence < requestedAfter)
            || (responseEventsEmpty && responseHeadSequence > 0 && localHighestSequence > responseHeadSequence)
    }

    /// Classifies an empty `agent.events.history` page during gap recovery.
    public static func classifyEmptyHistoryPage(
        afterSequence: UInt64,
        pageHeadSequence: UInt64,
        pageRetainedFromSequence: UInt64?,
        emptyGapRetries: Int,
        didResetStaleStream: Bool
    ) -> EmptyHistoryPageDecision {
        if pageHeadSequence <= afterSequence {
            if pageHeadSequence < afterSequence && !didResetStaleStream {
                return .resetAndRestartFromZero(headSequence: pageHeadSequence)
            }
            return .reconcileAtHostHead(
                headSequence: pageHeadSequence,
                retainedFromSequence: pageRetainedFromSequence
            )
        }
        if let retained = pageRetainedFromSequence, retained > afterSequence + 1 {
            return .installBoundary(
                retainedFromSequence: retained,
                headSequence: pageHeadSequence
            )
        }
        if emptyGapRetries < maxEmptyGapRetries {
            let nextRetry = UInt64(emptyGapRetries + 1)
            return .retryAfterDelay(nanoseconds: nextRetry * 200_000_000)
        }
        if !didResetStaleStream {
            return .resetAndRestartFromZero(headSequence: pageHeadSequence)
        }
        return .failIntegrity
    }

    /// Computes the next `afterSequence` cursor after saving a non-empty gap
    /// recovery page, or `nil` when the stream has converged.
    public static func nextGapAfterSequence(
        requestedAfter: UInt64,
        pageEvents: [WarrenRemoteAgentEvent],
        pageHeadSequence: UInt64,
        pageHasMore: Bool,
        savedState: WarrenAgentEventStore.SyncState
    ) -> UInt64? {
        if savedState.contiguousThrough >= savedState.headSequence {
            return nil
        }
        if requestedAfter == 0 {
            // `afterSequence == 0` queries the newest window in reverse;
            // `pageHasMore` means older rows before the window, not newer rows.
            return savedState.contiguousThrough > 0 ? savedState.contiguousThrough : nil
        }
        guard let last = pageEvents.map(\.sequence).max(), last > requestedAfter else {
            return nil
        }
        let next = max(last, savedState.contiguousThrough)
        if !pageHasMore && next >= pageHeadSequence {
            return nil
        }
        return next
    }

    /// Distinguishes transient transport/storage/cancellation failures (which
    /// should retry with backoff) from permanent stream integrity conflicts.
    public static func isTransientError(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        if error is URLError { return true }
        if let storeError = error as? WarrenAgentEventStoreError {
            if case .unavailable = storeError { return true }
            return false
        }
        if let clientError = error as? WarrenRemoteClientError {
            switch clientError {
            case .notConnected, .closed, .hostOffline, .requestTimedOut:
                return true
            case .requestFailed(let message), .requestFailedWithCode(_, let message, _):
                let lower = message.lowercased()
                return lower.contains("not found")
                    || lower.contains("disconnected")
                    || lower.contains("closed")
                    || lower.contains("timeout")
                    || lower.contains("timed out")
                    || lower.contains("canceled")
                    || lower.contains("cancelled")
            default:
                return false
            }
        }
        return false
    }
}
