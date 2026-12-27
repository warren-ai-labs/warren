import AppKit
import Foundation
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    private struct WireShellCommandRecord: Decodable {
        let id: String
        let command: String?
        let directory: String?
        let exitCode: Int?
        let startedAt: String
        let finishedAt: String?
        let durationMs: Int64?
        let running: Bool?
        let outputBytes: Int?
        let outputTruncated: Bool?

        func toDesktopRecord() -> WarrenDesktopShellCommandRecord {
            WarrenDesktopShellCommandRecord(
                id: id,
                command: command ?? "",
                directory: directory ?? "",
                exitCode: exitCode,
                startedAt: WarrenRemoteApplicationModel.parseISO8601Date(startedAt) ?? Date(),
                finishedAt: WarrenRemoteApplicationModel.parseISO8601Date(finishedAt),
                durationMs: durationMs,
                running: running ?? false,
                outputBytes: outputBytes ?? 0,
                outputTruncated: outputTruncated ?? false
            )
        }
    }

    private struct WireShellCommandsListResult: Decodable {
        let session: String
        let commands: [WireShellCommandRecord]
    }

    private struct WireShellCommandOutputResult: Decodable {
        let session: String
        let record: WireShellCommandRecord
        let output: String
    }

    /// Fetches the Host's OSC 133 command timeline for one shell Session,
    /// ordered from most recent to oldest.
    func fetchShellCommands(
        sessionID: TerminalSessionID,
        limit: Int = 50
    ) async throws -> [WarrenDesktopShellCommandRecord] {
        guard let wire else {
            throw NSError(
                domain: "WarrenShellCommands",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Not connected to Warren Host."]
            )
        }
        let decoded: WireShellCommandsListResult = try await wire.request(
            "session.commands.list",
            jsonParams: [
                "session": sessionID.description,
                "limit": limit,
            ],
            decoding: WireShellCommandsListResult.self
        )
        return decoded.commands.map { $0.toDesktopRecord() }
    }

    /// Fetches the sanitized output slice captured between OSC 133;C and 133;D
    /// for one command (or the most recently completed command when `commandID`
    /// is nil).
    func fetchShellCommandOutput(
        sessionID: TerminalSessionID,
        commandID: String? = nil
    ) async throws -> WarrenDesktopShellCommandOutput {
        guard let wire else {
            throw NSError(
                domain: "WarrenShellCommands",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Not connected to Warren Host."]
            )
        }
        var params: [String: Any] = ["session": sessionID.description]
        if let commandID, !commandID.isEmpty {
            params["commandId"] = commandID
        }
        let decoded: WireShellCommandOutputResult = try await wire.request(
            "session.commands.output",
            jsonParams: params,
            decoding: WireShellCommandOutputResult.self
        )
        return WarrenDesktopShellCommandOutput(
            sessionID: sessionID,
            record: decoded.record.toDesktopRecord(),
            output: decoded.output
        )
    }

    /// Copies the output of the specified (or most recent) shell command to the
    /// clipboard with brief feedback.
    func copyShellCommandOutput(sessionID: TerminalSessionID, commandID: String? = nil) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchShellCommandOutput(sessionID: sessionID, commandID: commandID)
                let text = result.output.isEmpty ? result.record.displayCommand : result.output
                WarrenCopyFeedback.shared.copy(
                    text,
                    announcing: "Copied output of \(result.record.displayCommand)"
                )
            } catch {
                self.addNotice(
                    title: "No command output available",
                    message: error.localizedDescription,
                    kind: .info
                )
            }
        }
    }

    /// Fetches a command's metadata + output slice and routes it to an active
    /// Agent Session in the same Workspace (preferring ACP, then terminal
    /// Agent). When no Agent Session is running in that Workspace, copies the
    /// formatted prompt to the clipboard so the user can launch one immediately.
    func sendShellCommandOutputToAgent(sessionID: TerminalSessionID, commandID: String? = nil) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let result = try await self.fetchShellCommandOutput(sessionID: sessionID, commandID: commandID)
                let prompt = WarrenDesktopShellCommandOutput.formatAgentPrompt(for: result)
                let sourceWorkspaceID = self.projection.session(id: sessionID)?.workspaceID
                let candidateAgents = self.projection.sessions.filter { candidate in
                    candidate.state != .exited
                        && candidate.isAgentSession
                        && candidate.id != sessionID
                        && (sourceWorkspaceID == nil || candidate.workspaceID == sourceWorkspaceID)
                }
                let targetAgent = candidateAgents.first(where: { self.conversationSessionIDs.contains($0.id) })
                    ?? candidateAgents.first

                if let targetAgent {
                    if self.conversationSessionIDs.contains(targetAgent.id) {
                        self.conversationDraftSeeds[targetAgent.id] = prompt
                    } else if let wire = self.wire {
                        _ = try await wire.request(
                            "session.draft",
                            params: ["session": targetAgent.id.description, "text": prompt]
                        )
                    }
                    self.selectSession(targetAgent.id)
                    self.addNotice(
                        title: "Sent command output to \(targetAgent.displayTitle)",
                        message: "Drafted \(result.record.displayCommand) into the Agent composer.",
                        kind: .info
                    )
                } else {
                    WarrenCopyFeedback.shared.copy(
                        prompt,
                        announcing: "Copied command context for Agent"
                    )
                    self.addNotice(
                        title: "No active Agent in this Workspace",
                        message: "Copied the formatted command and output to your clipboard. Start an Agent Session and paste.",
                        kind: .info
                    )
                }
            } catch {
                self.addNotice(
                    title: "Unable to send command to Agent",
                    message: error.localizedDescription,
                    kind: .warning
                )
            }
        }
    }
}
