import SwiftUI
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain

/// Sheet showing the Host's OSC 133 command timeline for one shell Session,
/// with output preview, one-click Copy Output, and one-click Send to Agent.
struct WarrenShellCommandHistorySheet: View {
    let sessionID: TerminalSessionID
    let sessionTitle: String
    @ObservedObject var model: WarrenRemoteApplicationModel
    let onDismiss: () -> Void

    @State private var commands: [WarrenDesktopShellCommandRecord] = []
    @State private var selectedCommandID: String?
    @State private var selectedOutput: WarrenDesktopShellCommandOutput?
    @State private var isLoadingList = true
    @State private var isLoadingOutput = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
            Divider()
            footer
        }
        .frame(width: 720, height: 480)
        .task(id: sessionID) {
            await loadCommands()
        }
        .onChange(of: selectedCommandID) { nextID in
            guard let nextID else {
                selectedOutput = nil
                return
            }
            Task { await loadOutput(commandID: nextID) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "terminal")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Command History")
                    .font(.headline)
                Text(sessionTitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task { await loadCommands() }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.borderless)
            .help("Refresh")
            Button("Done", action: onDismiss)
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var content: some View {
        if isLoadingList {
            VStack(spacing: 8) {
                ProgressView()
                Text("Loading shell commands…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text(errorMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if commands.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text("No commands recorded yet")
                    .font(.callout)
                Text("Commands appear here automatically as your shell emits OSC 133 prompt markers.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            HSplitView {
                commandList
                    .frame(minWidth: 240, idealWidth: 270, maxWidth: 340)
                outputPreview
                    .frame(minWidth: 340, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var commandList: some View {
        List(commands, selection: $selectedCommandID) { record in
            HStack(spacing: 8) {
                statusIndicator(for: record)
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.displayCommand)
                        .font(.system(.callout, design: .monospaced))
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let code = record.exitCode, record.didFail {
                            Text("exit \(code)")
                                .foregroundStyle(.red)
                        } else if record.running {
                            Text("running")
                                .foregroundStyle(.orange)
                        }
                        if let durationMs = record.durationMs {
                            Text(WarrenDesktopShellState.formatDuration(milliseconds: durationMs))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 2)
            .tag(record.id)
        }
        .listStyle(.inset)
    }

    @ViewBuilder
    private func statusIndicator(for record: WarrenDesktopShellCommandRecord) -> some View {
        if record.running {
            Image(systemName: "circle.dotted")
                .foregroundStyle(.orange)
        } else if record.didFail {
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        } else {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private var outputPreview: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let record = selectedRecord {
                HStack(spacing: 8) {
                    Text(record.displayCommand)
                        .font(.system(.callout, design: .monospaced).weight(.medium))
                        .lineLimit(1)
                    Spacer()
                    if !record.directory.isEmpty {
                        Text(record.directory)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                Divider()
            }

            if isLoadingOutput {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let output = selectedOutput {
                ScrollView([.vertical, .horizontal]) {
                    Text(output.output.isEmpty ? "(no output)" : output.output)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(output.output.isEmpty ? .secondary : .primary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
            } else {
                Text("Select a command to inspect its output.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var footer: some View {
        HStack {
            if let output = selectedOutput, output.record.outputTruncated {
                Text("Showing the last 64 KB of output.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Copy Output") {
                model.copyShellCommandOutput(sessionID: sessionID, commandID: selectedCommandID)
            }
            .disabled(selectedCommandID == nil)

            Button("Send to Agent") {
                let targetID = selectedCommandID
                onDismiss()
                model.sendShellCommandOutputToAgent(sessionID: sessionID, commandID: targetID)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedCommandID == nil)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var selectedRecord: WarrenDesktopShellCommandRecord? {
        guard let selectedCommandID else { return nil }
        return commands.first(where: { $0.id == selectedCommandID })
    }

    private func loadCommands() async {
        isLoadingList = true
        errorMessage = nil
        do {
            let list = try await model.fetchShellCommands(sessionID: sessionID, limit: 50)
            commands = list
            if selectedCommandID == nil || !list.contains(where: { $0.id == selectedCommandID }) {
                selectedCommandID = list.first?.id
            }
            if let currentID = selectedCommandID {
                await loadOutput(commandID: currentID)
            }
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoadingList = false
    }

    private func loadOutput(commandID: String) async {
        isLoadingOutput = true
        do {
            selectedOutput = try await model.fetchShellCommandOutput(
                sessionID: sessionID,
                commandID: commandID
            )
        } catch {
            selectedOutput = nil
        }
        isLoadingOutput = false
    }
}
