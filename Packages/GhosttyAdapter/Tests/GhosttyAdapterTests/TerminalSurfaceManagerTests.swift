import AppKit
import GhosttyKit
import os
import WarrenDomain
import XCTest
@testable import GhosttyAdapter

@MainActor
final class TerminalSurfaceManagerTests: XCTestCase {
    // Native snapshot fixture used to exercise restoreSnapshotResult without
    // round-tripping a live terminal (same payload as GhosttyAdapterTests).
    private static let atomicSnapshotFixture = """
    R0hPU1RTTlABAAEAlAMAAO/6KIooAAgAAAAAAAAAAAAAAAcAAAAnAAAAAAEAdAAAAAEBAQEAAAAACAAEIgBkAAAAAAQiAGQAAAAABCIAZAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAACAAAAAAAP//////////AAEBAQEdHyHMZma1vWjwxnSBor6ylLuKvrfFyMZmZmbVTlO5ykrnxUd6ptrDl9hwwLHq6uoAAAAAAF8AAIcAAK8AANcAAP8AXwAAX18AX4cAX68AX9cAX/8AhwAAh18Ah4cAh68Ah9cAh/8ArwAAr18Ar4cAr68Ar9cAr/8A1wAA118A14cA168A19cA1/8A/wAA/18A/4cA/68A/9cA//9fAABfAF9fAIdfAK9fANdfAP9fXwBfX19fX4dfX69fX9dfX/9fhwBfh19fh4dfh69fh9dfh/9frwBfr19fr4dfr69fr9dfr/9f1wBf119f14df169f19df1/9f/wBf/19f/4df/69f/9df//+HAACHAF+HAIeHAK+HANeHAP+HXwCHX1+HX4eHX6+HX9eHX/+HhwCHh1+Hh4eHh6+Hh9eHh/+HrwCHr1+Hr4eHr6+Hr9eHr/+H1wCH11+H14eH16+H19eH1/+H/wCH/1+H/4eH/6+H/9eH//+vAACvAF+vAIevAK+vANevAP+vXwCvX1+vX4evX6+vX9evX/+vhwCvh1+vh4evh6+vh9evh/+vrwCvr1+vr4evr6+vr9evr/+v1wCv11+v14ev16+v19ev1/+v/wCv/1+v/4ev/6+v/9ev///XAADXAF/XAIfXAK/XANfXAP/XXwDXX1/XX4fXX6/XX9fXX//XhwDXh1/Xh4fXh6/Xh9fXh//XrwDXr1/Xr4fXr6/Xr9fXr//X1wDX11/X14fX16/X19fX1//X/wDX/1/X/4fX/6/X/9fX////AAD/AF//AIf/AK//ANf/AP//XwD/X1//X4f/X6//X9f/X///hwD/h1//h4f/h6//h9f/h///rwD/r1//r4f/r6//r9f/r///1wD/11//14f/16//19f/1////wD//1///4f//6///9f///8ICAgSEhIcHBwmJiYwMDA6OjpEREROTk5YWFhiYmJsbGx2dnaAgICKioqUlJSenp6oqKiysrK8vLzGxsbQ0NDa2trk5OTu7u4AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgA2AAAAddWM0gAAAQAAAAAAAAAAAAYAAgABAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAgAAAAAAAAAAAAAAAAAAAMAowAAAKcxwt4oAAgAAQAAAIAAwAAAIAAAAAgAAAEAAAAAAAHwAAAAAAAAAAAAAAAFAGZpcnN0IBYAzAEABNABAATkAQAEsAEABJQBAASQAQAEgAAABIgBAASwAQAEhAEABLgBAASsAQAEgAAABIAAAASAAAAEgAAABIAAAASAAAAEgAAABIAAAASAAAAEgAAABAAEAGxhc3QAAAAAAAAAAAAAAAAAAAAAAAAABwAAAAAAJ4Bj0QUAAAAAAOQg7woEAAYAAAChEYpeAAAAAAAABgAAAAAAPutTPg==
    """

    func testManagerParksWarmViewAndReattachesSameNativeSurface() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        XCTAssertTrue(host.subviews.isEmpty, "Submitting intent must not mutate AppKit synchronously")
        XCTAssertNil(first.state.surface, "Submitting intent must not create Ghostty synchronously")
        try await waitUntil { first.state.surface != nil }
        let firstNativeSurface = first.state.surface
        XCTAssertEqual(host.subviews.count, 1)
        XCTAssertTrue(first.mountedTerminalView?.window === window)

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { second.state.surface != nil }
        XCTAssertEqual(host.subviews.count, 1)
        XCTAssertNil(first.mountedTerminalView?.window)
        XCTAssertNotNil(first.state.surface)
        XCTAssertEqual(manager.snapshot().warmSessionIDs, [first.id])

