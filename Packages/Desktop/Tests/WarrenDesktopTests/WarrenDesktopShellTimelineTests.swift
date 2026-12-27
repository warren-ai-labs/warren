import Foundation
import WarrenDomain
import XCTest
@testable import WarrenDesktop

final class WarrenDesktopShellTimelineTests: XCTestCase {
    func testShellStatusTooltipShowsCommandExitCodeAndDuration() {
        let failed = WarrenDesktopShellState(
            atPrompt: true,
            lastCommand: "swift test",
            lastExitCode: 1,
            lastExitAt: Date(timeIntervalSince1970: 1_000),
            lastDurationMs: 4_200
        )
        XCTAssertEqual(
            failed.statusTooltip(baseLabel: "Failed"),
            "Failed · swift test · exit 1 · 4.2s"
        )

        let succeeded = WarrenDesktopShellState(
            atPrompt: true,
            lastCommand: "go test ./...",
            lastExitCode: 0,
            lastExitAt: Date(timeIntervalSince1970: 1_000),
            lastDurationMs: 1_800
        )
        XCTAssertEqual(
            succeeded.statusTooltip(baseLabel: "Done"),
            "Done · go test ./... · 1.8s"
        )

        let startedAt = Date(timeIntervalSince1970: 2_000)
        let running = WarrenDesktopShellState(
            atPrompt: false,
            runningCommand: "cargo build --release",
            commandStartedAt: startedAt
        )
        XCTAssertEqual(
            running.statusTooltip(baseLabel: "Working", now: startedAt.addingTimeInterval(18)),
            "Working · cargo build --release · 18s"
        )
    }

    func testSmartCloseGuardPromptsOnlyWhenCommandIsRunning() {
        let busySession = WarrenDesktopSession(
            id: TerminalSessionID(),
            title: "Shell",
            kind: .shell,
            state: .attached,
            runtimeProcess: "swift",
            shellState: WarrenDesktopShellState(
                atPrompt: false,
                runningCommand: "swift test",
                shellName: "zsh"
            )
        )
        XCTAssertEqual(
            WarrenDesktopShellCloseGuard.runningCommandWarning(for: busySession),
            "swift test"
        )

        let idleSession = WarrenDesktopSession(
            id: TerminalSessionID(),
            title: "Shell",
            kind: .shell,
            state: .attached,
            runtimeProcess: "zsh",
            shellState: WarrenDesktopShellState(
                atPrompt: true,
                lastCommand: "swift test",
                lastExitCode: 0,
                shellName: "zsh"
            )
        )
        XCTAssertNil(WarrenDesktopShellCloseGuard.runningCommandWarning(for: idleSession))

        let stoppedBusySession = WarrenDesktopSession(
            id: TerminalSessionID(),
            title: "Shell",
            kind: .shell,
            state: .exited,
            shellState: WarrenDesktopShellState(atPrompt: false, runningCommand: "sleep 10")
        )
        XCTAssertNil(WarrenDesktopShellCloseGuard.runningCommandWarning(for: stoppedBusySession))
    }

    func testLongCommandTrackerEmitsOnlyNewCompletionsAboveThreshold() {
        var tracker = WarrenDesktopLongCommandTracker(thresholdMs: 10_000)
        let sessionID = TerminalSessionID()
        let t0 = Date(timeIntervalSince1970: 10_000)

        let initial = WarrenDesktopSession(
            id: sessionID,
            title: "Shell",
            kind: .shell,
            state: .attached,
            shellState: WarrenDesktopShellState(
                atPrompt: true,
                lastCommand: "old-build",
                lastExitCode: 0,
                lastExitAt: t0,
                lastDurationMs: 25_000
            )
        )
        // First observation seeds state without firing historic completions.
        XCTAssertTrue(tracker.observe(sessions: [initial]).isEmpty)

        // Short command (< 10s) does not notify.
        let shortDone = WarrenDesktopSession(
            id: sessionID,
            title: "Shell",
            kind: .shell,
            state: .attached,
            shellState: WarrenDesktopShellState(
                atPrompt: true,
                lastCommand: "ls",
                lastExitCode: 0,
                lastExitAt: t0.addingTimeInterval(5),
                lastDurationMs: 200
            )
        )
        XCTAssertTrue(tracker.observe(sessions: [shortDone]).isEmpty)

        // Long failed command (>= 10s) notifies once.
        let longFailed = WarrenDesktopSession(
            id: sessionID,
            title: "Shell",
            kind: .shell,
            state: .attached,
            shellState: WarrenDesktopShellState(
                atPrompt: true,
                lastCommand: "swift test",
                lastExitCode: 1,
                lastExitAt: t0.addingTimeInterval(30),
                lastDurationMs: 14_500
            )
        )
        let firstEmit = tracker.observe(sessions: [longFailed])
        XCTAssertEqual(firstEmit.count, 1)
        XCTAssertEqual(firstEmit.first?.command, "swift test")
        XCTAssertEqual(firstEmit.first?.notificationTitle, "Command failed (exit 1)")
        XCTAssertEqual(firstEmit.first?.notificationBody, "swift test · 15s")

        // Same snapshot again does not re-emit.
        XCTAssertTrue(tracker.observe(sessions: [longFailed]).isEmpty)
    }

    func testFormatAgentPromptIncludesMetadataAndOutputBlock() {
        let output = WarrenDesktopShellCommandOutput(
            sessionID: TerminalSessionID(),
            record: WarrenDesktopShellCommandRecord(
                id: "cmd-7",
                command: "go test ./...",
                directory: "/tmp/repo",
                exitCode: 1,
                startedAt: Date(timeIntervalSince1970: 5_000),
                finishedAt: Date(timeIntervalSince1970: 5_003),
                durationMs: 3_200,
                running: false,
                outputBytes: 42,
                outputTruncated: false
            ),
            output: "FAIL pkg/foo\nexpected 2, got 3"
        )
        let prompt = WarrenDesktopShellCommandOutput.formatAgentPrompt(for: output)
        XCTAssertTrue(prompt.contains("exit code 1"))
        XCTAssertTrue(prompt.contains("Command: `go test ./...`"))
        XCTAssertTrue(prompt.contains("Directory: `/tmp/repo`"))
        XCTAssertTrue(prompt.contains("Duration: 3.2s"))
        XCTAssertTrue(prompt.contains("FAIL pkg/foo"))
    }
}
