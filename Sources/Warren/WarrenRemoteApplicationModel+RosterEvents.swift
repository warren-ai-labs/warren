import Foundation
import AppKit
import GhosttyAdapter
import WarrenClientCore
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    @MainActor
    func consume(_ event: WarrenRemoteEvent) async {
        switch event {
        case .connection(let state):
            switch state {
            case .connected:
                connectionError = nil
                isMigratingRuntimeSessions = false
                cancelTransientConnectionIssue()
                clearMaintenance()
                // The handshake comes before the roster, and a Host that has
                // just started can take seconds to build its first one. Until
                // that roster lands the empty projection is not a fact: calling
                // it attached drew "Add Project" over a Host full of projects.
                // A reconnect already holds the last roster, so it attaches now.
                if currentRoster != nil {
                    publishProjectionIfChanged(projection.withConnectionState(.attached))
                }
            case .reconnecting, .connecting:
                if isLocalEndpoint {
                    refreshLocalRuntimeMigrationStatus()
                } else {
                    isMigratingRuntimeSessions = false
                }
                publishProjectionIfChanged(projection.withConnectionState(.reconnecting))
            case .disconnected:
                publishProjectionIfChanged(projection.withConnectionState(.disconnected))
            case .stopped:
                break
            }
        case .welcome:
            break
        case .roster(let remoteRoster):
            guard let roster = decodeApplicationRoster(remoteRoster) else { return }
            guard let wire else { return }
            cancelTransientConnectionIssue()
            clearMaintenance()
            guard Self.shouldApplyRoster(roster, after: currentRoster) else {
                ensureDeletionReconciliation(using: wire)
                publishProjectionIfChanged(projection.withConnectionState(.attached))
                scheduleRetainedSurfaceRebind()
                return
            }
            currentRoster = roster
            await syncAgentSubscriptions(using: wire, roster: roster)
            apply(roster)
            ensureDeletionReconciliation(using: wire)
            scheduleRetainedSurfaceRebind()
        case .rosterDelta(let remoteDelta):
            guard let delta = decodeApplicationRosterDelta(remoteDelta) else { return }
            guard let wire else { return }
            guard let current = currentRoster else {
                await refreshRosterAfterDeltaMismatch(using: wire)
                return
            }
            if let revision = current.revision, delta.baseRevision < revision {
                scheduleRetainedSurfaceRebind()
                return
            }
            guard let roster = current.applying(delta) else {
                await refreshRosterAfterDeltaMismatch(using: wire)
                return
            }
            cancelTransientConnectionIssue()
            clearMaintenance()
            guard Self.shouldApplyRoster(roster, after: currentRoster) else { return }
            currentRoster = roster
            await syncAgentSubscriptions(using: wire, roster: roster)
            apply(roster)
            ensureDeletionReconciliation(using: wire)
            scheduleRetainedSurfaceRebind()
        case .agentEvents(let streamID, _, let events):
            await receiveAgentEvents(events, streamID: streamID, using: wire)
        case .output(let frame):
            guard let sessionID = TerminalSessionID(uuidString: frame.sessionID) else { return }
            await consumeOutput(
                sessionID: sessionID,
                epoch: frame.epoch,
                sequence: frame.sequence,
                payload: frame.payload
            )
        case .atomicState(let state):
            guard let sessionID = TerminalSessionID(uuidString: state.sessionID) else { return }
            consumeAtomicState(
                sessionID: sessionID,
                epoch: state.epoch,
                sequence: state.sequence,
                format: state.format,
                payload: state.payload
            )
        case .browserFrame(let frame):
            guard let sessionID = TerminalSessionID(uuidString: frame.sessionID) else { return }
            consumeBrowserFrame(
                sessionID: sessionID,
                epoch: frame.epoch,
                sequence: frame.sequence,
                payload: frame.payload
            )
        case .anchor(let anchor):
            guard let sessionID = TerminalSessionID(uuidString: anchor.sessionID) else { return }
            if !anchor.synced {
                // The size at a new anchor must be in place before its
                // snapshot installs. An attachment without one returns the grid
                // to the pane.
                surfaceManager.setHostGrid(
                    anchor.grid.flatMap { TerminalSize(columns: $0.columns, rows: $0.rows) },
                    for: sessionID
                )
            }
            consumeAnchor(
                sessionID: sessionID,
                epoch: anchor.epoch,
                sequence: anchor.sequence,
                reanchor: anchor.reanchor,
                synced: anchor.synced
            )
        case .terminalResized(let resize):
            guard let sessionID = TerminalSessionID(uuidString: resize.sessionID),
                  let grid = TerminalSize(columns: resize.grid.columns, rows: resize.grid.rows)
            else { return }
            surfaceManager.enqueueGridChange(
                grid,
                for: sessionID,
                epoch: resize.epoch,
                sequence: resize.sequence
            )
        case .recoveryFailed(let sessionIDString, let reason):
            guard let sessionID = TerminalSessionID(uuidString: sessionIDString) else { return }
            handleRecoveryFailed(sessionID, reason: reason)
        case .focusTaken(let sessionIDString, _):
            guard let sessionID = TerminalSessionID(uuidString: sessionIDString) else { return }
            TerminalDiagnostics.log("focus_taken", [
                "session": sessionID.description,
                "selected": selectedSessionID == sessionID ? "true" : "false",
            ])
            surfaceManager.noteFocusLeaseTaken(sessionID)
            if focusedSessionID == sessionID {
                // The Host says another peer holds the lease. Keep the resize
                // routing honest until either the re-claim lands or the event
                // for a hand-back arrives.
                focusedSessionID = nil
            }
        case .focusGranted(let sessionIDString, _):
            guard let sessionID = TerminalSessionID(uuidString: sessionIDString) else { return }
            TerminalDiagnostics.log("focus_granted", [
                "session": sessionID.description,
                "selected": selectedSessionID == sessionID ? "true" : "false",
            ])
            surfaceManager.noteFocusLeaseGranted(sessionID)
            if selectedSessionID == sessionID, attachedSessionID == sessionID {
                focusedSessionID = sessionID
                if let pending = pendingFocusResizeSize {
                    pendingFocusResizeSize = nil
                    resize(columns: pending.columns, rows: pending.rows)
                }
            }
        case .inputRejected(let sessionIDString, let attachmentID, let message):
            // The Host refused a keystroke. Until we claimed it silently
            // vanished; make it traceable and attribute it to its Session.
            TerminalDiagnostics.log("input_rejected", [
                "session": sessionIDString ?? "nil",
                "attachment": attachmentID ?? "nil",
                "error": message,
                "selected": sessionIDString == selectedSessionID?.description ? "true" : "false",
            ])
        case .maintenance(let message):
            consumeMaintenance(message)
        case .disconnected(let reason):
            connectionError = reason
            scheduleTransientConnectionIssue(NSError(
                domain: "WarrenRemote",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: reason]
            ))
        case .hostAbsent(let detail):
            // Relay already waited for the Host before telling us it is absent,
            // so this is a confirmed absence rather than a flap: say it now
            // instead of sitting through the transient-issue delay.
            connectionError = detail
            cancelTransientConnectionIssue()
            presentDiagnostic(NSError(
                domain: "WarrenRemote",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: detail]
            ))
        case .credentialsRejected(let detail):
            // The connection loop has already failed the connection; keep the
            // reason for the Host popover.
            connectionError = detail
        }
    }

    func applyAgentProjection(_ status: AgentStatus, for sessionID: TerminalSessionID) {
            if let feed = conversationFeeds[sessionID], feed.status != status {
                feed.status = status
            }
            drainConversationQueue(sessionID)
            let previousActivity = lastObservedActivityBySessionID[sessionID]
            lastObservedActivityBySessionID[sessionID] = status.activity
            if status.activity == .working || status.activity == .blocked {
                observedWorkingAgentSessionIDs.insert(sessionID)
            } else if status.activity == .exited {
                observedWorkingAgentSessionIDs.remove(sessionID)
            }
            if status.activity == .ready, previousActivity != .ready {
                activityUpdatedAtBySessionID[sessionID] = Date()
            }
            agentStatusBySessionID[sessionID] = status
            // The Agent moved, so any completion notice this person read is now
            // about a previous state. Dropping it here is what lets a second
            // completion light up instead of being swallowed by the first one's
            // acknowledgment.
            if activityAcknowledgments.invalidate(
                sessionID: sessionID,
                currentActivity: status.activity
            ) {
                persistActivityAcknowledgments()
            }
            // Activity events are live updates and should not wait for the
            // next roster tick. The roster remains authoritative when it is
            // applied, so a stale event cache cannot overwrite a newer
            // server snapshot later.
            publishProjectionIfChanged(
                projection.withSessionAgentStatus(
                    status,
                    activityUpdatedAt: activityUpdatedAtBySessionID[sessionID],
                    acknowledgedActivity: activityAcknowledgments[sessionID],
                    for: sessionID
                )
            )
    }

    func consumeMaintenance(_ message: String?) {
            maintenanceMessage = message?.isEmpty == false ? message : "Warren is updating"
            maintenanceResetTask?.cancel()
            // Safety net for an announcement without a restart: the banner
            // clears on the next roster once the daemon is back, and after a
            // bounded timeout so an aborted update cannot linger forever.
            maintenanceResetTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled else { return }
                self?.clearMaintenance()
            }
    }

    /// Maps the wire roster into the application's own shape through JSON,
    /// which keeps one set of decoding rules (raw values, defaults, tolerated
    /// unknowns) for both. The round trip is a full encode and decode on the
    /// main actor, so an unchanged roster reuses the previous result; comparing
    /// two rosters costs far less than re-coding one.
    func decodeApplicationRoster(_ roster: WarrenRemoteRoster) -> RemoteRoster? {
        if let cached = decodedRosterCache, cached.source == roster { return cached.roster }
        guard let data = try? JSONEncoder().encode(roster),
              let decoded = try? JSONDecoder().decode(RemoteRoster.self, from: data) else { return nil }
        decodedRosterCache = (roster, decoded)
        return decoded
    }

    func decodeApplicationRosterDelta(_ delta: WarrenRemoteRoster.Delta) -> RemoteRoster.Delta? {
        guard let data = try? JSONEncoder().encode(delta) else { return nil }
        return try? JSONDecoder().decode(RemoteRoster.Delta.self, from: data)
    }

    nonisolated static func agentStatus(from value: RemoteRoster.AgentStatus) -> AgentStatus? {
        guard let activity = AgentActivityState(rawValue: value.activity) else { return nil }
        let attention = value.attention.flatMap { raw -> AgentAttention? in
            guard let kind = AgentAttentionKind(rawValue: raw.kind) else { return nil }
            return AgentAttention(
                kind: kind,
                reason: raw.reason,
                requestID: raw.requestID,
                since: raw.since
            )
        }
        return AgentStatus(activity: activity, attention: attention)
    }

    func apply(
        _ roster: RemoteRoster,
        advancesGeneration: Bool = true
    ) {
        if advancesGeneration {
            rosterApplicationGeneration &+= 1
        }
        loadSettings()
        clearMaintenance()
        guard let hostID = HostID(uuidString: roster.host.id) else { return }
        let host = WarrenDomain.Host(id: hostID, name: roster.host.name)
        let tasks = roster.tasks.enumerated().compactMap { index, value -> WarrenDomain.WarrenTask? in
            guard let id = TaskID(uuidString: value.id) else { return nil }
            return WarrenDomain.WarrenTask(
                id: id,
                hostID: hostID,
                name: value.name,
                source: value.source,
                externalID: value.externalID,
                url: value.url.flatMap(URL.init(string:)),
                pinned: value.pinned ?? false,
                order: value.order ?? index
            )
        }
        let projects = roster.projects.compactMap { value -> Project? in
            guard let id = ProjectID(uuidString: value.id) else { return nil }
            return Project(
                id: id,
                hostID: hostID,
                name: value.name,
                rootPath: value.path,
                setupScript: value.setupScript,
                autoImportGitWorktrees: value.autoImportGitWorktrees ?? false,
                pinned: value.pinned ?? false,
                activeSince: Self.parseISO8601Date(value.activeSince)
            )
        }
        let workspaces = roster.workspaces.compactMap { value -> Workspace? in
            guard let id = WorkspaceID(uuidString: value.id) else { return nil }
            let projectID: ProjectID?
            if let rawProject = value.project, !rawProject.isEmpty {
                guard let parsed = ProjectID(uuidString: rawProject) else { return nil }
                projectID = parsed
            } else {
                projectID = nil
            }
            return Workspace(
                id: id,
                projectID: projectID,
                taskID: value.task.flatMap(TaskID.init(uuidString:)),
                kind: value.kind.flatMap(WorkspaceKind.init(rawValue:)),
                name: value.name,
                path: value.path,
                branch: value.branch,
                pinned: value.pinned ?? false,
                mergeState: value.mergeState.flatMap(WorkspaceMergeState.init(rawValue:)),
                managedWorktree: value.managedWorktree ?? false,
                worktreeLocked: value.worktreeLocked ?? false,
                createdAt: Self.parseISO8601Date(value.createdAt),
                lastActivityAt: Self.parseISO8601Date(value.lastActivityAt)
            )
        }
        let liveProjectIDs = Set(projects.map(\.id))
        let liveWorkspaceIDs = Set(workspaces.map(\.id))
        let nextDeletingProjectIDs = Self.reconcileDeletionIDs(
            deletingProjectIDs,
            against: liveProjectIDs
        )
        if nextDeletingProjectIDs != deletingProjectIDs {
            deletingProjectIDs = nextDeletingProjectIDs
        }
        let nextDeletingWorkspaceIDs = Self.reconcileDeletionIDs(
            deletingWorkspaceIDs,
            against: liveWorkspaceIDs
        )
        if nextDeletingWorkspaceIDs != deletingWorkspaceIDs {
            deletingWorkspaceIDs = nextDeletingWorkspaceIDs
        }
        // Pane groups are Host state, so the projection carries them verbatim:
        // the client renders the arrangement the Host owns instead of keeping a
        // device-local copy that no other client can see.
        let paneGroups = roster.paneGroups.enumerated().compactMap { index, value -> PaneGroup? in
            guard let id = PaneGroupID(uuidString: value.id),
                  let tree = Self.paneTree(value.tree) else { return nil }
            guard let workspaceID = value.workspace.flatMap(WorkspaceID.init(uuidString:)) else {
                return nil
            }
            return PaneGroup(
                id: id,
                hostID: hostID,
                workspaceID: workspaceID,
                name: value.name,
                order: value.order ?? index,
                tree: tree,
                revision: value.revision ?? 0
            )
        }
        let workspacePaths = Dictionary(uniqueKeysWithValues: workspaces.map { ($0.id, $0.path) })
        // Every Session belongs to a Workspace; one the Host reports without
        // a resolvable Workspace has nowhere to be shown.
        let remoteSessions = roster.sessions.compactMap {
            value -> (RemoteRoster.Session, TerminalSessionID, WorkspaceID)? in
            guard let id = TerminalSessionID(uuidString: value.id),
                  let workspaceID = value.workspace.flatMap(WorkspaceID.init(uuidString:)) else {
                return nil
            }
            return (value, id, workspaceID)
        }
        conversationSessionIDs = Set(remoteSessions.compactMap { value, id, _ in
            value.lifecycle == "running" && value.runtimeKind == "acp" ? id : nil
        })
        conversationConfigSessionIDs = Set(remoteSessions.compactMap { value, id, _ in
            value.agentCapabilities?.contains(WarrenRemoteAgentCapability.config) == true ? id : nil
        })
        conversationAttachmentSessionIDs = Set(remoteSessions.compactMap { value, id, _ in
            value.agentCapabilities?.contains(WarrenRemoteAgentCapability.attachments) == true ? id : nil
        })
        conversationHandoffSessionIDs = Set(remoteSessions.compactMap { value, id, _ in
            value.agentSessionId?.isEmpty == false ? id : nil
        })
        conversationFeeds = conversationFeeds.filter { conversationSessionIDs.contains($0.key) }
        // A Lead is read from its own conversation, so every Conversation
        // Session needs a feed even while its pane is closed: the sidebar mark
        // and the system notification are decided before anyone opens it.
        for sessionID in conversationSessionIDs {
            _ = conversationFeed(for: sessionID)
        }
        let agentTurns = Dictionary(uniqueKeysWithValues: remoteSessions.compactMap {
            value, sessionID, _ in
            value.agentTurn.map { (sessionID, $0) }
        })
        let completedAgentSessions = agentCompletionTracker.observe(
            sessions: Set(remoteSessions.map { $0.1 }),
            turns: agentTurns
        )
        let previousProjectionSessions = Dictionary(
            uniqueKeysWithValues: projection.sessions.map { ($0.id, $0) }
        )
        let rosterObservationDate = Date()
        var nextLastObservedActivityBySessionID = lastObservedActivityBySessionID
        var nextObservedWorkingAgentSessionIDs = observedWorkingAgentSessionIDs
        var nextActivityUpdatedAtBySessionID = activityUpdatedAtBySessionID
        var nextAcknowledgments = activityAcknowledgments
        var acknowledgmentsChanged = false
        let sessions = remoteSessions.map { value, id, workspaceID in
            let sessionKind = TerminalSessionKind(rawValue: value.kind) ?? .custom
            let sessionAgentProvider = value.agentProvider.flatMap(TerminalSessionKind.init(rawValue:))
            let presentedKind = SessionTitle.presentedKind(sessionKind, agentProvider: sessionAgentProvider)
            let isAgent = presentedKind != .shell && presentedKind != .custom && presentedKind != .browser
            if !isAgent {
                agentStatusBySessionID.removeValue(forKey: id)
                nextObservedWorkingAgentSessionIDs.remove(id)
            }
            let candidateStatus: AgentStatus? = isAgent
                ? Self.resolvedAgentStatus(
                    rosterStatus: value.agentStatus,
                    liveStatus: agentStatusBySessionID[id]
                )
                : nil
            let candidateActivity = candidateStatus?.activity
            if isAgent {
                if candidateActivity == .working || candidateActivity == .blocked {
                    nextObservedWorkingAgentSessionIDs.insert(id)
                } else if candidateActivity == nil || candidateActivity == .exited {
                    nextObservedWorkingAgentSessionIDs.remove(id)
                }
            }
            let turnCompleted = (value.agentTurn?.id ?? 0) > 0
                && value.agentTurn?.status == "completed"
            let hasCompletedAgentTurn = isAgent && (
                turnCompleted
                || (candidateActivity == .ready && nextObservedWorkingAgentSessionIDs.contains(id))
            )
            let previousActivity = nextLastObservedActivityBySessionID[id]
                ?? previousProjectionSessions[id]?.activity
            let hadPreviousObservation = nextLastObservedActivityBySessionID[id] != nil
                || previousProjectionSessions[id] != nil
            if candidateActivity == .ready,
               previousActivity != .ready,
               hadPreviousObservation {
                nextActivityUpdatedAtBySessionID[id] = rosterObservationDate
            }
            if let candidateActivity {
                nextLastObservedActivityBySessionID[id] = candidateActivity
            } else {
                nextLastObservedActivityBySessionID.removeValue(forKey: id)
            }
            if nextAcknowledgments.invalidate(sessionID: id, currentActivity: candidateActivity) {
                acknowledgmentsChanged = true
            }
            let workingDirectory = value.directory
                ?? workspacePaths[workspaceID]
                ?? ""
            let previousShell = previousProjectionSessions[id]?.shellState
            let streamID = value.agentExecutionId?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let currentStep = streamID
                .flatMap { agentCurrentStepByStreamID[$0]?.step }
            let stepLine = Self.stepLine(currentStep, root: workingDirectory)
            let plan = streamID.flatMap { agentPlanByStreamID[$0] }
            let primaryLine = stepLine
                ?? plan?.currentStep
                ?? lastPrimaryLineBySessionID[id]
            if let primaryLine { lastPrimaryLineBySessionID[id] = primaryLine }
            let stopped = value.lifecycle == "ended"
            return WarrenDesktopSession(
                id: id,
                workspaceID: workspaceID,
                tabID: Self.tabID(id),
                title: value.title,
                customTitle: value.customTitle,
                pinned: value.pinned ?? false,
                kind: sessionKind,
                agentProvider: sessionAgentProvider,
                state: value.lifecycle == "running" ? .attached : .exited,
                agentStatus: candidateStatus,
                hasCompletedAgentTurn: hasCompletedAgentTurn,
                activityUpdatedAt: nextActivityUpdatedAtBySessionID[id],
                createdAt: Self.parseISO8601Date(value.createdAt),
                runtimeProcess: value.process ?? value.command ?? "",
                runtimeCommandLine: value.commandLine ?? "",
                workingDirectory: workingDirectory,
                shellState: Self.shellState(
                    from: value.shell,
                    previous: previousShell,
                    foregroundProcess: value.process ?? "",
                    now: rosterObservationDate
                ),
                acknowledgedActivity: nextAcknowledgments[id],
                programStatusMark: value.programStatus?.mark,
                programStatusMessage: value.programStatus?.message,
                programStatusTitle: value.programStatus?.title,
                currentStep: stepLine,
                resultSentence: value.resultSentence,
                titleRegeneratable: value.titleRegeneratable ?? false,
                primaryLine: primaryLine,
                lastActivity: lastActivityBySessionID[id],
                plan: plan,
                context: streamID.flatMap { agentContextByStreamID[$0] },
                turnCounts: streamID.map { Self.turnCounts(agentTurnStepsByStreamID[$0] ?? []) } ?? [],
                turnStartedAt: streamID.flatMap { agentTurnByStreamID[$0]?.startedAt },
                subagents: streamID.flatMap { agentSubagentsByStreamID[$0] } ?? [],
                endReason: stopped ? WarrenDesktopEndReason(wire: value.endReason) : nil,
                stoppedAction: stopped
                    ? WarrenDesktopStoppedSessionRoster.action(
                        kind: value.kind,
                        agentProvider: value.agentProvider,
                        agentSessionID: value.agentSessionId
                    )
                    : nil
            )
        }
        let liveSessionIDs = Set(remoteSessions.map(\.1))
        lastObservedActivityBySessionID = nextLastObservedActivityBySessionID.filter {
            liveSessionIDs.contains($0.key)
        }
        observedWorkingAgentSessionIDs = nextObservedWorkingAgentSessionIDs.filter {
            liveSessionIDs.contains($0)
        }
        activityUpdatedAtBySessionID = nextActivityUpdatedAtBySessionID.filter {
            liveSessionIDs.contains($0.key)
        }
        lastActivityBySessionID = lastActivityBySessionID.filter {
            liveSessionIDs.contains($0.key)
        }
        lastPrimaryLineBySessionID = lastPrimaryLineBySessionID.filter {
            liveSessionIDs.contains($0.key)
        }
        nextAcknowledgments.retain(sessionIDs: liveSessionIDs)
        if acknowledgmentsChanged || nextAcknowledgments != activityAcknowledgments {
            activityAcknowledgments = nextAcknowledgments
            persistActivityAcknowledgments()
        }
        let activeStatusSessionIDs = Set(
            remoteSessions.compactMap { value, id, _ in
                value.agentStatus == nil ? nil : id
            }
        )
        agentStatusBySessionID = agentStatusBySessionID.filter {
            liveSessionIDs.contains($0.key) && activeStatusSessionIDs.contains($0.key)
        }
        // A Session whose runtime ended without the user closing it keeps its
        // Tab as a stopped one: the pane shows the output the Host kept and
        // offers the single action that continues it. Everything else that ended
        // stays in the projection as history but has no Tab to open.
        let stoppedSessionIDs = Set(
            WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(
                remoteSessions.map { value, id, _ in
                    WarrenDesktopStoppedSessionInput(
                        sessionID: id.description,
                        lifecycle: value.lifecycle,
                        kind: value.kind,
                        runtimeKind: value.runtimeKind,
                        endReason: value.endReason,
                        resumedFrom: value.resumedFrom,
                        agentSessionID: value.agentSessionId
                    )
                }
            ).compactMap(TerminalSessionID.init(uuidString:))
        )
        // Forget stopped Sessions whose Tab is gone: a resumed or removed
        // Session must not keep its kept output in memory.
        stoppedSessionHistory = stoppedSessionHistory.filter { stoppedSessionIDs.contains($0.key) }
        stoppedSessionHistoryFed.formIntersection(stoppedSessionIDs)
        stoppedSessionActionInFlight.formIntersection(stoppedSessionIDs)
        stoppedSessionActionFailure = stoppedSessionActionFailure.filter { stoppedSessionIDs.contains($0.key) }
        // What Resume All may continue, read once here so the stopped banner
        // only filters a short list.
        let conversationsBySessionID = Dictionary(
            remoteSessions.compactMap { value, id, _ -> (TerminalSessionID, String)? in
                guard stoppedSessionIDs.contains(id),
                      let conversation = value.agentSessionId?
                        .trimmingCharacters(in: .whitespacesAndNewlines),
                      !conversation.isEmpty else { return nil }
                return (id, conversation)
            },
            uniquingKeysWith: { first, _ in first }
        )
        stoppedResumeCandidates = sessions.compactMap { session in
            guard session.stoppedAction == .resume,
                  let conversation = conversationsBySessionID[session.id] else { return nil }
            return WarrenDesktopResumeCandidate(
                sessionID: session.id.description,
                conversationID: conversation,
                createdAt: session.createdAt
            )
        }
        let unorderedTabs = remoteSessions.compactMap { value, id, _ -> ClientTab? in
            guard value.lifecycle == "running" || stoppedSessionIDs.contains(id) else {
                return nil
            }
            return ClientTab(
                id: Self.tabID(id),
                title: value.title,
                sessionID: id,
                // A Tab is a presentation entry, so it follows the bound
                // provider rather than the durable launch kind.
                kind: value.agentProvider.flatMap(TerminalSessionKind.init(rawValue:))
                    ?? TerminalSessionKind(rawValue: value.kind)
                    ?? .custom
            )
        }
        let sessionWorkspaces = Dictionary(uniqueKeysWithValues: remoteSessions.map { value in
            (value.1, value.2)
        })
        // A running Session that resumed a stopped one takes over that
        // stopped Tab's place in the strip.
        let tabSuccessors = Dictionary(
            remoteSessions.compactMap { value, id, _ -> (String, String)? in
                guard value.lifecycle == "running",
                      let resumedFrom = value.resumedFrom.flatMap(TerminalSessionID.init(uuidString:))
                else { return nil }
                return (Self.tabID(resumedFrom), Self.tabID(id))
            },
            uniquingKeysWith: { first, _ in first }
        )
        let tabs = applyingLocalTabOrder(
            unorderedTabs,
            sessionWorkspaces: sessionWorkspaces,
            successors: tabSuccessors
        )
        let nextProjection = WarrenDesktopProjection(
            host: host,
            tasks: tasks,
            projects: projects,
            workspaces: workspaces,
            sessions: sessions,
            tabs: tabs,
            sessionWorkspaceIDs: sessionWorkspaces,
            connectionState: .attached,
            paneGroups: paneGroups
        )
        publishProjectionIfChanged(nextProjection)
        refreshLeadMarks()
        // Which Sessions are Conversations, and their names, came with this
        // roster; the tray's decisions are filtered and worded by both.
        publishPendingDecisions()
        TerminalDiagnostics.log("roster_apply", [
            "tabs": String(tabs.count),
            "selectedTab": navigation.selectedTabID ?? "nil",
            "mounted": String(surfaceManager.retainedSurfaceCount),
            "paneGroups": String(paneGroups.count),
        ])
        let liveTabSessionIDs = Set(tabs.compactMap(\.sessionID))
        for sessionID in Array(outputAnchors.keys) where !liveTabSessionIDs.contains(sessionID) {
            outputAnchors.removeValue(forKey: sessionID)
            suppressFramedAnchorUpdates.remove(sessionID)
        }
        // Surface cleanup is only needed when the set of live tabs changes;
        // repeatedly scanning every mounted terminal makes roster bursts
        // compete with input and rendering on the main actor.
        if appliedLiveTabSessionIDs != liveTabSessionIDs {
            let pruned = appliedLiveTabSessionIDs.subtracting(liveTabSessionIDs)
            if !pruned.isEmpty {
                // Disposing a surface also drops its output subscription, so a
                // transiently narrow live tab set is what turns the next
                // visibility update into a burst of full snapshot installs.
                TerminalDiagnostics.log("mounted_surfaces_pruned", [
                    "pruned": String(pruned.count),
                    "sessions": pruned.map(\.description).sorted().joined(separator: ","),
                ])
            }
            surfaceManager.removeAll(except: liveTabSessionIDs)
            appliedLiveTabSessionIDs = liveTabSessionIDs
        }
        cancelTransientConnectionIssue()
        let previousTabID = navigation.selectedTabID
        let nextNavigation = WarrenDesktopNavigationReducer.reconcile(navigation, with: projection)
        if nextNavigation != navigation {
            navigation = nextNavigation
        }
        if let selectedSessionID, !sessions.contains(where: { $0.id == selectedSessionID }) {
            self.selectedSessionID = nil
            attachedSessionID = nil
            focusedSessionID = nil
            pendingFocusSessionID = nil
            pendingFocusSize = nil
            pendingFocusResizeSize = nil
            focusClaimInFlight = false
            focusClaimGeneration += 1
            inputRouter.discard(for: selectedSessionID)
            cancelResizeRequests()
        }
        if navigation.selectedTabID == nil {
            let previousSessionID = selectedSessionID
            selectedSessionID = nil
            attachedSessionID = nil
            focusedSessionID = nil
            pendingFocusSessionID = nil
            pendingFocusSize = nil
            pendingFocusResizeSize = nil
            focusClaimInFlight = false
            focusClaimGeneration += 1
            if let previousSessionID {
                inputRouter.discard(for: previousSessionID)
            }
            cancelResizeRequests()
        } else if WarrenRemoteTerminalProtocol.shouldAttach(
            previousTabID: previousTabID,
            nextTabID: navigation.selectedTabID,
            mountedSurfaceCount: surfaceManager.retainedSurfaceCount
        ) {
            // The first roster is also the desktop's restore point. Without
            // this explicit attach, the tab bar appears populated while the
            // pane remains empty until the user clicks the tab.
            Task { @MainActor [weak self] in
                await self?.presentSelectedSession()
            }
        }
        fulfillPendingTerminalOpenRequest()
        for sessionID in completedAgentSessions {
            guard let turn = agentTurns[sessionID] else { continue }
            agentCompletionSubject.send(WarrenAgentCompletionEvent(
                sessionID: sessionID,
                turnID: turn.id
            ))
        }
        for completion in longCommandTracker.observe(sessions: sessions) {
            shellCommandCompletionSubject.send(completion)
        }
    }
}
