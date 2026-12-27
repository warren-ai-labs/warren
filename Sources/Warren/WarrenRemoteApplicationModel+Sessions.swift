import Foundation
import AppKit
import GhosttyAdapter
import WarrenClientCore
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenProtocol
import WarrenTransport

extension WarrenRemoteApplicationModel {
    /// Opens a Session named by an event payload, such as an agent terminal.
    func openSession(named id: String) {
        guard let sessionID = TerminalSessionID(uuidString: id) else { return }
        selectSession(sessionID)
    }

    func sessionIsOpen(named id: String) -> Bool {
        guard let sessionID = TerminalSessionID(uuidString: id) else { return false }
        return projection.session(id: sessionID)?.state.isActive == true
    }

    func createSession(
        workspaceID: WorkspaceID,
        request launch: TerminalSessionLaunchRequest,
        token: UUID? = nil
    ) {
        guard canCreateSession(in: workspaceID) else { return }
        creatingSessionWorkspaceIDs.insert(workspaceID)
        Task { @MainActor [weak self] in
            await self?.createSessionNow(workspaceID: workspaceID, request: launch, token: token)
        }
    }

    private func canCreateSession(in workspaceID: WorkspaceID) -> Bool {
        guard wire != nil,
              let workspace = projection.workspace(id: workspaceID),
              !creatingSessionWorkspaceIDs.contains(workspaceID),
              !deletingWorkspaceIDs.contains(workspaceID),
              workspace.projectID.map({ !deletingProjectIDs.contains($0) }) ?? true else { return false }
        return true
    }

    /// Creates the Session and selects it. The caller has already marked the
    /// Workspace as creating; this clears the mark.
    @discardableResult
    private func createSessionNow(
        workspaceID: WorkspaceID,
        request launch: TerminalSessionLaunchRequest,
        token: UUID?
    ) async -> TerminalSessionID? {
        defer { finishCreatingSession(in: workspaceID) }
        guard let wire else { return nil }
        do {
            let call = Self.createSessionCall(
                workspaceID: workspaceID.description,
                request: launch
            )
            let data = try await wire.request(call.method, params: call.params)
            let created = try JSONDecoder().decode(CreatedSession.self, from: data)
            guard let sessionID = TerminalSessionID(uuidString: created.id) else {
                throw NSError(domain: "WarrenRemote", code: 10, userInfo: [
                    NSLocalizedDescriptionKey: "The daemon returned an invalid Session ID.",
                ])
            }
            // Published before the roster refresh so the requester can match
            // the Session whichever of the two reaches it first.
            if let token {
                createdSessionIDsByToken[token] = sessionID
            }

            // The create response is authoritative, but the projection is
            // roster-backed. Refresh it before selecting the new tab so the
            // terminal surface can be mounted against a real tab instead of
            // waiting for an arbitrary roster tick.
            try await refreshRoster(using: wire)
            guard selectedWorkspaceID == workspaceID else { return sessionID }
            // Creating and attaching are separate waits. End the create
            // indication before the terminal attach indication begins so
            // one user action never displays two spinners at once.
            finishCreatingSession(in: workspaceID)
            publishNavigationIfChanged(
                WarrenDesktopNavigationReducer.reduce(
                    navigation,
                    action: .selectTab(Self.tabID(sessionID)),
                    in: projection
                )
            )
            await presentSelectedSession(activatingInput: true)
            return sessionID
        } catch {
            present(error)
            return nil
        }
    }

