import Foundation
import WarrenDomain

/// One shell command captured by the Host's OSC 133 command timeline.
public struct WarrenDesktopShellCommandRecord: Identifiable, Hashable, Sendable {
    public let id: String
    public let command: String
    public let directory: String
    public let exitCode: Int?
    public let startedAt: Date
    public let finishedAt: Date?
    public let durationMs: Int64?
    public let running: Bool
    public let outputBytes: Int
    public let outputTruncated: Bool

    public init(
        id: String,
        command: String,
        directory: String = "",
        exitCode: Int? = nil,
        startedAt: Date,
        finishedAt: Date? = nil,
        durationMs: Int64? = nil,
        running: Bool = false,
        outputBytes: Int = 0,
        outputTruncated: Bool = false
    ) {
        self.id = id
        self.command = command
        self.directory = directory
        self.exitCode = exitCode
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.durationMs = durationMs
        self.running = running
        self.outputBytes = outputBytes
        self.outputTruncated = outputTruncated
    }

    public var didFail: Bool {
        guard let code = exitCode, code != 0 else { return false }
        return !WarrenDesktopShellState.interruptedExitCodes.contains(code)
    }

    public var displayCommand: String {
        let trimmed = command.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "(command)" : trimmed
    }
}

/// Output payload returned by `session.commands.output` for one command.
public struct WarrenDesktopShellCommandOutput: Hashable, Sendable {
    public let sessionID: TerminalSessionID
    public let record: WarrenDesktopShellCommandRecord
    public let output: String

    public init(
        sessionID: TerminalSessionID,
        record: WarrenDesktopShellCommandRecord,
        output: String
    ) {
        self.sessionID = sessionID
        self.record = record
        self.output = output
    }

    /// Formats a concise markdown context block suitable for seeding into an
    /// Agent conversation in the same Workspace.
    public static func formatAgentPrompt(for value: WarrenDesktopShellCommandOutput) -> String {
        var headerLines: [String] = []
        if value.record.didFail, let code = value.record.exitCode {
            headerLines.append("A shell command failed with exit code \(code). Please help diagnose and fix it.")
        } else {
            headerLines.append("Here is the output from a recent shell command in this workspace:")
        }
        var meta: [String] = ["Command: `\(value.record.displayCommand)`"]
        if !value.record.directory.isEmpty {
            meta.append("Directory: `\(value.record.directory)`")
        }
        if let code = value.record.exitCode {
            meta.append("Exit code: \(code)")
        }
        if let durationMs = value.record.durationMs {
            meta.append("Duration: \(WarrenDesktopShellState.formatDuration(milliseconds: durationMs))")
        }
        headerLines.append(meta.joined(separator: "\n"))
        let trimmedOutput = value.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedOutput.isEmpty {
            let truncationNote = value.record.outputTruncated ? " (tail)" : ""
            headerLines.append("Output\(truncationNote):\n```\n\(trimmedOutput)\n```")
        } else {
            headerLines.append("Output: (empty)")
        }
        return headerLines.joined(separator: "\n\n")
    }
}

public extension WarrenDesktopShellState {
    /// Formats a millisecond duration into a compact human-readable label.
    static func formatDuration(milliseconds: Int64) -> String {
        let clamped = max(0, milliseconds)
        if clamped < 1_000 {
            return "\(clamped)ms"
        }
        if clamped < 10_000 {
            let tenths = (clamped + 50) / 100
            let seconds = tenths / 10
            let rem = tenths % 10
            return rem == 0 ? "\(seconds)s" : "\(seconds).\(rem)s"
        }
        let totalSeconds = Int((clamped + 500) / 1_000)
        if totalSeconds < 60 {
            return "\(totalSeconds)s"
        }
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        if minutes < 60 {
            return seconds == 0 ? "\(minutes)m" : "\(minutes)m \(seconds)s"
        }
        let hours = minutes / 60
        let remMinutes = minutes % 60
        return remMinutes == 0 ? "\(hours)h" : "\(hours)h \(remMinutes)m"
    }

    /// Formats the sidebar tooltip detail for a shell session's quiet status
    /// glyph (for example `Failed · swift test · exit 1 · 4.2s`).
    func statusTooltip(baseLabel: String, now: Date = Date()) -> String {
        var parts: [String] = [baseLabel]
        if isRunningCommand {
            let cmd = compactCommand(runningCommand)
            if !cmd.isEmpty {
                parts.append(cmd)
            }
            if let startedAt = commandStartedAt {
                let elapsedMs = Int64(max(0, now.timeIntervalSince(startedAt) * 1_000))
                parts.append(Self.formatDuration(milliseconds: elapsedMs))
            }
        } else {
            let cmd = compactCommand(lastCommand)
            if !cmd.isEmpty {
                parts.append(cmd)
            }
            if let code = displayedExitCode {
                parts.append("exit \(code)")
            }
            if let durationMs = lastDurationMs {
                parts.append(Self.formatDuration(milliseconds: durationMs))
            }
        }
        return parts.joined(separator: " \u{00B7} ")
    }

