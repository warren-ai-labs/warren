import Foundation
import XCTest
@testable import Warren
import WarrenDesktop
import WarrenDomain
import WarrenTransport

private actor MockAgentStreamTransport: WarrenAgentStreamTransport {
    typealias SubscribeHandler = @Sendable (String, UInt64, Int) async throws -> WarrenRemoteAgentEventsSubscriptionResult
    typealias HistoryHandler = @Sendable (String, UInt64?, UInt64?, Int) async throws -> WarrenRemoteAgentEventsHistoryResult

    var subscribeCalls: [(streamID: String, afterSequence: UInt64, limit: Int)] = []
    var historyCalls: [(streamID: String, afterSequence: UInt64?, beforeSequence: UInt64?, limit: Int)] = []

    private let onSubscribe: SubscribeHandler
    private let onHistory: HistoryHandler

    init(
        onSubscribe: @escaping SubscribeHandler,
        onHistory: @escaping HistoryHandler
    ) {
        self.onSubscribe = onSubscribe
        self.onHistory = onHistory
    }

    func subscribeAgentEvents(
        streamID: String,
        afterSequence: UInt64,
        limit: Int
    ) async throws -> WarrenRemoteAgentEventsSubscriptionResult {
        subscribeCalls.append((streamID, afterSequence, limit))
        return try await onSubscribe(streamID, afterSequence, limit)
    }

    func agentEventsHistory(
        streamID: String,
        afterSequence: UInt64?,
        beforeSequence: UInt64?,
        limit: Int
    ) async throws -> WarrenRemoteAgentEventsHistoryResult {
        historyCalls.append((streamID, afterSequence, beforeSequence, limit))
        return try await onHistory(streamID, afterSequence, beforeSequence, limit)
    }
}

@MainActor
final class WarrenAgentStreamRecoveryTests: XCTestCase {
    private var tempDBURL: URL!
    private var store: WarrenAgentEventStore!
    private var model: WarrenRemoteApplicationModel!
    private let namespace = WarrenAgentEventStore.Namespace(hostID: "host-local", accessScopeID: "owner")
    private let sessionID = TerminalSessionID()
    private let streamID = "stream-test-1"

    override func setUp() async throws {
        try await super.setUp()
        tempDBURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("warren-desktop-agent-\(UUID().uuidString).sqlite3")
        store = WarrenAgentEventStore(databasePath: tempDBURL.path)
        model = WarrenRemoteApplicationModel()
        model.agentEventStore = store
        model.agentNamespace = namespace
        model.agentSessionByStreamID = [streamID: sessionID]
        model.agentSubscribedStreamIDs = [streamID]
    }

    override func tearDown() async throws {
        model.resetAgentReplicationState()
        model = nil
        store = nil
        try? FileManager.default.removeItem(at: tempDBURL)
        try await super.tearDown()
    }

    private func makeEvent(_ sequence: UInt64, content: String = "msg") -> WarrenRemoteAgentEvent {
        WarrenRemoteAgentEvent(
            sequence: sequence,
            eventID: "evt-\(sequence)",
            streamID: streamID,
            executionID: streamID,
            type: "message.created",
            payload: ["content": .string(content)]
        )
    }

    func testColdStartBootstrapWithMoreThan500EventsDoesNotTriggerEmptyPageOrNotice() async throws {
        // Host holds 1...800; subscribe(afterSequence: 0, limit: 500) returns
        // newest 500 events [301...800] with hasMore = true and retainedFrom = 1.
        let tail = (301...800).map { makeEvent(UInt64($0)) }
        let transport = MockAgentStreamTransport(
            onSubscribe: { [streamID] _, after, _ in
                XCTAssertEqual(after, 0)
                return WarrenRemoteAgentEventsSubscriptionResult(
                    streamID: streamID,
                    executionID: streamID,
                    checkpoint: .init(sequence: 800, state: [:]),
                    events: tail,
                    live: true,
                    nextAfterSequence: 800,
                    headSequence: 800,
                    hasMore: true,
                    retainedFromSequence: 1
                )
            },
            onHistory: { _, _, _, _ in
                XCTFail("cold-start bounded tail should not trigger redundant gap recovery")
                throw WarrenRemoteClientError.invalidResponse
            }
        )

        await model.bootstrapAgentStream(streamID: streamID, namespace: namespace, wire: transport)

        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
        let state = await store.syncState(namespace: namespace, streamID: streamID)
        XCTAssertEqual(state?.contiguousThrough, 800)
        XCTAssertEqual(state?.headSequence, 800)
        XCTAssertEqual(state?.retainedFromSequence, 1)
        XCTAssertEqual(state?.hasMoreBefore, true)
        let historyCalls = await transport.historyCalls
        XCTAssertTrue(historyCalls.isEmpty)
    }