    func handoffStatus(_ sessionID: TerminalSessionID) async -> WarrenDesktopHandoffStatus? {
        guard let wire else { return nil }
        struct Status: Decodable {
            var provider: String
            var model: String?
            var lastResponseAt: Date?
            var cacheTtlSeconds: Int
            var estimated: Bool
            var contextTokens: Int?
            var canAsk: Bool
        }
        do {
            let data = try await wire.request("session.handoff.status", params: ["session": sessionID.description])
            let status = try Self.handoffDecoder.decode(Status.self, from: data)
            return WarrenDesktopHandoffStatus(
                provider: status.provider,
                model: status.model,
                lastResponseAt: status.lastResponseAt,
                cacheTTL: TimeInterval(status.cacheTtlSeconds),
                estimated: status.estimated,
                contextTokens: status.contextTokens ?? 0,
                canAsk: status.canAsk
            )
        } catch {
            return nil
        }
    }

    private static let handoffDecoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text) {
                return date
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid date \(text)"))
        }
        return decoder
    }()

    /// Starts the new Session and has the brief written at the same time, so
    /// the new Tab appears at once. The brief then waits in the new Session's
    /// input for the person to send.
    func handoff(_ request: WarrenDesktopHandoffRequest) {
        guard let wire, canCreateSession(in: request.workspace) else { return }
        creatingSessionWorkspaceIDs.insert(request.workspace)
        Task { @MainActor [weak self] in
            async let brief = Self.handoffBrief(
                wire,
                sessionID: request.source,
                mode: request.mode
            )
            guard let self,
                  let created = await self.createSessionNow(workspaceID: request.workspace, request: request.launch, token: nil)
            else { return }
            do {
                let text = try await brief
                if request.launch.agentHandler == "acp" {
                    self.conversationDraftSeeds[created] = text
                } else {
                    _ = try await wire.request("session.draft", params: ["session": created.description, "text": text])
                }
            } catch {
                self.present(error)
            }
        }
    }

    /// Puts the brief a handoff would write on the pasteboard, so the person
    /// can start the Session from that text themselves. No Session is created.
    func copyHandoffBrief(_ sessionID: TerminalSessionID, mode: WarrenDesktopHandoffMode) {
        guard let wire else { return }
        Task { @MainActor [weak self] in
            do {
                let text = try await Self.handoffBrief(wire, sessionID: sessionID, mode: mode)
                WarrenCopyFeedback.shared.copy(text, announcing: "Copied handoff brief")
            } catch {
                self?.present(error)
            }
        }
    }

    private static func handoffBrief(
        _ wire: WarrenRemoteClient,
        sessionID: TerminalSessionID,
        mode: WarrenDesktopHandoffMode
    ) async throws -> String {
        struct Brief: Decodable { var text: String }
        let data = try await wire.request(
            "session.handoff.brief",
            params: ["session": sessionID.description, "mode": mode.rawValue]
        )
        return try JSONDecoder().decode(Brief.self, from: data).text
    }

    /// Resolves a launcher link and opens its requested resource. The request
    /// is retained until the local/remote roster is ready so a Raycast
    /// invocation can arrive during Warren's first connection attempt.
    func openTerminal(_ request: WarrenTerminalOpenRequest) {
        pendingTerminalOpenRequest = request
        fulfillPendingTerminalOpenRequest()
    }

    func fulfillPendingTerminalOpenRequest() {
        guard let request = pendingTerminalOpenRequest,
              wire != nil else { return }

        if request.hasPathTarget {
            fulfillPathOpenRequest(request)
            return
        }

        if request.hasResourceTarget {
            fulfillResourceOpenRequest(request)
            return
        }

        // A bare terminal link opens a shell where ⌘T would: in the selected
        // Workspace. With no Workspace selected there is nowhere to put one.
        pendingTerminalOpenRequest = nil
        guard let workspaceID = selectedWorkspaceID else {
            present(NSError(domain: "WarrenRemote", code: 30, userInfo: [
                NSLocalizedDescriptionKey: "Select a workspace before opening a Warren terminal.",
            ]))
            return
        }
        createSession(workspaceID: workspaceID, request: .shell)
    }

    func fulfillPathOpenRequest(_ request: WarrenTerminalOpenRequest) {
        guard let rawPath = request.path, let wire else { return }
        pendingTerminalOpenRequest = nil

        Task { @MainActor [weak self] in
            guard let self else { return }
            struct ResolvedPath: Decodable {
                var workspace: WarrenRemoteRoster.Workspace
                var created: Bool
                var targetDir: String
                var filePath: String?
                var isScript: Bool?
            }
            do {
                let data = try await wire.request("workspace.resolvePath", params: [
                    "path": rawPath,
                ])
                let resolved = try JSONDecoder().decode(ResolvedPath.self, from: data)
                guard let workspaceID = WorkspaceID(uuidString: resolved.workspace.id) else {
                    throw NSError(domain: "WarrenRemote", code: 32, userInfo: [
                        NSLocalizedDescriptionKey: "The daemon returned an invalid Workspace ID.",
                    ])
                }
                try await refreshRoster(using: wire)
                publishNavigationIfChanged(
                    WarrenDesktopNavigationReducer.reduce(
                        navigation,
                        action: .selectWorkspace(workspaceID),
                        in: projection
                    )
                )

                let existingTabs = projection.tabs(in: workspaceID)
                if let split = request.split, request.command == nil {
                    if existingTabs.isEmpty {
                        createSession(workspaceID: workspaceID, request: .shell)
                    } else {
                        await presentSelectedSession(activatingInput: true)
                        let commandName: Notification.Name = split == .right
                            ? WarrenDesktopCommand.splitRight
                            : WarrenDesktopCommand.splitBelow
                        NotificationCenter.default.post(name: commandName, object: nil)
                    }
                    return
                }

                let shouldCreateNewTab = request.newTab
                    || request.command != nil
                    || resolved.isScript == true
                    || existingTabs.isEmpty
                if shouldCreateNewTab {
                    let launch = TerminalSessionLaunchRequest(
                        kind: .shell,
                        command: request.command
                    )
                    createSession(workspaceID: workspaceID, request: launch)
                } else {
                    await presentSelectedSession(activatingInput: true)
                }

                if resolved.isScript == true, request.command == nil, let scriptPath = resolved.filePath {
                    let scriptName = URL(fileURLWithPath: scriptPath).lastPathComponent
                    NotificationCenter.default.post(
                        name: WarrenAppPresentation.message,
                        object: WarrenAppMessage(
                            title: "Opened script folder",
                            message: "Opened \(resolved.workspace.name) without auto-executing \(scriptName). Run it manually in the shell when ready."
                        )
                    )
                }
            } catch {
                present(error)
            }
        }
    }

    func fulfillResourceOpenRequest(_ request: WarrenTerminalOpenRequest) {
        let project: Project?
        if let selector = request.project {
            guard let resolved = resolveSelector(
                selector,
                in: projection.groups.map(\.project),
                name: { $0.name },
                id: { $0.id.description }
            ) else {
                failResourceOpenRequest(resource: "project", selector: selector)
                return
            }
            project = resolved
        } else {
            project = nil
        }

        let explicitlySelectedWorkspace: Workspace?
        if let selector = request.workspace {
            var candidates = projection.groups
                .filter { project == nil || $0.project.id == project?.id }
                .flatMap(\.workspaces)
            if project == nil {
                candidates.append(contentsOf: projection.standaloneWorkspaces)
            }
            guard let resolved = resolveSelector(
                selector,
                in: candidates,
                name: { $0.name },
                id: { $0.id.description }
            ) else {
                failResourceOpenRequest(resource: "workspace", selector: selector)
                return
            }
            explicitlySelectedWorkspace = resolved
        } else {
            explicitlySelectedWorkspace = nil
        }

        if let project, let workspace = explicitlySelectedWorkspace, workspace.projectID != project.id {
            failResourceOpenRequest(resource: "workspace", selector: request.workspace ?? workspace.name)
            return
        }

        if let selector = request.session {
            let candidates = projection.sessions.filter { session in
                if let workspace = explicitlySelectedWorkspace {
                    return session.workspaceID == workspace.id && session.tabID != nil
                }
                if let project {
                    return session.workspaceID.flatMap(projection.workspace(id:))?.projectID == project.id
                        && session.tabID != nil
                }
                return session.tabID != nil
            }
            guard let session = resolveSelector(
                selector,
                in: candidates,
                name: { $0.displayTitle },
                id: { $0.id.description }
            ) else {
                failResourceOpenRequest(resource: "session", selector: selector)
                return
            }
            pendingTerminalOpenRequest = nil
            publishNavigationIfChanged(
                WarrenDesktopNavigationReducer.reduce(
                    navigation,
                    action: .openSession(session.id),
                    in: projection
                )
            )
            Task { await presentSelectedSession(activatingInput: true) }
            return
        }

        let workspace = explicitlySelectedWorkspace
            ?? project.flatMap { projection.firstWorkspace(in: $0.id) }
        guard let workspace else {
            // A project can exist without a workspace. Selecting it is still
            // useful, but there is no terminal to create until one is added.
            if let project {
                pendingTerminalOpenRequest = nil
                publishNavigationIfChanged(
                    WarrenDesktopNavigationReducer.reduce(
                        navigation,
                        action: .selectProject(project.id),
                        in: projection
                    )
                )
                return
            }
            failResourceOpenRequest(resource: "workspace", selector: request.workspace ?? "")
            return
        }

        pendingTerminalOpenRequest = nil
        publishNavigationIfChanged(
            WarrenDesktopNavigationReducer.reduce(
                navigation,
                action: .selectWorkspace(workspace.id),
                in: projection
            )
        )
        if projection.tabs(in: workspace.id).isEmpty {
            createSession(workspaceID: workspace.id, request: .shell)
        } else {
            Task { await presentSelectedSession(activatingInput: true) }
        }
    }

    func failResourceOpenRequest(resource: String, selector: String) {
        pendingTerminalOpenRequest = nil
        let target = selector.isEmpty ? resource : "\(resource) ‘\(selector)’"
        present(NSError(domain: "WarrenRemote", code: 31, userInfo: [
            NSLocalizedDescriptionKey: "The Warren link target \(target) does not exist or is ambiguous.",
        ]))
    }

    func resolveSelector<Value>(
        _ selector: String,
        in values: [Value],
        name: (Value) -> String,
        id: (Value) -> String
    ) -> Value? {
        let normalized = selector.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = values.filter { value in
            id(value).caseInsensitiveCompare(normalized) == .orderedSame
                || name(value).caseInsensitiveCompare(normalized) == .orderedSame
        }
        guard matches.count == 1 else { return nil }
        return matches[0]
    }

    func finishCreatingSession(in workspaceID: WorkspaceID) {
        guard creatingSessionWorkspaceIDs.contains(workspaceID) else { return }
        creatingSessionWorkspaceIDs.remove(workspaceID)
    }

    func addProject(_ folder: URL) async {
        guard let wire else { return }
        do {
            _ = try await wire.request("project.add", params: [
                "path": folder.path,
                "name": folder.lastPathComponent,
            ])
            try await refreshRoster(using: wire)
        } catch {
            present(error)
        }
    }

    @discardableResult
    func openDirectoryWorkspace(_ folder: URL, name: String? = nil) async -> WorkspaceID? {
        guard let wire else { return nil }
        do {
            var params = ["path": folder.path]
            if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                params["name"] = name
            }
            let data = try await wire.request("workspace.create", params: params)
            let createdID: WorkspaceID?
            if let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
               let rawID = object["id"] as? String {
                createdID = WorkspaceID(uuidString: rawID)
            } else {
                createdID = nil
            }
            try await refreshRoster(using: wire)
            return createdID
        } catch {
            present(error)
            return nil
        }
    }

    func previewSupersetImport() async throws -> SupersetImportPreview {
        try await SupersetCLIImportSource().preview()
    }

    func commitSupersetImport(_ preview: SupersetImportPreview) async {
        guard let wire else { return }
        do {
            for project in preview.projects where project.status == .ready {
                let id: String
                do {
                    let data = try await wire.request("project.add", params: [
                        "path": project.repositoryPath,
                        "name": project.name,
                    ])
                    guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                          let createdID = object["id"] as? String else { continue }
                    id = createdID
                } catch {
                    // The user may have added this project just before importing.
                    // The local projection can still be one roster tick behind,
                    // so ask the daemon for an authoritative snapshot instead of
                    // treating its duplicate-path response as a fatal import error.
                    try await refreshRoster(using: wire)
                    guard let existing = findProject(path: project.repositoryPath) else {
                        throw error
                    }
                    id = existing.id
                }
                // project.add may have imported every Git worktree when the
                // host setting is enabled. Refresh before issuing explicit
                // workspace.create requests so this manual import remains
                // idempotent across both settings modes.
                try await refreshRoster(using: wire)
                for workspace in project.workspaces where workspace.status == .ready {
                    if normalizedPath(workspace.path) == normalizedPath(project.repositoryPath) {
                        continue
                    }
                    if hasWorkspace(path: workspace.path, projectID: id) {
                        continue
                    }
                    _ = try await wire.request("workspace.create", params: [
                        "project": id,
                        "branch": workspace.branch ?? "main",
                        "name": workspace.name,
                        "path": workspace.path,
                    ])
                }
            }
            try await refreshRoster(using: wire)
        } catch {
            present(error)
        }
    }

    func refreshRoster(using wire: WarrenRemoteClient) async throws {
        let generation = rosterApplicationGeneration
        let data = try await wire.request("roster")
        let roster = try JSONDecoder().decode(RemoteRoster.self, from: data)
        // A refresh may race with a stream roster or another refresh. Only
        // apply a response if this wire is still active and no newer roster
        // has already been applied while the request was in flight.
        guard self.wire === wire,
              Self.shouldApplyRoster(
                  startedAt: generation,
                  currentGeneration: rosterApplicationGeneration
              ) else { return }
        guard Self.shouldApplyRoster(roster, after: currentRoster) else {
            clearMaintenance()
            cancelTransientConnectionIssue()
            return
        }
        currentRoster = roster
        apply(roster)
    }

    func refreshRosterAfterDeltaMismatch(using wire: WarrenRemoteClient) async {
        do {
            try await refreshRoster(using: wire)
        } catch {
            present(error)
        }
    }

    func findProject(path: String) -> (id: String, path: String)? {
        guard let project = currentRoster?.projects.first(where: {
            normalizedPath($0.path) == normalizedPath(path)
        }) else { return nil }
        return (project.id, project.path)
    }

    func hasWorkspace(path: String, projectID: String) -> Bool {
        currentRoster?.workspaces.contains(where: {
            $0.project == projectID && normalizedPath($0.path) == normalizedPath(path)
        }) == true
    }

    func normalizedPath(_ path: String) -> String {
        URL(fileURLWithPath: path)
            .standardizedFileURL
            .resolvingSymlinksInPath()
            .path
    }

    func deleteProject(_ id: ProjectID) {
        guard let wire,
              let group = projection.groups.first(where: { $0.project.id == id }),
              !group.workspaces.contains(where: { deletingWorkspaceIDs.contains($0.id) }),
              deletingProjectIDs.insert(id).inserted else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("project.remove", params: [
                    "id": id.description,
                    "force": "true",
                ])
            } catch {
                guard let self else { return }
                if Self.isRemoteRequestOutcomeUnknown(error) {
                    if self.wire === wire {
                        self.ensureDeletionReconciliation(using: wire)
                    }
                } else {
                    self.deletingProjectIDs.remove(id)
                    if self.wire === wire {
                        self.present(error)
                    }
                }
                return
            }
            // Keep the row busy until an authoritative roster confirms that
            // the project is gone. The helper also retries when the refresh
            // itself times out.
            guard let self, self.wire === wire else { return }
            self.ensureDeletionReconciliation(using: wire)
        }
    }

    func deleteWorkspace(_ id: WorkspaceID, removeLocalWorktree: Bool) {
        guard let wire,
              let workspace = projection.workspace(id: id),
              workspace.projectID.map({ !deletingProjectIDs.contains($0) }) ?? true,
              deletingWorkspaceIDs.insert(id).inserted else { return }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("workspace.remove", params: [
                    "id": id.description,
                    "force": "true",
                    "remove_worktree": String(removeLocalWorktree),
                ])
            } catch {
                guard let self else { return }
                if Self.isRemoteRequestOutcomeUnknown(error) {
                    if self.wire === wire {
                        self.ensureDeletionReconciliation(using: wire)
                    }
                } else {
                    self.deletingWorkspaceIDs.remove(id)
                    if self.wire === wire {
                        self.present(error)
                    }
                }
                return
            }
            // Keep the row busy until an authoritative roster confirms that
            // the workspace is gone. The helper also retries when the refresh
            // itself times out.
            guard let self, self.wire === wire else { return }
            self.ensureDeletionReconciliation(using: wire)
        }
    }

    func closeSession(_ id: TerminalSessionID) {
        detachSessionBeingClosed(id)
        request("session.delete", params: ["id": id.description]) { [weak self] error in
            guard let self else { return }
            if Self.isSessionAlreadyClosed(error, sessionID: id) {
                // The tab may already have been closed by a previous action or
                // another client before its roster update arrived. A stale
                // close is a successful no-op, matching the local model's
                // closeTabIfPresent behavior; it must not create a notice.
                Task { await self.refreshRosterIfConnected() }
            } else {
                self.present(error)
            }
        }
    }

    func moveSession(
        _ id: TerminalSessionID,
        to destination: WarrenDesktopSessionMoveDestination
    ) {
        guard let wire else { return }
        let wasSelected = navigation.selectedTabID == Self.tabID(id)
        var params = ["id": id.description]
        switch destination {
        case .workspace(let workspaceID):
            params["workspace"] = workspaceID.description
        }
        Task { @MainActor [weak self] in
            do {
                _ = try await wire.request("session.move", params: params)
                guard let self else { return }
                try await self.refreshRoster(using: wire)
                guard wasSelected else { return }
                // The roster has already moved the tab into the destination
                // context; selecting the same tab now transfers navigation
                // (sidebar selection and active tab) with the UI.
                self.publishNavigationIfChanged(
                    WarrenDesktopNavigationReducer.reduce(
                        self.navigation,
                        action: .selectTab(Self.tabID(id)),
                        in: self.projection
                    )
                )
                await self.presentSelectedSession()
            } catch {
                self?.present(error)
            }
        }
    }

    /// Releases the local attachment as soon as a session is being closed.
    ///
    /// SwiftUI can demote the terminal view while the delete request is still
    /// in flight, which makes the host call `blur` for the same session. If the
    /// daemon has already removed the session by then, that stale focus request
    /// fails with "no attached session" and would create a notice during
    /// normal tab churn. Clearing attachment state first
    /// keeps the blur, attach, resize, and focus paths inert for the closed
    /// session; the roster still owns the durable cleanup.
    func detachSessionBeingClosed(_ id: TerminalSessionID) {
        guard selectedSessionID == id else { return }
        attachingSessionID = nil
        selectedSessionID = nil
        attachedSessionID = nil
        focusedSessionID = nil
        pendingFocusSessionID = nil
        pendingFocusSize = nil
        pendingFocusResizeSize = nil
        focusClaimInFlight = false
        focusClaimGeneration += 1
        attachGeneration &+= 1
        inputRouter.discard(for: id)
        cancelResizeRequests()
        focusTask?.cancel()
        focusTask = nil
    }

    func refreshRosterIfConnected() async {
        guard let wire else { return }
        try? await refreshRoster(using: wire)
    }

    func clearDeletionState() {
        stopDeletionReconciliation()
        deletingProjectIDs.removeAll()
        deletingWorkspaceIDs.removeAll()
    }

    func stopDeletionReconciliation() {
        deletionReconciliationTask?.cancel()
        deletionReconciliationTask = nil
        deletionReconciliationWire = nil
    }

    var hasPendingDeletion: Bool {
        !deletingProjectIDs.isEmpty || !deletingWorkspaceIDs.isEmpty
    }

    func ensureDeletionReconciliation(using wire: WarrenRemoteClient) {
        guard self.wire === wire, hasPendingDeletion else { return }
        if deletionReconciliationWire === wire, deletionReconciliationTask != nil {
            return
        }
        deletionReconciliationTask?.cancel()
        deletionReconciliationWire = wire
        deletionReconciliationTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.reconcilePendingDeletions(using: wire)
            guard self.deletionReconciliationWire === wire else { return }
            self.deletionReconciliationTask = nil
            self.deletionReconciliationWire = nil
        }
    }

    func reconcilePendingDeletions(using wire: WarrenRemoteClient) async {
        let deadline = ContinuousClock.now.advanced(by: Self.deletionReconciliationTimeout)
        var delayMilliseconds = 500
        while !Task.isCancelled,
              self.wire === wire,
              hasPendingDeletion {
            guard ContinuousClock.now < deadline else {
                deletingProjectIDs.removeAll()
                deletingWorkspaceIDs.removeAll()
                present(NSError(domain: "WarrenRemote", code: 14, userInfo: [
                    NSLocalizedDescriptionKey:
                        "Deletion did not finish within 30 seconds. Refresh the roster and try again.",
                ]))
                return
            }
            do {
                try await refreshRoster(using: wire)
            } catch is CancellationError {
                return
            } catch {
                // A timeout here does not prove that the deletion failed. Keep
                // the row unavailable and retry the read-only reconciliation.
            }
            guard !Task.isCancelled,
                  self.wire === wire,
                  hasPendingDeletion else { return }
            try? await Task.sleep(for: .milliseconds(delayMilliseconds))
            delayMilliseconds = min(delayMilliseconds * 2, 15_000)
        }
    }

    nonisolated static func isSessionAlreadyClosed(
        _ error: Error,
        sessionID: TerminalSessionID
    ) -> Bool {
        let nsError = error as NSError
        return nsError.domain == "WarrenRemote"
            && nsError.code == 1
            && nsError.localizedDescription == "session not found: \(sessionID)"
    }

    nonisolated static func reconcileDeletionIDs<T: Hashable>(
        _ pending: Set<T>,
        against live: Set<T>
    ) -> Set<T> {
        pending.intersection(live)
    }

    nonisolated static func shouldApplyRoster(
        startedAt generation: UInt64,
        currentGeneration: UInt64
    ) -> Bool {
        generation == currentGeneration
    }

    nonisolated static func isRemoteRequestOutcomeUnknown(_ error: Error) -> Bool {
        isTransportFailure(error as NSError)
    }

    nonisolated static func isTransportFailure(_ error: NSError) -> Bool {
        if error.domain == NSPOSIXErrorDomain {
            // URLSession occasionally surfaces a dropped WebSocket as a raw
            // POSIX error instead of an NSURLError. These are all expected
            // while the daemon is restarting or the client is reconnecting.
            switch error.code {
            case 32, 50, 51, 54, 57, 60, 61, 65:
                return true
            default:
                break
            }
        }
        switch URLError.Code(rawValue: error.code) {
        case .cancelled,
             .cannotConnectToHost,
             .cannotFindHost,
             .dnsLookupFailed,
             .networkConnectionLost,
             .notConnectedToInternet,
             .resourceUnavailable,
             .secureConnectionFailed,
             .timedOut:
            return true
        default:
            guard let underlying = error.userInfo[NSUnderlyingErrorKey] as? NSError else {
                return false
            }
            return isTransportFailure(underlying)
        }
    }

    func setProjectAutoImportGitWorktrees(_ projectID: ProjectID, enabled: Bool) {
        request("project.autoImportGitWorktrees", params: [
            "project": projectID.description,
            "enabled": enabled ? "true" : "false",
        ])
    }

    func setProjectSetupScript(_ projectID: ProjectID, script: String) {
        request("project.setupScript", params: [
            "project": projectID.description,
            "script": script.trimmingCharacters(in: .whitespacesAndNewlines),
        ])
    }

    func listProjectWorktrees(_ projectID: ProjectID) async throws -> [WarrenDesktopWorktreeCandidate] {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        let data = try await wire.request("project.worktrees", params: ["project": projectID.description])
        let values = try JSONDecoder().decode([RemoteRoster.WorktreeCandidate].self, from: data)
        return values.compactMap { value in
            guard let workspaceID = value.workspace.flatMap(WorkspaceID.init(uuidString:)) else {
                return WarrenDesktopWorktreeCandidate(
                    path: value.path,
                    name: value.name,
                    branch: value.branch,
                    locked: value.locked ?? false,
                    imported: value.imported,
                    workspaceID: nil
                )
            }
            return WarrenDesktopWorktreeCandidate(
                path: value.path,
                name: value.name,
                branch: value.branch,
                locked: value.locked ?? false,
                imported: value.imported,
                workspaceID: workspaceID
            )
        }
    }

    func importProjectWorktrees(_ projectID: ProjectID, paths: [String]) async throws {
        guard let wire else { throw URLError(.notConnectedToInternet) }
        let data = try JSONSerialization.data(withJSONObject: paths, options: [])
        guard let encoded = String(data: data, encoding: .utf8) else {
            throw NSError(domain: "WarrenRemote", code: 20, userInfo: [
                NSLocalizedDescriptionKey: "Unable to encode worktree selection.",
            ])
        }
        _ = try await wire.request("project.worktrees.import", params: [
            "project": projectID.description,
            "paths": encoded,
        ])
        try await refreshRoster(using: wire)
    }

    /// The one field a create answer is read for.
    ///
    /// `session.create` answers with the durable Session and
    /// `browser.session.create` answers with the live browser projection, so the
    /// two shapes differ. The new Session's ID is all either caller needs to
    /// select the tab it just made.
    struct CreatedSession: Decodable {
        let id: String
    }

    /// The Host call that creates one Session in a scope.
    ///
    /// A browser Session owns a Chromium instead of a PTY, so the Host refuses
    /// `kind = "browser"` on `session.create` and creates it through
    /// `browser.session.create` — which takes no command, because the Host
    /// launches the browser itself rather than typing anything into a shell.
    static func createSessionCall(
        workspaceID: String,
        request launch: TerminalSessionLaunchRequest
    ) -> (method: String, params: [String: String]) {
        // Only an explicit user-chosen name becomes the session title. Built-in
        // preset launches leave it nil so the Host keeps the custom-title slot
        // free for automatic AI title generation.
        var params: [String: String] = ["workspace": workspaceID]
        if let title = launch.title {
            params["title"] = title
        }
        guard launch.kind != .browser else {
            return ("browser.session.create", params)
        }
        params["kind"] = launch.kind.rawValue
        if let handler = launch.agentHandler {
            // The Host resolves the provider's ACP server; a terminal launch
            // command would be meaningless here.
            params["agentHandler"] = handler
            return ("session.create", params)
        }
        params["command"] = launch.command ?? ""
        return ("session.create", params)
    }

}
