import Foundation
import AppKit
import GhosttyAdapter
import WarrenDesignSystem
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    func updateTerminalFont(_ preference: TerminalFontPreference) {
        guard preference != terminalFont else { return }
        terminalFont = preference
        surfaceManager.apply(font: preference)
    }

    func updateTerminalBackgroundOpacity(_ opacity: Double) {
        guard opacity != terminalBackgroundOpacity else { return }
        terminalBackgroundOpacity = opacity
        surfaceManager.apply(backgroundOpacity: opacity)
    }

    func perform(_ action: WarrenDesktopAction) {
        TerminalDiagnostics.log("action", [
            "action": String(String(describing: action).prefix(160)),
        ])
        publishNavigationIfChanged(
            WarrenDesktopNavigationReducer.reduce(navigation, action: action, in: projection)
        )
        switch action {
        case .selectProject, .selectWorkspace, .openWorkspace, .selectTab, .restoreNavigation:
            // Every one of these is the user entering a Session or the
            // Workspace that holds it, including the Settings window closing
            // on to the Session it was opened over.
            Task { await presentSelectedSession(activatingInput: true) }
        case .openSession(let id):
            selectSession(id)
        case .deleteSession(let id):
            closeSession(id)
        case .clearSelectedTab:
            // Nothing is attached, so nothing needs presenting. The Sessions
            // stay running on the Host; only this client stopped showing one.
            break
        case .launchSession(let workspaceID, let launch):
            createSession(workspaceID: workspaceID, request: launch)
        case .handoff(let request):
            handoff(request)
        case .copyHandoffBrief(let sessionID, let mode):
            copyHandoffBrief(sessionID, mode: mode)
        case .addProject:
            present(NSError(domain: "WarrenRemote", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Remote projects must use remote paths. "
                    + "Run `warren --endpoint <server> project add /path`.",
            ]))
        case .openFolder:
            present(NSError(domain: "WarrenRemote", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Remote folders must use remote paths. "
                    + "Run `warren --endpoint <server> workspace create --path /path`.",
            ]))
        case .renameProject(let id, let name):
            request("project.rename", params: ["id": id.description, "name": name])
        case .renameTask(let id, let name):
            request("task.rename", params: ["id": id.description, "name": name])
        case .renameWorkspace(let id, let name):
            request("workspace.rename", params: ["id": id.description, "name": name])
        case .attachWorkspaceToTask(let taskID, let workspaceID):
            request("task.attach", params: [
                "id": taskID.description,
                "workspace": workspaceID.description,
            ])
        case .detachWorkspaceFromTask(let taskID, let workspaceID):
            request("task.detach", params: [
                "id": taskID.description,
                "workspace": workspaceID.description,
            ])
        case .deleteTask(let id):
            request("task.remove", params: ["id": id.description])
        case .deleteProject(let id):
            deleteProject(id)
        case .deleteWorkspace(let id, let removeLocalWorktree):
            deleteWorkspace(id, removeLocalWorktree: removeLocalWorktree)
        case .renameSession(let id, let title):
            request("session.rename", params: ["id": id.description, "title": title])
        case .regenerateSessionTitle(let id):
            // The Host writes the name as a rename, so the new title arrives
            // with the roster; only a failure has anything to say here.
            request("session.title.regenerate", params: ["id": id.description])
        case .setTaskPinned(let id, let pinned):
            request("task.pin", params: ["id": id.description, "pinned": String(pinned)])
        case .setProjectPinned(let id, let pinned):
            request("project.pin", params: ["id": id.description, "pinned": String(pinned)])
        case .setWorkspacePinned(let id, let pinned):
            request("workspace.pin", params: ["id": id.description, "pinned": String(pinned)])
        case .setSessionPinned(let id, let pinned):
            request("session.pin", params: ["id": id.description, "pinned": String(pinned)])
        case .dismissActivity(let id, let expectedActivity):
            // Records that the notice was read rather than erasing the status.
            // Nil-ing the status also dropped `agentStatus`, which made a shell
            // the Host had promoted to an Agent read as a plain shell again —
            // tolerable for a rarely-used menu item, wrong now that visiting a
            // row does this.
            guard let session = projection.session(id: id),
                  WarrenActivityDismissal.canDismiss(
                      candidate: session.activity,
                      expected: expectedActivity
                  ) else { return }
            acknowledgeActivity(for: session)
        case .moveProject(let projectID, let before):
            guard !deletingProjectIDs.contains(projectID),
                  let group = projection.groups.first(where: { $0.project.id == projectID }),
                  !group.workspaces.contains(where: { deletingWorkspaceIDs.contains($0.id) })
            else { return }
            var params = ["id": projectID.description]
            if let before { params["before"] = before.description }
            request("project.move", params: params)
        case .moveWorkspace(let workspaceID, let before):
            guard let workspace = projection.workspace(id: workspaceID),
                  !deletingWorkspaceIDs.contains(workspaceID)
            else { return }
            if let projectID = workspace.projectID {
                guard let group = projection.groups.first(where: { $0.project.id == projectID }),
                      !deletingProjectIDs.contains(projectID),
                      !group.workspaces.contains(where: { deletingWorkspaceIDs.contains($0.id) })
                else { return }
            } else {
                guard !projection.standaloneWorkspaces.contains(where: { deletingWorkspaceIDs.contains($0.id) })
                else { return }
            }
            var params = ["id": workspaceID.description]
            if let before { params["before"] = before.description }
            request("workspace.move", params: params)
        case .moveTab(let tabID, let before):
            moveTab(tabID, before: before)
        case .moveSession(let id, let destination):
            moveSession(id, to: destination)
        case .importSuperset, .requestNewWorkspace, .requestProjectWorktreeImport,
             .requestProjectSetupScript,
             .setProjectAutoImportGitWorktrees, .requestNewSession,
             .toggleSidebar, .openNotifications:
            break
        }
    }

    func resize(
        sessionID: TerminalSessionID,
        columns: Int,
        rows: Int
    ) {
        // A surface reports a grid whenever Ghostty recomputes metrics,
        // including the default surface it is created with before the view has
        // driven a real size. That report arrives asynchronously, so by now the
        // view already matches its pane and only a grid comparison can tell it
        // apart from a real resize. Forwarding it would reflow the running
        // program at the wrong width, which reads as a history replay.
        guard surfaceManager.acceptsReportedGrid(
            sessionID,
            columns: columns,
            rows: rows
        ) else { return }
        guard let size = TerminalSize(columns: columns, rows: rows) else { return }
        requestViewportSize(sessionID: sessionID, size: size)
    }

    /// Asks the Host to size a Session's PTY for its pane.
    func requestViewportSize(sessionID: TerminalSessionID, size: TerminalSize) {
        let columns = size.columns
        let rows = size.rows
        // The selected pane's size belongs to its focus claim while that claim
        // is being established. Routing it through the viewport-only path
        // would race the attach and can queue a bare `session.resize` ahead of
        // `session.subscribe` on the daemon's reader. Only a real sibling pane
        // — never the pane that is about to own focus — uses that path.
        let focusPending = focusClaimInFlight
            || pendingFocusSessionID == sessionID
            || attachedSessionID != sessionID
        if sessionID == selectedSessionID,
           focusedSessionID == sessionID || focusPending {
            resize(columns: columns, rows: rows)
        } else {
            resizePassive(sessionID: sessionID, columns: columns, rows: rows)
        }
    }

    /// Sizes a visible pane that does not own the keyboard lease.
    ///
    /// A split pane has to follow its own viewport even while another pane
    /// holds the input lease. The daemon arbitrates the shared runtime size
    /// independently of input control, so this is safe to send; it is ignored
    /// when another client currently owns the size. A pane must already be
    /// subscribed: a resize before `session.subscribe` is either rejected or
    /// queued ahead of the attach, which is how a slow PTY resize used to leave
    /// the terminal black.
    func resizePassive(
        sessionID: TerminalSessionID,
        columns: Int,
        rows: Int
    ) {
        guard visibleSessionIDs.contains(sessionID),
              outputSubscriptions.contains(sessionID),
              focusedSessionID != sessionID,
              let size = TerminalSize(columns: columns, rows: rows) else { return }
        var buffer = passiveResizeBuffers[sessionID] ?? WarrenResizeRequestBuffer()
        let shouldStart = buffer.offer(size)
        passiveResizeBuffers[sessionID] = buffer
        guard shouldStart, passiveResizeTasks[sessionID] == nil else { return }
        passiveResizeTasks[sessionID] = Task { @MainActor [weak self] in
            await self?.drainPassiveResizeRequests(sessionID: sessionID)
        }
    }

    func drainPassiveResizeRequests(sessionID: TerminalSessionID) async {
        defer { passiveResizeTasks[sessionID] = nil }
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .milliseconds(24))
            } catch {
                return
            }
            guard var buffer = passiveResizeBuffers[sessionID],
                  let size = buffer.take(),
                  let wire,
                  visibleSessionIDs.contains(sessionID),
                  outputSubscriptions.contains(sessionID),
                  focusedSessionID != sessionID else {
                return
            }
            buffer.markSent(size)
            passiveResizeBuffers[sessionID] = buffer
            TerminalDiagnostics.log("resize_request", [
                "session": sessionID.description,
                "cols": String(size.columns),
                "rows": String(size.rows),
            ])
            do {
                _ = try await wire.resize(
                    sessionID: sessionID.description,
                    size: size
                )
            } catch is CancellationError {
                return
            } catch {
                // A passive pane's viewport is best-effort: another client may
                // own the shared size, and a failed background resize must not
                // surface as a terminal error over the selected pane.
                return
            }
        }
    }

    func cancelPassiveResizeRequests() {
        for task in passiveResizeTasks.values {
            task.cancel()
        }
        passiveResizeTasks.removeAll()
        passiveResizeBuffers.removeAll()
    }

    func resize(columns: Int, rows: Int) {
        guard let sessionID = selectedSessionID else { return }
        guard let size = TerminalSize(columns: columns, rows: rows) else { return }
        guard attachedSessionID == sessionID, focusedSessionID == sessionID else {
            // The selected pane's size belongs to its focus claim. The very
            // first Ghostty metric can arrive before the attach and while the
            // claim is still in flight, so remember the latest size and let
            // `sendFocus` carry it once ownership is confirmed; sending a bare
            // `session.resize` here would race the attach and can block the
            // daemon's reader behind a slow PTY resize.
            if attachedSessionID != sessionID
                || focusClaimInFlight
                || pendingFocusSessionID == sessionID {
                pendingFocusResizeSize = size
            }
            return
        }
        pendingFocusResizeSize = nil
        guard resizeBuffer.offer(size) else { return }
        guard resizeTask == nil else { return }
        resizeTask = Task { @MainActor [weak self] in
            await self?.drainResizeRequests()
        }
    }

    func drainResizeRequests() async {
        defer { resizeTask = nil }
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: .milliseconds(24))
            } catch {
                return
            }

            guard let size = resizeBuffer.take(),
                  let wire,
                  let sessionID = selectedSessionID,
                  attachedSessionID == sessionID,
                  focusedSessionID == sessionID else {
                return
            }
            resizeBuffer.markSent(size)
            TerminalDiagnostics.log("resize_request", [
                "session": sessionID.description,
                "cols": String(size.columns),
                "rows": String(size.rows),
            ])
            do {
                _ = try await wire.resize(
                    sessionID: sessionID.description,
                    size: size
                )
            } catch {
                guard !Task.isCancelled,
                      selectedSessionID == sessionID,
                      attachedSessionID == sessionID,
                      focusedSessionID == sessionID else { return }
                present(error)
                return
            }
        }
    }

    func cancelResizeRequests() {
        resizeTask?.cancel()
        resizeTask = nil
        resizeBuffer.reset()
    }

    func focus(sessionID: TerminalSessionID, size: TerminalSize?) {
        guard selectedSessionID == sessionID else { return }
        let measuredSize = size ?? surfaceManager.viewportGrid(for: sessionID)
        guard attachedSessionID == sessionID else {
            pendingFocusSessionID = sessionID
            pendingFocusSize = measuredSize
            return
        }
        sendFocus(
            sessionID: sessionID,
            focused: true,
            size: measuredSize,
            reason: "surfaceFocus"
        )
    }

    /// Reports that the keyboard moved to a surface in this window that is not a
    /// terminal — today the embedded editor region.
    ///
    /// The surface manager reports blur when a pane is parked or its host goes
    /// away, neither of which happens here: the pane stays mounted and attached,
    /// only the keyboard left. Without this the Session is still told it has
    /// focus, so a program that tracks focus keeps drawing an active cursor
    /// while the user types into a document.
    ///
    /// Focus returns on its own. Clicking back into the terminal makes it first
    /// responder, and the manager reports that as a focus claim.
    func relinquishTerminalFocus() {
        guard let sessionID = selectedSessionID else { return }
        blur(sessionID: sessionID)
    }

    func blur(sessionID: TerminalSessionID) {
        // TerminalSurfaceManager reports blur for every pane that is parked
        // or whose host disappears. In a split window a passive sibling must
        // not cancel the selected pane's resize buffer or invalidate its
        // focus-claim generation; those pieces of state belong exclusively
        // to the selected control target.
        guard selectedSessionID == sessionID else {
            if pendingFocusSessionID == sessionID {
                pendingFocusSessionID = nil
                pendingFocusSize = nil
            }
            return
        }
        pendingFocusSessionID = nil
        pendingFocusSize = nil
        pendingFocusResizeSize = nil
        cancelResizeRequests()
        focusClaimInFlight = false
        focusClaimGeneration += 1
        focusTask?.cancel()
        focusedSessionID = nil
        guard attachedSessionID == sessionID else { return }
        sendFocus(sessionID: sessionID, focused: false, size: nil, reason: "surfaceBlur")
    }

    /// Sends the keyboard focus this pane holds to the daemon.
    ///
    /// A terminal application sees these as focus-in/focus-out, and a
    /// full-screen TUI is entitled to repaint its whole interface for one — pi
    /// does, which is why a repaint nobody asked for has to be attributable to a
    /// focus change before it is blamed on rendering. `reason` names the path
    /// that decided the pane holds focus.
    func sendFocus(
        sessionID: TerminalSessionID,
        focused: Bool,
        size: TerminalSize?,
        reason: String
    ) {
        guard let wire,
              selectedSessionID == sessionID,
              attachedSessionID == sessionID else {
            // The report never left. The pane may own the keyboard, but the
            // Host was told nothing, so the latch must not stay closed.
            if focused {
                surfaceManager.noteFocusReportOutcome(sessionID, accepted: false)
            }
            return
        }
        let sizeLabel = focused
            ? size.map { "\($0.columns)x\($0.rows)" } ?? "nil"
            : "nil"
        TerminalDiagnostics.log("terminal_focus_send", [
            "session": sessionID.description,
            "focused": focused ? "true" : "false",
            "size": sizeLabel,
            "reason": reason,
        ])
        focusTask?.cancel()
        focusClaimGeneration += 1
        let generation = focusClaimGeneration
        focusClaimInFlight = focused
        focusTask = Task { @MainActor [weak self, generation] in
            guard let self else { return }
            do {
                // A passive subscription does not populate the daemon's
                // legacy attached pointer. Always include the target session
                // when promoting or releasing its control lease.
                let result = try await wire.focus(
                    sessionID: sessionID.description,
                    focused: focused,
                    size: focused ? size : nil
                )
                guard self.focusClaimGeneration == generation,
                      self.selectedSessionID == sessionID,
                      self.attachedSessionID == sessionID else { return }
                TerminalDiagnostics.log("terminal_focus_sent", [
                    "session": sessionID.description,
                    "focused": focused ? "true" : "false",
                    "reason": reason,
                    "accepted": result.focused ? "true" : "false",
                ])
                self.focusClaimInFlight = false
                if focused {
                    // Only the Host's answer closes the latch. AppKit gave the
                    // pane the keyboard; the Host decides whether a keystroke
                    // is accepted from this client.
                    self.surfaceManager.noteFocusReportOutcome(
                        sessionID,
                        accepted: result.focused
                    )
                    self.focusedSessionID = result.focused ? sessionID : nil
                    if let pending = self.pendingFocusResizeSize {
                        self.pendingFocusResizeSize = nil
                        self.resize(columns: pending.columns, rows: pending.rows)
                    }
                } else if self.focusedSessionID == sessionID {
                    self.focusedSessionID = nil
                }
            } catch is CancellationError {
                // A newer report owns the latch and will record its own answer.
                return
            } catch {
                guard self.focusClaimGeneration == generation,
                      self.selectedSessionID == sessionID,
                      self.attachedSessionID == sessionID else { return }
                self.focusClaimInFlight = false
                if focused {
                    self.surfaceManager.noteFocusReportOutcome(sessionID, accepted: false)
                }
                self.present(error)
            }
        }
    }

    func report(_ error: Error) { present(error) }

    /// Writes one local arrangement back to the Host.
    ///
    /// The Host owns the shape, so this is a request rather than a store: a
    /// scope the Host has no group for is created around the tree's first
    /// Session, and every later edit is one tree replacement under the revision
    /// the roster reported. A rejected edit is not fatal: the roster's answer
    /// replaces the optimistic local value on the next update.
    func commitPaneTree(
        owner: WarrenDesktopPaneOwner,
        tree: PaneNode,
        target: WarrenDesktopPaneGroupTarget
    ) {
        guard let wire else { return }
        guard let workspaceID = owner.workspaceID?.description else { return }
        Task { @MainActor [weak self, wire] in
            guard let self, self.wire === wire else { return }
            // A Host that does not advertise the capability owns no
            // arrangements, so a write would be an unknown method rather than a
            // rejected tree. The read side needs no gate: an old Host has no
            // groups to project, and the scope renders its selected Tab alone.
            guard await wire.supportsCapability("pane-groups-v1") else {
                TerminalDiagnostics.log("pane_update_skipped", ["reason": "noCapability"])
                return
            }
            do {
                let groupID: String
                let revision: UInt64
                switch target {
                case .group(let id):
                    // A scope can hold several arrangements, so the window names
                    // the one it renders. Reaching for the scope's first group
                    // here would edit an arrangement that is not on screen.
                    guard let existing = self.projection.paneGroups.first(where: { $0.id == id }) else {
                        TerminalDiagnostics.log("pane_update_skipped", ["reason": "groupGone"])
                        await self.refreshRosterAfterDeltaMismatch(using: wire)
                        return
                    }
                    groupID = existing.id.description
                    revision = existing.revision
                case .newGroup:
                    // A new arrangement is opened around the tree's first
                    // Session, then given its full shape in one follow-up write
                    // under the revision create returned. Naming the revision
                    // here keeps the two writes off each other's CAS token,
                    // which two updates of one group could not do.
                    guard let sessionID = tree.sessionIDs.first else { return }
                    TerminalDiagnostics.log("pane_group_create", ["panes": String(tree.paneCount)])
                    let params: [String: Any] = [
                        "session": sessionID.description,
                        "workspace": workspaceID,
                    ]
                    let created: RemoteRoster.PaneGroup = try await wire.request(
                        "pane-group.create",
                        jsonParams: params,
                        decoding: RemoteRoster.PaneGroup.self
                    )
                    groupID = created.id
                    revision = created.revision ?? 0
                }
                let encoded = try JSONEncoder().encode(tree)
                let treeObject = try JSONSerialization.jsonObject(with: encoded)
                _ = try await wire.request(
                    "pane-group.update",
                    jsonParams: [
                        "id": groupID,
                        "tree": treeObject,
                        "expectedRevision": revision,
                    ]
                )
                TerminalDiagnostics.log("pane_update_accepted", [
                    "group": String(groupID.prefix(8)),
                    "expectedRevision": String(revision),
                    "panes": String(tree.paneCount),
                ])
                // The mutation is accepted, so the next roster delta carries the
                // Host's version of the tree. Nothing is cached locally.
            } catch {
                // A rejected write was invisible before this: the roster simply
                // kept the old arrangement and the split read as a no-op.
                TerminalDiagnostics.log("pane_update_rejected", [
                    "panes": String(tree.paneCount),
                    "error": String(error.localizedDescription.prefix(200)),
                ])
                // A revision conflict means another client shaped the same
                // arrangement first. Re-reading the roster is the whole
                // recovery: the Host's version is already authoritative.
                await self.refreshRosterAfterDeltaMismatch(using: wire)
            }
        }
    }

    func reportActiveScreenSessions(_ sessions: Set<TerminalSessionID>) {
        // The Desktop callback intentionally exposes a Set, so sort before
        // sending it to keep `session.current` and CLI output stable across
        // Swift hash-seed changes.
        let joined = sessions
            .sorted { $0.description < $1.description }
            .map(\.rawValue.uuidString)
            .joined(separator: ",")
        lastReportedScreenSessions = sessions
        guard let wire else { return }
        sendScreenReport(sessions, joined: joined, using: wire)
    }

    func sendScreenReport(
        _ sessions: Set<TerminalSessionID>,
        using wire: WarrenRemoteClient
    ) {
        let joined = sessions
            .sorted { $0.description < $1.description }
            .map(\.rawValue.uuidString)
            .joined(separator: ",")
        sendScreenReport(sessions, joined: joined, using: wire)
    }

    func sendScreenReport(
        _ sessions: Set<TerminalSessionID>,
        joined: String,
        using wire: WarrenRemoteClient
    ) {
        Task { @MainActor [weak self, wire] in
            guard let self, self.wire === wire,
                  self.lastReportedScreenSessions == sessions else { return }
            do {
                _ = try await wire.request("screen.report", params: ["sessions": joined])
            } catch {
                // Background report; fail silently
            }
        }
    }

    func addNotice(
        title: String,
        message: String,
        detail: String? = nil,
        kind: WarrenDesktopNotice.Kind = .info
    ) {
        notices.insert(
            WarrenDesktopNotice(
                kind: kind,
                title: title,
                message: message,
                detail: detail
            ),
            at: 0
        )
        if notices.count > 50 {
            notices.removeLast(notices.count - 50)
        }
    }

    func markNoticeRead(_ id: WarrenDesktopNotice.ID) {
        guard let index = notices.firstIndex(where: { $0.id == id }) else { return }
        guard notices[index].isUnread else { return }
        notices[index].isUnread = false
    }

    func dismissNotice(_ id: WarrenDesktopNotice.ID) {
        notices.removeAll { $0.id == id }
    }

    nonisolated static func diagnosticText(
        error: Error,
        endpoint: String? = nil,
        selectedSessionID: TerminalSessionID? = nil,
        attachedSessionID: TerminalSessionID? = nil,
        focusedSessionID: TerminalSessionID? = nil,
        now: Date = Date()
    ) -> String {
        WarrenRemoteDiagnostics.text(
            error: error,
            endpoint: endpoint,
            selectedSessionID: selectedSessionID,
            attachedSessionID: attachedSessionID,
            focusedSessionID: focusedSessionID,
            now: now
        )
    }

    func request(
        _ method: String,
        params: [String: String] = [:],
        onError: (@MainActor (Error) -> Void)? = nil
    ) {
        guard let wire else {
            let error = NSError(
                domain: "WarrenRemote",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Not connected to the Warren daemon. Check the menu bar status and try again."]
            )
            if let onError {
                onError(error)
            } else {
                present(error)
            }
            return
        }
        Task { @MainActor [weak self] in
            do { _ = try await wire.request(method, params: params) }
            catch {
                if let onError {
                    onError(error)
                } else {
                    self?.present(error)
                }
            }
        }
    }
}