    func testNormalRestartAfterLocalWindowingDoesNotRegressCursorOrNotify() async throws {
        // Seed local cache with a windowed tail [1001...1020] whose Host
        // retained prefix is 1 (mirroring post-pruning local cache).
        _ = try await store.saveEvents(
            (1001...1020).map { makeEvent(UInt64($0)) },
            namespace: namespace,
            streamID: streamID,
            headSequence: 1020,
            checkpointSequence: 1020,
            checkpoint: [:],
            retainedFromSequence: 1,
            seedContiguousWindow: true
        )

        let transport = MockAgentStreamTransport(
            onSubscribe: { [streamID] _, after, _ in
                XCTAssertEqual(after, 1020)
                return WarrenRemoteAgentEventsSubscriptionResult(
                    streamID: streamID,
                    executionID: streamID,
                    checkpoint: .init(sequence: 1020, state: [:]),
                    events: [],
                    live: true,
                    nextAfterSequence: 0,
                    headSequence: 1020,
                    hasMore: false,
                    retainedFromSequence: 1
                )
            },
            onHistory: { _, _, _, _ in
                XCTFail("no gap exists on normal restart")
                throw WarrenRemoteClientError.invalidResponse
            }
        )

        await model.bootstrapAgentStream(streamID: streamID, namespace: namespace, wire: transport)

        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
        let state = await store.syncState(namespace: namespace, streamID: streamID)
        XCTAssertEqual(state?.contiguousThrough, 1020)
        XCTAssertEqual(state?.headSequence, 1020)
    }

    func testEmptyHistoryPageAtHostHeadReconcilesStaleLocalHeadWithoutNotice() async throws {
        // Seed local store with contiguousThrough=10 but stale headSequence=25.
        _ = try await store.saveEvents(
            (1...10).map { makeEvent(UInt64($0)) },
            namespace: namespace,
            streamID: streamID,
            checkpointSequence: 25,
            checkpoint: [:]
        )

        let transport = MockAgentStreamTransport(
            onSubscribe: { _, _, _ in throw WarrenRemoteClientError.invalidResponse },
            onHistory: { [streamID] _, after, _, _ in
                XCTAssertEqual(after, 10)
                return WarrenRemoteAgentEventsHistoryResult(
                    streamID: streamID,
                    executionID: streamID,
                    events: [],
                    nextAfterSequence: 0,
                    headSequence: 10,
                    hasMore: false,
                    retainedFromSequence: 1
                )
            }
        )

        await model.recoverAgentGapIfNeeded(streamID: streamID, namespace: namespace, wire: transport)

        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
        let state = await store.syncState(namespace: namespace, streamID: streamID)
        XCTAssertEqual(state?.contiguousThrough, 10)
        XCTAssertEqual(state?.headSequence, 10)
    }