    private func compactCommand(_ raw: String) -> String {
        let collapsed = raw
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        guard collapsed.count > 48 else { return collapsed }
        return String(collapsed.prefix(47)) + "\u{2026}"
    }
}

/// Decides whether closing a terminal Tab or Pane should ask for confirmation
/// based on its OSC 133 semantic prompt state.
public enum WarrenDesktopShellCloseGuard {
    /// Returns a human-readable command label when the Session is a live shell
    /// actively executing a foreground command (`atPrompt == false`). Returns
    /// `nil` when idle at the prompt (`atPrompt == true`), stopped, or when
    /// prompt state is unknown.
    public static func runningCommandWarning(for session: WarrenDesktopSession) -> String? {
        guard session.state != .exited,
              !session.isAgentSession,
              session.kind != .browser,
              let shell = session.shellState,
              shell.isRunningCommand
        else {
            return nil
        }
        let cmd = shell.runningCommand.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cmd.isEmpty {
            return cmd.count > 64 ? String(cmd.prefix(63)) + "\u{2026}" : cmd
        }
        let process = session.runtimeProcess.trimmingCharacters(in: .whitespacesAndNewlines)
        if !process.isEmpty, process != shell.shellName {
            return process
        }
        return "a running command"
    }
}

/// One long-running shell command that just finished, eligible for a system
/// notification when the person is away from that tab or window.
public struct WarrenDesktopLongCommandCompletion: Equatable, Sendable {
    public let sessionID: TerminalSessionID
    public let sessionTitle: String
    public let command: String
    public let exitCode: Int?
    public let durationMs: Int64
    public let finishedAt: Date

    public init(
        sessionID: TerminalSessionID,
        sessionTitle: String,
        command: String,
        exitCode: Int?,
        durationMs: Int64,
        finishedAt: Date
    ) {
        self.sessionID = sessionID
        self.sessionTitle = sessionTitle
        self.command = command
        self.exitCode = exitCode
        self.durationMs = durationMs
        self.finishedAt = finishedAt
    }

    public var didFail: Bool {
        guard let code = exitCode, code != 0 else { return false }
        return !WarrenDesktopShellState.interruptedExitCodes.contains(code)
    }

    public var notificationTitle: String {
        if didFail, let code = exitCode {
            return "Command failed (exit \(code))"
        }
        return "Command finished"
    }

    public var notificationBody: String {
        let label = command.trimmingCharacters(in: .whitespacesAndNewlines)
        let dur = WarrenDesktopShellState.formatDuration(milliseconds: durationMs)
        if label.isEmpty {
            return "\(sessionTitle) \u{00B7} \(dur)"
        }
        return "\(label) \u{00B7} \(dur)"
    }
}

/// Tracks shell Sessions across roster refreshes and emits completions for
/// commands that ran at least `thresholdMs` (default 10 seconds).
public struct WarrenDesktopLongCommandTracker: Sendable {
    public static let defaultThresholdMs: Int64 = 10_000

    private let thresholdMs: Int64
    private var lastSeenExitAt: [TerminalSessionID: Date] = [:]
    private var hasSeeded = false

    public init(thresholdMs: Int64 = defaultThresholdMs) {
        self.thresholdMs = max(0, thresholdMs)
    }

    public mutating func observe(sessions: [WarrenDesktopSession]) -> [WarrenDesktopLongCommandCompletion] {
        var nextExitAt: [TerminalSessionID: Date] = [:]
        var completions: [WarrenDesktopLongCommandCompletion] = []

        for session in sessions where session.state != .exited && !session.isAgentSession && session.kind != .browser {
            guard let shell = session.shellState, let finishedAt = shell.lastExitAt else { continue }
            nextExitAt[session.id] = finishedAt
            guard hasSeeded else { continue }
            let previous = lastSeenExitAt[session.id]
            let isNewCompletion = previous.map { finishedAt > $0 } ?? true
            guard isNewCompletion,
                  let durationMs = shell.lastDurationMs,
                  durationMs >= thresholdMs
            else {
                continue
            }
            completions.append(
                WarrenDesktopLongCommandCompletion(
                    sessionID: session.id,
                    sessionTitle: session.displayTitle,
                    command: shell.lastCommand,
                    exitCode: shell.lastExitCode,
                    durationMs: durationMs,
                    finishedAt: finishedAt
                )
            )
        }

        lastSeenExitAt = nextExitAt
        hasSeeded = true
        return completions
    }

    public mutating func reset() {
        lastSeenExitAt.removeAll()
        hasSeeded = false
    }
}
