import Foundation
import AppKit
import GhosttyAdapter
import WarrenDesktop
import WarrenDomain
import WarrenTransport

extension WarrenRemoteApplicationModel {
    /// Writes a rejected atomic snapshot next to the terminal diagnostics log.
    /// The daemon only serves the current terminal state, so without this file
    /// the exact failing bytes are unrecoverable after a reconnect re-captures
    /// a new boundary. Bounded so a failing session cannot fill the disk.
    func persistRejectedSnapshot(
        sessionID: TerminalSessionID,
        payload: Data
    ) {
        let directory = URL(
            fileURLWithPath: NSHomeDirectory()
                .appending("/Library/Logs/Warren/failed-snapshots")
        )
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let existing = try fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            ).filter {
                $0.lastPathComponent.hasSuffix(".bin")
            }
            if existing.count >= 10 {
                for file in existing.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
                .prefix(existing.count - 9) {
                    try? fm.removeItem(at: file)
                }
            }
            let name = "\(Int(Date().timeIntervalSince1970))-\(sessionID.description).bin"
            try payload.write(to: directory.appendingPathComponent(name), options: .atomic)
            TerminalDiagnostics.log("atomic_rejected_snapshot_dumped", [
                "session": sessionID.description,
                "bytes": String(payload.count),
                "file": name,
            ])
        } catch {
            TerminalDiagnostics.log("atomic_rejected_snapshot_dump_failed", [
                "session": sessionID.description,
                "error": String(describing: error),
            ])
        }
    }

    func failAtomicRecovery(
        sessionID: TerminalSessionID,
        reason: String,
        closeWire: Bool = false
    ) {
        TerminalDiagnostics.log("atomic_recovery_failed", [
            "session": sessionID.description,
            "reason": reason,
        ])
        clearAtomicRecoveryState(for: sessionID)
        installedAtomicStateAnchors.removeValue(forKey: sessionID)
        failedAtomicRecoverySessions.insert(sessionID)
        reconnectPreservedSessions.remove(sessionID)
        guard closeWire else { return }
        Task { [wire] in await wire?.stop() }
    }

    func scheduleAtomicRecoveryRetry(for sessionID: TerminalSessionID) {
        recoveryRetryTasks[sessionID]?.cancel()
        let generation = recoveryRetryGenerations[sessionID, default: 0] &+ 1
        recoveryRetryGenerations[sessionID] = generation
        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if self.recoveryRetryGenerations[sessionID] == generation {
                    self.recoveryRetryTasks.removeValue(forKey: sessionID)
                }
            }

            while !Task.isCancelled,
                  self.recoveryRetryGenerations[sessionID] == generation {
                guard let pending = self.pendingAtomicRecoveries[sessionID] else {
                    return
                }
                if self.surfaceManager.isActive(sessionID) {
                    // The selected surface follows the cold-attach path: fit
                    // the view and wait for full presentability before
                    // installing so the snapshot lands into a sized grid.
                    guard self.surfaceManager.prepareForRecovery(sessionID) else {
                        do {
                            try await Task.sleep(for: .milliseconds(16))
                        } catch {
                            return
                        }
                        continue
                    }
                    guard self.surfaceManager.isReadyForRecovery(sessionID) else {
                        do {
                            try await Task.sleep(for: .milliseconds(16))
                        } catch {
                            return
                        }
                        continue
                    }
                } else {
                    // The user switched away before this snapshot could be
                    // installed. The warm surface keeps its native Ghostty
                    // surface ready off-screen (and its output subscription
                    // live), so install the bytes now without requiring the
                    // tab to be active — otherwise the retry loop spins until
                    // the user switches back, leaving the tab black on the
                    // next visit. Pixel presentation is still gated by
                    // schedulePresent on the next activation.
                    guard self.surfaceManager.isReadyToInstallRecovery(sessionID) else {
                        do {
                            try await Task.sleep(for: .milliseconds(16))
                        } catch {
                            return
                        }
                        continue
                    }
                }

                let restoreResult = self.surfaceManager.restoreSnapshotResult(
                    pending.payload,
                    for: sessionID,
                    epoch: pending.epoch,
                    sequence: pending.sequence
                )
                guard restoreResult == .restored else {
                    if restoreResult == .feedBusy {
                        do {
                            try await Task.sleep(for: .milliseconds(16))
                        } catch {
                            return
                        }
                        continue
                    }
                    guard restoreResult == .rejected else {
                        // The snapshot is valid; only the runtime config could
                        // not be reapplied. Retry config until it lands or the
                        // generation changes. A successful later install must
                        // still be recorded, but never treat this as a bad
                        // snapshot.
                        if self.recoveryRetryGenerations[sessionID] == generation {
                            try? await Task.sleep(for: .milliseconds(50))
                            continue
                        }
                        return
                    }
                    // At this point all lifecycle prerequisites are true, so
                    // a failure means the Ghostline payload itself is invalid
                    // rather than a cold-mount race. Persist the exact payload
                    // before reconnecting so a later recurrence can be
                    // reproduced offline against the same bytes.
                    self.persistRejectedSnapshot(
                        sessionID: sessionID,
                        payload: pending.payload
                    )
                    self.failAtomicRecovery(
                        sessionID: sessionID,
                        reason: "native snapshot rejected after surface became ready",
                        closeWire: true
                    )
                    return
                }

                // The readiness waits above let a newer install for this
                // Session run; the payload captured at the top of the loop is
                // then stale and must not replace the grid a second time.
                guard self.pendingAtomicRecoveries[sessionID]?.epoch == pending.epoch,
                      self.pendingAtomicRecoveries[sessionID]?.sequence == pending.sequence else {
                    return
                }

                let anchor = TerminalOutputAnchor(
                    epoch: pending.epoch,
                    sequence: pending.sequence
                )
                self.pendingAtomicRecoveries.removeValue(forKey: sessionID)
                self.installedAtomicStateAnchors[sessionID] = anchor
                self.noteRecoveryPayloadInstalled(sessionID)
                TerminalDiagnostics.log("atomic_recovery_installed", [
                    "session": sessionID.description,
                    "epoch": String(pending.epoch),
                    "sequence": String(pending.sequence),
                    "bytes": String(pending.payload.count),
                    "retry": "true",
                ])
                self.finishAtomicRecoveryIfSynced(sessionID: sessionID, anchor: anchor)
                return
            }
        }
        recoveryRetryTasks[sessionID] = task
    }

    func installAtomicRecovery(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64,
        format: String,
        payload: Data
    ) -> Bool {
        guard format == "ghostty-vt-snapshot-v1" else {
            failAtomicRecovery(
                sessionID: sessionID,
                reason: "unsupported format \(format)"
            )
            return false
        }
        supersedePendingAtomicRecovery(sessionID: sessionID, epoch: epoch, sequence: sequence)
        guard surfaceManager.restoreSnapshot(
            payload,
            for: sessionID,
            epoch: epoch,
            sequence: sequence
        ) else {
            pendingAtomicRecoveries[sessionID] = PendingAtomicRecovery(
                epoch: epoch,
                sequence: sequence,
                format: format,
                payload: payload
            )
            if surfaceManager.surface(for: sessionID) != nil {
                surfaceManager.beginRecovery(
                    for: sessionID,
                    preservingDisplay: reconnectPreservedSessions.contains(sessionID)
                )
            }
            TerminalDiagnostics.log("atomic_recovery_deferred", [
                "session": sessionID.description,
                "epoch": String(epoch),
                "sequence": String(sequence),
                "bytes": String(payload.count),
                "surfaceReady": surfaceManager.isReadyForRecovery(sessionID) ? "true" : "false",
            ])
            scheduleAtomicRecoveryRetry(for: sessionID)
            return false
        }
        let anchor = TerminalOutputAnchor(epoch: epoch, sequence: sequence)
        pendingAtomicRecoveries.removeValue(forKey: sessionID)
        installedAtomicStateAnchors[sessionID] = anchor
        noteRecoveryPayloadInstalled(sessionID)
        TerminalDiagnostics.log("atomic_recovery_installed", [
            "session": sessionID.description,
            "epoch": String(epoch),
            "sequence": String(sequence),
            "bytes": String(payload.count),
        ])
        finishAtomicRecoveryIfSynced(sessionID: sessionID, anchor: anchor)
        return true
    }

    /// Drops a deferred install for this Session that a newer state replaces.
    ///
    /// A background seed installs no snapshot while its pane is unmounted, so
    /// the payload waits in `pendingAtomicRecoveries` for a retry. When the user
    /// then selects that Session, the attach delivers the same state again and
    /// the retry would install the earlier copy too, replacing the grid twice
    /// and repainting the whole pane twice for one state. Anything the retry
    /// still holds is redundant once the same or a newer state installs, so
    /// cancel it.
    func supersedePendingAtomicRecovery(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64
    ) {
        guard let pending = pendingAtomicRecoveries[sessionID] else { return }
        let superseded = pending.epoch < epoch
            || (pending.epoch == epoch && pending.sequence <= sequence)
        guard superseded else { return }
        pendingAtomicRecoveries.removeValue(forKey: sessionID)
        recoveryRetryGenerations[sessionID, default: 0] &+= 1
        recoveryRetryTasks.removeValue(forKey: sessionID)?.cancel()
        TerminalDiagnostics.log("atomic_recovery_superseded", [
            "session": sessionID.description,
            "pendingEpoch": String(pending.epoch),
            "pendingSequence": String(pending.sequence),
            "epoch": String(epoch),
            "sequence": String(sequence),
        ])
    }

    @discardableResult
    func finishAtomicRecoveryIfSynced(
        sessionID: TerminalSessionID,
        anchor: TerminalOutputAnchor
    ) -> Bool {
        guard let synced = pendingSyncedAnchors.removeValue(forKey: sessionID) else {
            return false
        }
        guard synced == anchor else {
            failAtomicRecovery(
                sessionID: sessionID,
                reason: "synced marker did not match delayed snapshot"
            )
            return false
        }
        installedAtomicStateAnchors.removeValue(forKey: sessionID)
        surfaceManager.endRecovery(for: sessionID)
        reconnectPreservedSessions.remove(sessionID)
        if selectedSessionID == sessionID {
            initialRefreshPending = false
        }
        return true
    }

    func consumeOutput(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64,
        payload: Data
    ) async {
            if !suppressFramedAnchorUpdates.contains(sessionID) {
                let endSequence = sequence + UInt64(payload.count)
                if let current = outputAnchors[sessionID] {
                    if epoch > current.epoch
                        || (epoch == current.epoch && endSequence > current.sequence) {
                        outputAnchors[sessionID] = TerminalOutputAnchor(
                            epoch: epoch,
                            sequence: endSequence
                        )
                    }
                } else {
                    outputAnchors[sessionID] = TerminalOutputAnchor(
                        epoch: epoch,
                        sequence: endSequence
                    )
                }
            }
            await feedOutput(
                payload,
                sessionID: sessionID,
                epoch: epoch,
                sequence: sequence
            )
    }

    func consumeBrowserFrame(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64,
        payload: Data
    ) {
        browserFrameStore.install(
            sessionID: sessionID,
            frame: WarrenBrowserFrame(
                epoch: epoch,
                sequence: sequence,
                format: WarrenRemoteClient.browserFrameFormat,
                payload: payload
            )
        )
    }

    func consumeAtomicState(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64,
        format: String,
        payload: Data
    ) {
        _ = installAtomicRecovery(
                sessionID: sessionID,
                epoch: epoch,
                sequence: sequence,
                format: format,
                payload: payload
            )
    }

    func consumeAnchor(
        sessionID: TerminalSessionID,
        epoch: UInt64,
        sequence: UInt64,
        reanchor: Bool,
        synced: Bool
    ) {
            TerminalDiagnostics.log("recovery_anchor", [
                "session": sessionID.description,
                "reanchor": reanchor ? "true" : "false",
                "epoch": String(epoch),
                "sequence": String(sequence),
                "surface": surfaceManager.surface(for: sessionID) != nil ? "retained" : "absent",
            ])
            if !synced {
                failedAtomicRecoverySessions.remove(sessionID)
                clearAtomicRecoveryState(for: sessionID)
                installedAtomicStateAnchors.removeValue(forKey: sessionID)
                suppressFramedAnchorUpdates.insert(sessionID)
                if surfaceManager.surface(for: sessionID) != nil {
                    surfaceManager.beginRecovery(
                        for: sessionID,
                        preservingDisplay: reconnectPreservedSessions.contains(sessionID)
                    )
                    TerminalDiagnostics.log("recovery_stage_start", [
                        "session": sessionID.description,
                        "mode": "atomic",
                    ])
                }
            } else {
                suppressFramedAnchorUpdates.remove(sessionID)
                guard !failedAtomicRecoverySessions.contains(sessionID) else {
                    TerminalDiagnostics.log("atomic_recovery_marker_ignored", [
                        "session": sessionID.description,
                        "epoch": String(epoch),
                        "sequence": String(sequence),
                    ])
                    return
                }
                let syncedAnchor = TerminalOutputAnchor(epoch: epoch, sequence: sequence)
                if let pending = pendingAtomicRecoveries[sessionID] {
                    // A direct reader may emit the synced marker before the
                    // native surface has finished attaching. Keep both
                    // pieces until the retry installs the matching snapshot;
                    // presenting now would reveal an empty/black surface.
                    guard pending.epoch == epoch, pending.sequence == sequence else {
                        failAtomicRecovery(
                            sessionID: sessionID,
                            reason: "synced marker did not match pending snapshot"
                        )
                        return
                    }
                    pendingSyncedAnchors[sessionID] = syncedAnchor
                    scheduleAtomicRecoveryRetry(for: sessionID)
                    return
                }
                guard let installedAnchor = installedAtomicStateAnchors.removeValue(forKey: sessionID) else {
                    failAtomicRecovery(
                        sessionID: sessionID,
                        reason: "recovery marker arrived without an installed snapshot"
                    )
                    return
                }
                if installedAnchor != syncedAnchor {
                    TerminalDiagnostics.log("atomic_recovery_marker_mismatch", [
                        "session": sessionID.description,
                        "installed": "\(installedAnchor.epoch):\(installedAnchor.sequence)",
                        "synced": "\(epoch):\(sequence)",
                    ])
                    failAtomicRecovery(sessionID: sessionID, reason: "synced marker did not match installed snapshot")
                    return
                }
                surfaceManager.endRecovery(for: sessionID)
                reconnectPreservedSessions.remove(sessionID)
                if selectedSessionID == sessionID { initialRefreshPending = false }
            }
            if let current = outputAnchors[sessionID] {
                if epoch > current.epoch
                    || (epoch == current.epoch && sequence > current.sequence) {
                    outputAnchors[sessionID] = TerminalOutputAnchor(
                        epoch: epoch,
                        sequence: sequence
                    )
                }
            } else {
                outputAnchors[sessionID] = TerminalOutputAnchor(
                    epoch: epoch,
                    sequence: sequence
                )
            }
    }

    func feedOutput(
        _ data: Data,
        sessionID: TerminalSessionID? = nil,
        epoch: UInt64? = nil,
        sequence: UInt64? = nil
    ) async {
        guard !data.isEmpty,
              let targetSessionID = sessionID ?? selectedSessionID,
              surfaceManager.surface(for: targetSessionID) != nil else { return }
        let nudge = initialRefreshPending && targetSessionID == selectedSessionID
        if nudge {
            TerminalDiagnostics.log("feed_output", [
                "session": targetSessionID.description,
                "bytes": String(data.count),
                "nudge": "true",
            ])
        } else {
            TerminalDiagnostics.logVerbose("feed_output", [
                "session": targetSessionID.description,
                "bytes": String(data.count),
                "nudge": "false",
            ])
        }
        if let epoch, let sequence {
            surfaceManager.enqueueOutput(
                data,
                for: targetSessionID,
                epoch: epoch,
                sequence: sequence
            )
        } else {
            surfaceManager.enqueueRawOutput(data, for: targetSessionID)
        }
        if nudge {
            initialRefreshPending = false
            surfaceManager.requestPresent(targetSessionID)
        }
    }

    /// Entry point for every navigation that makes a session visible.
    ///
    /// A retained surface with a live output subscription is promoted
    /// locally: its grid already holds the current screen, so presentation
    /// is a reparent plus a control-lease swap and performs zero replay,
    /// snapshot, or clear. Everything else takes the cold seeding path.
    func makeSurface(
        for session: WarrenDesktopSession,
        readOnly: Bool = false
    ) -> GhosttySurface {
        let sessionID = session.id
        let inputRouter = self.inputRouter
        let inputBridge = WarrenOrderedInputBridge { [inputRouter, sessionID] data in
            inputRouter.enqueue(data, for: sessionID)
        }
        return GhosttySurface(
            id: sessionID,
            attachmentID: TerminalAttachmentID(),
            workingDirectory: session.workingDirectory,
            font: terminalFont,
            backgroundOpacity: terminalBackgroundOpacity,
            onInput: { data in
                // A stopped Session has no runtime, so its surface is a picture:
                // keystrokes belong to nothing and must never be queued for a
                // Session that no longer exists.
                guard !readOnly else { return }
                inputBridge.send(data)
            },
            onResize: { [weak self] columns, rows in
                Task { @MainActor in
                    // Every visible pane owns a native surface and therefore
                    // emits its own geometry callbacks. Only the selected
                    // surface may resize the shared PTY/control lease; a
                    // passive sibling must never resize whichever pane
                    // happens to be selected at the time its view lays out.
                    self?.resize(
                        sessionID: sessionID,
                        columns: columns,
                        rows: rows
                    )
                }
            },
            onOpenURL: { [weak self] url, kind, workingDirectory in
                guard let self else { return false }
                return self.onOpenTerminalURL?(
                    sessionID,
                    url,
                    kind,
                    workingDirectory ?? session.workingDirectory
                ) ?? false
            }
        )
    }

    /// Ensures every leaf currently rendered by the split window has a live
    /// output subscription. The selected leaf additionally owns the control
    /// lease; sibling subscriptions are passive and failures stay isolated to
    /// that pane.
    /// Selects the Tab that renders `sessionID`. Used when AppKit, not the UI,
    /// decides which split pane owns keyboard focus.
    func selectTab(forSessionID sessionID: TerminalSessionID) {
        let tabID = Self.tabID(sessionID)
        guard navigation.selectedTabID != tabID,
              projection.tabs.contains(where: { $0.id == tabID && $0.sessionID == sessionID }) else {
            return
        }
        perform(.selectTab(tabID))
    }

    func ensureVisibleSessions(_ sessionIDs: Set<TerminalSessionID>) {
        // A browser Session has no PTY: it is not a terminal screen to seed,
        // subscribe, or resize. Only the browser region renders it (RFC 0022 §3).
        let live = Set(
            projection.sessions
                .filter { $0.state.isActive && $0.kind != .browser && !conversationSessionIDs.contains($0.id) }
                .map(\.id)
        )
        let visible = sessionIDs.intersection(live)
        let departed = visibleSessionIDs.subtracting(visible)
        let changed = visibleSessionIDs != visible
        visibleSessionIDs = visible
        for sessionID in departed where sessionID != selectedSessionID {
            releaseResizeOwnership(sessionID)
        }
        let selectedID = navigation.selectedTabID.flatMap { tabID in
            projection.tabs.first(where: { $0.id == tabID })?.sessionID
        }
        var seeding: [TerminalSessionID] = []
        var alreadySubscribed = 0
        for sessionID in visible where sessionID != selectedID {
            // Only a Session without a subscription will actually subscribe;
            // recording every leaf made the event look like a burst of seeds
            // when nothing was re-subscribed.
            guard !outputSubscriptions.contains(sessionID) else {
                alreadySubscribed += 1
                continue
            }
            guard backgroundAttachTokens[sessionID] == nil else { continue }
            nextBackgroundAttachToken &+= 1
            let token = nextBackgroundAttachToken
            backgroundAttachTokens[sessionID] = token
            seeding.append(sessionID)
            Task { @MainActor [weak self] in
                await self?.attachBackgroundSession(sessionID, token: token)
            }
        }
        // Every seed below is a `session.subscribe`, and a subscribe answers
        // with a complete atomic state. A burst here is therefore a burst of
        // full snapshot installs, which is what a visible reflow looks like.
        if !seeding.isEmpty {
            TerminalDiagnostics.log("visible_sessions_seed", [
                "visible": String(visible.count),
                "seeding": String(seeding.count),
                "subscribed": String(alreadySubscribed),
                "changed": changed ? "true" : "false",
                "sessions": seeding.map(\.description).sorted().joined(separator: ","),
            ])
        }
        guard let selectedID, visible.contains(selectedID) else { return }
        Task { @MainActor [weak self] in
            await self?.presentSelectedSession()
        }
    }

    /// Releases the viewport ownership a passive pane adopted while it was on
    /// screen. The daemon only clears it for the current owner, so this is a
    /// no-op for a pane that never resized. Input focus is untouched: the peer
    /// never claimed it for a passive pane.
    func releaseResizeOwnership(_ sessionID: TerminalSessionID) {
        passiveResizeTasks[sessionID]?.cancel()
        passiveResizeTasks[sessionID] = nil
        passiveResizeBuffers[sessionID] = nil
        guard let wire, outputSubscriptions.contains(sessionID) else { return }
        Task {
            _ = try? await wire.focus(
                sessionID: sessionID.description,
                focused: false,
                size: nil
            )
        }
    }

    func attachBackgroundSession(
        _ sessionID: TerminalSessionID,
        token: UInt64
    ) async {
        defer {
            if backgroundAttachTokens[sessionID] == token {
                backgroundAttachTokens.removeValue(forKey: sessionID)
            }
        }
        guard backgroundAttachTokens[sessionID] == token,
              let wire,
              let session = projection.session(id: sessionID),
              session.state.isActive,
              !outputSubscriptions.contains(sessionID) else {
            TerminalDiagnostics.logVerbose("background_attach_skipped", [
                "session": sessionID.description,
                "subscribed": outputSubscriptions.contains(sessionID) ? "true" : "false",
                "tokenCurrent": backgroundAttachTokens[sessionID] == token ? "true" : "false",
                "active": projection.session(id: sessionID)?.state.isActive == true ? "true" : "false",
            ])
            return
        }

        let surface: GhosttySurface
        if let existing = surfaceManager.surface(for: sessionID) {
            surface = existing
        } else {
            outputAnchors.removeValue(forKey: sessionID)
            suppressFramedAnchorUpdates.remove(sessionID)
            surface = makeSurface(for: session)
            surfaceManager.insert(surface, recoveryGated: true)
        }
        guard self.wire === wire,
              backgroundAttachTokens[sessionID] == token else { return }
        surfaceManager.beginRecovery(for: sessionID)
        do {
            try await seedSessionSubscription(
                using: wire,
                sessionID: sessionID,
                size: nil,
                claimControl: false
            )
            guard self.wire === wire,
                  backgroundAttachTokens[sessionID] == token else { return }
            noteOutputSubscriptionAdded(sessionID, reason: "attachBackgroundSession")
        } catch {
            // A sibling's recovery failure must not tear down the selected
            // pane or the shared WebSocket. The next visibility update can
            // retry from the same Session-keyed anchor.
            if self.wire === wire,
               backgroundAttachTokens[sessionID] == token,
               selectedSessionID != sessionID {
                removeMountedSurface(sessionID: sessionID)
            }
        }
    }

    /// Whether this Session is a Host-owned browser rather than a terminal.
    ///
    /// A browser Session carries no PTY (RFC 0022 §3): it has no surface, no
    /// subscribe, no grid, and no resize. Treating one as a terminal mounts an
    /// empty pane and reports that pane's character grid as the browser's pixel
    /// viewport, which shrinks the page.
    func isBrowserSession(_ sessionID: TerminalSessionID) -> Bool {
        projection.session(id: sessionID)?.kind == .browser
    }

    /// Whether this Session is an ACP Agent, which has no terminal.
    func isConversationSession(_ sessionID: TerminalSessionID) -> Bool {
        conversationSessionIDs.contains(sessionID)
    }

    /// Presents the Session the navigation selects.
    ///
    /// `activatingInput` marks the calls that come from the user entering a
    /// Session — a row, a Tab, the palette, a shortcut, a fresh Session, or the
    /// Settings window closing. Those are the calls that have to leave the
    /// keyboard in the Session's own input instead of on the control that was
    /// just used. Roster-driven restoration stays passive so a reconnect does
    /// not take focus away from whatever the user is doing.
    func presentSelectedSession(activatingInput: Bool = false) async {
        guard let tabID = navigation.selectedTabID,
              let sessionID = projection.tabs.first(where: { $0.id == tabID })?.sessionID else { return }
        // A stopped Session has no runtime to attach to. Its pane shows the output
        // the Host kept and the one action that continues it, so it must never
        // ask for a subscription, the control lease, or the keyboard.
        if let stopped = projection.sessions.first(where: { $0.id == sessionID && $0.isStopped }) {
            presentStoppedSession(stopped, activatingInput: activatingInput)
            return
        }
        // A browser Session is presented by the browser region, not here. Leaving
        // the Terminal attached to its previous Session is what keeps that
        // Session on screen beside the viewer.
        guard !isConversationSession(sessionID) else {
            // The Conversation surface owns the pane and its keyboard focus.
            if activatingInput {
                surfaceManager.cancelPendingInputFocus()
            }
            relinquishTerminalFocus()
            if activatingInput {
                requestConversationFocus(sessionID)
            }
            return
        }
        guard !isBrowserSession(sessionID) else {
            if activatingInput {
                surfaceManager.cancelPendingInputFocus()
            }
            TerminalDiagnostics.log("present_skipped_browser", [
                "session": sessionID.description,
            ])
            // The browser now owns the content area, on its own or beside the
            // Terminal. Either way the keyboard intent moved to the viewer, and
            // leaving the Terminal focused would send typing to a pane the user
            // is not looking at.
            relinquishTerminalFocus()
            return
        }
        // Retained before the attach so every path below — promotion, a cold
        // subscribe, or the retry after a pane appears late — claims the
        // keyboard with the user's instruction rather than as a layout turn.
        if activatingInput {
            surfaceManager.requestInputFocus(for: sessionID)
        }
        // A retained surface is the source of truth across ordinary navigation:
        // reparent it and swap the control lease. Re-subscribe only after a
        // transport gap (the preserved session set) or when no live surface or
        // subscription exists at all.
        if surfaceManager.surface(for: sessionID) != nil,
           reconnectPreservedSessions.contains(sessionID) {
            await attachSelectedSession(preservingExistingSurface: true)
            return
        }
        // A sibling pane may be seeding this Session in the background. Let it
        // finish so promotion can reuse that subscription, but never wait
        // indefinitely: a hung or slow seed must fall through to the cold path
        // instead of leaving the pane unattached.
        let backgroundAttachDeadline = ContinuousClock.now + .seconds(2)
        while backgroundAttachTokens[sessionID] != nil,
              ContinuousClock.now < backgroundAttachDeadline {
            do {
                try await Task.sleep(for: .milliseconds(10))
            } catch {
                return
            }
            guard navigation.selectedTabID == tabID else { return }
        }
        // Promote only a surface that is actually usable to present. A retained
        // surface can outlive its native renderer — a cleared `state.surface`,
        // an idle eviction that kept the Swift object, or a view that never
        // reattached — and `schedulePresent` waits on `terminalSurfaceIsReady`,
        // so promoting it would leave the pane black forever: nothing else would
        // re-create the native surface. Falling back to the cold path runs
        // `beginRecovery`/`waitForSurfaceReady` and re-subscribes, which revives
        // it. The predicate deliberately ignores AppKit visibility so it stays
        // stable before the reconciliation that re-attaches the view.
        if surfaceManager.surface(for: sessionID) != nil,
           outputSubscriptions.contains(sessionID),
           surfaceManager.isReadyToInstallRecovery(sessionID) {
            await promoteRetainedSession(sessionID)
            return
        }
        await attachSelectedSession()
    }

    /// Promotes an already-current retained surface without touching the
    /// terminal byte stream. The daemon-side work is one control-lease swap;
    /// the pixels on screen are the live surface itself, not a replay.
    func promoteRetainedSession(_ sessionID: TerminalSessionID) async {
        guard let wire else { return }
        if selectedSessionID != sessionID {
            if let previousSessionID = selectedSessionID {
                // Split siblings stay mounted, but only one Session owns the
                // daemon control lease. Release the previous focus before
                // promoting the newly selected retained surface.
                blur(sessionID: previousSessionID)
            }
            pendingFocusSessionID = nil
            pendingFocusSize = nil
            pendingFocusResizeSize = nil
            cancelResizeRequests()
            attachedSessionID = nil
            focusedSessionID = nil
        }
        inputRouter.prepare(for: sessionID)
        selectedSessionID = sessionID
        TerminalDiagnostics.log("tab_promote", [
            "session": sessionID.description,
        ])
        guard selectedSessionID == sessionID, self.wire === wire else { return }
        attachedSessionID = sessionID
        TerminalDiagnostics.log("promote_complete", [
            "session": sessionID.description,
        ])
        surfaceManager.requestPresent(sessionID)
        inputRouter.activate(for: sessionID) { [wire] data in
            try? await wire.sendInput(sessionID: sessionID.description, payload: data)
        }
        let measuredSize = surfaceManager.viewportGrid(for: sessionID)
        // Focus ownership is claimed only when the surface actually gained
        // keyboard focus: either the manager parked a request here while the
        // promotion was in flight, or a split sibling is already the first
        // responder and will not report focus again. An unfocused window
        // switching panes must not steal resize authority from another
        // endpoint viewing the same terminal.
        //
        // The claim goes through `session.focus`, never `claimControl`: only a
        // real focus records the client's control lease, so a reconnect
        // reclaims it for this pane instead of the sibling that held it.
        guard pendingFocusSessionID == sessionID
            || surfaceManager.ownsTerminalFocus(sessionID) else { return }
        let pendingSize = pendingFocusSize ?? measuredSize
        pendingFocusSessionID = nil
        pendingFocusSize = nil
        sendFocus(
            sessionID: sessionID,
            focused: true,
            size: pendingSize,
            reason: "promote"
        )
    }

    /// Ends a recovery-failure streak once a payload actually installed.
    ///
    /// Installing the snapshot is the first moment the Host has proved it can
    /// produce a recovery payload; a subscribe acknowledgement cannot. The
    /// retry that follows a failure is cancelled here for the same reason —
    /// the pane is drawing again, so nothing is waiting to re-attach.
    func noteRecoveryPayloadInstalled(_ sessionID: TerminalSessionID) {
        recoveryFailureStreak.noteInstalled(sessionID)
        recoveryFailureTasks.removeValue(forKey: sessionID)?.cancel()
    }

    /// Recovers an attach whose recovery payload the Host failed to produce.
    ///
    /// `session.subscribe` is acknowledged before that payload, so the client
    /// has already marked the attach complete and is waiting for markers that
    /// will never come. Cancel the staged recovery, drop the stale
    /// subscription, and attach again from a clean boundary. Bounded, because
    /// a Host that keeps failing must end in a visible error rather than a
    /// reconnect loop.
    func handleRecoveryFailed(_ sessionID: TerminalSessionID, reason: String) {
        let attempt = recoveryFailureStreak.noteFailure(sessionID)
        TerminalDiagnostics.log("recovery_failed", [
            "session": sessionID.description,
            "reason": reason,
            "attempt": String(attempt),
        ])
        // The Host detached this subscription when the payload failed, so the
        // client's copy is stale either way.
        surfaceManager.cancelRecovery(for: sessionID)
        noteOutputSubscriptionDropped(sessionID, reason: "recoveryFailed")
        clearAtomicRecoveryState(for: sessionID)
        reconnectPreservedSessions.remove(sessionID)
        if attachedSessionID == sessionID {
            attachedSessionID = nil
        }
        if selectedSessionID == sessionID {
            focusedSessionID = nil
            focusClaimInFlight = false
            focusClaimGeneration += 1
            focusTask?.cancel()
            focusTask = nil
            // Nothing can accept these bytes until the re-attach lands.
            inputRouter.discard(for: sessionID)
        }
        guard selectedSessionID == sessionID else {
            // A background surface re-attaches when it is selected; the stale
            // subscription is gone, so that path takes the cold attach.
            return
        }
        guard let delay = RecoveryFailureRetry.delay(afterAttempt: attempt) else {
            recoveryFailureStreak.clear(sessionID)
            TerminalDiagnostics.log("recovery_retries_exhausted", [
                "session": sessionID.description,
                "reason": reason,
            ])
            present(NSError(
                domain: "WarrenRemote",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Terminal recovery failed: " + reason]
            ))
            return
        }
        recoveryFailureTasks[sessionID]?.cancel()
        recoveryFailureTasks[sessionID] = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, self.selectedSessionID == sessionID else { return }
            self.recoveryFailureTasks[sessionID] = nil
            TerminalDiagnostics.log("recovery_retry", [
                "session": sessionID.description,
                "attempt": String(attempt),
            ])
            await self.attachSelectedSession()
        }
    }

    /// Recovers the selected Session after its promotion stalled.
    ///
    /// `attachSelectedSession` refuses a Session that is already selected and
    /// attached, and a stalled promotion leaves exactly that state, so clear
    /// the attach marker first: the pane is attached but has never drawn.
    func recoverStalledPrimarySession(_ sessionID: TerminalSessionID) async {
        guard sessionID == selectedSessionID, wire != nil else { return }
        TerminalDiagnostics.log("present_stall_recovery", [
            "session": sessionID.description,
        ])
        attachedSessionID = nil
        await attachSelectedSession()
    }

}