    func testHostRestartWithLowerHeadResetsLocalReplicaAndResubscribesSilently() async throws {
        _ = try await store.saveEvents(
            (1...50).map { makeEvent(UInt64($0), content: "old-\($0)") },
            namespace: namespace,
            streamID: streamID,
            headSequence: 50,
            retainedFromSequence: 1
        )

        let freshEvents = (1...5).map { makeEvent(UInt64($0), content: "fresh-\($0)") }
        let transport = MockAgentStreamTransport(
            onSubscribe: { [streamID] _, after, _ in
                if after == 50 {
                    return WarrenRemoteAgentEventsSubscriptionResult(
                        streamID: streamID,
                        executionID: streamID,
                        checkpoint: .init(sequence: 5, state: [:]),
                        events: [],
                        live: true,
                        nextAfterSequence: 0,
                        headSequence: 5,
                        hasMore: false,
                        retainedFromSequence: 1
                    )
                }
                XCTAssertEqual(after, 0)
                return WarrenRemoteAgentEventsSubscriptionResult(
                    streamID: streamID,
                    executionID: streamID,
                    checkpoint: .init(sequence: 5, state: [:]),
                    events: freshEvents,
                    live: true,
                    nextAfterSequence: 5,
                    headSequence: 5,
                    hasMore: false,
                    retainedFromSequence: 1
                )
            },
            onHistory: { _, _, _, _ in
                XCTFail("fresh subscribe already returned all 5 events")
                throw WarrenRemoteClientError.invalidResponse
            }
        )

        await model.bootstrapAgentStream(streamID: streamID, namespace: namespace, wire: transport)

        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
        let state = await store.syncState(namespace: namespace, streamID: streamID)
        XCTAssertEqual(state?.contiguousThrough, 5)
        XCTAssertEqual(state?.headSequence, 5)
        let stored = await store.loadRecentEvents(namespace: namespace, streamID: streamID, limit: 20)
        XCTAssertEqual(stored.map(\.sequence), [1, 2, 3, 4, 5])
        let subscribeCalls = await transport.subscribeCalls
        XCTAssertEqual(subscribeCalls.map(\.afterSequence), [50, 0])
    }

    func testTransientDisconnectAndCancellationDoNotQuarantineOrNotify() async throws {
        let disconnected = MockAgentStreamTransport(
            onSubscribe: { _, _, _ in throw WarrenRemoteClientError.closed },
            onHistory: { _, _, _, _ in throw WarrenRemoteClientError.closed }
        )
        await model.bootstrapAgentStream(streamID: streamID, namespace: namespace, wire: disconnected)
        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
        XCTAssertFalse(model.agentSubscribedStreamIDs.contains(streamID))

        model.agentSubscribedStreamIDs.insert(streamID)
        let cancelled = MockAgentStreamTransport(
            onSubscribe: { _, _, _ in throw CancellationError() },
            onHistory: { _, _, _, _ in throw CancellationError() }
        )
        await model.bootstrapAgentStream(streamID: streamID, namespace: namespace, wire: cancelled)
        XCTAssertTrue(model.notices.isEmpty)
        XCTAssertTrue(model.agentQuarantinedStreamIDs.isEmpty)
    }

    func testPermanentIntegrityConflictQuarantinesOnceWithWarningKind() async throws {
        _ = try await store.saveEvents(
            [makeEvent(1, content: "original")],
            namespace: namespace,
            streamID: streamID
        )
        let conflicting = WarrenRemoteAgentEvent(
            sequence: 1,
            eventID: "evt-different",
            streamID: streamID,
            executionID: streamID,
            type: "message.created",
            payload: ["content": .string("tampered")]
        )
        let transport = MockAgentStreamTransport(
            onSubscribe: { _, _, _ in throw WarrenRemoteClientError.invalidResponse },
            onHistory: { _, _, _, _ in throw WarrenRemoteClientError.invalidResponse }
        )

        await model.receiveAgentEvents([conflicting], streamID: streamID, using: transport)
        // Second quarantine call for the same stream must be deduplicated.
        model.quarantineAgentStream(streamID: streamID, error: WarrenAgentEventStoreError.sequenceConflict(streamID: streamID, sequence: 1))

        XCTAssertTrue(model.agentQuarantinedStreamIDs.contains(streamID))
        XCTAssertEqual(model.notices.count, 1)
        XCTAssertEqual(model.notices.first?.kind, .warning)
    }
}
