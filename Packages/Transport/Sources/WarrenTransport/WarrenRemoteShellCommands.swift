import Foundation

/// One command captured by the Host's OSC 133 timeline scanner.
public struct WarrenRemoteShellCommandRecord: Codable, Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let command: String?
    public let directory: String?
    public let exitCode: Int?
    public let startedAt: String
    public let finishedAt: String?
    public let durationMs: Int64?
    public let running: Bool?
    public let outputBytes: Int?
    public let outputTruncated: Bool?

    public var displayCommand: String {
        let trimmed = (command ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "(command)" : trimmed
    }

    public var isRunning: Bool {
        running ?? false
    }

    public init(
        id: String,
        command: String? = nil,
        directory: String? = nil,
        exitCode: Int? = nil,
        startedAt: String,
        finishedAt: String? = nil,
        durationMs: Int64? = nil,
        running: Bool? = nil,
        outputBytes: Int? = nil,
        outputTruncated: Bool? = nil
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
}

public struct WarrenRemoteShellCommandsListResult: Codable, Equatable, Sendable {
    public let session: String
    public let commands: [WarrenRemoteShellCommandRecord]
}

public struct WarrenRemoteShellCommandOutputResult: Codable, Equatable, Sendable {
    public let session: String
    public let record: WarrenRemoteShellCommandRecord
    public let output: String
}

extension WarrenRemoteClient {
    /// Lists the Host's OSC 133 command timeline for one shell Session, ordered
    /// from most recent to oldest.
    public func shellCommands(
        sessionID: String,
        limit: Int = 50
    ) async throws -> WarrenRemoteShellCommandsListResult {
        try await request(
            "session.commands.list",
            jsonParams: [
                "session": sessionID,
                "limit": limit,
            ],
            decoding: WarrenRemoteShellCommandsListResult.self
        )
    }

    /// Reads the sanitized plain-text output captured between OSC 133;C and
    /// 133;D for one command (or the most recently finished command when
    /// `commandID` is nil).
    public func shellCommandOutput(
        sessionID: String,
        commandID: String? = nil
    ) async throws -> WarrenRemoteShellCommandOutputResult {
        var params: [String: Any] = ["session": sessionID]
        if let commandID, !commandID.isEmpty {
            params["commandId"] = commandID
        }
        return try await request(
            "session.commands.output",
            jsonParams: params,
            decoding: WarrenRemoteShellCommandOutputResult.self
        )
    }
}
