import AppKit
import Darwin
import Foundation
import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WebKit

struct WarrenEmbeddedEditorConfiguration: Equatable, Sendable {
    static let managedExtensionIDs = [
        "golang.go",
        "rust-lang.rust-analyzer",
    ]

    let executableURL: URL
    let userDataDirectory: URL
    let extensionsDirectory: URL
    let port: UInt16
    let sessionSocket: URL?

    // A stopped or detached editor must eventually release its server while
    // still leaving enough time for the prewarmed pane to be opened.
    static let idleTimeoutSeconds = 900

    init(
        executableURL: URL,
        userDataDirectory: URL,
        extensionsDirectory: URL,
        port: UInt16,
        sessionSocket: URL? = nil
    ) {
        self.executableURL = executableURL
        self.userDataDirectory = userDataDirectory
        self.extensionsDirectory = extensionsDirectory
        self.port = port
        self.sessionSocket = sessionSocket
    }

    var serverURL: URL {
        URL(string: "http://127.0.0.1:\(port)/")!
    }

    var sharedArguments: [String] {
        [
            "--user-data-dir", userDataDirectory.path,
            "--extensions-dir", extensionsDirectory.path,
        ]
    }

    var serverArguments: [String] {
        var arguments = sharedArguments
        if let sessionSocket {
            arguments += ["--session-socket", sessionSocket.path]
        }
        arguments += [
            "--bind-addr", "127.0.0.1:\(port)",
            "--auth", "none",
            "--disable-telemetry",
            "--disable-update-check",
            "--disable-workspace-trust",
            "--ignore-last-opened",
            "--idle-timeout-seconds", String(Self.idleTimeoutSeconds),
        ]
        return arguments
    }

    func workspaceURL(
        path: String,
        filePath: String? = nil,
        line: Int? = nil,
        column: Int? = nil
    ) -> URL {
        Self.workspaceURL(
            serverURL: serverURL,
            path: path,
            filePath: filePath,
            line: line,
            column: column
        )
    }

    static func workspaceURL(
        serverURL: URL,
        path: String,
        filePath: String? = nil,
        line: Int? = nil,
        column: Int? = nil
    ) -> URL {
        var components = URLComponents(url: serverURL, resolvingAgainstBaseURL: false)!
        var queryItems = [URLQueryItem(name: "folder", value: path)]
        if let filePath {
            let host = serverURL.host.flatMap { $0.isEmpty ? nil : $0 } ?? "127.0.0.1"
            var fileURIComponents = URLComponents()
            fileURIComponents.scheme = "vscode-remote"
            fileURIComponents.host = host
            fileURIComponents.port = serverURL.port
            var remotePath = filePath
            var payloadItems: [[String]] = []
            if let line {
                payloadItems.append(["gotoLineMode", "true"])
                remotePath += ":\(line)"
                if let column {
                    remotePath += ":\(column)"
                }
            }
            fileURIComponents.path = remotePath
            let port = serverURL.port.map { ":\($0)" } ?? ""
            let fileURIString = fileURIComponents.string
                ?? "vscode-remote://\(host)\(port)\(remotePath)"
            payloadItems.append(["openFile", fileURIString])
            if let data = try? JSONSerialization.data(withJSONObject: payloadItems),
               let payloadString = String(data: data, encoding: .utf8) {
                queryItems.append(URLQueryItem(name: "payload", value: payloadString))
            }
        }
        components.queryItems = queryItems
        return components.url!
    }

    func installArguments(extensionID: String) -> [String] {
        sharedArguments + ["--install-extension", extensionID]
    }
}

enum WarrenEmbeddedEditorExecutableResolver {
    static func candidates(environment: [String: String]) -> [URL] {
        var paths: [String] = []
        if let override = environment["WARREN_CODE_SERVER_PATH"], !override.isEmpty {
            paths.append(override)
        }
        paths.append(contentsOf: (environment["PATH"] ?? "")
            .split(separator: ":")
            .map { String($0) + "/code-server" })
        if let home = environment["HOME"], !home.isEmpty {
            paths.append(home + "/.local/bin/code-server")
        }
        paths.append(contentsOf: [
            "/opt/homebrew/bin/code-server",
            "/usr/local/bin/code-server",
        ])

        var seen = Set<String>()
        return paths.compactMap { path in
            let standardized = URL(fileURLWithPath: path).standardizedFileURL
            return seen.insert(standardized.path).inserted ? standardized : nil
        }
    }

    static func resolve(environment: [String: String]) -> URL? {
        candidates(environment: environment).first {
            FileManager.default.isExecutableFile(atPath: $0.path)
        }
    }
}

/// Where the embedded editor keeps its state.
///
/// One place names these paths because two very different callers need them:
/// the editor model builds the server's arguments, and the app delegate has to
/// find the servers at exit, when no model may still exist.
enum WarrenEmbeddedEditorLocations {
    /// Shared by an installed release and a debug build on purpose, so signing
    /// in and installing extensions happens once.
    static var supportDirectory: URL {
        FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Warren/EmbeddedEditor", isDirectory: true)
    }

    static func sessionsDirectory(in supportDirectory: URL) -> URL {
        supportDirectory.appendingPathComponent("sessions", isDirectory: true)
    }
}

/// Ends the editor servers an earlier run of Warren left behind.
///
/// Closing the last window terminates the app before SwiftUI reaches the
/// editor model's `stop()`, so the server that model launched is reparented to
/// launchd and outlives the app. Nothing collects those, so every relaunch
/// would leave one more behind: 74 session sockets had piled up on one
/// machine before this existed.
///
/// Only a server reparented to launchd is ended. One still parented to a live
/// Warren belongs to that instance, and taking it down would break the editor
/// pane of the other instance (a debug build and an installed release share
/// this support directory).
enum WarrenEmbeddedEditorServerReaper {
    struct ProcessEntry: Equatable, Sendable {
        let processID: pid_t
        let parentProcessID: pid_t
        let command: String
    }

    /// What one pass would do, before anything is signalled or removed.
    struct Plan: Equatable, Sendable {
        var orphanedProcessIDs: [pid_t] = []
        var removableSessionSockets: [String] = []

        var isEmpty: Bool {
            orphanedProcessIDs.isEmpty && removableSessionSockets.isEmpty
        }
    }

    struct Outcome: Equatable, Sendable {
        var endedProcessIDs: [pid_t] = []
        var removedSessionSockets: [String] = []
    }

    /// The longest `reap` waits between SIGTERM and SIGKILL. A server that has
    /// ignored SIGTERM this long is not going to act on it.
    static let graceSeconds: TimeInterval = 2

    static func reap(
        sessionsDirectory: URL,
        fileManager: FileManager = .default
    ) -> Outcome {
        // Reading the directory first keeps a model built against a temporary
        // support directory from paying for a process listing it cannot use.
        let socketNames = sessionSocketNames(
            in: sessionsDirectory,
            fileManager: fileManager
        )
        guard !socketNames.isEmpty else { return Outcome() }

        let plan = plan(
            sessionsDirectory: sessionsDirectory,
            socketNames: socketNames,
            processes: listProcesses()
        )
        guard !plan.isEmpty else { return Outcome() }

        let ended = terminateProcessGroups(
            plan.orphanedProcessIDs,
            graceSeconds: graceSeconds
        )
        var outcome = Outcome(endedProcessIDs: ended)
        for name in plan.removableSessionSockets {
            try? fileManager.removeItem(
                at: sessionsDirectory.appendingPathComponent(name)
            )
            outcome.removedSessionSockets.append(name)
        }
        return outcome
    }

    /// The names of the sockets a server may have bound in `sessionsDirectory`.
    ///
    /// The file type decides, not the extension: a socket path longer than the
    /// 104 byte `sun_path` limit is truncated by the kernel, so most of these
    /// files end mid-UUID with no `.sock` left to match on.
    static func sessionSocketNames(
        in sessionsDirectory: URL,
        fileManager: FileManager = .default
    ) -> [String] {
        let entries = (try? fileManager.contentsOfDirectory(
            atPath: sessionsDirectory.path
        )) ?? []
        return entries.filter { name in
            let path = sessionsDirectory.appendingPathComponent(name).path
            let attributes = try? fileManager.attributesOfItem(atPath: path)
            return attributes?[.type] as? FileAttributeType == .typeSocket
        }.sorted()
    }

    static func plan(
        sessionsDirectory: URL,
        socketNames: [String],
        processes: [ProcessEntry]
    ) -> Plan {
        // Refuse a directory that is not the editor's own, so a caller passing
        // the wrong one cannot end every code-server on the machine.
        guard isEditorSessionsDirectory(sessionsDirectory) else { return Plan() }

        let owned = processes.filter {
            $0.command.contains(sessionsDirectory.path)
        }
        let orphaned = owned
            .filter { $0.parentProcessID == 1 }
            .map(\.processID)
            .sorted()
        // A socket is only dropped once nothing that survives this pass names
        // it: the socket a live server answers on is still in use.
        let orphanedIDs = Set(orphaned)
        let survivingCommands = processes
            .filter { !orphanedIDs.contains($0.processID) }
            .map(\.command)
        let removable = socketNames.filter { name in
            !survivingCommands.contains { $0.contains(name) }
        }
        return Plan(
            orphanedProcessIDs: orphaned,
            removableSessionSockets: removable.sorted()
        )
    }

    static func listProcesses() -> [ProcessEntry] {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-Ao", "pid=,ppid=,command="]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return []
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return [] }
        return parseProcessList(String(decoding: data, as: UTF8.self))
    }

    static func parseProcessList(_ listing: String) -> [ProcessEntry] {
        listing.split(separator: "\n").compactMap { line in
            let fields = line.split(
                separator: " ",
                maxSplits: 2,
                omittingEmptySubsequences: true
            )
            guard fields.count == 3,
                  let processID = pid_t(fields[0]),
                  let parentProcessID = pid_t(fields[1]) else { return nil }
            return ProcessEntry(
                processID: processID,
                parentProcessID: parentProcessID,
                command: String(fields[2])
            )
        }
    }

    /// Ends each process group and reports the pids that are gone afterwards.
    static func terminateProcessGroups(
        _ processIDs: [pid_t],
        graceSeconds: TimeInterval = 2
    ) -> [pid_t] {
        var signalled: [Signalled] = []
        for processID in processIDs {
            guard processID > 1, isAlive(processID) else { continue }
            let groupID = Darwin.getpgid(processID)
            // Foundation launches the server into its own group, so signalling
            // the group takes the extension hosts with it. A group this process
            // does not lead is never signalled: `kill(-group)` would reach
            // whatever else had joined it.
            let leadsGroup = groupID == processID && groupID != Darwin.getpgrp()
            deliver(SIGTERM, to: processID, groupID: groupID, leadsGroup: leadsGroup)
            signalled.append(
                Signalled(processID: processID, groupID: groupID, leadsGroup: leadsGroup)
            )
        }
        guard !signalled.isEmpty else { return [] }

        let deadline = Date().addingTimeInterval(graceSeconds)
        while Date() < deadline, signalled.contains(where: { isAlive($0.processID) }) {
            Thread.sleep(forTimeInterval: 0.05)
        }

        var ended: [pid_t] = []
        for entry in signalled {
            guard isAlive(entry.processID) else {
                ended.append(entry.processID)
                continue
            }
            // Keep the forced signal aimed at the group we signalled: the pid
            // may have been reused by something that is not ours.
            guard Darwin.getpgid(entry.processID) == entry.groupID else { continue }
            deliver(
                SIGKILL,
                to: entry.processID,
                groupID: entry.groupID,
                leadsGroup: entry.leadsGroup
            )
            ended.append(entry.processID)
        }
        return ended
    }

    private struct Signalled {
        let processID: pid_t
        let groupID: pid_t
        let leadsGroup: Bool
    }

    private static func deliver(
        _ signal: Int32,
        to processID: pid_t,
        groupID: pid_t,
        leadsGroup: Bool
    ) {
        if leadsGroup {
            _ = Darwin.kill(-groupID, signal)
        } else {
            _ = Darwin.kill(processID, signal)
        }
    }

    private static func isAlive(_ processID: pid_t) -> Bool {
        guard processID > 1 else { return false }
        if Darwin.kill(processID, 0) == 0 { return true }
        return errno == EPERM
    }

    private static func isEditorSessionsDirectory(_ url: URL) -> Bool {
        let standardized = url.standardizedFileURL
        return standardized.lastPathComponent == "sessions"
            && standardized.deletingLastPathComponent().lastPathComponent == "EmbeddedEditor"
    }
}

extension WarrenEmbeddedEditorServerReaper {
    /// Ends every server this process launched, synchronously.
    ///
    /// `applicationWillTerminate` is the one cleanup point every way of ending
    /// the app reaches, but the editor model's `stop()` is a SwiftUI callback
    /// that closing the last window skips. Matching on parent pid needs no
    /// handle on the model, so the app delegate can call this directly.
    @discardableResult
    static func endServersOwnedByCurrentProcess(
        supportDirectory: URL = WarrenEmbeddedEditorLocations.supportDirectory,
        graceSeconds: TimeInterval = 1
    ) -> [pid_t] {
        let sessionsDirectory = WarrenEmbeddedEditorLocations
            .sessionsDirectory(in: supportDirectory)
        guard isEditorSessionsDirectory(sessionsDirectory),
              FileManager.default.fileExists(atPath: sessionsDirectory.path) else {
            return []
        }
        let ownProcessID = Darwin.getpid()
        let owned = listProcesses().filter {
            $0.parentProcessID == ownProcessID
                && $0.command.contains(sessionsDirectory.path)
        }
        return terminateProcessGroups(
            owned.map(\.processID),
            graceSeconds: graceSeconds
        )
    }
}

/// The embedded editor's palette, per appearance.
///
/// VS Code accepts CSS color strings at its settings boundary, so the hex
/// values live here rather than in `WarrenColorTokens`, which owns SwiftUI
/// `Color`s. What is deliberately *not* duplicated is the ~80-entry workbench
/// key map: it is derived once, from these named roles. An earlier revision
/// held the keys as a flat literal dictionary, which was fine while there was
/// one appearance and would have meant two independently editable copies of the
/// same map as soon as there were two.
struct WarrenEmbeddedEditorPalette {
    let background: String
    let chrome: String
    /// Menus, notifications, and the quick-input palette.
    let raised: String
    let input: String
    let muted: String
    let border: String
    let ring: String
    let foreground: String
    let mutedForeground: String
    let accent: String
    /// Content drawn on top of `accent`.
    let onAccent: String
    /// `accent` with an alpha suffix, for the editor's selection wash.
    let accentWash: String
    let primaryButton: String
    let primaryButtonHover: String
    let onPrimaryButton: String
    let destructive: String
    let warning: String
    let info: String
    let listSelected: String
    let listHover: String
    /// Base hex for the scrollbar slider, which VS Code wants with alpha.
    let scrollbar: String