        submit(first.id, to: manager, host: host)
        try await waitUntil { first.mountedTerminalView?.window === window }
        XCTAssertTrue(first.state.surface === firstNativeSurface)
        XCTAssertEqual(host.subviews.count, 1)
        XCTAssertEqual(manager.snapshot().activeSessionID, first.id)
    }

    func testViewportOnlySubmitDoesNotScheduleAnotherReconciliation() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: host.bounds.size,
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { _ in }
        )
        try await waitUntil { manager.snapshot().activeSessionID == surface.id }
        try await Task.sleep(for: .milliseconds(100))
        let settledGeneration = manager.snapshot().transitionGeneration

        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: CGSize(width: 640, height: 480),
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { _ in }
        )
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertEqual(
            manager.snapshot().transitionGeneration,
            settledGeneration,
            "a SwiftUI viewport-only update must wait for hostDidLayout"
        )
    }

    func testWindowKeyTransitionWaitsForBecomeBeforeBlurring() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        manager.windowBlurDelay = .milliseconds(20)
        let surface = makeSurface()
        var blurred: [TerminalSessionID] = []
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: host.bounds.size,
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { blurred.append($0) }
        )
        try await waitUntil { surface.mountedTerminalView?.window === window }

        // AppKit can pair a transient resign with a become during one view
        // hierarchy transaction. The pending blur must be cancelled by the
        // matching become before it releases the remote lease.
        NotificationCenter.default.post(
            name: NSWindow.didResignKeyNotification,
            object: window
        )
        NotificationCenter.default.post(
            name: NSWindow.didBecomeKeyNotification,
            object: window
        )
        try await Task.sleep(for: .milliseconds(60))

        XCTAssertTrue(blurred.isEmpty)
    }

    func testWindowResignBlursAfterTransitionSettles() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        manager.windowBlurDelay = .milliseconds(20)
        let surface = makeSurface()
        var blurred: [TerminalSessionID] = []
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: host.bounds.size,
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { blurred.append($0) }
        )
        try await waitUntil { surface.mountedTerminalView?.window === window }

        NotificationCenter.default.post(
            name: NSWindow.didResignKeyNotification,
            object: window
        )
        try await Task.sleep(for: .milliseconds(60))

        XCTAssertEqual(blurred, [surface.id])
    }

    func testPresentRequestBeforeActivationIsRetainedByLifecycleTransition() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface)

        manager.requestPresent(surface.id)
        XCTAssertEqual(manager.snapshot().hiddenRenderAttemptCount, 0)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == surface.id
                && surface.terminalViewIsPresentable
        }

        XCTAssertNotNil(surface.state.surface)
        XCTAssertEqual(manager.snapshot().hiddenRenderAttemptCount, 0)
    }

    func testAttachRetriesWhenHostWindowAppearsAfterFirstLayoutTurn() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface)
        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: host.bounds.size,
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { _ in }
        )
        // The first reconciliation runs before AppKit has attached the host
        // to a window. It must retry instead of leaving the surface black.
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertNil(surface.mountedTerminalView?.window)

        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }
        try await waitUntil {
            surface.mountedTerminalView?.window === window
                && !(surface.mountedTerminalView?.isHidden ?? true)
        }
    }

    func testRecoveryGateEnablesDisplayOnlyAfterSynced() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface, recoveryGated: true)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil { surface.mountedTerminalView?.window === window }
        manager.beginRecovery(for: surface.id)
        manager.requestPresent(surface.id)
        XCTAssertFalse(manager.isDisplayVisible(surface.id))

        manager.endRecovery(for: surface.id)
        // Ending the protocol recovery gate schedules the final present, but
        // keeps the display occluded until the writer has caught up.
        XCTAssertFalse(manager.isDisplayVisible(surface.id))
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        try await waitUntil { !(surface.mountedTerminalView?.isHidden ?? true) }
    }

    func testTransientRecoveryPreservesLastPresentedFrame() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        var postRevealRedraws: [TerminalSessionID] = []
        manager.postRevealRedrawObserver = { postRevealRedraws.append($0) }
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil {
            surface.terminalViewIsPresentable
                && manager.isDisplayVisible(surface.id)
        }

        manager.beginRecovery(for: surface.id, preservingDisplay: true)
        XCTAssertTrue(manager.isDisplayVisible(surface.id))
        XCTAssertFalse(surface.mountedTerminalView?.isHidden ?? true)
        XCTAssertEqual(surface.mountedTerminalView?.alphaValue, 1)

        manager.endRecovery(for: surface.id)
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertTrue(postRevealRedraws.isEmpty, "recovery-preserved display must not use warm redraw")
    }

    func testWarmPromotionHoldsDisplayUntilQueuedOutputIsRendered() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        var postRevealRedraws: [TerminalSessionID] = []
        manager.postRevealRedrawObserver = { postRevealRedraws.append($0) }
        // The writer gate below holds the drain mid-burst, so the budget only
        // has to split the burst into several slices. The drain must not be
        // slow: once released, it has to reach the boundary well inside the
        // promotion's 2s output-stall deadline, after which the manager
        // deliberately reveals a partial boundary.
        let first = makeSurface(
            outputRenderBudgetBytes: 4096,
            outputRenderYield: .microseconds(200)
        )
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        let writeGate = AsyncWriteGate()
        defer {
            first.outputWriter.setBeforeWriteHook(nil)
            Task { await writeGate.release() }
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            first.state.surface != nil
                && first.terminalViewIsPresentable
                && manager.isDisplayVisible(first.id)
        }

        // Let the first slice reach Ghostty, then hold the drain before the
        // second one so the promotion starts from a known partial boundary.
        let writes = OSAllocatedUnfairLock(initialState: 0)
        first.outputWriter.setBeforeWriteHook {
            let write = writes.withLock { count -> Int in
                count += 1
                return count
            }
            if write > 1 {
                await writeGate.enterAndWait()
            }
        }

        // Capture the promotion boundary before switching away. The display
        // must remain occluded until the hidden writer consumes this fixed
        // boundary; output arriving after it must not extend the wait.
        first.outputWriter.enqueueRaw(Data(repeating: 0x78, count: 100_000))
        await writeGate.waitUntilEntered()
        let promotionTarget = first.outputWriter.enqueuedBoundary
        let heldBoundary = first.outputWriter.renderedBoundary
        XCTAssertEqual(heldBoundary.epoch, promotionTarget.epoch)
        XCTAssertLessThan(heldBoundary.sequence, promotionTarget.sequence)

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && first.terminalViewIsPresentable
        }
        XCTAssertEqual(first.outputWriter.renderedBoundary, heldBoundary)
        XCTAssertFalse(
            manager.isDisplayVisible(first.id),
            "promotion must not reveal a partially drained output boundary"
        )

        first.outputWriter.setBeforeWriteHook(nil)
        await writeGate.release()
        try await waitUntil(timeout: 5) {
            manager.isDisplayVisible(first.id)
        }
        XCTAssertTrue(manager.isDisplayVisible(first.id))
        XCTAssertTrue(
            first.outputWriter.renderedBoundary.epoch == promotionTarget.epoch
                && first.outputWriter.renderedBoundary.sequence >= promotionTarget.sequence,
            "promotion must render its captured boundary before reveal"
        )
        try await waitUntil { postRevealRedraws == [first.id] }

        manager.requestPresent(first.id)
        try await Task.sleep(for: .milliseconds(40))
        XCTAssertEqual(postRevealRedraws, [first.id], "warm promotion redraw must be one-shot")
    }

    func testWarmPromotionDoesNotWaitForAContinuouslyGrowingQueue() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface(
            outputRenderBudgetBytes: 128,
            outputRenderYield: .milliseconds(4)
        )
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            first.state.surface != nil
                && first.terminalViewIsPresentable
                && manager.isDisplayVisible(first.id)
        }

        // Seed a backlog before promotion, then keep appending while the
        // presentation task is waiting. A moving endpoint must not turn the
        // tab switch into an unbounded wait.
        let writer = first.outputWriter
        writer.enqueueRaw(Data(repeating: 0x78, count: 20_000))
        try await waitUntil { writer.enqueuedSequence > writer.renderedSequence }

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        let producer = Task.detached {
            for _ in 0..<200 {
                writer.enqueueRaw(Data(repeating: 0x79, count: 128))
                try? await Task.sleep(for: .milliseconds(2))
            }
        }
        defer { producer.cancel() }

        submit(first.id, to: manager, host: host)
        try await waitUntil(timeout: 5) {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
        }
    }

    func testWarmPromotionRedrawCancelsWhenTabChangesAgain() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        manager.postRevealRedrawDelay = .seconds(1)
        var postRevealRedraws: [TerminalSessionID] = []
        var scheduledRedraws: [TerminalSessionID] = []
        manager.postRevealRedrawObserver = { postRevealRedraws.append($0) }
        manager.postRevealRedrawScheduledObserver = { scheduledRedraws.append($0) }
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
        }

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
        }
        try await waitUntil { scheduledRedraws == [first.id] }

        // A second tab switch invalidates the pending redraw before its next
        // display interval. The stale callback must not draw the parked view.
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }
        try await Task.sleep(for: .milliseconds(1_200))
        XCTAssertFalse(postRevealRedraws.contains(first.id))
    }

    func testWarmPromotionRedrawCancelsWhenSurfaceIsDisposed() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        manager.postRevealRedrawDelay = .seconds(1)
        var postRevealRedraws: [TerminalSessionID] = []
        var scheduledRedraws: [TerminalSessionID] = []
        manager.postRevealRedrawObserver = { postRevealRedraws.append($0) }
        manager.postRevealRedrawScheduledObserver = { scheduledRedraws.append($0) }
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
        }
        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
        }
        try await waitUntil { scheduledRedraws == [first.id] }
        manager.remove(first.id)
        try await waitUntil {
            manager.surface(for: first.id) == nil
        }
        try await Task.sleep(for: .milliseconds(1_200))
        XCTAssertTrue(postRevealRedraws.isEmpty)
    }

    func testAttachUsesMeasuredHostGeometryWhenIntentIsStale() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        // Simulate an NSViewRepresentable update that still carries the
        // previous pane size while AppKit has already measured the host.
        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: surface.id,
                viewportSize: CGSize(width: 320, height: 200),
                wantsTerminalFocus: false
            ),
            onFocused: { _, _ in },
            onBlurred: { _ in }
        )
        // Keep the stale intent in place so the attach path itself must use
        // the measured host bounds rather than a later layout callback.
        host.manager = nil

        try await waitUntil {
            surface.mountedTerminalView?.window === window
        }
        XCTAssertEqual(surface.mountedTerminalView?.frame.size, host.bounds.size)
    }

    func testManagerEvictsLeastRecentlyUsedWarmSurface() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surfaces = (0..<3).map { _ in makeSurface() }
        var disposed: [TerminalSessionID] = []
        manager.onSurfaceDisposed = { disposed.append($0) }

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        for surface in surfaces {
            manager.insert(surface)
            submit(surface.id, to: manager, host: host)
            try await waitUntil { manager.snapshot().activeSessionID == surface.id }
        }

        XCTAssertNil(manager.surface(for: surfaces[0].id))
        XCTAssertNotNil(manager.surface(for: surfaces[1].id))
        XCTAssertNotNil(manager.surface(for: surfaces[2].id))
        XCTAssertEqual(manager.snapshot().retainedSurfaceCount, 2)
        XCTAssertEqual(manager.snapshot().surfaceDisposalCount, 1)
        XCTAssertEqual(disposed, [surfaces[0].id])
    }

    func testManagerMaintainsSingleHostAcrossFiveHundredSwitches() {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)
        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        manager.insert(second)
        submit(second.id, to: manager, host: host)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        for index in 0..<500 {
            let sessionID = index.isMultiple(of: 2) ? first.id : second.id
            submit(sessionID, to: manager, host: host)
            RunLoop.main.run(until: Date().addingTimeInterval(0.001))
            XCTAssertLessThanOrEqual(host.subviews.count, 1)
        }

        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        let snapshot = manager.snapshot()
        XCTAssertEqual(snapshot.activeSessionID, second.id)
        XCTAssertEqual(snapshot.retainedSurfaceCount, 2)
        XCTAssertEqual(host.subviews.count, 1)
        XCTAssertEqual(snapshot.hiddenRenderAttemptCount, 0)
    }

    func testShutdownDefersNativeViewReleaseUntilOutputDrainExits() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil {
            surface.state.surface != nil && surface.terminalViewIsPresentable
        }

        // Keep a drain in flight while the manager is asked to tear down.
        surface.outputWriter.enqueueRaw(makeLines(start: 0, count: 1000))
        manager.shutdown()

        // The entry must leave the live roster immediately, but its native
        // view/surface release has to wait for the background writer to exit.
        XCTAssertEqual(manager.retainedSurfaceCount, 0)
        XCTAssertEqual(manager.snapshot().surfaceDisposalCount, 1)

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while manager.pendingDisposalCount > 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTAssertEqual(manager.pendingDisposalCount, 0)
    }

    func testReattachPreservesPinnedViewport() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            first.state.surface != nil
                && first.terminalViewIsPresentable
                && manager.isDisplayVisible(first.id)
        }
        let raw = try XCTUnwrap(first.state.surface?.rawValue)

        first.receive(makeLines(start: 0, count: 2000))
        try await waitForViewport(on: first, containing: "line-1999")
        _ = "scroll_to_top".withCString { pointer in
            ghostty_surface_binding_action(raw, pointer, UInt("scroll_to_top".utf8.count))
        }
        try await waitForViewport(on: first, containing: "line-0000")
        let pinned = try viewportText(on: first)
        XCTAssertFalse(pinned.contains("line-1999"), "pinned viewport must not already be at bottom")

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id && first.terminalViewIsPresentable
        }

        // A normal warm reattach must keep the pinned viewport where it was.
        let reattached = try viewportText(on: first)
        XCTAssertTrue(reattached.contains("line-0000"), "normal reattach must preserve scroll position")
        XCTAssertFalse(reattached.contains("line-1999"), "normal reattach must not jump to live bottom")
    }

    func testReattachPreservesTheWarmSurfaceViewportAfterScrollChanges() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            first.state.surface != nil
                && first.terminalViewIsPresentable
                && manager.isDisplayVisible(first.id)
        }
        let raw = try XCTUnwrap(first.state.surface?.rawValue)

        first.receive(makeLines(start: 0, count: 2000))
        try await waitForViewport(on: first, containing: "line-1999")
        _ = "scroll_to_top".withCString { pointer in
            ghostty_surface_binding_action(raw, pointer, UInt("scroll_to_top".utf8.count))
        }
        try await waitForViewport(on: first, containing: "line-0000")
        let pinned = try viewportText(on: first)
        XCTAssertFalse(pinned.contains("line-1999"), "pinned viewport must not already be at bottom")

        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil { manager.snapshot().activeSessionID == second.id }

        // While warm, the viewport can move independently of the last frame
        // shown before demotion. Reattaching the same native surface must
        // preserve that live viewport rather than replaying or clearing it.
        _ = "scroll_to_bottom".withCString { pointer in
            ghostty_surface_binding_action(raw, pointer, UInt("scroll_to_bottom".utf8.count))
        }
        try await waitForViewport(on: first, containing: "line-1999")

        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id && first.terminalViewIsPresentable
        }
        try await waitForViewport(on: first, containing: "line-1999")
    }

    func testInactiveWarmSurfaceCanInstallRecoveryAndPresentOnReactivate() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        // Activate first.
        submit(first.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == first.id
                && first.terminalViewIsPresentable
                && first.state.surface != nil
        }

        // Insert second and activate it, demoting first to warm/inactive.
        manager.insert(second)
        submit(second.id, to: manager, host: host)
        try await waitUntil {
            manager.snapshot().activeSessionID == second.id
                && second.terminalViewIsPresentable
        }
        XCTAssertEqual(manager.snapshot().warmSessionIDs, [first.id])
        XCTAssertFalse(manager.isActive(first.id))

        // The demoted surface keeps its native Ghostty surface ready even
        // though its AppKit view is parked. A snapshot arriving while the
        // tab is not selected must be installable (fixes the black-pane
        // retry spin) without requiring the tab to be active.
        XCTAssertTrue(first.terminalSurfaceIsReady)
        XCTAssertTrue(manager.isReadyToInstallRecovery(first.id))
        XCTAssertFalse(manager.isReadyForRecovery(first.id))

        let snapshot = try XCTUnwrap(Data(base64Encoded: Self.atomicSnapshotFixture))
        let result = manager.restoreSnapshotResult(
            snapshot,
            for: first.id,
            epoch: 7,
            sequence: 100
        )
        XCTAssertEqual(result, .restored)

        // Re-activating the tab must present normally (no deadlock).
        submit(first.id, to: manager, host: host)
        try await waitUntil(timeout: 8) {
            manager.snapshot().activeSessionID == first.id
                && manager.isDisplayVisible(first.id)
                && !(first.mountedTerminalView?.isHidden ?? true)
        }
        XCTAssertEqual(manager.snapshot().activeSessionID, first.id)
        XCTAssertTrue(manager.isDisplayVisible(first.id))
    }

    private func makeLines(start: Int, count: Int) -> Data {
        var data = Data()
        for index in start..<(start + count) {
            data.append(Data("line-\(String(format: "%04d", index))\n".utf8))
        }
        return data
    }

    private func viewportText(on surface: GhosttySurface) throws -> String {
        guard let raw = surface.state.surface?.rawValue else {
            struct NoSurface: Error {}
            throw NoSurface()
        }
        let topLeft = ghostty_point_s(
            tag: GHOSTTY_POINT_VIEWPORT,
            coord: GHOSTTY_POINT_COORD_TOP_LEFT,
            x: 0,
            y: 0
        )
        let bottomRight = ghostty_point_s(
            tag: GHOSTTY_POINT_VIEWPORT,
            coord: GHOSTTY_POINT_COORD_BOTTOM_RIGHT,
            x: 0,
            y: 0
        )
        let selection = ghostty_selection_s(
            top_left: topLeft,
            bottom_right: bottomRight,
            rectangle: false
        )
        var out = ghostty_text_s()
        guard ghostty_surface_read_text(raw, selection, &out) else {
            struct ReadFailed: Error {}
            throw ReadFailed()
        }
        defer { ghostty_surface_free_text(raw, &out) }
        guard let text = out.text, out.text_len > 0 else { return "" }
        let bytes = UnsafeBufferPointer(start: text, count: Int(out.text_len))
            .map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func waitForViewport(
        on surface: GhosttySurface,
        containing needle: String,
        timeout: TimeInterval = 10
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        while ContinuousClock.now < deadline {
            if try viewportText(on: surface).contains(needle) { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        struct Timeout: Error {}
        throw Timeout()
    }

    private func makeSurface(
        outputRenderBudgetBytes: Int = 64 * 1024,
        outputRenderYield: Duration = .milliseconds(1)
    ) -> GhosttySurface {
        GhosttySurface(
            id: TerminalSessionID(),
            attachmentID: TerminalAttachmentID(),
            workingDirectory: "/tmp",
            outputRenderBudgetBytes: outputRenderBudgetBytes,
            outputRenderYield: outputRenderYield,
            onInput: { _ in },
            onResize: { _, _ in }
        )
    }

    private func submit(
        _ sessionID: TerminalSessionID,
        to manager: TerminalSurfaceManager,
        host: TerminalHostContainerView,
        wantsTerminalFocus: Bool = false,
        onFocused: @escaping (TerminalSessionID, TerminalSize?) -> Void = { _, _ in },
        onBlurred: @escaping (TerminalSessionID) -> Void = { _ in }
    ) {
        manager.submit(
            host: host,
            intent: TerminalPresentationIntent(
                activeSessionID: sessionID,
                viewportSize: host.bounds.size,
                wantsTerminalFocus: wantsTerminalFocus
            ),
            onFocused: onFocused,
            onBlurred: onBlurred
        )
    }

    func testManagerSupportsMultipleActiveSplitHostsSimultaneously() async throws {
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()

        manager.insert(first)
        manager.insert(second)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container

        let hostA = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        let hostB = TerminalHostContainerView(frame: NSRect(x: 400, y: 0, width: 400, height: 600))
        container.addSubview(hostA)
        container.addSubview(hostB)

        submit(first.id, to: manager, host: hostA, wantsTerminalFocus: true)
        submit(second.id, to: manager, host: hostB)

        try await Task.sleep(for: .milliseconds(100))

        XCTAssertTrue(manager.isActive(first.id))
        XCTAssertTrue(manager.isActive(second.id))
        XCTAssertEqual(manager.snapshot().activeSessionID, first.id)
        XCTAssertEqual(manager.snapshot().activeSessionIDs, Set([first.id, second.id]))
        XCTAssertTrue(first.mountedTerminalView?.superview === hostA)
        XCTAssertTrue(second.mountedTerminalView?.superview === hostB)
        XCTAssertEqual(hostA.subviews.count, 1)
        XCTAssertEqual(hostB.subviews.count, 1)

        // A duplicate placement for one Session replaces only that Session's
        // host. The sibling remains mounted and active in its own host.
        let hostC = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        container.addSubview(hostC)
        submit(first.id, to: manager, host: hostC, wantsTerminalFocus: true)
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertTrue(first.mountedTerminalView?.superview === hostC)
        XCTAssertTrue(second.mountedTerminalView?.superview === hostB)
        XCTAssertTrue(hostA.subviews.isEmpty)
        XCTAssertEqual(manager.snapshot().activeSessionIDs, Set([first.id, second.id]))

        // Re-submitting one host must not orphan or remount the sibling.
        submit(first.id, to: manager, host: hostA)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(first.mountedTerminalView?.superview === hostA)
        XCTAssertTrue(second.mountedTerminalView?.superview === hostB)
    }

    func testExplicitVisibilitySetCanParkMountedSplitHostsForEditorMode() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)
        manager.insert(second)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container
        let hostA = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        let hostB = TerminalHostContainerView(frame: NSRect(x: 400, y: 0, width: 400, height: 600))
        container.addSubview(hostA)
        container.addSubview(hostB)
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: hostA)
        submit(second.id, to: manager, host: hostB)
        try await waitUntil {
            manager.snapshot().activeSessionIDs == Set([first.id, second.id])
        }

        manager.activateMultiple(sessionIDs: [])
        try await waitUntil {
            manager.snapshot().activeSessionIDs.isEmpty
                && manager.snapshot().warmSessionIDs.count == 2
        }
        XCTAssertTrue(hostA.subviews.isEmpty)
        XCTAssertTrue(hostB.subviews.isEmpty)
        XCTAssertNotNil(manager.surface(for: first.id))
        XCTAssertNotNil(manager.surface(for: second.id))

        manager.activateMultiple(sessionIDs: [first.id, second.id])
        try await waitUntil {
            manager.snapshot().activeSessionIDs == Set([first.id, second.id])
                && first.mountedTerminalView?.superview === hostA
                && second.mountedTerminalView?.superview === hostB
        }
        XCTAssertTrue(first.mountedTerminalView?.superview === hostA)
        XCTAssertTrue(second.mountedTerminalView?.superview === hostB)
    }

    func testVisibilityPreparationParksBeforeHiddenHostLayout() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 1)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        var blurred: [TerminalSessionID] = []
        submit(
            surface.id,
            to: manager,
            host: host,
            onBlurred: { blurred.append($0) }
        )
        try await waitUntil {
            manager.isActive(surface.id)
                && surface.terminalSurfaceIsReady
                && surface.mountedTerminalView?.superview === host
        }
        // Queue a geometry reconciliation for the old presentation. The
        // visibility preparation below must cancel that stale task before the
        // hidden host receives its new editor-sized bounds.
        let generationBeforeDebounce = manager.snapshot().transitionGeneration
        host.setFrameSize(NSSize(width: 640, height: 420))
        manager.hostDidLayout(host, size: host.bounds.size)
        let viewportAfterActiveLayout = surface.terminalSize

        // Mode actions prepare the next visibility set before SwiftUI changes
        // the host's proposed size. Parking must therefore be observable
        // synchronously, before the queued reconciliation turn runs.
        manager.prepareForVisibilityChange(sessionIDs: [])
        XCTAssertFalse(manager.isActive(surface.id))
        XCTAssertNil(surface.mountedTerminalView?.superview)
        XCTAssertEqual(blurred, [surface.id])

        host.setFrameSize(NSSize(width: 320, height: 240))
        manager.hostDidLayout(host, size: host.bounds.size)
        XCTAssertEqual(
            surface.terminalSize,
            viewportAfterActiveLayout,
            "a parked terminal must not resize when its hidden host lays out"
        )
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(
            manager.snapshot().transitionGeneration,
            generationBeforeDebounce,
            "cancelling a stale geometry debounce must not reconcile the parked host"
        )

        manager.activateMultiple(sessionIDs: [])
        try await waitUntil {
            manager.snapshot().activeSessionIDs.isEmpty
                && manager.snapshot().warmSessionIDs == [surface.id]
        }
        XCTAssertEqual(blurred, [surface.id])
    }

    func testClickingAPassiveSplitPaneRequestsFocusForThatSession() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)
        manager.insert(second)

        var requested: [TerminalSessionID] = []
        manager.onFocusRequested = { requested.append($0) }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container
        let hostA = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        let hostB = TerminalHostContainerView(frame: NSRect(x: 400, y: 0, width: 400, height: 600))
        container.addSubview(hostA)
        container.addSubview(hostB)
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(first.id, to: manager, host: hostA, wantsTerminalFocus: true)
        submit(second.id, to: manager, host: hostB)
        try await waitUntil {
            manager.snapshot().activeSessionIDs == Set([first.id, second.id])
                && second.mountedTerminalView?.superview === hostB
        }

        // AppKit, not SwiftUI, decides which pane a click focuses. The manager
        // has to forward that decision so the owner can move input routing.
        guard let passiveView = second.mountedTerminalView else {
            return XCTFail("expected the passive pane to be mounted")
        }
        window.makeFirstResponder(passiveView)
        XCTAssertEqual(requested, [second.id])

        // The primary pane regaining focus is not a new request: the owner
        // already treats it as the control target.
        requested.removeAll()
        if let primaryView = first.mountedTerminalView {
            window.makeFirstResponder(primaryView)
        }
        XCTAssertTrue(requested.isEmpty)
    }

    func testDismantledSplitHostIsNotRetainedByTheManager() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        weak var weakHost: TerminalHostContainerView?
        // SwiftUI can drop a pane without a final `disconnect`. The manager
        // records the placement synchronously in `submit`, and must not be the
        // last owner of the host once the view tree lets go of it.
        autoreleasepool {
            let host = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
            container.addSubview(host)
            weakHost = host
            submit(surface.id, to: manager, host: host)
            host.removeFromSuperview()
        }

        XCTAssertNil(weakHost, "the manager must hold split hosts weakly")
        // A dismantled host must not keep the Session active either.
        try await waitUntil { manager.snapshot().activeSessionIDs.isEmpty }
    }

    func testDisconnectReportsBlurToTheDisconnectedSession() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let first = makeSurface()
        let second = makeSurface()
        manager.insert(first)
        manager.insert(second)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        window.contentView = container
        let hostA = TerminalHostContainerView(frame: NSRect(x: 0, y: 0, width: 400, height: 600))
        let hostB = TerminalHostContainerView(frame: NSRect(x: 400, y: 0, width: 400, height: 600))
        container.addSubview(hostA)
        container.addSubview(hostB)
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        var blurred: [TerminalSessionID] = []
        submit(first.id, to: manager, host: hostA, onBlurred: { blurred.append($0) })
        submit(second.id, to: manager, host: hostB, onBlurred: { blurred.append($0) })
        try await waitUntil { manager.snapshot().activeSessionIDs == Set([first.id, second.id]) }

        manager.disconnect(host: hostA)
        XCTAssertEqual(blurred, [first.id])
    }

    /// A promotion must re-mount a parked view through reconciliation when
    /// nothing else in SwiftUI would: the requested active set already contains
    /// the Session, so no layout update arrives to re-attach it. Without this
    /// the presentation task exits on its host check and the pane stays black.
    func testRequestPresentReattachesAParkedViewThatStayedInTheActiveSet() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        XCTAssertTrue(surface.mountedTerminalView?.window === window)

        // Park the AppKit view while the residency stays active.
        manager.prepareForVisibilityChange(sessionIDs: [])
        XCTAssertNil(surface.mountedTerminalView?.window)
        manager.prepareForVisibilityChange(sessionIDs: [surface.id])
        XCTAssertNil(surface.mountedTerminalView?.window)

        manager.requestPresent(surface.id)

        try await waitUntil { surface.mountedTerminalView?.window === window }
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        XCTAssertTrue(manager.snapshot().activeSessionIDs.contains(surface.id))
    }

    /// A promotion whose view and grid are ready is missing only a draw, so the
    /// synchronized-output deferral must be escapable on demand instead of
    /// leaving the pane black until the block closes.
    func testForcedDrawBypassesTheSynchronizedOutputDeferral() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        XCTAssertTrue(surface.terminalViewIsPresentable)

        surface.outputWriter.receive(Data("\u{1b}[?2026h".utf8))
        XCTAssertTrue(surface.outputWriter.isInSynchronizedOutput)
        XCTAssertFalse(
            surface.outputWriter.isSyncStalled,
            "the escape window must not have elapsed before the deferral is asserted"
        )

        XCTAssertFalse(surface.presentNow(), "an open block defers a normal present")
        XCTAssertTrue(
            surface.presentNow(forceDraw: true),
            "a forced present must draw while the block is still open"
        )

        surface.outputWriter.receive(Data("\u{1b}[?2026l".utf8))
        XCTAssertFalse(surface.outputWriter.isInSynchronizedOutput)
        XCTAssertTrue(surface.presentNow())
    }

    /// A promotion that cannot draw must be reported instead of leaving the
    /// pane black with nothing in flight.
    ///
    /// A collapsed host makes the view windowed but not presentable while the
    /// native surface still exists, which is the state that produced a black
    /// pane with no diagnostics at all: every gate before `presentNow()` is
    /// silent.
    func testPromotionThatCannotPresentReportsTheStall() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        var stalled: [TerminalSessionID] = []
        manager.onPresentStalled = { stalled.append($0) }

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil { manager.isDisplayVisible(surface.id) }
        XCTAssertTrue(stalled.isEmpty, "a healthy promotion must not report a stall")

        // Park the retained surface, keep it in the requested active set, then
        // collapse the host so the reattached view can never be presentable.
        manager.prepareForVisibilityChange(sessionIDs: [])
        XCTAssertNil(surface.mountedTerminalView?.window)
        manager.prepareForVisibilityChange(sessionIDs: [surface.id])
        host.setFrameSize(.zero)

        manager.requestPresent(surface.id)

        let started = ContinuousClock.now
        try await waitUntil(timeout: 15) { !stalled.isEmpty }
        let elapsed = ContinuousClock.now - started
        XCTAssertEqual(stalled, [surface.id])
        // The draw itself gets a short bound. Waiting the whole output-stall
        // window instead would keep the pane black for two seconds.
        XCTAssertLessThan(
            elapsed,
            .milliseconds(1500),
            "a promotion that cannot draw must escalate before the output-stall deadline"
        )
        XCTAssertFalse(
            manager.isDisplayVisible(surface.id),
            "a stalled promotion must not claim the pane is visible"
        )
    }

    /// Ghostty reports its default surface grid before the view drives a real
    /// size. That report reaches the client asynchronously, so the view already
    /// matches its host by then; only a grid comparison can reject it.
    func testReportedGridMustMatchThePanesLayout() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let surface = makeSurface()
        manager.insert(surface)

        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        submit(surface.id, to: manager, host: host)
        try await waitUntil { manager.isDisplayVisible(surface.id) }

        let metrics = try XCTUnwrap(surface.state.surface?.size())
        let scale = Double(window.backingScaleFactor)
        let expectedColumns = Int(
            (Double(host.bounds.width) * scale / Double(metrics.cellWidthPixels)).rounded(.down)
        )
        let expectedRows = Int(
            (Double(host.bounds.height) * scale / Double(metrics.cellHeightPixels)).rounded(.down)
        )
        XCTAssertNotEqual(expectedColumns, 50, "fixture must not collide with the default grid")
        XCTAssertTrue(
            manager.acceptsReportedGrid(surface.id, columns: expectedColumns, rows: expectedRows)
        )
        XCTAssertFalse(
            manager.acceptsReportedGrid(surface.id, columns: 50, rows: 17),
            "the default surface grid must never resize the PTY"
        )
        XCTAssertFalse(
            manager.acceptsReportedGrid(surface.id, columns: expectedColumns + 20, rows: expectedRows),
            "a grid from a different viewport must not resize the PTY"
        )

        // A parked view has no pane to measure against.
        manager.prepareForVisibilityChange(sessionIDs: [])
        XCTAssertFalse(
            manager.acceptsReportedGrid(surface.id, columns: expectedColumns, rows: expectedRows)
        )
    }

    func testColdRecoveryInsertSurvivesReconcileBeforeHostCommit() async throws {
        _ = NSApplication.shared
        let manager = TerminalSurfaceManager(warmLimit: 2)
        let host = TerminalHostContainerView(
            frame: NSRect(x: 0, y: 0, width: 800, height: 600)
        )
        let window = NSWindow(
            contentRect: host.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentView = host
        defer {
            manager.shutdown()
            window.orderOut(nil as Any?)
        }

        // Simulate an empty workspace (or prior tab) where the visible session
        // set does not yet contain the newly created session.
        manager.activateMultiple(sessionIDs: [])
        try await Task.sleep(for: .milliseconds(40))

        // Cold attach inserts the surface with recoveryGated: true before
        // SwiftUI mounts the new tab's host or updates activeVisibleSessions.
        let created = makeSurface()
        manager.insert(created, recoveryGated: true)
        manager.beginRecovery(for: created.id)

        // Allow the reconciliation scheduled by `insert` to run while the new
        // session is still absent from `activeHostBoxes` and `requestedActiveSessionIDs`.
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(
            manager.surface(for: created.id) === created,
            "a recovering cold surface must not be disposed before SwiftUI commits its host"
        )

        // Once SwiftUI commits the host and visible session set, the same
        // surface becomes active and ready for recovery.
        manager.activateMultiple(sessionIDs: [created.id])
        submit(created.id, to: manager, host: host)
        try await waitUntil {
            manager.isReadyForRecovery(created.id)
                && created.mountedTerminalView?.superview === host
        }
        XCTAssertTrue(manager.surface(for: created.id) === created)
    }

    private func waitUntil(
        timeout: TimeInterval = 5,
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(timeout))
        while !condition(), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        guard condition() else {
            struct Timeout: Error {}
            throw Timeout()
        }
    }
}
