import Foundation
import XCTest
@testable import WarrenTransport

final class WarrenAgentStreamSyncTests: XCTestCase {
    private let namespace = WarrenAgentEventStore.Namespace(
        hostID: "host-sync-test",
        accessScopeID: "scope-sync-test"
    )

    func testHistoryBoundaryParsesNumericAndStringDetailsAndGuardsUnderflow() {
        let error = WarrenRemoteClientError.requestFailedWithCode(
            code: "history_boundary",
            message: "behind retention",
            details: [
                "retainedFromSequence": .number(120),
                "headSequence": .string("150"),
                "checkpointSequence": .number(119),
                "checkpoint": .object(["phase": .string("ready")]),
            ]
        )

        let boundary = WarrenAgentHistoryBoundary.parse(from: error)
        XCTAssertEqual(boundary?.retainedFromSequence, 120)
        XCTAssertEqual(boundary?.headSequence, 150)
        XCTAssertEqual(boundary?.checkpointSequence, 119)
        XCTAssertEqual(boundary?.state["phase"], .string("ready"))
        XCTAssertEqual(boundary?.resumeAfterSequence, 119)

        let zeroRetained = WarrenAgentHistoryBoundary(
            retainedFromSequence: 0,
            headSequence: 50,
            checkpointSequence: 42
        )
        XCTAssertEqual(zeroRetained.resumeAfterSequence, 42)

        let unrelated = WarrenRemoteClientError.requestFailedWithCode(
            code: "other_error",
            message: "nope",
            details: ["headSequence": .number(10)]
        )
        XCTAssertNil(WarrenAgentHistoryBoundary.parse(from: unrelated))
    }

    func testShouldResetLocalStreamDetectsHostHeadRegression() {
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
            requestedAfter: 50,
            localHighestSequence: 50,
            responseHeadSequence: 12,
            responseEventsEmpty: false
        ))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
            requestedAfter: 0,
            localHighestSequence: 25,
            responseHeadSequence: 10,
            responseEventsEmpty: true
        ))
        XCTAssertFalse(WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
            requestedAfter: 50,
            localHighestSequence: 50,
            responseHeadSequence: 50,
            responseEventsEmpty: true
        ))
        XCTAssertFalse(WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
            requestedAfter: 0,
            localHighestSequence: 99,
            responseHeadSequence: 0,
            responseEventsEmpty: true
        ))
        XCTAssertFalse(WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
            requestedAfter: 0,
            localHighestSequence: 10,
            responseHeadSequence: 50,
            responseEventsEmpty: false
        ))
    }

    func testClassifyEmptyHistoryPageCoversAllBranches() {
        // Equal head: silent reconcile
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 40,
                pageHeadSequence: 40,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 0,
                didResetStaleStream: false
            ),
            .reconcileAtHostHead(headSequence: 40, retainedFromSequence: 1)
        )

        // Lower head before reset: reset and restart from zero
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 40,
                pageHeadSequence: 10,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 0,
                didResetStaleStream: false
            ),
            .resetAndRestartFromZero(headSequence: 10)
        )

        // Lower head already reset once: reconcile instead of looping
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 40,
                pageHeadSequence: 10,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 0,
                didResetStaleStream: true
            ),
            .reconcileAtHostHead(headSequence: 10, retainedFromSequence: 1)
        )

        // Retained prefix advanced past cursor: install boundary
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 10,
                pageHeadSequence: 100,
                pageRetainedFromSequence: 50,
                emptyGapRetries: 0,
                didResetStaleStream: false
            ),
            .installBoundary(retainedFromSequence: 50, headSequence: 100)
        )

        // Unexplained empty page with head > after: retry twice, then reset once, then fail
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 10,
                pageHeadSequence: 100,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 0,
                didResetStaleStream: false
            ),
            .retryAfterDelay(nanoseconds: 200_000_000)
        )
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 10,
                pageHeadSequence: 100,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 2,
                didResetStaleStream: false
            ),
            .resetAndRestartFromZero(headSequence: 100)
        )
        XCTAssertEqual(
            WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                afterSequence: 10,
                pageHeadSequence: 100,
                pageRetainedFromSequence: 1,
                emptyGapRetries: 2,
                didResetStaleStream: true
            ),
            .failIntegrity
        )
    }

    func testNextGapAfterSequenceHandlesReverseWindowAndForwardCatchUp() {
        let converged = WarrenAgentEventStore.SyncState(
            namespace: namespace,
            streamID: "s1",
            retainedFromSequence: 1,
            headSequence: 200,
            contiguousThrough: 200
        )
        XCTAssertNil(WarrenAgentStreamSyncPolicy.nextGapAfterSequence(
            requestedAfter: 0,
            pageEvents: [makeEvent(sequence: 200)],
            pageHeadSequence: 200,
            pageHasMore: true,
            savedState: converged
        ))

        let reverseGap = WarrenAgentEventStore.SyncState(
            namespace: namespace,
            streamID: "s1",
            retainedFromSequence: 1,
            headSequence: 600,
            contiguousThrough: 550
        )
        XCTAssertEqual(WarrenAgentStreamSyncPolicy.nextGapAfterSequence(
            requestedAfter: 0,
            pageEvents: [makeEvent(sequence: 550)],
            pageHeadSequence: 600,
            pageHasMore: true,
            savedState: reverseGap
        ), 550)

        let forwardGap = WarrenAgentEventStore.SyncState(
            namespace: namespace,
            streamID: "s1",
            retainedFromSequence: 1,
            headSequence: 600,
            contiguousThrough: 550
        )
        XCTAssertEqual(WarrenAgentStreamSyncPolicy.nextGapAfterSequence(
            requestedAfter: 500,
            pageEvents: [makeEvent(sequence: 560)],
            pageHeadSequence: 600,
            pageHasMore: true,
            savedState: forwardGap
        ), 560)
    }

    func testTransientErrorClassificationSeparatesTransportFromIntegrity() {
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(CancellationError()))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(URLError(.networkConnectionLost)))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(WarrenAgentEventStoreError.unavailable))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(WarrenRemoteClientError.notConnected))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(WarrenRemoteClientError.requestTimedOut("agent.events.history")))
        XCTAssertTrue(WarrenAgentStreamSyncPolicy.isTransientError(WarrenRemoteClientError.requestFailed("session not found")))

        XCTAssertFalse(WarrenAgentStreamSyncPolicy.isTransientError(
            WarrenAgentEventStoreError.sequenceConflict(streamID: "s1", sequence: 10)
        ))
        XCTAssertFalse(WarrenAgentStreamSyncPolicy.isTransientError(
            WarrenAgentEventStoreError.eventConflict(streamID: "s1", eventID: "e1")
        ))
        XCTAssertFalse(WarrenAgentStreamSyncPolicy.isTransientError(
            WarrenRemoteClientError.requestFailed("Host returned an empty Agent history page while a gap remained.")
        ))
    }

    private func makeEvent(sequence: UInt64) -> WarrenRemoteAgentEvent {
        WarrenRemoteAgentEvent(
            sequence: sequence,
            eventID: "ev-\(sequence)",
            streamID: "s1",
            executionID: "s1",
            id: "ev-\(sequence)",
            type: "message.appended"
        )
    }
}