    /// Neutral dark. Matches `WarrenColorTokens.dark`.
    static let dark = Self(
        background: "#0b0b0b",
        chrome: "#121212",
        raised: "#1a1a1a",
        input: "#111111",
        muted: "#1c1c1c",
        border: "#1f1f1f",
        ring: "#3a3a3a",
        foreground: "#ededed",
        mutedForeground: "#a3a3a3",
        accent: "#e07850",
        onAccent: "#0b0b0b",
        accentWash: "#e0785040",
        primaryButton: "#ededed",
        primaryButtonHover: "#d4d4d4",
        onPrimaryButton: "#0b0b0b",
        destructive: "#cc4444",
        warning: "#e5c07b",
        info: "#61afef",
        listSelected: "#262626",
        listHover: "#171717",
        scrollbar: "#a3a3a3"
    )

    /// Ember Paper. Matches `WarrenColorTokens.light`.
    static let light = Self(
        background: "#ffffff",
        chrome: "#f2efec",
        raised: "#ffffff",
        input: "#fcfbfa",
        muted: "#ebe7e3",
        border: "#e0dbd6",
        ring: "#d2ccc6",
        foreground: "#1c1917",
        mutedForeground: "#6b6560",
        accent: "#b7522c",
        onAccent: "#ffffff",
        accentWash: "#b7522c2e",
        primaryButton: "#1c1917",
        primaryButtonHover: "#33302c",
        onPrimaryButton: "#ffffff",
        destructive: "#b3261e",
        warning: "#8a5a00",
        info: "#1c6fb8",
        listSelected: "#e3ded8",
        listHover: "#eeeae6",
        scrollbar: "#6b6560"
    )

    static func resolved(for appearance: WarrenEmbeddedEditorAppearance) -> Self {
        switch appearance {
        case .light: light
        case .dark: dark
        }
    }

    /// VS Code's built-in theme this palette customizes.
    ///
    /// The customizations below do not cover syntax token colors, so the base
    /// theme still has to be on the right side of the appearance or code would
    /// render dark-theme syntax colors on paper.
    var baseThemeName: String {
        self == Self.light ? "Default Light Modern" : "Default Dark Modern"
    }

    var colorCustomizations: [String: String] {
        [
            "activityBar.background": chrome,
            "activityBar.foreground": foreground,
            "activityBar.inactiveForeground": mutedForeground,
            "badge.background": accent,
            "badge.foreground": onAccent,
            "breadcrumb.background": background,
            "breadcrumb.foreground": mutedForeground,
            "breadcrumb.focusForeground": foreground,
            "breadcrumb.activeSelectionForeground": accent,
            "button.background": primaryButton,
            "button.foreground": onPrimaryButton,
            "button.hoverBackground": primaryButtonHover,
            "button.secondaryBackground": muted,
            "button.secondaryForeground": foreground,
            "dropdown.background": raised,
            "dropdown.border": border,
            "dropdown.foreground": foreground,
            "editor.background": background,
            "editor.foreground": foreground,
            "editor.lineHighlightBackground": chrome,
            "editor.selectionBackground": accentWash,
            "editorCursor.foreground": accent,
            "editorError.foreground": destructive,
            "editorGroup.border": border,
            "editorGroupHeader.tabsBackground": chrome,
            "editorIndentGuide.activeBackground1": ring,
            "editorIndentGuide.background1": muted,
            "editorInfo.foreground": info,
            "editorWarning.foreground": warning,
            "focusBorder": ring,
            "input.background": input,
            "input.border": border,
            "input.foreground": foreground,
            "input.placeholderForeground": mutedForeground,
            "list.activeSelectionBackground": listSelected,
            "list.activeSelectionForeground": foreground,
            "list.focusBackground": listSelected,
            "list.highlightForeground": accent,
            "list.hoverBackground": listHover,
            "list.inactiveSelectionBackground": muted,
            "menu.background": raised,
            "menu.border": border,
            "menu.foreground": foreground,
            "menu.selectionBackground": muted,
            "menu.selectionForeground": foreground,
            "notificationCenterHeader.background": chrome,
            "notifications.background": raised,
            "notifications.border": border,
            "panel.background": background,
            "panel.border": border,
            "panelTitle.activeBorder": accent,
            "panelTitle.activeForeground": foreground,
            "panelTitle.inactiveForeground": mutedForeground,
            "quickInput.background": raised,
            "quickInput.foreground": foreground,
            "quickInputList.focusBackground": muted,
            "scrollbarSlider.activeBackground": scrollbar + "66",
            "scrollbarSlider.background": scrollbar + "33",
            "scrollbarSlider.hoverBackground": scrollbar + "4d",
            "sideBar.background": chrome,
            "sideBar.border": border,
            "sideBar.foreground": mutedForeground,
            "sideBarSectionHeader.background": chrome,
            "sideBarSectionHeader.foreground": foreground,
            "sideBarTitle.foreground": foreground,
            "statusBar.background": chrome,
            "statusBar.border": border,
            "statusBar.foreground": mutedForeground,
            "statusBar.noFolderBackground": chrome,
            "tab.activeBackground": background,
            "tab.activeForeground": foreground,
            "tab.border": border,
            "tab.inactiveBackground": chrome,
            "tab.inactiveForeground": mutedForeground,
            "titleBar.activeBackground": chrome,
            "titleBar.activeForeground": foreground,
            "titleBar.border": border,
        ]
    }
}

extension WarrenEmbeddedEditorPalette: Equatable, Sendable {}

/// Which appearance the embedded editor paints.
///
/// A separate two-case type rather than `ColorScheme`: this value crosses into
/// a `nonisolated` settings writer and a JavaScript string, neither of which
/// should have to reason about SwiftUI's `@unknown default`.
enum WarrenEmbeddedEditorAppearance: Sendable {
    case light
    case dark

    init(_ colorScheme: ColorScheme) {
        self = colorScheme == .light ? .light : .dark
    }

    /// The application's current appearance, for use before a SwiftUI
    /// `colorScheme` is available.
    @MainActor
    static func resolvedFromApplication() -> Self {
        let appearance = NSApp?.effectiveAppearance ?? .currentDrawing()
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? .light : .dark
    }
}

enum WarrenEmbeddedEditorProfile {

    static func managedSettings(
        appearance: WarrenEmbeddedEditorAppearance
    ) -> [String: Any] {
        let palette = WarrenEmbeddedEditorPalette.resolved(for: appearance)
        return [
            "breadcrumbs.enabled": true,
            "chat.disableAIFeatures": true,
            // Keep the embedded Monaco surface aligned with the native Warren
            // editor and Superset's compact code-view rhythm.
            "editor.fontFamily": "SFMono-Regular, Menlo, Monaco, Consolas, monospace",
            "editor.fontSize": 13,
            "editor.lineHeight": 20,
            "editor.minimap.enabled": false,
            "editor.scrollbar.horizontalScrollbarSize": 8,
            "editor.scrollbar.verticalScrollbarSize": 8,
            "editor.stickyScroll.enabled": false,
            "explorer.compactFolders": true,
            "explorer.decorations.badges": false,
            "extensions.autoCheckUpdates": false,
            "extensions.autoUpdate": false,
            "extensions.ignoreRecommendations": true,
            "extensions.showRecommendationsOnlyOnDemand": true,
            // The embedded editor is scoped to the selected workspace. Keep
            // Git from discovering sibling repositories or worktrees, while
            // still allowing repositories opened by an editor to be tracked.
            "git.autoRepositoryDetection": "openEditors",
            "git.detectWorktrees": false,
            "git.openDiffOnClick": false,
            "git.showInlineOpenFileAction": true,
            "git.showCommitInput": true,
            "git.untrackedChanges": "mixed",
            "go.showWelcome": false,
            "go.survey.prompt": false,
            "go.toolsManagement.checkForUpdates": "off",
            "security.workspace.trust.enabled": false,
            "scm.graph.pageOnScroll": false,
            "scm.graph.pageSize": 20,
            "telemetry.telemetryLevel": "off",
            "update.showReleaseNotes": false,
            "window.commandCenter": false,
            "window.customTitleBarVisibility": "never",
            "window.density.editorTabHeight": "compact",
            "window.menuBarVisibility": "hidden",
            "workbench.activityBar.location": "top",
            "workbench.colorTheme": palette.baseThemeName,
            "workbench.colorCustomizations": palette.colorCustomizations,
            "workbench.commandPalette.showAskInChat": false,
            "workbench.editor.editorActionsLocation": "hidden",
            "workbench.editor.empty.hint": "hidden",
            "workbench.editor.pinnedTabSizing": "compact",
            "workbench.editor.showTabs": "multiple",
            "workbench.editor.tabSizing": "shrink",
            "workbench.editorAssociations": [
                "*.md": "vscode.markdown.preview.editor",
                "*.html": WarrenEmbeddedEditorHTMLPreviewExtension.viewType,
                "*.htm": WarrenEmbeddedEditorHTMLPreviewExtension.viewType,
            ],
            "workbench.iconTheme": "vs-seti",
            "workbench.layoutControl.enabled": false,
            "workbench.navigationControl.enabled": false,
            "workbench.panel.defaultLocation": "bottom",
            "workbench.secondarySideBar.defaultVisibility": "hidden",
            "workbench.settings.showAISearchToggle": false,
            "workbench.sideBar.location": "right",
            "workbench.startupEditor": "none",
            "workbench.statusBar.visible": true,
            "workbench.tips.enabled": false,
            "workbench.tree.enableStickyScroll": false,
            "workbench.tree.indent": 10,
            "workbench.tree.renderIndentGuides": "none",
            "workbench.welcomePage.walkthroughs.openOnInstall": false,
        ]
    }

    static func mergingManagedSettings(
        into existing: [String: Any],
        appearance: WarrenEmbeddedEditorAppearance
    ) -> [String: Any] {
        var merged = existing.merging(managedSettings(appearance: appearance)) { _, managed in managed }
        if let existingAssociations = existing["workbench.editorAssociations"] as? [String: String],
           let managedAssociations = merged["workbench.editorAssociations"] as? [String: String] {
            merged["workbench.editorAssociations"] = existingAssociations.merging(
                managedAssociations
            ) { _, managed in managed }
        }
        return merged
    }
}

/// First-party custom editor extension that renders `.html` and `.htm` files
/// automatically in the embedded editor.
///
/// VS Code ships a built-in custom editor for Markdown
/// (`vscode.markdown.preview.editor`) but none for local HTML files, and Open
/// VSX's `ms-vscode.live-server` contributes only commands rather than a
/// `customEditors` viewType for `workbench.editorAssociations`. Installing this
/// small extension directly into the managed extensions directory during
/// `prepare` makes HTML preview work immediately and offline.
enum WarrenEmbeddedEditorHTMLPreviewExtension {
    static let publisher = "warren"
    static let name = "html-preview"
    static let version = "1.0.0"
    static let identifier = "\(publisher).\(name)"
    static let directoryName = "\(identifier)-\(version)"
    static let viewType = "warren.htmlPreview"

    static let manifestSource = #"""
    {
      "name": "html-preview",
      "publisher": "warren",
      "displayName": "Warren HTML Preview",
      "description": "Automatic HTML preview for Warren's embedded editor.",
      "version": "1.0.0",
      "engines": {
        "vscode": "^1.80.0"
      },
      "activationEvents": [
        "onCustomEditor:warren.htmlPreview",
        "onLanguage:html",
        "onLanguage:markdown",
        "onCustomEditor:vscode.markdown.preview.editor"
      ],
      "main": "./extension.js",
      "contributes": {
        "customEditors": [
          {
            "viewType": "warren.htmlPreview",
            "displayName": "HTML Preview",
            "selector": [
              { "filenamePattern": "*.html" },
              { "filenamePattern": "*.htm" }
            ],
            "priority": "option"
          }
        ],
        "commands": [
          {
            "command": "warren.htmlPreview.openSource",
            "title": "Open Source",
            "category": "HTML Preview",
            "icon": "$(go-to-file)"
          },
          {
            "command": "warren.htmlPreview.openPreview",
            "title": "Open Preview",
            "category": "HTML Preview",
            "icon": "$(open-preview)"
          }
        ],
        "keybindings": [
          {
            "command": "warren.htmlPreview.openPreview",
            "key": "shift+ctrl+v",
            "mac": "shift+cmd+v",
            "when": "editorLangId == html && !notebookEditorFocused"
          },
          {
            "command": "warren.htmlPreview.openSource",
            "key": "shift+ctrl+v",
            "mac": "shift+cmd+v",
            "when": "activeCustomEditorId == warren.htmlPreview"
          },
          {
            "command": "markdown.showSource",
            "key": "shift+ctrl+v",
            "mac": "shift+cmd+v",
            "when": "activeCustomEditorId == vscode.markdown.preview.editor || activeWebviewPanelId == markdown.preview"
          }
        ],
        "menus": {
          "editor/title": [
            {
              "command": "warren.htmlPreview.openSource",
              "when": "activeCustomEditorId == warren.htmlPreview",
              "group": "navigation"
            },
            {
              "command": "warren.htmlPreview.openPreview",
              "when": "editorLangId == html && !notebookEditorFocused",
              "group": "navigation"
            }
          ]
        }
      }
    }
    """#

    static let scriptSource = #"""
    const crypto = require("crypto");
    const fs = require("fs");
    const http = require("http");
    const path = require("path");
    const vscode = require("vscode");

    const VIEW_TYPE = "warren.htmlPreview";

    const MIME_TYPES = {
      ".css": "text/css; charset=utf-8",
      ".gif": "image/gif",
      ".htm": "text/html; charset=utf-8",
      ".html": "text/html; charset=utf-8",
      ".ico": "image/x-icon",
      ".jpeg": "image/jpeg",
      ".jpg": "image/jpeg",
      ".js": "application/javascript; charset=utf-8",
      ".json": "application/json; charset=utf-8",
      ".mjs": "application/javascript; charset=utf-8",
      ".png": "image/png",
      ".svg": "image/svg+xml",
      ".txt": "text/plain; charset=utf-8",
      ".wasm": "application/wasm",
      ".webp": "image/webp",
      ".woff": "font/woff",
      ".woff2": "font/woff2",
    };

