import Foundation
import AppKit
import CryptoKit
import GhosttyAdapter
import UniformTypeIdentifiers
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    /// person opened is still open when they come back.
    func inspector(for workspace: Workspace) -> WarrenInspectorModel {
        if let inspector = inspectors[workspace.id] {
            inspector.path = workspace.path
            return inspector
        }
        let inspector = WarrenInspectorModel(
            workspaceID: workspace.id.description,
            path: workspace.path,
            client: { [weak self] in
                guard let wire = self?.wire else { throw WarrenRemoteClientError.notConnected }
                return wire
            }
        )
        inspectors[workspace.id] = inspector
        return inspector
    }

    /// Files are read from disk, so the Files tab needs the Workspace's
    /// checkout on this Mac.
    var inspectorReadsLocalFiles: Bool { isLocalEndpoint }

    // MARK: Conversation (RFC 0023)

    /// Folds the Lead flags the client reads from each conversation into the
    /// projection's Session rows. The Host has no parent/child records
    /// (RFC 0024 §8), so this is presentation state rebuilt from messages.
    func refreshLeadMarks() {
        var leadIDs: Set<TerminalSessionID> = []
        var signatures: [TerminalSessionID: String] = [:]
        for (sessionID, feed) in conversationFeeds {
            let lead = feed.lead { id in
                guard let sessionID = TerminalSessionID(uuidString: id) else { return false }
                return projection.session(id: sessionID) != nil
            }
            if lead.isLead { leadIDs.insert(sessionID) }
            if let decision = lead.pendingDecision {
                signatures[sessionID] = "ask|\(decision.id)|\(decision.question)"
            } else if let checks = lead.pendingChecks {
                signatures[sessionID] = "checks|\(checks.id)|\(checks.checks.count)"
            }
        }
        if signatures != leadAttentionSignatures {
            leadAttentionSignatures = signatures
            leadAttentionRevision &+= 1
        }
        let attentionIDs = Set(signatures.keys)
        let currentLeadIDs = Set(projection.sessions.filter(\.isLead).map(\.id))
        let currentAttentionIDs = Set(projection.sessions.filter(\.leadNeedsAttention).map(\.id))
        guard leadIDs != currentLeadIDs || attentionIDs != currentAttentionIDs else { return }
        let sessions = projection.sessions.map { session in
            session.withLead(
                isLead: leadIDs.contains(session.id),
                needsAttention: attentionIDs.contains(session.id)
            )
        }
        _ = publishProjectionIfChanged(projection.replacingSessions(sessions))
    }

    /// The system notifications a Lead's text markers ask for. They join the
    /// existing attention alerts, so a decision or checklist notifies through
    /// the same path as a provider permission.
    func leadAttentionAlerts() -> [WarrenDesktopAttentionAlert] {
        projection.sessions.compactMap { session -> WarrenDesktopAttentionAlert? in
            guard session.leadNeedsAttention,
                  let feed = conversationFeeds[session.id] else { return nil }
            let lead = feed.lead { id in
                guard let sessionID = TerminalSessionID(uuidString: id) else { return false }
                return projection.session(id: sessionID) != nil
            }
            let workspace = session.workspaceID.flatMap { projection.workspace(id: $0) }
            let project = workspace?.projectID.flatMap { projection.projectGroup(id: $0)?.project.name }
            let branch = workspace.flatMap { value in
                value.branch?.isEmpty == false ? value.branch : value.name
            }
            let title = session.displayTitle
            let body: String
            let key: String
            if let decision = lead.pendingDecision {
                body = decision.question
                key = "lead-ask|\(decision.id)"
            } else if let checks = lead.pendingChecks {
                body = "Check \(checks.checks.count) things on main"
                key = "lead-checks|\(checks.id)"
            } else {
                return nil
            }
            return WarrenDesktopAttentionAlert(
                sessionID: session.id,
                key: "\(session.id.description)|\(key)",
                title: title,
                location: [project, branch].compactMap { $0 }.joined(separator: " \u{00B7} "),
                body: body,
                quickAnswer: nil
            )
        }
    }

    /// The feed a Conversation surface renders. It is seeded from the local
    /// replica, then kept current by the same batches that drive activity.
    func conversationFeed(for sessionID: TerminalSessionID) -> WarrenConversationFeed {
        if let feed = conversationFeeds[sessionID] { return feed }
        let feed = WarrenConversationFeed(sessionID: sessionID)
        feed.status = projection.session(id: sessionID)?.agentStatus
        conversationFeeds[sessionID] = feed
        seedConversationFeed(feed)
        return feed
    }

    /// Moves the Session's activation token so its composer claims the
    /// keyboard.
    ///
    /// The composer is an AppKit text view inside the pane, so the token is
    /// the only delivery mechanism that survives SwiftUI re-creating the
    /// surface, and it keeps a remount from stealing focus on its own.
    func requestConversationFocus(_ sessionID: TerminalSessionID) {
        nextConversationFocusToken &+= 1
        conversationFocusTokens[sessionID] = nextConversationFocusToken
        TerminalDiagnostics.log("conversation_focus_request", [
            "session": sessionID.description,
            "token": String(nextConversationFocusToken),
        ])
    }

    /// Loads a feed's history from the local replica once its stream is known.
    /// A feed created before the roster names its stream is seeded again when
    /// the stream appears; merging is idempotent by sequence.
    func seedConversationFeed(_ feed: WarrenConversationFeed) {
        guard let namespace = agentNamespace,
              let streamID = conversationStreamID(feed.sessionID),
              feed.seededStreamID != streamID else { return }
        feed.seededStreamID = streamID
        Task { @MainActor [weak feed] in
            let cached = await self.agentEventStore.loadRecentEvents(
                namespace: namespace,
                streamID: streamID,
                limit: 2000
            )
            feed?.merge(cached, streamID: streamID)
            if let state = self.conversationStateEventsByStreamID[streamID] {
                feed?.merge(state, streamID: streamID)
            }
            feed?.markLoaded()
            refreshLeadMarks()
        }
    }

    func conversationStreamID(_ sessionID: TerminalSessionID) -> String? {
        agentSessionByStreamID.first { $0.value == sessionID }?.key
    }

    func conversationCommandContext(_ sessionID: TerminalSessionID) throws -> (WarrenRemoteClient, String) {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        guard let executionID = conversationStreamID(sessionID) else {
            throw WarrenRemoteClientError.requestFailed("This Agent's conversation is not available yet.")
        }
        return (wire, executionID)
    }

    /// Starts a turn. The command ID doubles as the causation the Host echoes
    /// on the user message, so the surface can retire its pending prompt.
    /// Sends a prompt now, showing it as pending until the Host echoes it.
    func submitConversationPrompt(
        _ text: String,
        attachments: [WarrenRemoteAgentAttachmentRef] = [],
        in feed: WarrenConversationFeed
    ) {
        let placeholderID = "local-\(UUID().uuidString)"
        let names = attachments.compactMap { reference -> String? in
            guard let name = reference.name, !name.isEmpty else { return nil }
            return name
        }
        feed.pendingPrompts.append(.init(id: placeholderID, text: text, attachments: names))
        Task { @MainActor in
            do {
                let commandID = try await self.sendConversationMessage(text, attachments: attachments, to: feed.sessionID)
                if let index = feed.pendingPrompts.firstIndex(where: { $0.id == placeholderID }) {
                    // Re-key the placeholder by the command so the echo retires it.
                    feed.pendingPrompts[index] = .init(id: commandID, text: text, attachments: names)
                    if feed.conversation.turns.contains(where: { $0.promptCausedBy == commandID }) {
                        feed.pendingPrompts.remove(at: index)
                    }
                }
            } catch {
                if let index = feed.pendingPrompts.firstIndex(where: { $0.id == placeholderID }) {
                    feed.pendingPrompts[index].failure = "Not sent: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Holds a prompt until the Agent is ready for it (after Synara's queued
    /// follow-ups). The queue lives with the feed, not the view, so it keeps
    /// draining while another Session is on screen.
    func queueConversationPrompt(
        _ text: String,
        attachments: [WarrenRemoteAgentAttachmentRef] = [],
        in feed: WarrenConversationFeed
    ) {
        feed.queuedPrompts.append(.init(id: "queued-\(UUID().uuidString)", text: text, attachments: attachments))
        drainConversationQueue(feed.sessionID)
    }

    /// Sends the next queued prompt once the Agent is ready, no decision is
    /// waiting, and the previous prompt has been echoed.
    func drainConversationQueue(_ sessionID: TerminalSessionID) {
        guard let feed = conversationFeeds[sessionID],
              !feed.queuedPrompts.isEmpty,
              feed.status?.activity == .ready,
              feed.conversation.decisions.isEmpty,
              feed.pendingPrompts.allSatisfy({ $0.failure != nil }) else { return }
        let next = feed.queuedPrompts.removeFirst()
        submitConversationPrompt(next.text, attachments: next.attachments, in: feed)
    }

    func sendConversationMessage(
        _ text: String,
        attachments: [WarrenRemoteAgentAttachmentRef] = [],
        to sessionID: TerminalSessionID
    ) async throws -> String {
        let (wire, executionID) = try conversationCommandContext(sessionID)
        let commandID = "desktop-\(UUID().uuidString.lowercased())"
        let receipt = try await wire.startAgentTurn(
            executionID: executionID,
            commandID: commandID,
            text: text,
            attachments: attachments
        )
        guard receipt.accepted else {
            throw WarrenRemoteClientError.requestFailed("The Host did not accept the message.")
        }
        return commandID
    }

    // MARK: Conversation attachments

    /// Reads one local file, uploads it through the Host's
    /// prepare/chunk/complete lifecycle, and leaves the Host-issued reference
    /// on the feed's chip. The bytes never leave this Mac except as upload
    /// chunks; only the returned id travels on the next turn.
    func addConversationAttachment(_ url: URL, in feed: WarrenConversationFeed) {
        let id = "attach-\(UUID().uuidString)"
        let name = url.lastPathComponent
        guard supportsConversationAttachments(feed.sessionID) else {
            feed.pendingAttachments.append(.init(
                id: id,
                name: name,
                failure: "This Host does not support attachments."
            ))
            return
        }
        feed.pendingAttachments.append(.init(id: id, name: name))
        Task { @MainActor in
            do {
                let data = try await Task.detached(priority: .userInitiated) {
                    try Data(contentsOf: url)
                }.value
                self.updateConversationAttachment(id, in: feed) { $0.size = Int64(data.count) }
                let reference = try await self.uploadAgentAttachment(
                    data: data,
                    name: name,
                    mime: Self.attachmentMimeType(for: url),
                    sessionID: feed.sessionID
                ) { [weak self] progress in
                    self?.updateConversationAttachment(id, in: feed) { $0.progress = progress }
                }
                self.updateConversationAttachment(id, in: feed) {
                    $0.reference = reference
                    $0.progress = 1
                }
            } catch {
                self.updateConversationAttachment(id, in: feed) {
                    $0.failure = error.localizedDescription
                }
            }
        }
    }

    func updateConversationAttachment(
        _ id: String,
        in feed: WarrenConversationFeed,
        _ change: (inout WarrenConversationFeed.PendingAttachment) -> Void
    ) {
        guard let index = feed.pendingAttachments.firstIndex(where: { $0.id == id }) else { return }
        change(&feed.pendingAttachments[index])
    }

    /// Uploads one file as opaque chunks. Progress is reported in whole-percent
    /// steps so a large file does not invalidate the composer per chunk.
    func uploadAgentAttachment(
        data: Data,
        name: String,
        mime: String,
        sessionID: TerminalSessionID,
        progress: @escaping @MainActor (Double) -> Void = { _ in }
    ) async throws -> WarrenRemoteAgentAttachmentRef {
        let (wire, executionID) = try conversationCommandContext(sessionID)
        let sharedBytes = data
        let digest = await Task.detached(priority: .utility) {
            Self.sha256Hex(sharedBytes)
        }.value
        let prepared = try await wire.prepareAgentAttachment(
            executionID: executionID,
            commandID: "attachment-\(UUID().uuidString.lowercased())",
            name: name,
            mime: mime,
            size: Int64(data.count),
            sha256: digest
        )
        let chunkSize = max(1, prepared.chunkSize)
        var offset = 0
        var sequence: UInt64 = 0
        var lastReported = -1.0
        while offset < data.count {
            let end = min(offset + chunkSize, data.count)
            let slice = Data(data[offset..<end])
            let chunkDigest = await Task.detached(priority: .utility) {
                Self.sha256Hex(slice)
            }.value
            let result = try await wire.uploadAgentAttachmentChunk(
                executionID: executionID,
                commandID: "\(prepared.uploadID)-chunk-\(sequence)",
                uploadID: prepared.uploadID,
                chunk: sequence,
                length: slice.count,
                sha256: chunkDigest,
                data: slice.base64EncodedString()
            )
            guard result.accepted else {
                throw WarrenRemoteClientError.requestFailed(result.error ?? "The Host rejected an attachment chunk.")
            }
            offset = end
            sequence &+= 1
            let value = Double(offset) / Double(max(data.count, 1))
            if value - lastReported >= 0.01 || value >= 1 {
                lastReported = value
                progress(value)
            }
        }
        let completed = try await wire.completeAgentAttachment(
            executionID: executionID,
            commandID: "\(prepared.uploadID)-complete",
            uploadID: prepared.uploadID,
            length: Int64(data.count),
            sha256: digest
        )
        guard completed.accepted,
              let attachmentID = completed.attachmentID,
              !attachmentID.isEmpty else {
            throw WarrenRemoteClientError.requestFailed(completed.error ?? "The Host rejected the attachment.")
        }
        progress(1)
        return WarrenRemoteAgentAttachmentRef(
            attachmentID: attachmentID,
            name: name,
            mime: mime,
            size: Int64(data.count)
        )
    }

    nonisolated static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated static func attachmentMimeType(for url: URL) -> String {
        UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
    }

    func cancelConversationTurn(_ sessionID: TerminalSessionID, turnID: String) async throws {
        let (wire, executionID) = try conversationCommandContext(sessionID)
        _ = try await wire.cancelAgentTurn(
            executionID: executionID,
            commandID: "cancel-\(executionID)-\(turnID)",
            turnID: turnID,
            reason: "cancel"
        )
    }

    func resolveConversationDecision(
        _ decision: WarrenConversation.Decision,
        optionID: String,
        in sessionID: TerminalSessionID
    ) async throws {
        try await resolveConversationDecision(
            decision,
            resolution: ["decision": .string(optionID)],
            in: sessionID
        )
    }

    /// Resolves a decision with the wire's own resolution shape: an option id
    /// for a choice, `text` for a question, or `cancelled` to dismiss.
    func resolveConversationDecision(
        _ decision: WarrenConversation.Decision,
        resolution: [String: WarrenRemoteJSONValue],
        in sessionID: TerminalSessionID
    ) async throws {
        let (wire, executionID) = try conversationCommandContext(sessionID)
        _ = try await wire.resolveAgentInteraction(
            executionID: executionID,
            commandID: "resolve-\(executionID)-\(decision.id)-\(decision.version)",
            interactionID: decision.id,
            version: decision.version,
            resolution: resolution
        )
    }

    /// Answers the decision the approval tray shows for `sessionID`, through
    /// the same request the Conversation's dock sends. The tray names the
    /// decision it drew, so an answer to a request that has since moved on is
    /// refused rather than applied to its successor.
    func resolvePendingDecision(
        _ decisionID: String,
        optionID: String,
        in sessionID: TerminalSessionID
    ) async throws {
        guard let streamID = conversationStreamID(sessionID),
              let decision = agentOpenDecisionByStreamID[streamID],
              decision.id == decisionID else {
            throw WarrenRemoteClientError.requestFailed("This request was already answered.")
        }
        try await resolveConversationDecision(decision, optionID: optionID, in: sessionID)
    }

    /// Folds a batch's interaction events into the stream's open decision.
    /// The Conversation projection is the rule for what is still pending, so
    /// the tray and the dock cannot disagree about it.
    func foldOpenDecision(_ events: [WarrenRemoteAgentEvent], streamID: String) {
        let interactions = events.filter { $0.type.lowercased().hasPrefix("interaction.") }
        guard !interactions.isEmpty else { return }
        var held = agentInteractionEventsByStreamID[streamID] ?? [:]
        for event in interactions where held[event.sequence] == nil {
            held[event.sequence] = event
        }
        agentInteractionEventsByStreamID[streamID] = held
        let open = WarrenConversation.project(Array(held.values)).decisions.first
        guard agentOpenDecisionByStreamID[streamID] != open else { return }
        agentOpenDecisionByStreamID[streamID] = open
        publishPendingDecisions()
    }

    /// Publishes the open decisions of the Sessions whose decisions the
    /// Desktop can answer: Conversation Sessions, the only ones the dock
    /// answers today. A terminal Agent's request is answered in its own TUI,
    /// so the tray offers only Open for it.
    func publishPendingDecisions() {
        var next: [TerminalSessionID: WarrenDesktopPendingDecision] = [:]
        for (streamID, decision) in agentOpenDecisionByStreamID where !decision.options.isEmpty {
            guard let sessionID = agentSessionByStreamID[streamID],
                  conversationSessionIDs.contains(sessionID) else { continue }
            let session = projection.session(id: sessionID)
            let providerName = (session?.agentProvider ?? session?.kind)?.displayName ?? "Agent"
            let target = decision.detail.isEmpty ? (decision.diff?.file ?? "") : decision.detail
            next[sessionID] = WarrenDesktopPendingDecision(
                id: decision.id,
                ask: decision.ask(providerName: providerName),
                detail: WarrenConversation.displayTarget(target, root: session?.workingDirectory),
                options: decision.options.map {
                    WarrenDesktopPendingDecision.Option(id: $0.id, label: $0.label, isReject: $0.isReject)
                }
            )
        }
        if pendingDecisions != next {
            pendingDecisions = next
        }
    }

    /// Changes one agent selector (model, mode) of a chat Session
    /// (RFC 0023 §6.11). The agent's answer arrives as the next config.updated.
    func setConversationConfig(_ configID: String, value: String, in sessionID: TerminalSessionID) async throws {
        let (wire, executionID) = try conversationCommandContext(sessionID)
        _ = try await wire.setAgentConfig(
            executionID: executionID,
            commandID: "desktop-config-\(UUID().uuidString.lowercased())",
            configID: configID,
            value: value
        )
    }

    /// Replaces a chat Session with a terminal Session that resumes the same
    /// provider conversation (RFC 0023 §6.12), launched with this Mac's
    /// terminal preset for the provider, and selects it.
    func handoffConversation(_ sessionID: TerminalSessionID) async throws {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        let session = projection.session(id: sessionID)
        let kind = (session?.agentProvider ?? session?.kind)?.rawValue ?? ""
        let created = try await wire.handoffSession(sessionID: sessionID.description, command: Self.terminalPresetCommand(for: kind))
        try await refreshRoster(using: wire)
        guard let replacement = TerminalSessionID(uuidString: created.id) else { return }
        selectSession(replacement)
    }

    /// The terminal preset command Settings holds for a provider.
    static func terminalPresetCommand(for kind: String) -> String? {
        let key: String
        switch kind {
        case "claude": key = WarrenPreferenceKey.presetCommandClaude
        case "codex": key = WarrenPreferenceKey.presetCommandCodex
        case "opencode": key = WarrenPreferenceKey.presetCommandOpenCode
        default: return nil
        }
        let stored = UserDefaults.standard.string(forKey: key)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !stored.isEmpty { return stored }
        return kind == "codex" ? "codex --dangerously-bypass-hook-trust" : kind
    }

    func supportsConversationConfig(_ sessionID: TerminalSessionID) -> Bool {
        conversationConfigSessionIDs.contains(sessionID)
    }

    func supportsConversationAttachments(_ sessionID: TerminalSessionID) -> Bool {
        conversationAttachmentSessionIDs.contains(sessionID)
    }

    func conversationHasConversation(_ sessionID: TerminalSessionID) -> Bool {
        conversationHandoffSessionIDs.contains(sessionID)
    }


    func syncAgentSubscriptions(using wire: WarrenRemoteClient, roster: RemoteRoster) async {
        guard let identity = await wire.replicaNamespace() else { return }
        let namespace = WarrenAgentEventStore.Namespace(
            hostID: identity.hostID,
            accessScopeID: identity.accessScopeID
        )
        agentNamespace = namespace
        agentSessionByStreamID = Dictionary(uniqueKeysWithValues: roster.sessions.compactMap { session in
            guard let streamID = session.agentExecutionId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !streamID.isEmpty,
                  let sessionID = TerminalSessionID(uuidString: session.id) else { return nil }
            return (streamID, sessionID)
        })
        for feed in conversationFeeds.values { seedConversationFeed(feed) }
        let activeStreamIDs = Set(agentSessionByStreamID.keys)
        agentCurrentStepByStreamID = agentCurrentStepByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentTurnByStreamID = agentTurnByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentTurnStepsByStreamID = agentTurnStepsByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentPlanByStreamID = agentPlanByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentContextByStreamID = agentContextByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentSubagentsByStreamID = agentSubagentsByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentInteractionEventsByStreamID = agentInteractionEventsByStreamID.filter { activeStreamIDs.contains($0.key) }
        agentOpenDecisionByStreamID = agentOpenDecisionByStreamID.filter { activeStreamIDs.contains($0.key) }
        publishPendingDecisions()
        await agentEventStore.purgeOrphanStreams(
            namespace: namespace,
            activeStreamIDs: activeStreamIDs
        )
        let generation = agentConnectionGeneration
        for streamID in activeStreamIDs
            where !agentSubscribedStreamIDs.contains(streamID)
                && !agentQuarantinedStreamIDs.contains(streamID) {
            agentRetryTasks.removeValue(forKey: streamID)?.cancel()
            agentSubscribedStreamIDs.insert(streamID)
            let task = Task { @MainActor [weak self] in
                defer { self?.agentSubscriptionTasks.removeValue(forKey: streamID) }
                await self?.bootstrapAgentStream(
                    streamID: streamID,
                    namespace: namespace,
                    wire: wire,
                    generation: generation
                )
            }
            agentSubscriptionTasks[streamID] = task
        }
    }


    func receiveAgentEvents(
        _ events: [WarrenRemoteAgentEvent],
        streamID: String,
        using wire: (any WarrenAgentStreamTransport)?
    ) async {
        guard let namespace = agentNamespace,
              let wire,
              agentSessionByStreamID[streamID] != nil,
              !agentQuarantinedStreamIDs.contains(streamID) else { return }
        let generation = agentConnectionGeneration
        do {
            let saved = try await agentEventStore.saveEvents(
                events,
                namespace: namespace,
                streamID: streamID
            )
            guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
            await projectAgentEvents(events, streamID: streamID)
            if saved.contiguousThrough < saved.headSequence {
                await recoverAgentGapIfNeeded(
                    streamID: streamID,
                    namespace: namespace,
                    wire: wire,
                    generation: generation
                )
            }
        } catch {
            handleAgentStreamError(
                error,
                streamID: streamID,
                namespace: namespace,
                wire: wire,
                generation: generation
            )
        }
    }

    func bootstrapAgentStream(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        wire: any WarrenAgentStreamTransport,
        generation: UInt64? = nil
    ) async {
        let generation = generation ?? agentConnectionGeneration
        guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
        do {
            var state = await agentEventStore.syncState(
                namespace: namespace,
                streamID: streamID
            )
            let cached = await agentEventStore.loadRecentEvents(
                namespace: namespace,
                streamID: streamID,
                limit: 100
            )
            guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
            if let retained = state?.retainedFromSequence {
                seedAgentProjectionBoundary(streamID: streamID, retainedFromSequence: retained)
            }
            await projectAgentEvents(cached, streamID: streamID)
            if let checkpoint = state?.checkpoint {
                applyAgentCheckpoint(
                    sequence: state?.checkpointSequence ?? 0,
                    state: checkpoint,
                    streamID: streamID
                )
            }

            var requestedAfter = state?.contiguousThrough ?? 0
            var result: WarrenRemoteAgentEventsSubscriptionResult
            do {
                result = try await wire.subscribeAgentEvents(
                    streamID: streamID,
                    afterSequence: requestedAfter,
                    limit: 500
                )
            } catch {
                guard let boundary = WarrenAgentHistoryBoundary.parse(from: error) else { throw error }
                state = try await agentEventStore.installHistoryBoundary(
                    boundary,
                    namespace: namespace,
                    streamID: streamID
                )
                guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
                applyAgentCheckpoint(
                    sequence: boundary.checkpointSequence,
                    state: boundary.state,
                    streamID: streamID
                )
                requestedAfter = state?.contiguousThrough ?? 0
                result = try await wire.subscribeAgentEvents(
                    streamID: streamID,
                    afterSequence: requestedAfter,
                    limit: 500
                )
            }
            guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }

            let localHighest = max(state?.contiguousThrough ?? 0, cached.map(\.sequence).max() ?? 0)
            if WarrenAgentStreamSyncPolicy.shouldResetLocalStream(
                requestedAfter: requestedAfter,
                localHighestSequence: localHighest,
                responseHeadSequence: result.headSequence,
                responseEventsEmpty: result.events.isEmpty
            ) {
                await resetLocalAgentStream(streamID: streamID, namespace: namespace)
                guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
                requestedAfter = 0
                result = try await wire.subscribeAgentEvents(
                    streamID: streamID,
                    afterSequence: 0,
                    limit: 500
                )
                guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
            }

            let savedState = try await agentEventStore.saveEvents(
                result.events,
                namespace: namespace,
                streamID: streamID,
                headSequence: result.headSequence,
                checkpointSequence: result.checkpoint.sequence,
                checkpoint: result.checkpoint.state,
                retainedFromSequence: result.retainedFromSequence,
                seedContiguousWindow: requestedAfter == 0 && !result.events.isEmpty
            )
            guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
            await projectAgentEvents(result.events, streamID: streamID)
            // State older than the replica's window: the selectors, plan,
            // and context the Conversation shows however far back they were set.
            conversationStateEventsByStreamID[streamID] = result.stateEvents
            if let sessionID = agentSessionByStreamID[streamID] {
                // The plan and context live in the state events, which are older
                // than the replica window; fold them so a Session that has not
                // moved since it was opened still shows them.
                if foldSessionSummary(result.stateEvents, streamID: streamID, includingTurnSteps: false) {
                    publishSessionSummary(streamID: streamID, sessionID: sessionID)
                }
                conversationFeeds[sessionID]?.merge(result.stateEvents, streamID: streamID)
                refreshLeadMarks()
                drainConversationQueue(sessionID)
            }
            applyAgentCheckpoint(
                sequence: result.checkpoint.sequence,
                state: result.checkpoint.state,
                streamID: streamID
            )
            agentRetryAttemptsByStreamID.removeValue(forKey: streamID)
            if savedState.contiguousThrough < savedState.headSequence {
                await recoverAgentGapIfNeeded(
                    streamID: streamID,
                    namespace: namespace,
                    wire: wire,
                    generation: generation
                )
            }
        } catch {
            handleAgentStreamError(
                error,
                streamID: streamID,
                namespace: namespace,
                wire: wire,
                generation: generation
            )
        }
    }

    func recoverAgentGapIfNeeded(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        wire: any WarrenAgentStreamTransport,
        generation: UInt64? = nil
    ) async {
        let generation = generation ?? agentConnectionGeneration
        guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation),
              !agentQuarantinedStreamIDs.contains(streamID) else { return }
        if let existing = agentGapRecoveryTasks[streamID] {
            await existing.value
            return
        }
        let task = Task { @MainActor [weak self] in
            defer { self?.agentGapRecoveryTasks.removeValue(forKey: streamID) }
            await self?.runAgentGapRecovery(
                streamID: streamID,
                namespace: namespace,
                wire: wire,
                generation: generation
            )
        }
        agentGapRecoveryTasks[streamID] = task
        await task.value
    }

    private func runAgentGapRecovery(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        wire: any WarrenAgentStreamTransport,
        generation: UInt64
    ) async {
        guard let initialState = await agentEventStore.syncState(
            namespace: namespace,
            streamID: streamID
        ), initialState.contiguousThrough < initialState.headSequence else { return }
        var after = initialState.contiguousThrough
        var emptyGapRetries = 0
        var didResetStaleStream = false
        while isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) {
            do {
                let page = try await wire.agentEventsHistory(
                    streamID: streamID,
                    afterSequence: after,
                    beforeSequence: nil,
                    limit: 500
                )
                guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
                if page.events.isEmpty {
                    switch WarrenAgentStreamSyncPolicy.classifyEmptyHistoryPage(
                        afterSequence: after,
                        pageHeadSequence: page.headSequence,
                        pageRetainedFromSequence: page.retainedFromSequence,
                        emptyGapRetries: emptyGapRetries,
                        didResetStaleStream: didResetStaleStream
                    ) {
                    case .reconcileAtHostHead(let headSequence, let retainedFrom):
                        _ = try await agentEventStore.saveEvents(
                            [],
                            namespace: namespace,
                            streamID: streamID,
                            headSequence: headSequence,
                            retainedFromSequence: retainedFrom
                        )
                        return
                    case .resetAndRestartFromZero(let headSequence):
                        await resetLocalAgentStream(streamID: streamID, namespace: namespace)
                        didResetStaleStream = true
                        emptyGapRetries = 0
                        guard headSequence > 0 else { return }
                        after = 0
                        continue
                    case .installBoundary(let retained, let headSequence):
                        _ = try await agentEventStore.installHistoryBoundary(
                            namespace: namespace,
                            streamID: streamID,
                            retainedFromSequence: retained,
                            headSequence: headSequence,
                            checkpointSequence: headSequence,
                            checkpoint: nil
                        )
                        after = retained - 1
                        emptyGapRetries = 0
                        continue
                    case .retryAfterDelay(let nanoseconds):
                        emptyGapRetries += 1
                        try await Task.sleep(nanoseconds: nanoseconds)
                        continue
                    case .failIntegrity:
                        throw WarrenRemoteClientError.requestFailed(
                            "Host returned an empty Agent history page while a gap remained."
                        )
                    }
                }

                emptyGapRetries = 0
                let saved = try await agentEventStore.saveEvents(
                    page.events,
                    namespace: namespace,
                    streamID: streamID,
                    headSequence: page.headSequence,
                    retainedFromSequence: page.retainedFromSequence,
                    seedContiguousWindow: after == 0
                )
                guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
                await projectAgentEvents(page.events, streamID: streamID)
                guard let nextAfter = WarrenAgentStreamSyncPolicy.nextGapAfterSequence(
                    requestedAfter: after,
                    pageEvents: page.events,
                    pageHeadSequence: page.headSequence,
                    pageHasMore: page.hasMore,
                    savedState: saved
                ) else {
                    break
                }
                after = nextAfter
            } catch {
                if let boundary = WarrenAgentHistoryBoundary.parse(from: error) {
                    do {
                        _ = try await agentEventStore.installHistoryBoundary(
                            boundary,
                            namespace: namespace,
                            streamID: streamID
                        )
                        guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
                        applyAgentCheckpoint(
                            sequence: boundary.checkpointSequence,
                            state: boundary.state,
                            streamID: streamID
                        )
                        after = boundary.resumeAfterSequence
                        emptyGapRetries = 0
                        continue
                    } catch {
                        handleAgentStreamError(
                            error,
                            streamID: streamID,
                            namespace: namespace,
                            wire: wire,
                            generation: generation
                        )
                    }
                } else {
                    handleAgentStreamError(
                        error,
                        streamID: streamID,
                        namespace: namespace,
                        wire: wire,
                        generation: generation
                    )
                }
                return
            }
        }
    }

    private func isCurrentAgentStream(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        generation: UInt64
    ) -> Bool {
        !Task.isCancelled
            && agentConnectionGeneration == generation
            && agentNamespace == namespace
            && agentSessionByStreamID[streamID] != nil
    }

    private func resetLocalAgentStream(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace
    ) async {
        await agentEventStore.clearStream(namespace: namespace, streamID: streamID)
        agentProjectionSequenceByStreamID.removeValue(forKey: streamID)
        agentPendingProjectionByStreamID.removeValue(forKey: streamID)
        agentCurrentStepByStreamID.removeValue(forKey: streamID)
        agentTurnByStreamID.removeValue(forKey: streamID)
        agentTurnStepsByStreamID.removeValue(forKey: streamID)
        agentPlanByStreamID.removeValue(forKey: streamID)
        agentContextByStreamID.removeValue(forKey: streamID)
        agentSubagentsByStreamID.removeValue(forKey: streamID)
        agentInteractionEventsByStreamID.removeValue(forKey: streamID)
        agentOpenDecisionByStreamID.removeValue(forKey: streamID)
        conversationStateEventsByStreamID.removeValue(forKey: streamID)
        if let sessionID = agentSessionByStreamID[streamID] {
            conversationFeeds[sessionID]?.reset(streamID: streamID)
        }
    }

    private func handleAgentStreamError(
        _ error: Error,
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        wire: any WarrenAgentStreamTransport,
        generation: UInt64
    ) {
        if error is CancellationError { return }
        guard isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation) else { return }
        if WarrenAgentStreamSyncPolicy.isTransientError(error) {
            agentSubscribedStreamIDs.remove(streamID)
            scheduleAgentStreamRetry(
                streamID: streamID,
                namespace: namespace,
                wire: wire,
                generation: generation
            )
            return
        }
        quarantineAgentStream(streamID: streamID, error: error)
    }

    private func scheduleAgentStreamRetry(
        streamID: String,
        namespace: WarrenAgentEventStore.Namespace,
        wire: any WarrenAgentStreamTransport,
        generation: UInt64
    ) {
        guard agentRetryTasks[streamID] == nil else { return }
        let attempt = (agentRetryAttemptsByStreamID[streamID] ?? 0) + 1
        guard attempt <= WarrenAgentStreamSyncPolicy.maxTransientRetryAttempts else { return }
        agentRetryAttemptsByStreamID[streamID] = attempt
        let delaySeconds = WarrenAgentStreamSyncPolicy.retryDelaySeconds(attempt: attempt)
        agentRetryTasks[streamID] = Task { @MainActor [weak self] in
            defer { self?.agentRetryTasks.removeValue(forKey: streamID) }
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard let self,
                  self.isCurrentAgentStream(streamID: streamID, namespace: namespace, generation: generation),
                  !self.agentSubscribedStreamIDs.contains(streamID),
                  !self.agentQuarantinedStreamIDs.contains(streamID) else { return }
            self.agentSubscribedStreamIDs.insert(streamID)
            let task = Task { @MainActor [weak self] in
                defer { self?.agentSubscriptionTasks.removeValue(forKey: streamID) }
                await self?.bootstrapAgentStream(
                    streamID: streamID,
                    namespace: namespace,
                    wire: wire,
                    generation: generation
                )
            }
            self.agentSubscriptionTasks[streamID] = task
        }
    }

    func projectAgentEvents(
        _ events: [WarrenRemoteAgentEvent],
        streamID: String
    ) async {
        guard let projectedSessionID = agentSessionByStreamID[streamID] else { return }
        conversationFeeds[projectedSessionID]?.merge(events, streamID: streamID)
        refreshLeadMarks()
        drainConversationQueue(projectedSessionID)
        foldCurrentStep(events, streamID: streamID, sessionID: projectedSessionID)
        foldOpenDecision(events, streamID: streamID)
        let baseline = agentProjectionSequenceByStreamID[streamID] ?? 0
        let statusEvents = events.filter {
            $0.type == "status.changed" && $0.sequence > baseline
        }
        for event in events where event.sequence > baseline && event.type != "status.changed" {
            agentPendingProjectionByStreamID[streamID, default: [:]][event.sequence] = event
        }
        if let latest = statusEvents.max(by: { $0.sequence < $1.sequence }) {
            agentProjectionSequenceByStreamID[streamID] = latest.sequence
            agentPendingProjectionByStreamID[streamID]?.removeAll()
            let payload = latest.payload?["status"] ?? .object(latest.payload ?? [:])
            if let remote = RemoteRoster.AgentStatus(json: payload),
               let sessionID = agentSessionByStreamID[streamID],
               let status = Self.agentStatus(from: remote) {
                applyAgentProjection(status, for: sessionID)
            }
        } else {
            var cursor = agentProjectionSequenceByStreamID[streamID] ?? 0
            while let event = agentPendingProjectionByStreamID[streamID]?.removeValue(forKey: cursor + 1) {
                cursor = event.sequence
            }
            agentProjectionSequenceByStreamID[streamID] = cursor
        }
    }

    func foldCurrentStep(
        _ events: [WarrenRemoteAgentEvent],
        streamID: String,
        sessionID: TerminalSessionID
    ) {
        let folded = agentCurrentStepByStreamID[streamID]
        let fresh = events.filter { $0.sequence > (folded?.sequence ?? 0) }
        guard let last = fresh.map(\.sequence).max() else { return }
        let step = WarrenConversation.currentStep(after: folded?.step, applying: fresh)
        agentCurrentStepByStreamID[streamID] = (step, last)
        var turn = agentTurnByStreamID[streamID] ?? WarrenAgentTurnFold()
        guard let session = projection.session(id: sessionID) else { return }
        // Most tool events leave the line as it was (an update or a result for
        // the step already shown); only a changed line republishes the tree.
        let line = Self.stepLine(step, root: session.workingDirectory)
        let lastActivity = Self.lastActivity(
            after: session.lastActivity,
            applying: fresh,
            from: folded?.step,
            root: session.workingDirectory,
            turn: &turn
        )
        agentTurnByStreamID[streamID] = turn
        let summaryChanged = foldSessionSummary(fresh, streamID: streamID)
        // A resting row's age is measured from the turn's own end, which the
        // replayed history carries too. Without it, a Session that was already
        // idle when this client connected has no age until its next turn ends.
        var settledAt: Date?
        if let ended = Self.lastSettledDate(in: fresh),
           ended > (activityUpdatedAtBySessionID[sessionID] ?? .distantPast) {
            activityUpdatedAtBySessionID[sessionID] = ended
            settledAt = ended
        }
        // The secondary line holds the last primary fact it showed. A tool step
        // wins, then the plan entry being advanced, then whatever was shown
        // before, so a gap between steps never swaps the subject.
        let primaryLine = line
            ?? agentPlanByStreamID[streamID]?.currentStep
            ?? lastPrimaryLineBySessionID[sessionID]
        let linesChanged = line != session.currentStep
            || primaryLine != session.primaryLine
            || lastActivity != session.lastActivity
        guard linesChanged || summaryChanged || settledAt != nil else { return }
        if let lastActivity { lastActivityBySessionID[sessionID] = lastActivity }
        if let primaryLine { lastPrimaryLineBySessionID[sessionID] = primaryLine }
        var next = projection
        if linesChanged {
            next = next.withSessionActivityLines(
                currentStep: line,
                primaryLine: primaryLine,
                lastActivity: lastActivity,
                for: sessionID
            )
        }
        if summaryChanged {
            next = next.withSessionSummary(
                plan: agentPlanByStreamID[streamID],
                context: agentContextByStreamID[streamID],
                turnCounts: Self.turnCounts(agentTurnStepsByStreamID[streamID] ?? []),
                turnStartedAt: agentTurnByStreamID[streamID]?.startedAt,
                subagents: agentSubagentsByStreamID[streamID] ?? [],
                for: sessionID
            )
        }
        if let settledAt {
            next = next.withSessionAgentStatus(
                session.agentStatus,
                activityUpdatedAt: settledAt,
                acknowledgedActivity: session.acknowledgedActivity,
                for: sessionID
            )
        }
        publishProjectionIfChanged(next)
    }

    /// When the last turn in a batch of events ended, by the Host's stamp.
    nonisolated static func lastSettledDate(in events: [WarrenRemoteAgentEvent]) -> Date? {
        events
            .filter { turnEndingEventTypes.contains($0.type.lowercased()) }
            .compactMap { eventDate($0) }
            .max()
    }

    nonisolated static let turnEndingEventTypes: Set<String> = [
        "turn.completed", "turn.failed", "turn.cancelled", "turn.interrupted", "turn.aborted",
    ]

    /// What a Session last did, folded forward over a batch of events.
    ///
    /// A settled tool call is what a resting row reports: the last thing the
    /// Session did, in the past tense, and nothing in a turn's ending replaces
    /// it. A turn that settled no call at all still has to say something about
    /// itself, and the honest thing Warren holds is how long it ran.
    ///
    /// A step still in flight moves nothing, so a half-done action never gets
    /// frozen in the past tense; the previous line stands until the call it
    /// belongs to settles.
    nonisolated static func lastActivity(
        after current: String?,
        applying events: [WarrenRemoteAgentEvent],
        from start: WarrenConversation.Step?,
        root: String?,
        turn: inout WarrenAgentTurnFold
    ) -> String? {
        var step = start
        var line = current
        for event in events.sorted(by: { $0.sequence < $1.sequence }) {
            step = WarrenConversation.currentStep(after: step, applying: [event])
            switch event.type.lowercased() {
            case "turn.started":
                turn = WarrenAgentTurnFold(startedAt: eventDate(event))
            case let type where turnEndingEventTypes.contains(type):
                line = turn.settledLine(replacing: line, at: eventDate(event))
            case "tool.completed", "tool.failed":
                guard let step, step.status == .completed || step.status == .failed else { break }
                line = stepLine(step, root: root) ?? line
                turn.settledCalls += 1
            default:
                break
            }
        }
        return line
    }

    /// When an event says it happened. The Host stamps both fields; a client
    /// that has neither has no duration to report.
    nonisolated static func eventDate(_ event: WarrenRemoteAgentEvent) -> Date? {
        [event.occurredAt, event.recordedAt, event.timestamp]
            .compactMap { $0 }
            .compactMap { parseISO8601Date($0) }
            .first
    }

    /// One sidebar line for a step, e.g. "Running git status".
    nonisolated static func stepLine(_ step: WarrenConversation.Step?, root: String?) -> String? {
        guard let step else { return nil }
        let line = step.line(relativeTo: root)
        let text = [line.verb, line.target]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    /// Maps the Host's OSC 133 prompt state onto the Desktop read model. A nil
    /// input stays nil so a shell that never emitted a marker stays unknown,
    /// which is not the same as sitting at an empty prompt.
    ///
    /// Two facts outlive one snapshot and are carried forward from `previous`:
    /// the shell's own name, captured while the foreground process named it,
    /// and when the running command began. The Host reports a foreground
    /// process, not a command start time, so this client records the prompt
    /// transition it observed.
    nonisolated static func shellState(
        from shell: RemoteRoster.ShellMetadata?,
        previous: WarrenDesktopShellState?,
        foregroundProcess: String,
        now: Date
    ) -> WarrenDesktopShellState? {
        guard let shell else { return nil }
        let shellName = TerminalSessionPresentation.shellName(process: foregroundProcess)
            ?? previous?.shellName
            ?? ""
        let lastExitAt = parseISO8601Date(shell.lastExitAt)
        let hostStartedAt = parseISO8601Date(shell.startedAt)
        let commandStartedAt: Date?
        if shell.atPrompt {
            commandStartedAt = nil
        } else if let hostStartedAt {
            commandStartedAt = hostStartedAt
        } else if previous?.isRunningCommand == true {
            commandStartedAt = previous?.commandStartedAt ?? lastExitAt ?? now
        } else {
            // A fresh client meets a command already running without a Host
            // timestamp. Fall back to the previous command's end or now.
            commandStartedAt = lastExitAt ?? now
        }
        return WarrenDesktopShellState(
            atPrompt: shell.atPrompt,
            runningCommand: shell.runningCommand ?? "",
            lastCommand: shell.lastCommand ?? "",
            lastExitCode: shell.lastExitCode,
            lastExitAt: lastExitAt,
            shellName: shellName,
            commandStartedAt: commandStartedAt,
            lastDurationMs: shell.lastDurationMs
        )
    }

    /// Folds a batch of events into the values the sidebar's second line reads
    /// from a Session: this turn's steps, the plan, the context, and the
    /// subagents. Returns whether anything changed, so a caller can avoid
    /// republishing a tree that did not move.
    @discardableResult
    func foldSessionSummary(
        _ events: [WarrenRemoteAgentEvent],
        streamID: String,
        includingTurnSteps: Bool = true
    ) -> Bool {
        var changed = false
        if includingTurnSteps {
            let before = agentTurnStepsByStreamID[streamID] ?? []
            let after = WarrenConversation.steps(after: before, applying: events)
            if after != before {
                agentTurnStepsByStreamID[streamID] = after
                changed = true
            }
        }
        var subagents = agentSubagentsByStreamID[streamID] ?? []
        for event in events.sorted(by: { $0.sequence < $1.sequence }) {
            let type = event.type.lowercased()
            let payload = event.payload ?? [:]
            switch type {
            case "plan.updated":
                guard let plan = Self.planProgress(from: payload) else { break }
                if agentPlanByStreamID[streamID] != plan {
                    agentPlanByStreamID[streamID] = plan
                    changed = true
                }
            case "context.updated":
                let usage = WarrenDesktopContextUsage(
                    used: payload.int("used"),
                    size: payload.int("size")
                )
                guard usage.size > 0 else { break }
                if agentContextByStreamID[streamID] != usage {
                    agentContextByStreamID[streamID] = usage
                    changed = true
                }
            case "subagent", "subagent.updated":
                guard let id = payload.string("subagentId"), !id.isEmpty else { break }
                let state: WarrenDesktopSubagent.State =
                    payload.string("state") == "completed" ? .completed : .running
                if let index = subagents.firstIndex(where: { $0.id == id }) {
                    let existing = subagents[index]
                    let next = WarrenDesktopSubagent(
                        id: id,
                        parentCallID: payload.string("parentCallId") ?? existing.parentCallID,
                        title: payload.string("title") ?? payload.string("label") ?? existing.title,
                        summary: payload.string("summary") ?? existing.summary,
                        // A later row without a state leaves the previous one
                        // standing; a completed child never goes back to running.
                        state: payload.string("state") == nil ? existing.state : state,
                        lastActivity: existing.lastActivity,
                        isWaiting: existing.isWaiting
                    )
                    if next != existing {
                        subagents[index] = next
                        changed = true
                    }
                } else {
                    subagents.append(WarrenDesktopSubagent(
                        id: id,
                        parentCallID: payload.string("parentCallId"),
                        title: payload.string("title") ?? payload.string("label") ?? "Subagent",
                        summary: payload.string("summary") ?? "",
                        state: state,
                        lastActivity: nil
                    ))
                    changed = true
                }
            case "tool.started", "tool.updated", "tool.completed", "tool.failed":
                // A child's tool call rides the parent stream tagged with the
                // child's id; only that child's activity moves.
                guard event.sidechain,
                      let id = payload.string("subagentId"),
                      !id.isEmpty,
                      let index = subagents.firstIndex(where: { $0.id == id })
                else { break }
                let line = Self.subagentActivityLine(type: type, payload: payload)
                if subagents[index].lastActivity != line {
                    let existing = subagents[index]
                    subagents[index] = WarrenDesktopSubagent(
                        id: existing.id,
                        parentCallID: existing.parentCallID,
                        title: existing.title,
                        summary: existing.summary,
                        state: existing.state,
                        lastActivity: line,
                        isWaiting: existing.isWaiting
                    )
                    changed = true
                }
            case "interaction.requested", "interaction.resolved", "interaction.expired":
                // A child's pending question or approval rides the same
                // sidechain stream. The Host lifts it to the parent's
                // attention; folding it here is what lets the row name which
                // child is asking and reveal only that row.
                guard event.sidechain,
                      let id = payload.string("subagentId"),
                      !id.isEmpty,
                      let index = subagents.firstIndex(where: { $0.id == id })
                else { break }
                let state = payload.string("state") ?? ""
                guard let waiting = Self.subagentWaiting(type: type, state: state) else { break }
                if subagents[index].isWaiting != waiting {
                    let existing = subagents[index]
                    subagents[index] = WarrenDesktopSubagent(
                        id: existing.id,
                        parentCallID: existing.parentCallID,
                        title: existing.title,
                        summary: existing.summary,
                        state: existing.state,
                        lastActivity: existing.lastActivity,
                        isWaiting: waiting
                    )
                    changed = true
                }
            default:
                break
            }
        }
        if changed {
            agentSubagentsByStreamID[streamID] = subagents
        }
        return changed
    }

    /// Publishes one Session's summary values after a fold changed them.
    func publishSessionSummary(streamID: String, sessionID: TerminalSessionID) {
        publishProjectionIfChanged(projection.withSessionSummary(
            plan: agentPlanByStreamID[streamID],
            context: agentContextByStreamID[streamID],
            turnCounts: Self.turnCounts(agentTurnStepsByStreamID[streamID] ?? []),
            turnStartedAt: agentTurnByStreamID[streamID]?.startedAt,
            subagents: agentSubagentsByStreamID[streamID] ?? [],
            for: sessionID
        ))
    }

    /// The sidebar's count order, heaviest first, and the wording each kind
    /// uses. It is data, not a switch inside the function, so the priority can
    /// be read and changed in one place.
    nonisolated static let turnCountOrder: [WarrenConversation.TurnSummaryItem.Kind] = [
        .edited,
        .gitWrite,
        .ran,
        .fetched,
        .searched,
        .read,
        .other,
        .decision,
    ]

    /// This turn's counts, heaviest first. The sidebar's priority differs from
    /// `summarize`'s stable order: an edit outranks a Git write, which outranks
    /// a command, which outranks fetching, searching, and reading, because that
    /// is the order a person would name what a turn did.
    nonisolated static func turnCounts(_ steps: [WarrenConversation.Step]) -> [String] {
        let rank = Dictionary(
            uniqueKeysWithValues: turnCountOrder.enumerated().map { ($0.element, $0.offset) }
        )
        return WarrenConversation.summaryItems(steps)
            .sorted { (rank[$0.kind] ?? 99) < (rank[$1.kind] ?? 99) }
            .map(\.label)
    }

    /// The plan `plan.updated` reports, in the sidebar's shape.
    nonisolated static func planProgress(
        from payload: [String: WarrenRemoteJSONValue]
    ) -> WarrenDesktopPlanProgress? {
        guard case let .array(items)? = payload["items"] else { return nil }
        var entries: [(title: String, state: String)] = []
        for item in items {
            guard case let .object(value) = item else { continue }
            let title = value.string("title") ?? value.string("label") ?? ""
            if title.isEmpty { continue }
            entries.append((title, value.string("state") ?? "pending"))
        }
        guard !entries.isEmpty else { return nil }
        let done = entries.filter { $0.state == "completed" }.count
        let current = (entries.first { $0.state == "in_progress" }
            ?? entries.first { $0.state == "pending" })?.title ?? ""
        return WarrenDesktopPlanProgress(done: done, total: entries.count, currentStep: current)
    }

    /// Whether one interaction event leaves a child waiting on a person. A
    /// pending request asks; a resolved or expired one settles it. A type that
    /// is not an interaction returns nil so the caller leaves the state alone.
    nonisolated static func subagentWaiting(type: String, state: String) -> Bool? {
        switch type.lowercased() {
        case "interaction.requested":
            return state.isEmpty || state == "pending"
        case "interaction.resolved", "interaction.expired":
            return false
        default:
            return nil
        }
    }

    /// One child tool call as a line, built from the same step vocabulary the
    /// parent's activity line uses.
    nonisolated static func subagentActivityLine(
        type: String,
        payload: [String: WarrenRemoteJSONValue]
    ) -> String? {
        var step = WarrenConversation.Step(id: payload.string("callId") ?? "", kind: .tool)
        step.toolKind = payload.string("toolKind") ?? ""
        step.title = payload.string("toolName") ?? ""
        step.detail = payload.string("toolDetail") ?? ""
        step.status = type == "tool.completed"
            ? .completed
            : type == "tool.failed"
                ? .failed
                : (payload.string("toolStatus") == "in_progress" ? .running : .pending)
        return stepLine(step, root: nil)
    }

    func applyAgentCheckpoint(
        sequence: UInt64,
        state: [String: WarrenRemoteJSONValue],
        streamID: String
    ) {
        guard sequence >= (agentProjectionSequenceByStreamID[streamID] ?? 0) else { return }
        agentProjectionSequenceByStreamID[streamID] = sequence
        agentPendingProjectionByStreamID[streamID] = agentPendingProjectionByStreamID[streamID]?.filter {
            $0.key > sequence
        }
        guard let rawStatus = state["status"],
              let remote = RemoteRoster.AgentStatus(json: rawStatus),
              let sessionID = agentSessionByStreamID[streamID],
              let status = Self.agentStatus(from: remote) else { return }
        applyAgentProjection(status, for: sessionID)
    }

    func seedAgentProjectionBoundary(streamID: String, retainedFromSequence: UInt64) {
        guard retainedFromSequence > 0 else { return }
        let baseline = retainedFromSequence - 1
        guard baseline > (agentProjectionSequenceByStreamID[streamID] ?? 0) else { return }
        agentProjectionSequenceByStreamID[streamID] = baseline
        agentPendingProjectionByStreamID[streamID] = agentPendingProjectionByStreamID[streamID]?.filter {
            $0.key > baseline
        }
    }

    func quarantineAgentStream(streamID: String, error: Error) {
        guard agentQuarantinedStreamIDs.insert(streamID).inserted else { return }
        agentSubscribedStreamIDs.remove(streamID)
        agentRetryTasks.removeValue(forKey: streamID)?.cancel()
        let detail = error.localizedDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        addNotice(
            title: "Agent stream paused",
            message: detail.isEmpty ? "Agent stream \(streamID) failed its integrity check." : detail,
            kind: .warning
        )
    }
}