    function escapeAttribute(value) {
      return String(value).replace(/&/g, "&amp;").replace(/"/g, "&quot;");
    }

    function contentTypeFor(filePath) {
      return MIME_TYPES[path.extname(filePath).toLowerCase()] || "application/octet-stream";
    }

    function rootDirectoryFor(documentURI) {
      const folder = vscode.workspace.getWorkspaceFolder(documentURI);
      if (folder) {
        return folder.uri.fsPath;
      }
      return path.dirname(documentURI.fsPath);
    }

    function isWithinRoot(rootDir, targetPath) {
      const relative = path.relative(rootDir, targetPath);
      return relative === "" || (!relative.startsWith("..") && !path.isAbsolute(relative));
    }

    function realPathOrResolved(targetPath) {
      try {
        return fs.realpathSync(targetPath);
      } catch (_) {
        return path.resolve(targetPath);
      }
    }

    function startPreviewServer(document) {
      const rootDir = realPathOrResolved(rootDirectoryFor(document.uri));
      const docPath = realPathOrResolved(document.uri.fsPath);
      const token = crypto.randomBytes(16).toString("hex");
      const prefix = `/${token}/`;

      const server = http.createServer((req, res) => {
        if (req.method !== "GET" && req.method !== "HEAD") {
          res.writeHead(405);
          res.end();
          return;
        }
        let pathname;
        try {
          pathname = decodeURIComponent(new URL(req.url, "http://127.0.0.1").pathname);
        } catch (_) {
          res.writeHead(400);
          res.end();
          return;
        }
        if (!pathname.startsWith(prefix)) {
          res.writeHead(404);
          res.end();
          return;
        }
        const rel = pathname.slice(prefix.length);
        let resolved = path.resolve(rootDir, rel);
        if (!isWithinRoot(rootDir, resolved)) {
          res.writeHead(403);
          res.end();
          return;
        }
        if (resolved === docPath) {
          const body = Buffer.from(document.getText(), "utf8");
          res.writeHead(200, {
            "Content-Type": "text/html; charset=utf-8",
            "Cache-Control": "no-store",
            "Content-Length": body.length,
          });
          res.end(req.method === "HEAD" ? undefined : body);
          return;
        }
        fs.realpath(resolved, (realErr, realTarget) => {
          if (realErr || !isWithinRoot(rootDir, realTarget)) {
            res.writeHead(realErr ? 404 : 403);
            res.end();
            return;
          }
          fs.stat(realTarget, (statErr, stats) => {
            if (statErr) {
              res.writeHead(404);
              res.end();
              return;
            }
            const fileToServe = stats.isDirectory()
              ? path.join(realTarget, "index.html")
              : realTarget;
            fs.readFile(fileToServe, (err, data) => {
              if (err) {
                res.writeHead(404);
                res.end();
                return;
              }
              res.writeHead(200, {
                "Content-Type": contentTypeFor(fileToServe),
                "Cache-Control": "no-store",
                "Content-Length": data.length,
              });
              res.end(req.method === "HEAD" ? undefined : data);
            });
          });
        });
      });

      return new Promise((resolve, reject) => {
        server.once("error", reject);
        server.listen(0, "127.0.0.1", () => {
          const { port } = server.address();
          const relDoc = path
            .relative(rootDir, docPath)
            .split(path.sep)
            .map(encodeURIComponent)
            .join("/");
          resolve({
            server,
            url: `http://127.0.0.1:${port}${prefix}${relDoc}`,
          });
        });
      });
    }

    function buildShellHTML(previewURL) {
      return `<!DOCTYPE html>
    <html data-warren-html-preview="1">
    <head>
      <meta charset="utf-8">
      <style>
        html, body {
          margin: 0 !important;
          padding: 0 !important;
          width: 100%;
          height: 100%;
          overflow: hidden;
          background: #ffffff !important;
        }
        #preview {
          border: 0;
          width: 100%;
          height: 100%;
          display: block;
          background: #ffffff;
        }
      </style>
    </head>
    <body>
      <iframe id="preview" src="${escapeAttribute(previewURL)}"></iframe>
      <script>
        window.addEventListener("message", (event) => {
          if (event.data && event.data.type === "reload") {
            const frame = document.getElementById("preview");
            if (frame) {
              const url = new URL(event.data.url);
              url.searchParams.set("_warren_rev", String(Date.now()));
              frame.src = url.toString();
            }
          }
        });
      </script>
    </body>
    </html>`;
    }

    function activeDocumentURI(explicitURI) {
      if (explicitURI && explicitURI.scheme) {
        return explicitURI;
      }
      const activeTab = vscode.window.tabGroups.activeTabGroup?.activeTab;
      const input = activeTab?.input;
      if (input && input.uri) {
        return input.uri;
      }
      return vscode.window.activeTextEditor?.document.uri;
    }

    function activate(context) {
      const provider = {
        async resolveCustomTextEditor(document, webviewPanel) {
          webviewPanel.webview.options = {
            enableScripts: true,
          };
          const { server, url } = await startPreviewServer(document);
          webviewPanel.webview.html = buildShellHTML(url);

          let updateTimer = null;
          const scheduleReload = () => {
            if (updateTimer) {
              clearTimeout(updateTimer);
            }
            updateTimer = setTimeout(() => {
              updateTimer = null;
              webviewPanel.webview.postMessage({
                type: "reload",
                url,
              });
            }, 150);
          };

          const subscription = vscode.workspace.onDidChangeTextDocument((event) => {
            if (event.document.uri.toString() === document.uri.toString()) {
              scheduleReload();
            }
          });

          webviewPanel.onDidDispose(() => {
            if (updateTimer) {
              clearTimeout(updateTimer);
              updateTimer = null;
            }
            subscription.dispose();
            server.close();
          });
        },
      };

      context.subscriptions.push(
        vscode.window.registerCustomEditorProvider(VIEW_TYPE, provider, {
          webviewOptions: { retainContextWhenHidden: true },
          supportsMultipleEditorsPerDocument: false,
        }),
        vscode.commands.registerCommand("warren.htmlPreview.openSource", (uri) => {
          const target = activeDocumentURI(uri);
          if (target) {
            return vscode.commands.executeCommand("vscode.openWith", target, "default");
          }
        }),
        vscode.commands.registerCommand("warren.htmlPreview.openPreview", (uri) => {
          const target = activeDocumentURI(uri);
          if (target) {
            return vscode.commands.executeCommand("vscode.openWith", target, VIEW_TYPE);
          }
        })
      );
    }

    module.exports = { activate };
    """#

    nonisolated static func install(
        in extensionsDirectory: URL,
        fileManager: FileManager = .default
    ) throws {
        let extensionDirectory = extensionsDirectory.appendingPathComponent(
            directoryName,
            isDirectory: true
        )
        try fileManager.createDirectory(
            at: extensionDirectory,
            withIntermediateDirectories: true
        )
        try writeIfChanged(
            Data(manifestSource.utf8),
            to: extensionDirectory.appendingPathComponent("package.json")
        )
        try writeIfChanged(
            Data(scriptSource.utf8),
            to: extensionDirectory.appendingPathComponent("extension.js")
        )
        try registerInExtensionsManifestIfPresent(
            extensionDirectory: extensionDirectory,
            extensionsDirectory: extensionsDirectory,
            fileManager: fileManager
        )
    }

    private nonisolated static func writeIfChanged(_ data: Data, to url: URL) throws {
        if (try? Data(contentsOf: url)) == data { return }
        try data.write(to: url, options: .atomic)
    }

    /// Updates `extensions.json` when it already exists so `code-server` sees
    /// the bundled extension immediately instead of relying on a first-time
    /// directory scan. When `extensions.json` does not exist yet, `code-server`
    /// scans the directory and generates the manifest itself.
    private nonisolated static func registerInExtensionsManifestIfPresent(
        extensionDirectory: URL,
        extensionsDirectory: URL,
        fileManager: FileManager
    ) throws {
        let manifestURL = extensionsDirectory.appendingPathComponent("extensions.json")
        guard fileManager.fileExists(atPath: manifestURL.path),
              let existingData = try? Data(contentsOf: manifestURL),
              var entries = try? JSONSerialization.jsonObject(with: existingData)
                as? [[String: Any]] else {
            return
        }

        let path = extensionDirectory.standardizedFileURL.path
        let entry: [String: Any] = [
            "identifier": ["id": identifier],
            "version": version,
            "location": [
                "$mid": 1,
                "fsPath": path,
                "external": extensionDirectory.standardizedFileURL.absoluteString,
                "path": path,
                "scheme": "file",
            ],
            "relativeLocation": directoryName,
        ]

        entries.removeAll { item in
            let id = (item["identifier"] as? [String: Any])?["id"] as? String
            return id?.lowercased() == identifier
        }
        entries.append(entry)

        let updatedData = try JSONSerialization.data(
            withJSONObject: entries,
            options: [.sortedKeys]
        )
        try writeIfChanged(updatedData, to: manifestURL)
    }
}

enum WarrenEmbeddedEditorExtensionRegistry {
    static func installedExtensionIDs(
        in extensionsDirectory: URL,
        fileManager: FileManager = .default
    ) -> Set<String> {
        guard let extensionDirectories = try? fileManager.contentsOfDirectory(
            at: extensionsDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        return Set(extensionDirectories.compactMap { directory in
            let manifestURL = directory.appendingPathComponent("package.json")
            guard let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? JSONSerialization.jsonObject(with: data)
                    as? [String: Any],
                  let publisher = manifest["publisher"] as? String,
                  let name = manifest["name"] as? String,
                  !publisher.isEmpty,
                  !name.isEmpty else {
                return nil
            }
            return "\(publisher).\(name)".lowercased()
        })
    }
}

enum WarrenEmbeddedEditorPointerBridge {
    static let installationSource = #"""
    (() => {
        const stateKey = "__warrenPointerState";
        const cancelFunction = "__warrenCancelPointerInteraction";

        const originOf = (event) => ({
            clientX: event.clientX,
            clientY: event.clientY,
            screenX: event.screenX,
            screenY: event.screenY,
            ctrlKey: event.ctrlKey,
            metaKey: event.metaKey,
            altKey: event.altKey,
            shiftKey: event.shiftKey
        });

        window.addEventListener("pointerdown", (event) => {
            if (event.button !== 0 || !event.isPrimary) {
                return;
            }
            window[stateKey] = {
                target: event.target,
                pointerId: event.pointerId,
                pointerType: event.pointerType,
                isPrimary: event.isPrimary,
                startedAt: performance.now(),
                origin: originOf(event)
            };
        }, true);
        window.addEventListener("mousedown", (event) => {
            if (event.button !== 0 || window[stateKey]) {
                return;
            }
            // WebKit occasionally delivers Monaco's mouse event without the
            // corresponding PointerEvent during multi-click trackpad input.
            window[stateKey] = {
                target: event.target,
                pointerId: 1,
                pointerType: "mouse",
                isPrimary: true,
                startedAt: performance.now(),
                origin: originOf(event)
            };
        }, true);

        window.addEventListener("pointerup", (event) => {
            // Do not clear first: WKWebView may omit the following mouseup,
            // which would leave Monaco's mouse-driven selection monitor live.
            window[cancelFunction]?.(event);
        }, true);
        window.addEventListener("pointercancel", (event) => {
            window[cancelFunction]?.(event);
        }, true);
        window.addEventListener("lostpointercapture", (event) => {
            const state = window[stateKey];
            if (state && state.pointerId === event.pointerId) {
                window[cancelFunction]?.(event);
            }
        }, true);
        window.addEventListener("mouseup", (event) => {
            window[cancelFunction]?.(event);
        }, true);
        window.addEventListener("blur", () => {
            window[cancelFunction]?.();
        }, true);

        window[cancelFunction] = (sourceEvent, collapseToOrigin) => {
            const state = window[stateKey];
            if (!state || !state.target) {
                return;
            }
            window[stateKey] = null;

            try {
                if (state.target.hasPointerCapture?.(state.pointerId)) {
                    state.target.releasePointerCapture(state.pointerId);
                }
            } catch (_) {
                // The target may already be detached while switching workspaces.
            }

            // A stale press ended somewhere the user never pressed. Finish at
            // the original pointer position so Monaco collapses the selection
            // back to a caret instead of freezing the drifted range.
            const endpoint = collapseToOrigin && state.origin
                ? state.origin
                : sourceEvent;
            const coordinates = {
                clientX: endpoint?.clientX ?? 0,
                clientY: endpoint?.clientY ?? 0,
                screenX: endpoint?.screenX ?? 0,
                screenY: endpoint?.screenY ?? 0
            };
            const modifiers = collapseToOrigin
                ? (state.origin ?? {})
                : (endpoint ?? {});
            const pointerInit = {
                bubbles: true,
                cancelable: true,
                composed: true,
                pointerId: state.pointerId,
                pointerType: state.pointerType,
                isPrimary: state.isPrimary,
                button: 0,
                buttons: 0,
                ...coordinates,
                ctrlKey: modifiers.ctrlKey ?? false,
                metaKey: modifiers.metaKey ?? false,
                altKey: modifiers.altKey ?? false,
                shiftKey: modifiers.shiftKey ?? false
            };
            if (sourceEvent?.type !== "pointerup") {
                state.target.dispatchEvent(new PointerEvent("pointercancel", pointerInit));
                state.target.dispatchEvent(new PointerEvent("pointerup", pointerInit));
                window.dispatchEvent(new PointerEvent("pointerup", pointerInit));
            }

            const mouseInit = {
                bubbles: true,
                cancelable: true,
                composed: true,
                button: 0,
                buttons: 0,
                ...coordinates,
                ctrlKey: modifiers.ctrlKey ?? false,
                metaKey: modifiers.metaKey ?? false,
                altKey: modifiers.altKey ?? false,
                shiftKey: modifiers.shiftKey ?? false
            };
            if (sourceEvent?.type !== "mouseup") {
                state.target.dispatchEvent(new MouseEvent("mouseup", mouseInit));
                window.dispatchEvent(new MouseEvent("mouseup", mouseInit));
            }
        };

        const trackPressedPointer = (event) => {
            const state = window[stateKey];
            if (!state) {
                return;
            }
            if (event.buttons !== 0) {
                // The press is still moving; remember when it was last alive
                // so a later buttonless move can tell a fresh release from a
                // long-idle tap.
                state.lastActiveAt = performance.now();
                return;
            }
            // WKWebView can omit pointerup after a macOS tap-to-click gesture.
            // VS Code #146486 and nyaterm #243 document the same stale
            // selection: Monaco keeps dragging with no button held, so later
            // trackpad drift paints an unintended selection.
            event.stopImmediatePropagation();
            const idleForMs = performance.now()
                - (state.lastActiveAt ?? state.startedAt ?? 0);
            // A press that kept moving until now behaves like a normal
            // release that WebKit dropped; finish where the pointer is. A
            // press idle for a while followed by motion is a stray tap, so
            // collapse back to the original click position instead.
            window[cancelFunction](event, idleForMs > 300);
        };
        window.addEventListener("pointermove", trackPressedPointer, true);
        window.addEventListener("mousemove", trackPressedPointer, true);
    })();
    """#

    static let cancellationSource = "window.__warrenCancelPointerInteraction?.();"

    @MainActor
    static func install(in configuration: WKWebViewConfiguration) {
        configuration.userContentController.addUserScript(WKUserScript(
            source: installationSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
    }

    @MainActor
    static func cancel(in webView: WKWebView) {
        webView.evaluateJavaScript(cancellationSource, completionHandler: nil)
    }
}

enum WarrenEmbeddedEditorNativeSelectionBridge {
    static let installationSource = #"""
    (() => {
        const editorTextSelector = [
            ".monaco-editor .lines-content",
            ".monaco-editor .view-lines",
            ".monaco-editor .view-line"
        ].join(",");

        window.addEventListener("selectstart", (event) => {
            const target = event.target instanceof Element
                ? event.target
                : event.target?.parentElement;
            if (target?.closest(editorTextSelector)) {
                // Monaco renders its own selection. Letting WebKit also start a
                // DOM selection makes tap-to-click gestures remain selected.
                event.preventDefault();
            }
        }, true);
    })();
    """#

    @MainActor
    static func install(in configuration: WKWebViewConfiguration) {
        configuration.userContentController.addUserScript(WKUserScript(
            source: installationSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
    }
}

enum WarrenEmbeddedEditorChrome {
    static let reloadMessageHandlerName = "warrenEmbeddedEditor"
    static let readyMessage = "ready"

    /// The style node that paints the page ground.
    ///
    /// `appearanceSource` installs it and `appearanceRefreshSource` replaces it,
    /// so the id has to be one value rather than two matching literals.
    static let backgroundStyleElementID = "warren-editor-background-style"

    /// Paints the page ground and declares `color-scheme` before the workbench
    /// has loaded its own theme, so the editor does not flash an unstyled frame
    /// of the wrong appearance on every navigation.
    ///
    /// This is separate from `statusBarSource` because it is the only injected
    /// script whose content depends on the appearance preference: keeping the
    /// several hundred lines of layout observers appearance-independent means
    /// they stay a plain constant.
    static func appearanceSource(appearance: WarrenEmbeddedEditorAppearance) -> String {
        let palette = WarrenEmbeddedEditorPalette.resolved(for: appearance)
        let scheme = appearance == .light ? "light" : "dark"
        return #"""
        (() => {
            const background = "\#(palette.background)";
            const scheme = "\#(scheme)";
            const styleID = "\#(backgroundStyleElementID)";
            const install = () => {
                if (!document.documentElement) {
                    return false;
                }
                document.documentElement.style.setProperty(
                    "background-color",
                    background,
                    "important"
                );
                document.documentElement.style.colorScheme = scheme;
                const existing = document.getElementById(styleID);
                if (existing) {
                    existing.remove();
                }
                const style = document.createElement("style");
                style.id = styleID;
                style.textContent = `:root {
                    color-scheme: ${scheme} !important;
                }
                html,
                body,
                #workbench-container,
                .monaco-workbench {
                    background-color: ${background} !important;
                }`;
                document.documentElement.appendChild(style);
                return true;
            };

            if (!install()) {
                window.addEventListener("DOMContentLoaded", install, { once: true });
            }
        })();
        """#
    }

    /// Narrows the file tree to its minimum once the workbench has laid out.
    ///
    /// VS Code has no setting for the sidebar's width. Seeding the stored
    /// `workbench.sideBar.size` does not hold either: on a new workspace
    /// storage with a window no wider than 1024pt, the layout overrides it
    /// with `min(300, width / 4)`, and this editor's data store is
    /// non-persistent, so every open is that case. So the script drags the
    /// sidebar's own sash once, the way a person would, and the workbench
    /// keeps every later resize the person makes.
    ///
    /// The drag waits until the sidebar's width has held for one poll, since
    /// the workbench lays out more than once while it boots and a drag before
    /// the last layout is undone. It stops at the minimum width rather than
    /// past it: a drag past half the minimum closes the sidebar.
    /// The file tree's narrowest width: VS Code's own minimum for the sidebar.
    static let sidebarMinimumWidth = 170

    static let sidebarNarrowingSource = #"""
    (() => {
        const minimum = \#(sidebarMinimumWidth);
        let lastWidth = -1;
        let polls = 0;
        const narrow = () => {
            const sidebar = document.querySelector(".part.sidebar");
            const editor = document.querySelector(".part.editor");
            if (!sidebar || !editor) { return false; }
            const box = sidebar.getBoundingClientRect();
            if (box.width < 1 || box.width !== lastWidth) {
                lastWidth = box.width;
                return false;
            }
            if (box.width <= minimum + 1) { return true; }
            // The sash to drag is the sidebar's edge facing the editor.
            const onRight = editor.getBoundingClientRect().left < box.left;
            const edge = onRight ? box.left : box.right;
            const sash = [...document.querySelectorAll(".monaco-sash.vertical")].find(element => {
                const r = element.getBoundingClientRect();
                return r.height > box.height / 2 && Math.abs((r.left + r.width / 2) - edge) < 6;
            });
            if (!sash) { return false; }
            const r = sash.getBoundingClientRect();
            const y = r.top + r.height / 2;
            const x = r.left + r.width / 2;
            const shrink = box.width - minimum;
            const end = x + (onRight ? shrink : -shrink);
            // The sash follows mouse events, not pointer events: it starts on
            // its own mousedown and tracks moves on the window.
            const fire = (target, type, clientX) => target.dispatchEvent(new MouseEvent(type, {
                bubbles: true, cancelable: true, button: 0,
                buttons: type === "mouseup" ? 0 : 1, clientX, clientY: y,
            }));
            fire(sash, "mousedown", x);
            fire(window, "mousemove", end);
            fire(window, "mouseup", end);
            return true;
        };
        const timer = setInterval(() => {
            // A workbench that never lays out must not keep the timer.
            if (narrow() || ++polls > 120) { clearInterval(timer); }
        }, 250);
    })();
    """#

    static let statusBarSource = #"""
    (() => {
        let layoutObserver;
        let resizeObserver;
        let waitObserver;

        const setImportant = (element, property, value) => {
            if (element.style.getPropertyValue(property) === value
                && element.style.getPropertyPriority(property) === "important") {
                return;
            }
            element.style.setProperty(property, value, "important");
        };

        const pixels = (value, fallback) => {
            const parsed = Number.parseFloat(value);
            return Number.isFinite(parsed) ? parsed : fallback;
        };

        const installStyle = () => {
            if (document.getElementById("warren-workbench-fill-style")) {
                return;
            }
            const style = document.createElement("style");
            style.id = "warren-workbench-fill-style";
            style.textContent = `
                .monaco-workbench > .monaco-grid-view,
                .monaco-workbench > .monaco-grid-view .monaco-grid-branch-node,
                .monaco-workbench > .monaco-grid-view .monaco-split-view2,
                .monaco-workbench > .monaco-grid-view .monaco-split-view2
                    > .monaco-scrollable-element,
                .monaco-workbench > .monaco-grid-view .monaco-split-view2
                    > .monaco-scrollable-element > .split-view-container,
                .monaco-workbench > .monaco-grid-view .split-view-view > .part {
                    height: 100% !important;
                }
            `;
            document.documentElement.appendChild(style);
        };

        // Hiding the title bar through CSS alone leaves every nested split
        // sized as if the row were still visible; the reclaimed space leaks
        // out as a gap above the status bar. Re-stack each split of the
        // workbench grid so hidden rows collapse and the flexible content
        // rows absorb the freed height.
        const redistribute = () => {
            const gridRoot = document.querySelector(
                ".monaco-workbench > .monaco-grid-view"
            );
            if (!gridRoot || !gridRoot.isConnected) {
                return false;
            }
            waitObserver?.disconnect();
            installStyle();

            for (const split of gridRoot.querySelectorAll(".monaco-split-view2")) {
                const isVertical = split.classList.contains("vertical");
                const container = split.querySelector(
                    ":scope > .monaco-scrollable-element > .split-view-container"
                );
                if (!container) {
                    continue;
                }
                const rows = Array.from(container.children).filter((row) =>
                    row.classList.contains("split-view-view")
                );
                if (!rows.length) {
                    continue;
                }

                // Warren only ever removes the title bar row; hide it before
                // measuring so it contributes nothing to the stack.
                for (const row of rows) {
                    if (row.querySelector(".part.titlebar")) {
                        setImportant(row, "display", "none");
                    }
                }

                const axis = isVertical ? "top" : "left";
                const sizeProperty = isVertical ? "height" : "width";
                const extent = (row) => {
                    if (getComputedStyle(row).display === "none") {
                        return 0;
                    }
                    return pixels(
                        row.style.getPropertyValue(sizeProperty),
                        row.getBoundingClientRect()[sizeProperty]
                    );
                };
                const ordered = rows.slice().sort(
                    (first, second) =>
                        first.getBoundingClientRect()[axis]
                            - second.getBoundingClientRect()[axis]
                );
                let flexibleRow = null;
                for (const row of ordered) {
                    if (row.querySelector(".part.editor")) {
                        flexibleRow = row;
                        break;
                    }
                }
                flexibleRow ??= ordered.reduce(
                    (largest, row) =>
                        extent(row) >= extent(largest) ? row : largest,
                    ordered[0]
                );
                const fixedExtent = ordered.reduce(
                    (total, row) => row === flexibleRow ? total : total + extent(row),
                    0
                );
                const totalExtent = isVertical
                    ? container.clientHeight
                    : container.clientWidth;
                setImportant(
                    flexibleRow,
                    sizeProperty,
                    `${Math.max(totalExtent - fixedExtent, 0)}px`
                );
                let offset = 0;
                for (const row of ordered) {
                    setImportant(row, axis, `${offset}px`);
                    offset += extent(row);
                }
            }
            if (!layoutObserver) {
                let layoutTimer = null;
                const scheduleRedistribute = () => {
                    if (layoutTimer !== null) return;
                    layoutTimer = setTimeout(() => {
                        layoutTimer = null;
                        redistribute();
                    }, 16);
                };
                layoutObserver = new MutationObserver(scheduleRedistribute);
                layoutObserver.observe(gridRoot, {
                    subtree: true,
                    attributes: true,
                    attributeFilter: ["style"]
                });
            }
            if (!resizeObserver) {
                resizeObserver = new ResizeObserver(redistribute);
                resizeObserver.observe(gridRoot);
            }
            return true;
        };

        if (!redistribute()) {
            let pollTimer = null;
            const watch = () => {
                if (redistribute() && pollTimer) {
                    clearInterval(pollTimer);
                }
            };
            pollTimer = setInterval(() => {
                if (redistribute()) {
                    clearInterval(pollTimer);
                }
            }, 250);
            // Stop the safety net after 20 seconds to avoid busy-looping on
            // pages without a workbench grid.
            setTimeout(() => clearInterval(pollTimer), 20_000);
            const observeWhenParsed = () => {
                waitObserver = new MutationObserver(watch);
                waitObserver.observe(document.documentElement, {
                    childList: true,
                    subtree: true
                });
            };
            // At document-start the root element may not exist yet.
            if (document.documentElement) {
                observeWhenParsed();
            } else {
                window.addEventListener("DOMContentLoaded", observeWhenParsed, { once: true });
            }
        }
    })();


    (() => {
        const editorPartSelector = ".monaco-workbench .part.editor";
        const startupProgressSelector =
            ".monaco-workbench .part.editor .monaco-progress-container";
        let observer;
        let notified = false;
        const postReady = () => {
            window.webkit?.messageHandlers?.\#(reloadMessageHandlerName)
                ?.postMessage("\#(readyMessage)");
        };
        // Reveal only once the workbench stopped showing its startup
        // progress and icon fonts finished loading; otherwise the page is
        // visible but still unresponsive for a few seconds.
        const notifyWhenSettled = () => {
            if (notified
                || !document.querySelector(editorPartSelector)
                || document.querySelector(startupProgressSelector)) {
                return false;
            }
            notified = true;
            observer?.disconnect();
            requestAnimationFrame(() => {
                requestAnimationFrame(() => {
                    Promise.race([
                        document.fonts?.ready ?? Promise.resolve(),
                        new Promise((resolve) => setTimeout(resolve, 1500))
                    ]).then(postReady, postReady);
                });
            });
            return true;
        };

        if (!notifyWhenSettled()) {
            const watch = () => {
                notifyWhenSettled();
            };
            const observeWhenParsed = () => {
                observer = new MutationObserver(watch);
                observer.observe(document.documentElement, {
                    childList: true,
                    subtree: true
                });
            };
            // At document-start the root element may not exist yet.
            if (document.documentElement) {
                observeWhenParsed();
            } else {
                window.addEventListener("DOMContentLoaded", observeWhenParsed, { once: true });
            }
        }
    })();

    (() => {
        const hiddenClass = "warren-statusbar-hidden";
        const visibleItems = new Set([
            "status.scm.0",
            "status.problems",
            "status.debug",
            "status.progress",
            "status.message",
            "status.editor.selection",
            "status.editor.mode",
            "status.notifications"
        ]);

        let waitObserver;
        const attach = () => {
            const statusBar = document.querySelector(
                ".monaco-workbench .part.statusbar"
            );
            if (!statusBar) {
                return false;
            }
            waitObserver?.disconnect();

            const style = document.createElement("style");
            style.textContent = `.${hiddenClass} { display: none !important; }`;
            document.documentElement.appendChild(style);

            const trim = () => {
                for (const item of statusBar.querySelectorAll(".statusbar-item")) {
                    item.classList.toggle(hiddenClass, !visibleItems.has(item.id));
                }
            };
            trim();
            new MutationObserver(trim).observe(statusBar, {
                childList: true,
                subtree: true
            });
            return true;
        };

        if (!attach()) {
            const watch = () => {
                if (attach()) {
                    return;
                }
                waitObserver = new MutationObserver(attach);
                waitObserver.observe(document.documentElement, {
                    childList: true,
                    subtree: true
                });
            };
            if (document.documentElement) {
                watch();
            } else {
                window.addEventListener("DOMContentLoaded", watch, { once: true });
            }
        }
    })();

    (() => {
        const historyChangeSelector = [
            ".scm-history-view .history-item-change",
            ".scm-history-view .history-item-change .monaco-list-row"
        ].join(",");

        document.addEventListener("click", (event) => {
            if (event.button !== 0 || event.defaultPrevented) {
                return;
            }
            const target = event.target instanceof Element
                ? event.target
                : event.target?.parentElement;
            if (!target
                || target.closest(".action-label")
                || !target.closest(historyChangeSelector)) {
                return;
            }
            const change = target.closest(".history-item-change");
            const openFile = change?.querySelector(
                ".action-label.codicon-go-to-file"
            );
            if (!openFile) {
                return;
            }
            // Git's history rows open a diff by default. Warren's compact
            // history affordance is for navigating to the current file.
            event.preventDefault();
            event.stopImmediatePropagation();
            openFile.click();
        }, true);
    })();

    (() => {
        const controlClass = "warren-sidebar-control";
        let waitObserver;
        let syncObserver;
        let sidebarObserver;
        let headerObserver;
        let observedSidebar = null;
        let observedHeader = null;

        const injected = () =>
            !!document.querySelector(`.${controlClass}-files`);

        const installStyle = () => {
            if (document.getElementById("warren-sidebar-toolbar-style")) {
                return;
            }
            const style = document.createElement("style");
            style.id = "warren-sidebar-toolbar-style";
            style.textContent = `
                .monaco-workbench .part.titlebar {
                    display: none !important;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .monaco-action-bar
                    .actions-container {
                    align-items: center;
                    display: flex;
                    gap: 1px;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .monaco-action-bar
                    .actions-container
                    > .action-item:not(.${controlClass}) {
                    display: none !important;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    > .global-actions,
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    > .global-actions-left,
                .monaco-workbench .part.sidebar
                    > .title
                    > .global-actions,
                .monaco-workbench .part.sidebar
                    > .title
                    > .global-actions-left {
                    display: none !important;
                }
                .monaco-workbench .part.sidebar
                    > .title
                    > .title-actions,
                .monaco-workbench .part.sidebar
                    .scm-viewlet
                    .pane-header
                    > .actions,
                .monaco-workbench .part.sidebar
                    .scm-viewlet
                    .scm-provider
                    > .actions {
                    display: none !important;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass} {
                    align-items: center;
                    box-sizing: border-box;
                    display: flex;
                    height: 28px !important;
                    justify-content: center;
                    margin: 0 !important;
                    padding: 0 !important;
                    width: 28px !important;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass} > .action-label {
                    align-items: center;
                    border-radius: 5px;
                    box-sizing: border-box;
                    color: var(--vscode-activityBarTop-foreground);
                    cursor: pointer;
                    display: flex;
                    font-size: 16px !important;
                    height: 26px !important;
                    justify-content: center;
                    line-height: 16px !important;
                    margin: 0 !important;
                    padding: 0 !important;
                    text-decoration: none;
                    width: 26px !important;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass} > .action-label::before {
                    font-size: 16px !important;
                    height: 16px;
                    line-height: 16px !important;
                    text-align: center;
                    width: 16px;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass} > .action-label:hover {
                    background: var(--vscode-toolbar-hoverBackground);
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass} > .action-label:focus-visible {
                    outline: 1px solid var(--vscode-focusBorder);
                    outline-offset: -1px;
                }
                .monaco-workbench .part.sidebar
                    > .header-or-footer.header
                    .${controlClass}-markdown-preview.${controlClass}-hidden {
                    display: none !important;
                }
            `;
            document.documentElement.appendChild(style);
        };

        // VS Code's keybinding service still reads keyCode in the browser;
        // KeyboardEvent constructors leave it at zero. Most macOS bindings
        // resolve through metaKey (Cmd), while callers can override the
        // modifier for web-only bindings that explicitly use ctrlKey.
        const usesMetaModifier = () => /mac/i.test(navigator.platform ?? "");
        const sendShortcut = (key, code, preferredTarget, useMeta) => {
            const keyCode = key.toUpperCase().charCodeAt(0);
            const isMeta = useMeta ?? usesMetaModifier();
            const keyboardEvent = (type) => {
                const syntheticEvent = new KeyboardEvent(type, {
                    key,
                    code,
                    ctrlKey: !isMeta,
                    metaKey: isMeta,
                    shiftKey: true,
                    bubbles: true,
                    cancelable: true,
                    composed: true
                });
                Object.defineProperty(syntheticEvent, "keyCode", {
                    configurable: true,
                    value: keyCode
                });
                Object.defineProperty(syntheticEvent, "which", {
                    configurable: true,
                    value: keyCode
                });
                return syntheticEvent;
            };
            // Dispatch from the preferred editor target or focused element so
            // the event bubbles through the same path as a real keystroke. An
            // iframe swallows events behind its document boundary, so fall
            // back to the body.
            const focused = preferredTarget ?? document.activeElement;
            const target = !focused || focused.tagName === "IFRAME"
                ? document.body
                : focused;
            target.dispatchEvent(keyboardEvent("keydown"));
            target.dispatchEvent(keyboardEvent("keyup"));
        };
        const dispatchShortcut = (event, key, code, preferredTarget, useMeta) => {
            event.preventDefault();
            event.stopPropagation();
            sendShortcut(key, code, preferredTarget, useMeta);
        };

        const openSourceControl = (event) => {
            event.preventDefault();
            event.stopPropagation();
            const sourceControl = document.querySelector(
                ".part.sidebar > .header-or-footer.header "
                    + ".action-label.codicon-source-control-view-icon, "
                    + ".part.activitybar "
                    + ".action-label.codicon-source-control-view-icon"
            );
            if (sourceControl) {
                sourceControl.click();
                return;
            }
            // Older VS Code builds may not expose the activity bar action.
            // code-server's web Source Control binding uses Control on macOS.
            dispatchShortcut(event, "g", "KeyG", undefined, false);
        };

        const markdownPreviewTarget = () => document.querySelector(
            ".monaco-editor.focused .native-edit-context, "
                + ".monaco-editor .native-edit-context, "
                + ".monaco-editor.focused .inputarea, "
                + ".monaco-editor .inputarea"
        );

        const makeAction = ({ id, icon, label, activate }) => {
            const item = document.createElement("li");
            item.className = `action-item ${controlClass} ${controlClass}-${id}`;
            const action = document.createElement("a");
            action.className = `action-label codicon codicon-${icon}`;
            action.setAttribute("role", "button");
            action.setAttribute("aria-label", label);
            action.setAttribute("tabindex", "0");
            action.title = label;
            action.addEventListener("click", activate);
            action.addEventListener("keydown", (event) => {
                if (event.key === "Enter" || event.key === " ") {
                    activate(event);
                }
            });
            item.appendChild(action);
            return item;
        };

        const controls = [
            {
                id: "files",
                icon: "folder-opened",
                label: "Files",
                activate: (event) => dispatchShortcut(event, "e", "KeyE")
            },
            {
                id: "search",
                icon: "search",
                label: "Search",
                activate: (event) => dispatchShortcut(event, "f", "KeyF")
            },
            {
                id: "git",
                icon: "git-commit",
                label: "Git Commit Changes",
                activate: openSourceControl
            },
            {
                id: "markdown-preview",
                icon: "open-preview",
                label: "Toggle Preview",
                activate: (event) => {
                    const startedInSource = !!markdownPreviewTarget();
                    dispatchShortcut(
                        event,
                        "v",
                        "KeyV",
                        markdownPreviewTarget()
                    );
                    // The first invocation from a source editor may race the
                    // preview extension's activation; retry once only if the
                    // source editor is still mounted so we never bounce back.
                    if (startedInSource) {
                        setTimeout(() => {
                            const target = markdownPreviewTarget();
                            if (target) {
                                sendShortcut("v", "KeyV", target);
                            }
                        }, 350);
                    }
                }
            },
            {
                id: "reload",
                icon: "refresh",
                label: "Reload Editor",
                activate: (event) => {
                    event.preventDefault();
                    event.stopPropagation();
                    window.webkit?.messageHandlers?.\#(reloadMessageHandlerName)
                        ?.postMessage("reload");
                }
            }
        ];
        let previewControl;
        let previewVisibilityObserver;
        let previewTimer = null;

        const attach = () => {
            const workbench = document.querySelector(".monaco-workbench");
            if (!workbench) {
                return false;
            }
            waitObserver?.disconnect();
            installStyle();

            const watchHeader = () => {
                const sidebar = workbench.querySelector(".part.sidebar");
                if (sidebar && sidebar !== observedSidebar) {
                    sidebarObserver?.disconnect();
                    observedSidebar = sidebar;
                    sidebarObserver = new MutationObserver(sync);
                    sidebarObserver.observe(sidebar, {
                        childList: true,
                        subtree: false
                    });
                }
                const header = workbench.querySelector(
                    ".part.sidebar > .header-or-footer.header"
                );
                if (header && header !== observedHeader) {
                    headerObserver?.disconnect();
                    observedHeader = header;
                    headerObserver = new MutationObserver(sync);
                    headerObserver.observe(header, {
                        childList: true,
                        subtree: true
                    });
                }
                if (observedSidebar && observedHeader) {
                    syncObserver?.disconnect();
                }
            };

            const sync = () => {
                watchHeader();
                const actions = workbench.querySelector(
                    ".part.sidebar > .header-or-footer.header "
                        + ".monaco-action-bar .actions-container"
                );
                if (!actions) {
                    return;
                }
                if (actions.querySelector(`.${controlClass}-files`)) {
                    return;
                }
                const isPreviewableMode = (mode) =>
                    /^\s*(markdown|html)\s*$/i.test(mode);
                const isPreviewablePath = (value) =>
                    /\.(md|markdown|mdown|mkd|mkdn|mdx|html?)(?:$|[?#,\s])/i.test(value);
                const isMarkdown = () => {
                    const editor = workbench.querySelector(
                        ".monaco-editor.focused, .monaco-editor"
                    );
                    if (editor?.getAttribute("data-mode-id")) {
                        return isPreviewableMode(editor.getAttribute("data-mode-id"));
                    }
                    // VS Code 1.112 replaced Monaco's data-mode-id with the
                    // status bar language item and data-uri on .monaco-editor.
                    // Prefer the status bar mode when present (handles untitled
                    // and extensionless Markdown/HTML), and fall back to
                    // data-uri or the active editor tab (for preview webviews).
                    const mode = workbench.querySelector(
                        '[id="status.editor.mode"]'
                    );
                    const modeName = mode?.getAttribute("aria-label")
                        ?? mode?.textContent
                        ?? "";
                    if (modeName.trim()) {
                        return isPreviewableMode(modeName);
                    }
                    const uri = editor?.getAttribute("data-uri") ?? "";
                    if (uri) {
                        return isPreviewablePath(uri);
                    }
                    const activeTab = workbench.querySelector(
                        ".part.editor .tab.active"
                    );
                    const tabName = activeTab?.getAttribute("data-resource-name")
                        ?? activeTab?.getAttribute("aria-label")
                        ?? activeTab?.textContent
                        ?? "";
                    return isPreviewablePath(tabName);
                };
                previewControl = undefined;
                const mountedControls = controls.map((control) => {
                    const item = makeAction(control);
                    if (control.id === "markdown-preview") {
                        previewControl = item;
                    }
                    return item;
                });
                actions.append(...mountedControls);
                const syncPreviewVisibility = () => {
                    previewControl?.classList.toggle(
                        `${controlClass}-hidden`,
                        !isMarkdown()
                    );
                };
                syncPreviewVisibility();
                previewVisibilityObserver?.disconnect();
                if (previewTimer !== null) {
                    clearTimeout(previewTimer);
                    previewTimer = null;
                }
                const schedulePreviewSync = () => {
                    if (previewTimer !== null) return;
                    previewTimer = setTimeout(() => {
                        previewTimer = null;
                        syncPreviewVisibility();
                    }, 16);
                };
                previewVisibilityObserver = new MutationObserver(schedulePreviewSync);
                previewVisibilityObserver.observe(workbench, {
                    attributes: true,
                    attributeFilter: ["aria-label", "class", "data-mode-id", "data-uri"],
                    childList: true,
                    subtree: true
                });
            };

            sync();
            // Observe the whole workbench only until the sidebar header mounts.
            // Once headerObserver and sidebarObserver are attached, broad
            // workbench observation stops while action-bar re-renders (from
            // startup hydration, sash narrowing, or resizes) still re-inject
            // the controls immediately.
            syncObserver?.disconnect();
            if (!observedSidebar || !observedHeader) {
                syncObserver = new MutationObserver(sync);
                syncObserver.observe(workbench, {
                    childList: true,
                    subtree: true
                });
            }
            return true;
        };

        if (!attach() || !injected()) {
            let pollTimer = null;
            const watch = () => {
                if (injected() && pollTimer) {
                    clearInterval(pollTimer);
                    waitObserver?.disconnect();
                    return;
                }
                attach();
            };
            pollTimer = setInterval(() => {
                if (injected()) {
                    clearInterval(pollTimer);
                    waitObserver?.disconnect();
                    return;
                }
                attach();
            }, 250);
            // Stop the safety net after 20 seconds; a workbench that never
            // renders the sidebar header cannot host the controls.
            setTimeout(() => clearInterval(pollTimer), 20_000);
            const observeWhenParsed = () => {
                waitObserver = new MutationObserver(watch);
                waitObserver.observe(document.documentElement, {
                    childList: true,
                    subtree: true
                });
            };
            // At document-start the root element may not exist yet.
            if (document.documentElement) {
                observeWhenParsed();
            } else {
                window.addEventListener("DOMContentLoaded", observeWhenParsed, { once: true });
            }
        }
    })();
    """#

    @MainActor
    static func install(
        in configuration: WKWebViewConfiguration,
        appearance: WarrenEmbeddedEditorAppearance
    ) {
        configuration.userContentController.addUserScript(WKUserScript(
            source: appearanceSource(appearance: appearance),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        configuration.userContentController.addUserScript(WKUserScript(
            source: statusBarSource,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        ))
        configuration.userContentController.addUserScript(WKUserScript(
            source: WarrenEmbeddedEditorPreviewTheme.source(appearance: appearance),
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        // Last, and at document end: it only acts once the workbench has laid
        // out, so it has nothing to do before the scripts above.
        configuration.userContentController.addUserScript(WKUserScript(
            source: sidebarNarrowingSource,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
    }
}

enum WarrenEmbeddedEditorPreviewTheme {
    static let styleElementID = "warren-markdown-preview-style"

    /// Markdown previews render in their own webview frame, which does not
    /// inherit the workbench's `color-scheme`. The `var(...)` fallbacks only
    /// apply before the workbench has published its theme variables, so they
    /// have to be on the right side of the appearance too.
    static func source(appearance: WarrenEmbeddedEditorAppearance) -> String {
        let palette = WarrenEmbeddedEditorPalette.resolved(for: appearance)
        let scheme = appearance == .light ? "light" : "dark"
        return #"""
        (() => {
            const previewPath = "/vs/workbench/contrib/webview/browser/pre/";
            if (!window.location.href.includes(previewPath)) {
                return;
            }

            const styleID = "\#(styleElementID)";
            const install = () => {
                if (!document.documentElement) {
                    return false;
                }
                const existing = document.getElementById(styleID);
                if (existing) {
                    existing.remove();
                }
                const style = document.createElement("style");
                style.id = styleID;
                style.textContent = `
                    :root:not([data-warren-html-preview]),
                    html:not([data-warren-html-preview]),
                    html:not([data-warren-html-preview]) body {
                        color-scheme: \#(scheme) !important;
                    }
                    html:not([data-warren-html-preview]),
                    html:not([data-warren-html-preview]) body {
                        background-color: var(--vscode-editor-background, \#(palette.background)) !important;
                        color: var(--vscode-editor-foreground, \#(palette.foreground)) !important;
                    }
                `;
                document.documentElement.appendChild(style);
                return true;
            };

            if (!install()) {
                window.addEventListener("DOMContentLoaded", install, { once: true });
            }
        })();
        """#
    }
}

enum WarrenEmbeddedEditorNavigationDecision: Equatable {
    case allow
    case openExternally
    case cancel
}

enum WarrenEmbeddedEditorNavigationPolicy {
    static func decision(for destination: URL) -> WarrenEmbeddedEditorNavigationDecision {
        if destination.absoluteString == "about:srcdoc"
            || destination.absoluteString == "about:blank" {
            return .allow
        }
        guard let scheme = destination.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            // vscode-webview:// and vscode-resource:// are handled by the
            // embedded editor. Never hand custom schemes to macOS, otherwise
            // NSWorkspace may show an application chooser.
            return .cancel
        }
        if destination.host == "127.0.0.1" {
            return .allow
        }
        return .openExternally
    }
}

enum WarrenEmbeddedEditorPointerBoundary {
    enum Action: Equatable {
        case cancelInactiveEditors
        case cancelAllAfterDispatch
        case none
    }

    static func action(for eventType: NSEvent.EventType) -> Action {
        switch eventType {
        case .leftMouseDown:
            .cancelInactiveEditors
        case .leftMouseUp:
            .cancelAllAfterDispatch
        default:
            .none
        }
    }

    /// Whether a pointer event moves the keyboard into or out of the editor
    /// region, or says nothing about it.
    ///
    /// The press is the decision: it is what hands AppKit's first responder to
    /// the web content, or takes it away. The release carries the same location,
    /// so acting on it too would only repeat the answer — and a release outside
    /// the region that ends a drag started inside it would wrongly read as
    /// leaving. `nil` means this event decides nothing.
    static func keyboardFocusChange(
        for eventType: NSEvent.EventType,
        hitEditor: Bool
    ) -> Bool? {
        guard eventType == .leftMouseDown else { return nil }
        return hitEditor
    }
}

enum WarrenEmbeddedEditorPageVisibility {
    @MainActor
    static func conceal(_ webView: WKWebView) {
        webView.isHidden = true
    }

    @MainActor
    static func reveal(_ webView: WKWebView) {
        webView.isHidden = false
    }
}

@MainActor
private final class WarrenEmbeddedEditorNavigationDelegate:
    NSObject,
    WKNavigationDelegate,
    WKScriptMessageHandler
{
    private var revealFallbacks: [ObjectIdentifier: Task<Void, Never>] = [:]

    func webView(
        _ webView: WKWebView,
        didStartProvisionalNavigation navigation: WKNavigation?
    ) {
        cancelRevealFallback(for: webView)
        WarrenEmbeddedEditorPageVisibility.conceal(webView)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        scheduleRevealFallback(for: webView)
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
    ) {
        guard let destination = navigationAction.request.url else {
            decisionHandler(.cancel)
            return
        }
        switch WarrenEmbeddedEditorNavigationPolicy.decision(for: destination) {
        case .allow:
            decisionHandler(.allow)
        case .openExternally:
            NSWorkspace.shared.open(destination)
            decisionHandler(.cancel)
        case .cancel:
            decisionHandler(.cancel)
        }
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == WarrenEmbeddedEditorChrome.reloadMessageHandlerName,
              let action = message.body as? String,
              let webView = message.webView else { return }
        switch action {
        case WarrenEmbeddedEditorChrome.readyMessage:
            cancelRevealFallback(for: webView)
            WarrenEmbeddedEditorPageVisibility.reveal(webView)
        case "reload":
            reload(webView)
        default:
            break
        }
    }

    func reload(_ webView: WKWebView) {
        cancelRevealFallback(for: webView)
        WarrenEmbeddedEditorPointerBridge.cancel(in: webView)
        WarrenEmbeddedEditorPageVisibility.conceal(webView)
        webView.stopLoading()
        webView.reloadFromOrigin()
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        cancelRevealFallback(for: webView)
        WarrenEmbeddedEditorPointerBridge.cancel(in: webView)
        WarrenEmbeddedEditorPageVisibility.conceal(webView)
        webView.reload()
    }

    private func scheduleRevealFallback(for webView: WKWebView) {
        let identifier = ObjectIdentifier(webView)
        cancelRevealFallback(for: webView)
        // The workbench keeps initializing after the document finishes
        // loading; give the settled readiness signal room to fire before
        // falling back to a plain reveal.
        revealFallbacks[identifier] = Task { @MainActor [weak self, weak webView] in
            defer { self?.revealFallbacks.removeValue(forKey: identifier) }
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled,
                  let webView,
                  webView.isHidden else { return }
            WarrenEmbeddedEditorPageVisibility.reveal(webView)
        }
    }

    private func cancelRevealFallback(for webView: WKWebView) {
        let identifier = ObjectIdentifier(webView)
        revealFallbacks.removeValue(forKey: identifier)?.cancel()
    }
}

private final class WarrenEmbeddedEditorWKWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if window != nil, newWindow == nil {
            WarrenEmbeddedEditorPointerBridge.cancel(in: self)
        }
        super.viewWillMove(toWindow: newWindow)
    }

    /// The color behind the page, shown during load and when the page is
    /// rubber-banded past its own edge.
    ///
    /// A `CGColor` on a layer cannot be appearance-dynamic the way an `NSColor`
    /// can, so the view repaints it itself rather than relying on AppKit to
    /// re-resolve it. Without this, switching appearance leaves an Ember-dark
    /// band around a light workbench until the editor is relaunched.
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyPageGround()
    }

    func applyPageGround() {
        // Read the native token rather than parsing the palette's CSS string:
        // the ground behind the page has to be the same value the surrounding
        // SwiftUI pane paints, or the seam shows during load.
        let scheme: ColorScheme =
            effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light
        let ground = NSColor(WarrenColorTokens.resolved(for: scheme).background)
        wantsLayer = true
        layer?.backgroundColor = ground.cgColor
        underPageBackgroundColor = ground
    }
}

@MainActor
final class WarrenEmbeddedEditorWebViewStorage {
    /// Keep each workspace's browser state alive independently of its cached
    /// WebView. The default WebKit store is shared by every view for this
    /// origin, while a non-persistent store gives each workspace an isolated
    /// in-memory namespace for the lifetime of the editor server.
    private var dataStores: [String: WKWebsiteDataStore] = [:]

    static func makeIsolatedDataStore() -> WKWebsiteDataStore {
        .nonPersistent()
    }

    func dataStore(for workspacePath: String) -> WKWebsiteDataStore {
        if let dataStore = dataStores[workspacePath] {
            return dataStore
        }
        let dataStore = Self.makeIsolatedDataStore()
        dataStores[workspacePath] = dataStore
        return dataStore
    }

    func removeAll() {
        dataStores.removeAll()
    }
}

@MainActor
final class WarrenEmbeddedEditorModel: ObservableObject {
    typealias ExecutableResolver = ([String: String]) -> URL?

    enum Phase: Equatable {
        case idle
        case preparing
        case starting
        case ready(URL)
        case unavailable
        case failed(String)
    }

    @Published private(set) var activeWorkspacePath: String?
    @Published private(set) var phase: Phase = .idle
    /// True once the user has clicked into the editor region, until they click
    /// back out of it.
    ///
    /// RFC 0021 §3.2 leaves focus routing to Warren, and until this existed only
    /// the terminal-to-editor direction was routed: the editor took AppKit's
    /// first responder, while every consumer that asks "where is the keyboard"
    /// — the pane's own focus mark, the terminal's focus intent, and the PTY
    /// focus report — still answered "the terminal".
    ///
    /// Derived from the pointer boundary below rather than from
    /// `becomeFirstResponder`: a click lands on a WKWebView's internal content
    /// view, so the WKWebView subclass is never asked to become first responder
    /// and cannot report it. This therefore tracks the pointer specifically, and
    /// a Tab into the region from the keyboard is not observed.
    @Published private(set) var hasKeyboardFocus = false

    // Keep the current and two most recently used workspaces warm without
    // letting workspace switching grow WebKit memory usage without a bound.
    private static let maximumCachedWebViews = 3
    private var webViews: [String: WKWebView] = [:]
    private var webViewOrder: [String] = []
    private let webViewStorage = WarrenEmbeddedEditorWebViewStorage()
    private var requestedWorkspacePaths: Set<String> = []
    private var process: Process?
    private var processGroupID: pid_t?
    private var sessionSocketURL: URL?
    private struct PendingOpenFile {
        let workspacePath: String
        let filePath: String
        let line: Int?
        let column: Int?
    }
    private var pendingOpenFile: PendingOpenFile?
    private var launchTask: Task<Void, Never>?
    private var monitorTask: Task<Void, Never>?
    private var extensionTask: Task<Void, Never>?
    private var mouseEventMonitor: Any?
    private var generation = UUID()
    /// Runs the abandoned-server sweep once, off the main actor, from `init`.
    ///
    /// It starts here rather than in `stop()`'s counterpart because the leaks
    /// this collects were left by a process that never reached `stop()` at all.
    /// It is not started lazily from `launch` so the sweep has the whole gap
    /// between app launch and the first editor open to finish in.
    private var abandonedServerReaping: Task<Void, Never>?
    private let environment: [String: String]
    private let supportDirectory: URL
    private let executableResolver: ExecutableResolver
    private let navigationDelegate = WarrenEmbeddedEditorNavigationDelegate()
    /// The appearance the editor is currently painted in.
    ///
    /// Held rather than read on demand because `writeManagedSettings` runs
    /// `nonisolated`, off the main actor, and cannot touch `NSApp`. The surface
    /// feeds this from SwiftUI's `colorScheme`, which is the only observer that
    /// sees both the preference and a system appearance change. The initial
    /// value covers the window between `init` and that first update.
    private(set) var currentAppearance: WarrenEmbeddedEditorAppearance = .resolvedFromApplication()

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        supportDirectory: URL? = nil,
        executableResolver: @escaping ExecutableResolver = WarrenEmbeddedEditorExecutableResolver.resolve
    ) {
        self.environment = environment
        self.supportDirectory = supportDirectory
            ?? WarrenEmbeddedEditorLocations.supportDirectory
        self.executableResolver = executableResolver

        let sessionsDirectory = WarrenEmbeddedEditorLocations
            .sessionsDirectory(in: self.supportDirectory)
        abandonedServerReaping = Task.detached(priority: .utility) {
            _ = WarrenEmbeddedEditorServerReaper.reap(sessionsDirectory: sessionsDirectory)
        }
    }

    isolated deinit {
        if let mouseEventMonitor {
            NSEvent.removeMonitor(mouseEventMonitor)
        }
        launchTask?.cancel()
        monitorTask?.cancel()
        extensionTask?.cancel()
        if let process {
            Self.terminate(process: process, groupID: processGroupID)
        }
        Self.removeSessionSocket(at: sessionSocketURL)
    }

    func openFile(
        workspacePath: String,
        filePath: String,
        line: Int? = nil,
        column: Int? = nil
    ) {
        if case .ready(let serverURL) = phase {
            activeWorkspacePath = workspacePath
            requestedWorkspacePaths = [workspacePath]
            pendingOpenFile = nil
            ensureWebView(
                workspacePath: workspacePath,
                serverURL: serverURL,
                filePath: filePath,
                line: line,
                column: column
            )
            return
        }
        pendingOpenFile = PendingOpenFile(
            workspacePath: workspacePath,
            filePath: filePath,
            line: line,
            column: column
        )
        activate(workspacePath: workspacePath)
    }

    func activate(workspacePath: String, force: Bool = false) {
        activeWorkspacePath = workspacePath
        requestedWorkspacePaths = [workspacePath]

        if !force {
            switch phase {
            case .preparing, .starting:
                return
            case .ready(let serverURL):
                ensureWebView(workspacePath: workspacePath, serverURL: serverURL)
                return
            case .idle, .unavailable, .failed:
                break
            }
        }

        let requestedPaths = requestedWorkspacePaths
        stop(resetPhase: false)
        requestedWorkspacePaths = requestedPaths
        activeWorkspacePath = workspacePath
        phase = .preparing
        let requestGeneration = UUID()
        generation = requestGeneration
        launchTask = Task { [weak self] in
            await self?.launch(generation: requestGeneration)
        }
    }

    /// Starts the shared local editor server and optionally loads a concealed
    /// workspace web view before the editor pane is opened.
    func prewarm(workspacePath: String? = nil) {
        if let workspacePath {
            activeWorkspacePath = workspacePath
            requestedWorkspacePaths = [workspacePath]
        }
        guard executableResolver(environment) != nil else { return }
        switch phase {
        case .idle, .unavailable, .failed:
            break
        case .preparing, .starting:
            return
        case .ready(let serverURL):
            if let workspacePath {
                ensureWebView(workspacePath: workspacePath, serverURL: serverURL)
            }
            return
        }
        let prewarmGeneration = UUID()
        generation = prewarmGeneration
        phase = .preparing
        launchTask = Task { [weak self] in
            await self?.launch(generation: prewarmGeneration)
        }
    }

    func stop() {
        stop(resetPhase: true)
    }

    func webView(workspacePath: String) -> WKWebView? {
        webViews[workspacePath]
    }

    private func stop(resetPhase: Bool) {
        generation = UUID()
        launchTask?.cancel()
        launchTask = nil
        monitorTask?.cancel()
        monitorTask = nil
        extensionTask?.cancel()
        extensionTask = nil
        clearWebViews()
        let processToStop = process
        let processGroupToStop = processGroupID
        let sessionSocketToRemove = sessionSocketURL
        process = nil
        processGroupID = nil
        sessionSocketURL = nil
        if let processToStop {
            Self.terminate(process: processToStop, groupID: processGroupToStop)
        }
        Self.removeSessionSocket(at: sessionSocketToRemove)
        activeWorkspacePath = nil
        requestedWorkspacePaths = []
        if resetPhase {
            pendingOpenFile = nil
            phase = .idle
        }
    }

    private func launch(generation: UUID) async {
        guard let executableURL = executableResolver(environment) else {
            guard isCurrent(generation) else { return }
            phase = .unavailable
            return
        }

        // A server this instance is about to start must not be mistaken for an
        // abandoned one, so the sweep settles before anything is launched. The
        // task is kept rather than cleared so a launch that follows a forced
        // one waits for the same sweep instead of running ahead of it.
        await finishAbandonedServerReaping()
        guard isCurrent(generation), !Task.isCancelled else { return }

        var launchedProcess: Process?
        var launchedProcessGroupID: pid_t?
        var launchedSessionSocketURL: URL?
        do {
            let port = try Self.reserveLoopbackPort()
            let configuration = WarrenEmbeddedEditorConfiguration(
                executableURL: executableURL,
                userDataDirectory: supportDirectory.appendingPathComponent(
                    "user-data",
                    isDirectory: true
                ),
                extensionsDirectory: supportDirectory.appendingPathComponent(
                    "extensions",
                    isDirectory: true
                ),
                port: port,
                sessionSocket: supportDirectory
                    .appendingPathComponent("sessions", isDirectory: true)
                    .appendingPathComponent("\(UUID().uuidString).sock")
            )
            launchedSessionSocketURL = configuration.sessionSocket
            sessionSocketURL = configuration.sessionSocket
            try await Self.prepare(
                configuration: configuration,
                appearance: currentAppearance
            )
            guard isCurrent(generation), !Task.isCancelled else {
                if isCurrent(generation) {
                    let sessionSocketToRemove = sessionSocketURL
                    sessionSocketURL = nil
                    Self.removeSessionSocket(at: sessionSocketToRemove)
                }
                return
            }

            phase = .starting
            let process = Process()
            process.executableURL = configuration.executableURL
            process.arguments = configuration.serverArguments
            process.environment = environment.merging([
                "CS_DISABLE_GETTING_STARTED_OVERRIDE": "1",
            ]) { _, new in new }
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            launchedProcess = process
            launchedProcessGroupID = Self.processGroupID(for: process.processIdentifier)
            self.process = process
            self.processGroupID = launchedProcessGroupID

            try await waitUntilReady(
                at: configuration.serverURL,
                process: process,
                generation: generation
            )
            guard isCurrent(generation), !Task.isCancelled else {
                stopLaunchedProcessIfCurrent(
                    launchedProcess,
                    groupID: launchedProcessGroupID
                )
                clearSessionSocketIfCurrent(launchedSessionSocketURL)
                return
            }
            for path in requestedWorkspacePaths.sorted() {
                if let pending = pendingOpenFile, pending.workspacePath == path {
                    ensureWebView(
                        workspacePath: path,
                        serverURL: configuration.serverURL,
                        filePath: pending.filePath,
                        line: pending.line,
                        column: pending.column
                    )
                    pendingOpenFile = nil
                } else {
                    ensureWebView(workspacePath: path, serverURL: configuration.serverURL)
                }
            }
            phase = .ready(configuration.serverURL)
            installManagedExtensions(configuration: configuration)
            monitor(
                process: process,
                groupID: launchedProcessGroupID,
                generation: generation
            )
        } catch is CancellationError {
            stopLaunchedProcessIfCurrent(
                launchedProcess,
                groupID: launchedProcessGroupID
            )
            clearSessionSocketIfCurrent(launchedSessionSocketURL)
            return
        } catch {
            let shouldReport = isCurrent(generation)
            stopLaunchedProcessIfCurrent(
                launchedProcess,
                groupID: launchedProcessGroupID
            )
            clearSessionSocketIfCurrent(launchedSessionSocketURL)
            guard shouldReport else { return }
            phase = .failed(error.localizedDescription)
        }
    }

    private func finishAbandonedServerReaping() async {
        guard let reaping = abandonedServerReaping else { return }
        _ = await reaping.value
    }

    private func isCurrent(_ requestGeneration: UUID) -> Bool {
        generation == requestGeneration
    }

    private func stopLaunchedProcessIfCurrent(
        _ launchedProcess: Process?,
        groupID: pid_t?
    ) {
        guard let launchedProcess,
              let currentProcess = process,
              currentProcess === launchedProcess else { return }
        process = nil
        processGroupID = nil
        let sessionSocketToRemove = sessionSocketURL
        sessionSocketURL = nil
        Self.terminate(process: launchedProcess, groupID: groupID)
        Self.removeSessionSocket(at: sessionSocketToRemove)
    }

    private func clearSessionSocketIfCurrent(_ launchedSocket: URL?) {
        guard let launchedSocket,
              sessionSocketURL == launchedSocket else { return }
        sessionSocketURL = nil
        Self.removeSessionSocket(at: launchedSocket)
    }

    private func monitor(
        process: Process,
        groupID: pid_t?,
        generation: UUID
    ) {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            while !Task.isCancelled, process.isRunning {
                try? await Task.sleep(for: .seconds(1))
            }
            guard !Task.isCancelled,
                  let self,
                  self.isCurrent(generation) else { return }
            self.process = nil
            self.processGroupID = nil
            let sessionSocketToRemove = self.sessionSocketURL
            self.sessionSocketURL = nil
            Self.terminate(process: process, groupID: groupID)
            Self.removeSessionSocket(at: sessionSocketToRemove)
            self.clearWebViews()
            self.phase = .failed("code-server stopped. Retry to reopen the editor.")
        }
    }

    private func ensureWebView(
        workspacePath: String,
        serverURL: URL,
        filePath: String? = nil,
        line: Int? = nil,
        column: Int? = nil
    ) {
        if let existingWebView = webViews[workspacePath] {
            touchWebView(workspacePath)
            if let filePath {
                let targetURL = WarrenEmbeddedEditorConfiguration.workspaceURL(
                    serverURL: serverURL,
                    path: workspacePath,
                    filePath: filePath,
                    line: line,
                    column: column
                )
                WarrenEmbeddedEditorPointerBridge.cancel(in: existingWebView)
                WarrenEmbeddedEditorPageVisibility.conceal(existingWebView)
                existingWebView.stopLoading()
                existingWebView.load(URLRequest(url: targetURL))
            }
            return
        }
        objectWillChange.send()
        webViews[workspacePath] = makeWebView(
            workspacePath: workspacePath,
            url: WarrenEmbeddedEditorConfiguration.workspaceURL(
                serverURL: serverURL,
                path: workspacePath,
                filePath: filePath,
                line: line,
                column: column
            )
        )
        touchWebView(workspacePath)
        evictExcessWebViews()
    }

    private func touchWebView(_ workspacePath: String) {
        webViewOrder.removeAll { $0 == workspacePath }
        webViewOrder.append(workspacePath)
    }

    private func evictExcessWebViews() {
        while webViews.count > Self.maximumCachedWebViews {
            guard let workspacePath = webViewOrder.first(where: {
                $0 != activeWorkspacePath && !requestedWorkspacePaths.contains($0)
            }) ?? webViewOrder.first(where: { $0 != activeWorkspacePath }) else {
                return
            }
            webViewOrder.removeAll { $0 == workspacePath }
            guard let webView = webViews.removeValue(forKey: workspacePath) else {
                continue
            }
            disposeWebView(webView)
        }
    }

    /// Repaints the editor for a new appearance without restarting it.
    ///
    /// Three things have to move together, because each covers a surface the
    /// others do not:
    ///
    /// - `settings.json`, which the editor server reads when serving the page.
    /// - The user scripts themselves, so the *next* navigation starts on the new
    ///   appearance rather than flashing the old one.
    /// - Live web views, which must reload from origin so code-server picks up
    ///   the updated theme settings while keeping open tabs and edits intact.
    func applyAppearance(_ appearance: WarrenEmbeddedEditorAppearance) {
        guard appearance != currentAppearance else { return }
        currentAppearance = appearance

        let settingsDirectory = supportDirectory
            .appendingPathComponent("user-data", isDirectory: true)
        Task { @MainActor [weak self] in
            guard let self else { return }
            await Task.detached(priority: .utility) {
                try? Self.writeManagedSettings(
                    settingsDirectory: settingsDirectory,
                    appearance: appearance
                )
            }.value

            guard self.currentAppearance == appearance else { return }

            for webView in self.webViews.values {
                (webView as? WarrenEmbeddedEditorWKWebView)?.applyPageGround()
                let controller = webView.configuration.userContentController
                controller.removeAllUserScripts()
                WarrenEmbeddedEditorPointerBridge.install(in: webView.configuration)
                WarrenEmbeddedEditorNativeSelectionBridge.install(in: webView.configuration)
                WarrenEmbeddedEditorChrome.install(
                    in: webView.configuration,
                    appearance: appearance
                )
                self.navigationDelegate.reload(webView)
            }
        }
    }

    private func makeWebView(workspacePath: String, url: URL) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore =
            webViewStorage.dataStore(for: workspacePath)
        WarrenEmbeddedEditorPointerBridge.install(in: configuration)
        WarrenEmbeddedEditorNativeSelectionBridge.install(in: configuration)
        WarrenEmbeddedEditorChrome.install(
            in: configuration,
            appearance: currentAppearance
        )
        configuration.userContentController.add(
            navigationDelegate,
            name: WarrenEmbeddedEditorChrome.reloadMessageHandlerName
        )
        installMouseEventMonitorIfNeeded()
        let webView = WarrenEmbeddedEditorWKWebView(
            frame: .zero,
            configuration: configuration
        )
        webView.navigationDelegate = navigationDelegate
        webView.applyPageGround()
        WarrenEmbeddedEditorPageVisibility.conceal(webView)
        webView.allowsMagnification = false
        webView.allowsBackForwardNavigationGestures = false
        webView.load(URLRequest(url: url))
        return webView
    }

    private func clearWebViews() {
        for webView in webViews.values {
            disposeWebView(webView)
        }
        webViews = [:]
        webViewOrder = []
        webViewStorage.removeAll()
        setKeyboardFocus(false)
        if let mouseEventMonitor {
            NSEvent.removeMonitor(mouseEventMonitor)
            self.mouseEventMonitor = nil
        }
    }

    private func disposeWebView(_ webView: WKWebView) {
        WarrenEmbeddedEditorPointerBridge.cancel(in: webView)
        webView.stopLoading()
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(
            forName: WarrenEmbeddedEditorChrome.reloadMessageHandlerName
        )
    }

    private func installMouseEventMonitorIfNeeded() {
        guard mouseEventMonitor == nil else { return }
        mouseEventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .leftMouseUp]
        ) { [weak self] event in
            self?.handleMouseBoundary(event)
            return event
        }
    }

    private func handleMouseBoundary(_ event: NSEvent) {
        let interactiveWebViews = webViews.values.filter {
            $0.window != nil && !$0.isHidden
        }
        guard !interactiveWebViews.isEmpty else {
            // With no region on screen there is nothing to hold focus. A region
            // that closes while focused would otherwise leave the flag set and
            // the terminal permanently treated as unfocused.
            setKeyboardFocus(false)
            return
        }
        let hitWebView = embeddedEditor(at: event, in: interactiveWebViews)
        if let focused = WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
            for: event.type,
            hitEditor: hitWebView != nil
        ) {
            setKeyboardFocus(focused)
        }
        switch WarrenEmbeddedEditorPointerBoundary.action(for: event.type) {
        case .cancelInactiveEditors:
            for webView in interactiveWebViews where webView !== hitWebView {
                WarrenEmbeddedEditorPointerBridge.cancel(in: webView)
            }
        case .cancelAllAfterDispatch:
            let affectedWebViews = hitWebView.map { [$0] } ?? interactiveWebViews
            DispatchQueue.main.async {
                for webView in affectedWebViews {
                    WarrenEmbeddedEditorPointerBridge.cancel(in: webView)
                }
            }
        case .none:
            break
        }
    }

    private func setKeyboardFocus(_ focused: Bool) {
        guard hasKeyboardFocus != focused else { return }
        hasKeyboardFocus = focused
    }

    /// Seeds the focus flag so a test can assert it is released on teardown.
    /// The real signal comes from the pointer boundary, which needs a window, a
    /// loaded workbench, and a live code-server.
    func setKeyboardFocusForTesting(_ focused: Bool) {
        setKeyboardFocus(focused)
    }

    /// True when an open region has to ask for activation again.
    ///
    /// The region activates from a task keyed on its Workspace path, which fires
    /// once. That is not enough, because the model can be stopped from outside
    /// while the region stays on screen and the path never changes: an Endpoint
    /// change does exactly that, and at launch the restored Endpoint selection
    /// counts as a change. The region was then left on its spinner with nothing
    /// able to start the editor again.
    ///
    /// `unavailable` and `failed` are deliberately excluded. Both already show
    /// their own retry affordance, and a launch that fails leaves the phase
    /// unchanged — so treating them as "ask again" would retry from a view
    /// update, forever.
    func needsActivation(workspacePath: String) -> Bool {
        switch phase {
        case .idle:
            // Never started, or stopped out from under the region.
            return true
        case .ready:
            // Running, but this Workspace's view is gone: evicted by the cache
            // bound, or cleared by a stop that kept the phase.
            return webViews[workspacePath] == nil
        case .preparing, .starting, .unavailable, .failed:
            return false
        }
    }

    private func embeddedEditor(
        at event: NSEvent,
        in candidates: some Collection<WKWebView>
    ) -> WKWebView? {
        guard let contentView = event.window?.contentView else { return nil }
        let point = contentView.convert(event.locationInWindow, from: nil)
        guard let hitView = contentView.hitTest(point) else { return nil }
        return candidates.first { webView in
            hitView === webView || hitView.isDescendant(of: webView)
        }
    }

    private func waitUntilReady(
        at url: URL,
        process: Process,
        generation: UUID
    ) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(20))
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            guard isCurrent(generation), process.isRunning else {
                throw WarrenEmbeddedEditorError.exitedBeforeReady
            }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.timeoutInterval = 1
            if let (_, response) = try? await URLSession.shared.data(for: request),
               let response = response as? HTTPURLResponse,
               (200..<500).contains(response.statusCode) {
                return
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        throw WarrenEmbeddedEditorError.startupTimedOut
    }

    nonisolated private static func prepare(
        configuration: WarrenEmbeddedEditorConfiguration,
        appearance: WarrenEmbeddedEditorAppearance
    ) async throws {
        try await Task.detached(priority: .utility) {
            let fileManager = FileManager.default
            try fileManager.createDirectory(
                at: configuration.userDataDirectory,
                withIntermediateDirectories: true
            )
            try fileManager.createDirectory(
                at: configuration.extensionsDirectory,
                withIntermediateDirectories: true
            )
            if let sessionSocket = configuration.sessionSocket {
                try fileManager.createDirectory(
                    at: sessionSocket.deletingLastPathComponent(),
                    withIntermediateDirectories: true
                )
            }
            try WarrenEmbeddedEditorHTMLPreviewExtension.install(
                in: configuration.extensionsDirectory,
                fileManager: fileManager
            )
            try writeManagedSettings(
                configuration: configuration,
                appearance: appearance
            )
        }.value
    }

    private func installManagedExtensions(
        configuration: WarrenEmbeddedEditorConfiguration
    ) {
        extensionTask?.cancel()
        extensionTask = Task.detached(priority: .background) {
            try? await Task.sleep(for: .seconds(15))
            guard !Task.isCancelled else { return }
            let installed = WarrenEmbeddedEditorExtensionRegistry.installedExtensionIDs(
                in: configuration.extensionsDirectory
            )

            for extensionID in WarrenEmbeddedEditorConfiguration.managedExtensionIDs
            where !installed.contains(extensionID.lowercased()) {
                guard !Task.isCancelled else { return }
                _ = try? await Self.runAndCapture(
                    executableURL: configuration.executableURL,
                    arguments: configuration.installArguments(extensionID: extensionID)
                )
            }
        }
    }

    nonisolated private static func writeManagedSettings(
        configuration: WarrenEmbeddedEditorConfiguration,
        appearance: WarrenEmbeddedEditorAppearance
    ) throws {
        try writeManagedSettings(
            settingsDirectory: configuration.userDataDirectory,
            appearance: appearance
        )
    }

    /// Takes the user-data directory rather than a full configuration: an
    /// appearance change has to rewrite these settings while the editor is
    /// already running, and at that point the port and session socket of the
    /// live server are not the caller's business.
    nonisolated private static func writeManagedSettings(
        settingsDirectory userDataDirectory: URL,
        appearance: WarrenEmbeddedEditorAppearance
    ) throws {
        let settingsDirectory = userDataDirectory
            .appendingPathComponent("User", isDirectory: true)
        let settingsURL = settingsDirectory.appendingPathComponent("settings.json")
        try FileManager.default.createDirectory(
            at: settingsDirectory,
            withIntermediateDirectories: true
        )
        let existingSettings: [String: Any]
        if FileManager.default.fileExists(atPath: settingsURL.path) {
            let existingData = try Data(contentsOf: settingsURL)
            guard let object = try JSONSerialization.jsonObject(with: existingData)
                as? [String: Any] else {
                throw WarrenEmbeddedEditorError.invalidProfileSettings
            }
            existingSettings = object
        } else {
            existingSettings = [:]
        }
        let settings = WarrenEmbeddedEditorProfile.mergingManagedSettings(
            into: existingSettings,
            appearance: appearance
        )
        let data = try JSONSerialization.data(
            withJSONObject: settings,
            options: [.prettyPrinted, .sortedKeys]
        )
        if (try? Data(contentsOf: settingsURL)) == data { return }
        try data.write(to: settingsURL, options: .atomic)
    }

    nonisolated private static func runAndCapture(
        executableURL: URL,
        arguments: [String]
    ) async throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = output
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            try process.run()
            defer {
                if process.isRunning {
                    process.terminate()
                    process.waitUntilExit()
                }
            }
            try Task.checkCancellation()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw WarrenEmbeddedEditorError.commandFailed
            }
            return String(decoding: data, as: UTF8.self)
        } onCancel: {
            if process.isRunning {
                process.terminate()
            }
        }
    }

    nonisolated private static func removeSessionSocket(at url: URL?) {
        guard let url else { return }
        try? FileManager.default.removeItem(at: url)
    }

    nonisolated private static func processGroupID(for processID: pid_t) -> pid_t? {
        guard processID > 0 else { return nil }
        // Foundation currently launches Process instances in their own group
        // on macOS. Keep the explicit setpgid fallback for launchers that do
        // not, then verify the result before ever signalling the group.
        if Darwin.getpgid(processID) == processID {
            return processID
        }
        guard Darwin.setpgid(processID, processID) == 0 else { return nil }
        return Darwin.getpgid(processID) == processID ? processID : nil
    }

    nonisolated private static func canSignalProcessGroup(
        _ groupID: pid_t,
        processID: pid_t?,
        processIsRunning: Bool
    ) -> Bool {
        guard groupID > 1, groupID != Darwin.getpgrp() else { return false }
        if processIsRunning,
           let processID,
           Darwin.getpgid(processID) != groupID {
            return false
        }
        let result = Darwin.kill(-groupID, 0)
        return result == 0 || errno == EPERM
    }

    nonisolated private static func terminate(
        process: Process,
        groupID: pid_t?
    ) {
        let processID = process.processIdentifier
        let processIsRunning = process.isRunning
        if let groupID,
           canSignalProcessGroup(
               groupID,
               processID: processID,
               processIsRunning: processIsRunning
           ) {
            _ = Darwin.kill(-groupID, SIGTERM)
            scheduleForcedTermination(
                process: process,
                processID: processID,
                groupID: groupID
            )
        } else if processIsRunning {
            process.terminate()
            scheduleForcedTermination(
                process: process,
                processID: processID,
                groupID: nil
            )
        }
    }

    nonisolated private static func scheduleForcedTermination(
        process: Process,
        processID: pid_t,
        groupID: pid_t?
    ) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if let groupID,
               canSignalProcessGroup(
                   groupID,
                   processID: processID,
                   processIsRunning: process.isRunning
               ) {
                _ = Darwin.kill(-groupID, SIGKILL)
            } else if process.isRunning {
                _ = Darwin.kill(processID, SIGKILL)
            }
        }
    }

    nonisolated private static func reserveLoopbackPort() throws -> UInt16 {
        let descriptor = Darwin.socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { throw WarrenEmbeddedEditorError.portUnavailable }
        defer { Darwin.close(descriptor) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = 0
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else { throw WarrenEmbeddedEditorError.portUnavailable }

        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let nameResult = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.getsockname(descriptor, $0, &length)
            }
        }
        guard nameResult == 0 else { throw WarrenEmbeddedEditorError.portUnavailable }
        return UInt16(bigEndian: address.sin_port)
    }
}

private enum WarrenEmbeddedEditorError: LocalizedError {
    case commandFailed
    case exitedBeforeReady
    case invalidProfileSettings
    case portUnavailable
    case startupTimedOut

    var errorDescription: String? {
        switch self {
        case .commandFailed:
            "An editor background task failed."
        case .exitedBeforeReady:
            "code-server exited before the editor was ready."
        case .invalidProfileSettings:
            "Warren could not update the embedded editor settings."
        case .portUnavailable:
            "Warren could not reserve a local editor port."
        case .startupTimedOut:
            "The embedded editor did not become ready in time."
        }
    }
}

struct WarrenEmbeddedEditorSurface: View {
    let workspace: Workspace
    @ObservedObject var model: WarrenEmbeddedEditorModel

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    /// What the region is asking the model for.
    ///
    /// Carries the activation need alongside the path so the task re-fires when
    /// the model loses the editor without the Workspace changing.
    private struct ActivationRequest: Equatable {
        let workspacePath: String
        let needsActivation: Bool
    }

    private var activationRequest: ActivationRequest {
        ActivationRequest(
            workspacePath: workspace.path,
            needsActivation: model.needsActivation(workspacePath: workspace.path)
        )
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        Group {
            phaseContent(model.phase, tokens: tokens)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(tokens.canvas)
        // Keyed on what the region needs, not only on which Workspace it shows.
        // A task keyed on the path alone fires once, and the model can lose the
        // editor while the path stays put — see `needsActivation`.
        .task(id: activationRequest) {
            model.activate(workspacePath: workspace.path)
        }
        // SwiftUI is the one place that observes both sources of an appearance
        // change: the preference writing `NSApp.appearance`, and macOS changing
        // its own appearance while the preference is System.
        .task(id: colorScheme) {
            model.applyAppearance(WarrenEmbeddedEditorAppearance(colorScheme))
        }
    }

    @ViewBuilder
    private func phaseContent(
        _ phase: WarrenEmbeddedEditorModel.Phase,
        tokens: WarrenColorTokens
    ) -> some View {
        switch phase {
        case .idle, .preparing:
            progress("Preparing editor…", tokens: tokens)
        case .starting:
            progress("Starting editor…", tokens: tokens)
        case .ready:
            if let webView = model.webView(workspacePath: workspace.path) {
                WarrenEmbeddedEditorWebViewHost(webView: webView)
            } else {
                progress("Restoring editor…", tokens: tokens)
            }
        case .unavailable:
            unavailable(tokens: tokens)
        case .failed(let message):
            failure(message, tokens: tokens)
        }
    }

    private func progress(_ label: String, tokens: WarrenColorTokens) -> some View {
        VStack(spacing: WarrenSpacing.compact) {
            WarrenLoadingIndicator(size: 20, accessibilityLabel: label)
            Text(label)
                .font(WarrenTypography.body)
                .foregroundStyle(tokens.mutedForeground)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
    }

    private func unavailable(tokens: WarrenColorTokens) -> some View {
        VStack(spacing: WarrenSpacing.standard) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(tokens.mutedForeground)
            Text("code-server is required")
                .font(WarrenTypography.emptyStateTitle)
                .foregroundStyle(tokens.foreground)
            Text("Install it with Homebrew, then retry. Warren keeps a separate editor profile and prepares language extensions after the editor opens.")
                .font(WarrenTypography.body)
                .multilineTextAlignment(.center)
                .foregroundStyle(tokens.mutedForeground)
                .frame(maxWidth: 460)
            HStack(spacing: WarrenSpacing.compact) {
                Button("Copy install command") {
                    WarrenCopyFeedback.shared.copy("brew install code-server", announcing: "Copied command")
                }
                .buttonStyle(WarrenSecondaryButtonStyle())
                Button("Retry") {
                    model.activate(workspacePath: workspace.path, force: true)
                }
                .buttonStyle(WarrenPrimaryButtonStyle())
            }
        }
        .padding(WarrenSpacing.large)
        .accessibilityElement(children: .contain)
    }

    private func failure(_ message: String, tokens: WarrenColorTokens) -> some View {
        VStack(spacing: WarrenSpacing.standard) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(tokens.warning)
            Text("Editor unavailable")
                .font(WarrenTypography.emptyStateTitle)
                .foregroundStyle(tokens.foreground)
            Text(message)
                .font(WarrenTypography.body)
                .foregroundStyle(tokens.mutedForeground)
                .multilineTextAlignment(.center)
            Button("Retry") {
                model.activate(workspacePath: workspace.path, force: true)
            }
            .buttonStyle(WarrenPrimaryButtonStyle())
        }
        .padding(WarrenSpacing.large)
        .accessibilityElement(children: .contain)
    }
}

/// Hosts whichever cached web view belongs to the Workspace on screen.
///
/// The web view is mounted into a container rather than being returned as the
/// representable's own view. `makeNSView` runs once per view identity, and the
/// editor region has one identity for every Workspace: it sits at the same place
/// in the same `WarrenDesktopCentralSplit`, so SwiftUI reuses it across a
/// Workspace change and only calls `updateNSView`. Returning the web view
/// directly therefore pinned the region to whichever Workspace happened to
/// create the host first, and a Workspace whose web view was already cached
/// never even re-rendered the branch that would have rebuilt it — the region
/// kept showing another Workspace's files and Git branch.
struct WarrenEmbeddedEditorWebViewHost: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> ContainerView {
        let container = ContainerView()
        container.mount(webView)
        return container
    }

    func updateNSView(_ container: ContainerView, context: Context) {
        container.mount(webView)
    }

    final class ContainerView: NSView {
        /// Weak: the model owns the cached web views and evicts them on its own
        /// schedule, so the container must not be what keeps one alive.
        private weak var mounted: WKWebView?

        func mount(_ webView: WKWebView) {
            guard mounted !== webView else { return }
            // Only detach the view this container put on screen. `addSubview`
            // moves a view that still has another parent, which is what makes
            // handing the same web view to a new container safe.
            if let mounted, mounted.superview === self {
                mounted.removeFromSuperview()
            }
            mounted = webView
            webView.frame = bounds
            webView.autoresizingMask = [.width, .height]
            addSubview(webView)
        }
    }
}
