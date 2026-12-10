import SwiftUI
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain
import WarrenDomain

/// The floating surfaces, drawn on their own for design review.
///
/// `UIShot` renders these offscreen: a dialog, a command palette and the rest
/// of the overlay family are hard to look at in the running app, because
/// looking at one normally means opening it over whatever the person was doing.
/// This gallery exists only to be photographed; nothing in the app mounts it.
///
/// It is inside `WarrenDesktop` rather than in the shot tool because the
/// components it composes are internal, and making them public to photograph
/// them would widen the module's contract for a review convenience.
public struct WarrenDesktopShotGallery: View {
    public enum Surface: String, CaseIterable, Sendable {
        case dialog
        /// The empty content card a worktree with no Session shows.
        case empty
        case palette
        /// The split group's stacked icons at rest, which cannot be
        /// photographed without a group in the user's own tabs.
        case fan
        /// The Settings window, which otherwise needs live Host state to open.
        case settings
        /// The update/restart card, which only appears for a few seconds.
        case hud
        /// The approval tray's "N waiting" pill and its panel.
        case tray
        /// The launch-command bar that hangs off the "+" menu.
        case presets
        /// A notice toast stack over the window it lands on.
        case toasts
        /// The sidebar header's update marker, in each of its states.
        case badge
        /// Action context menu (normal, checked, submenu, disabled, destructive).
        case contextmenu
        /// Chrome popovers (External IDE picker + Notice Center popover).
        case popover
        /// Host picker panel (connected + retrying states).
        case hostpicker
        /// Public Access / Web addresses drill-in panel (running + stopped states).
        case web
        /// Split-pane drag drop overlay highlighting a split zone.
        case splitOverlay = "split-overlay"
        /// Top tab bar (expanded sidebar and collapsed sidebar rail).
        case tabs
        /// Right inspector sidebar with header tabs and external IDE control.
        case rightSidebar = "right-sidebar"
        /// Sidebar bottom footer toolbar at 256pt sidebar width.
        case footer
        /// Alias for `empty`, the empty worktree stage card.
        case emptyStage = "empty-stage"
        /// Standalone rename dialog.
        case rename
        /// Standalone destructive confirmation dialog.
        case confirm
    }

    public let surface: Surface
    public let projection: WarrenDesktopProjection
    /// Which Settings page to draw when `surface` is `.settings`.
    public let settingsSection: WarrenDesktopSettingsSection

    public init(
        surface: Surface,
        projection: WarrenDesktopProjection,
        settingsSection: WarrenDesktopSettingsSection = .appearance
    ) {
        self.surface = surface
        self.projection = projection
        self.settingsSection = settingsSection
    }

    public var body: some View {
        switch surface {
        case .dialog: DialogGallery()
        case .empty: emptyStage
        case .palette: palette
        case .fan: FanGallery()
        case .settings: settings
        case .hud: hud
        case .tray: tray
        case .presets: presets
        case .toasts: toasts
        case .badge: badge
        case .contextmenu: contextMenuGallery
        case .popover: PopoverGallery()
        case .hostpicker: hostPickerGallery
        case .web: webPanelGallery
        case .splitOverlay: SplitOverlayGallery()
        case .tabs: TabsGallery(projection: projection)
        case .rightSidebar: rightSidebarGallery
        case .footer: FooterGallery()
        case .emptyStage: emptyStage
        case .rename: RenameDialogGallery()
        case .confirm: ConfirmDialogGallery()
        }
    }

    /// The update marker as the sidebar header draws it, state by state.
    private var badge: some View {
        VStack(alignment: .leading, spacing: 20) {
            // The footer glyph the release builds use, beside the marker the
            // preview builds use, so the two can be compared in one shot.
            HStack(spacing: 24) {
                ForEach(Array([
                    ("available", WarrenDesktopUpdateStatus.available(version: "0.35.0")),
                    ("downloading", .downloading(version: "0.35.0")),
                    ("downloaded", .downloaded(version: "0.35.0")),
                    ("installing", .updating),
                    ("failed", .failed),
                ].enumerated()), id: \.offset) { _, item in
                    VStack(spacing: 8) {
                        Text(item.0)
                            .font(WarrenTypography.caption)
                            .foregroundStyle(WarrenColorTokens.dark.ink4)
                        WarrenDesktopUpdateIcon(status: item.1, onAction: {})
                    }
                }
            }
            .padding(.bottom, 8)

            ForEach(Array([
                ("Local build, no update", WarrenDesktopUpdateStatus.none),
                ("Update available", .available(version: "0.35.0")),
                ("Downloading", .downloading(version: "0.35.0")),
                ("Downloaded", .downloaded(version: "0.35.0")),
                ("Installing", .updating),
                ("Update failed", .failed),
            ].enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 8) {
                    Text(item.0)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopBuildBadge(updateStatus: item.1, isCompact: false)
                }
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WarrenColorTokens.dark.windowBackdrop)
    }

    /// A worktree with no Session, the way the app's content card draws it.
    private var emptyStage: some View {
        ZStack {
            galleryBackdrop
            WarrenDesktopEmptyStage(
                mark: .symbol("terminal"),
                title: "No sessions here",
                message: "Start a shell or an Agent from + in the tab bar.",
                hints: [.init(keys: "⌘T", label: "New shell")]
            )
            .padding(.leading, 316)
        }
    }

    /// The update/restart card over a dimmed window.
    private var hud: some View {
        ZStack {
            galleryBackdrop
            WarrenDesktopUpdateHUD(detail: "Installing 0.35.0")
        }
    }

    /// A stand-in for the window behind a floating surface: the ground, a few
    /// blocks where the sidebar and a pane would be, and nothing else.
    private var galleryBackdrop: some View {
        ZStack(alignment: .topLeading) {
            WarrenColorTokens.dark.windowBackdrop
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(WarrenColorTokens.dark.workbenchCardFill)
                    .frame(width: 300)
                RoundedRectangle(cornerRadius: 12)
                    .fill(WarrenColorTokens.dark.workbenchCardFill)
            }
            .padding(8)
        }
    }

    /// The approval tray pill, with two Agents waiting.
    private var tray: some View {
        let store = WarrenDesktopApprovalTrayStore()
        store.update([
            WarrenDesktopApprovalTrayEntry(
                id: TerminalSessionID(UUID(uuidString: "af02b8a4-6e7e-418a-a245-759c8170e3bf")!),
                kind: .claude,
                title: "检查 herdr app UI",
                location: "warren · feat/workbench-cards",
                mark: .approvalNeeded,
                ask: "Claude wants to run a command",
                detail: "git push origin main",
                decision: nil
            ),
            WarrenDesktopApprovalTrayEntry(
                id: TerminalSessionID(UUID(uuidString: "43517822-7987-4519-8d7c-efaa0b170a7d")!),
                kind: .codex,
                title: "sumi redundancy cleanup",
                location: "sumi · refactor/sumi/redundancy",
                mark: .inputNeeded,
                ask: "Codex is asking a question",
                detail: nil,
                decision: nil
            ),
        ])
        return VStack(alignment: .leading, spacing: 24) {
            WarrenDesktopApprovalTrayPill(
                store: store,
                onOpen: { _ in },
                onResolve: { _, _, _ in }
            )
            VStack(alignment: .leading, spacing: 8) {
                Text("The panel it opens")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(WarrenColorTokens.dark.ink4)
                // The panel as the menu layer presents it: the shared menu
                // surface at the tray's own width, not a bare stack.
                WarrenDesktopApprovalTrayPanel(
                    store: store,
                    onOpen: { _ in },
                    onResolve: { _, _, _ in },
                    onDismiss: {}
                )
                .frame(width: WarrenDesktopApprovalTray.width)
                // The menu layer's own surface, which is what caps the panel's
                // height; a bare card stretched it to the shots's full canvas.
                .modifier(WarrenDesktopMenuSurfaceModifier(width: WarrenDesktopApprovalTray.width))
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WarrenColorTokens.dark.windowBackdrop)
    }

    /// The launch-command bar with the fixture's first workspace.
    private var presets: some View {
        let workspace = projection.groups.first?.workspaces.first
        return VStack(alignment: .leading, spacing: 16) {
            WarrenDesktopPresetBar(
                workspace: workspace,
                isBusy: false,
                canUseEmbeddedBrowser: true,
                onLaunch: { _ in }
            )
            Text("The bar as it drops from the pane's + control.")
                .font(WarrenTypography.caption)
                .foregroundStyle(WarrenColorTokens.dark.ink4)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WarrenColorTokens.dark.windowBackdrop)
    }

    /// Two notices stacked as they arrive.
    ///
    /// The stack only takes notices that arrive *after* it appears, so the
    /// gallery primes it empty and fills it a beat later — otherwise the shot
    /// photographs an empty corner.
    private var toasts: some View {
        ToastGallery()
    }

    /// The Settings window with a Host's shape but no live Host behind it.
    ///
    /// The page takes thirty-five parameters of Host state; everything it needs
    /// to *look* right is a value, so the gallery supplies values rather than
    /// opening the real page over the user's work.
    private var settings: some View {
        WarrenDesktopSettingsView(
            onBack: {},
            hostName: "mbp14-m3",
            webStatus: WarrenDesktopWebStatus(
                isRunning: true,
                localURL: URL(string: "http://127.0.0.1:8789")
            ),
            onWebTest: nil,
            onWebStop: nil,
            onWebReset: nil,
            onRelayEnroll: nil,
            onRelayPairing: nil,
            lanPairing: WarrenDesktopLANPairing(),
            onLANPairing: nil,
            relaySettings: WarrenDesktopRelaySettings(),
            onSetRelayEnabled: nil,
            onResetRelay: nil,
            relayDevices: [],
            onLoadRelayDevices: nil,
            onRevokeRelayDevice: nil,
            defaultRuntime: "ghostline",
            onSetRuntime: { _ in },
            autoOpenShell: true,
            onSetAutoOpenShell: { _ in },
            autoStartAI: false,
            onSetAutoStartAI: { _ in },
            openAIBaseURL: "",
            openAIModel: "",
            openAITitleEnabled: false,
            onSetOpenAISetting: { _, _ in },
            onTestOpenAI: { _, _, _ in },
            projects: projection.groups.map(\.project),
            projectGroups: projection.groups,
            onSetProjectSetupScript: { _, _ in },
            usageStats: WarrenUsageStats(),
            usageState: .idle,
            onLoadUsage: nil,
            onRebuildUsage: nil,
            initialSettingsSection: settingsSection
        )
    }

    /// The palette over the window it would open on, at its real width.
    private var palette: some View {
        ZStack(alignment: .top) {
            WarrenColorTokens.dark.windowBackdrop
            // A suggestion of the window behind it: the palette is judged
            // against content, not against an empty ground.
            VStack(alignment: .leading, spacing: 10) {
                ForEach(0..<14, id: \.self) { line in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.white.opacity(0.06))
                        .frame(width: [520.0, 380, 610, 300, 460][line % 5], height: 10)
                        .padding(.leading, line % 3 == 0 ? 0 : 24)
                }
                Spacer(minLength: 0)
            }
            .padding(56)

            WarrenDesktopCommandPalette(
                projection: projection,
                onAction: { _ in },
                onDismiss: {},
                width: WarrenLayoutMetrics.commandPaletteWidth,
                resultsMaxHeight: WarrenLayoutMetrics.commandPaletteResultsMaxHeight
            )
            .padding(.top, 96)
        }
    }

    /// Context menu with standard, checked, submenu, disabled, and destructive rows.
    private var contextMenuGallery: some View {
        ZStack(alignment: .topLeading) {
            galleryBackdrop
            WarrenDesktopActionMenu(
                actions: [
                    .button(title: "Rename Session…", action: {}),
                    .check(title: "Pin to Top", isOn: true, action: {}),
                    .menu(title: "Move to Workspace", actions: [
                        .button(title: "warren · main", action: {}),
                        .button(title: "warren · feat/sidebar-redesign", action: {}),
                    ]),
                    .divider,
                    .button(title: "Split Right", isEnabled: false, action: {}),
                    .divider,
                    .button(title: "Close Session", destructive: true, action: {}),
                ],
                title: "Session",
                onDismiss: {}
            )
            .padding(56)
        }
    }

    /// Public Access / Web addresses drill-in panel in running and stopped states.
    private var webPanelGallery: some View {
        ZStack(alignment: .topLeading) {
            galleryBackdrop
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Running · Public Access On")
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopMenuSurface(width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                        WarrenDesktopWebPanel(
                            status: WarrenDesktopWebStatus(
                                isRunning: true,
                                localURL: URL(string: "http://127.0.0.1:8789/"),
                                lanURL: URL(string: "http://192.168.1.42:8789/"),
                                secureURL: URL(string: "https://studio.example.dev/"),
                                canControl: true,
                                tunnelRunning: true,
                                publicAccessEnabled: true,
                                publicAccessAuthenticated: true
                            ),
                            onStart: {},
                            onOpenSettings: {},
                            onStop: {},
                            onOpenURL: { _ in },
                            onCopyURL: { _ in }
                        )
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Stopped · Local Only")
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopMenuSurface(width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                        WarrenDesktopWebPanel(
                            status: WarrenDesktopWebStatus(
                                isRunning: false,
                                localURL: URL(string: "http://127.0.0.1:8789/"),
                                canControl: true
                            ),
                            onStart: {},
                            onOpenSettings: {},
                            onStop: {},
                            onOpenURL: { _ in },
                            onCopyURL: { _ in }
                        )
                    }
                }
            }
            .padding(56)
        }
    }

    /// Host picker popover in connected and reconnecting states.
    private var hostPickerGallery: some View {
        ZStack(alignment: .topLeading) {
            galleryBackdrop
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Connected")
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopMenuSurface(width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                        WarrenDesktopCurrentHostPanel(
                            hostIdentity: WarrenDesktopSidebarHostIdentity(
                                name: "mbp14-m3",
                                subtitle: "This Mac",
                                isLocal: true,
                                connectionState: .attached,
                                address: "127.0.0.1:8789"
                            ),
                            connectionState: .attached,
                            onRetry: {},
                            onStop: {},
                            onDismiss: {},
                            publicAccess: WarrenDesktopHostPanelPublicAccess(
                                isOn: true,
                                url: URL(string: "https://studio.example.dev/"),
                                content: AnyView(EmptyView()),
                                copy: { _ in }
                            ),
                            onSettings: {}
                        )
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Failed / Retry")
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopMenuSurface(width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                        WarrenDesktopCurrentHostPanel(
                            hostIdentity: WarrenDesktopSidebarHostIdentity(
                                name: "studio-remote",
                                subtitle: "SSH · studio",
                                isLocal: false,
                                connectionState: .failed,
                                address: "ssh://studio"
                            ),
                            connectionState: .failed,
                            onRetry: {},
                            onStop: {},
                            onDismiss: {},
                            publicAccess: nil,
                            onSettings: {}
                        )
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Footer Hosts")
                        .font(WarrenTypography.caption)
                        .foregroundStyle(WarrenColorTokens.dark.ink4)
                    WarrenDesktopMenuSurface(width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                        WarrenDesktopHostsFooterPanel(
                            currentHost: WarrenDesktopSidebarOtherHost(
                                id: "local",
                                name: "mbp14-m3",
                                isLocal: true,
                                address: "127.0.0.1:8789",
                                isOnline: true,
                                marks: []
                            ),
                            otherHosts: [
                                WarrenDesktopSidebarOtherHost(
                                    id: "studio",
                                    name: "studio",
                                    isLocal: false,
                                    address: "dev@studio",
                                    isOnline: true,
                                    marks: [.approvalNeeded]
                                )
                            ],
                            connectionState: .attached,
                            isCheckingHosts: false,
                            onSelectHost: { _ in },
                            onRetry: {},
                            onStop: {},
                            onDismiss: {},
                            onAddHostFallback: {},
                            publicAccess: WarrenDesktopHostPanelPublicAccess(
                                isOn: false,
                                url: nil,
                                content: AnyView(EmptyView()),
                                copy: { _ in }
                            )
                        )
                    }
                }
            }
            .padding(56)
        }
    }

    /// Right inspector sidebar docked on the trailing edge of the window.
    private var rightSidebarGallery: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: .dark)
        return ZStack(alignment: .trailing) {
            t3.canvasBackground
            WarrenDesktopRightSidebar(
                tab: .changes,
                changeCount: 7,
                content: { _ in
                    AnyView(
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach([
                                ("M", "WarrenDesktopSidebarFeedView.swift", 42, 12),
                                ("M", "WarrenDesktopWorkbenchStyle.swift", 18, 6),
                                ("A", "WarrenDesktopShotGallery.swift", 140, 0),
                                ("M", "GhosttySurface.swift", 4, 4),
                            ], id: \.1) { status, file, added, removed in
                                HStack(spacing: 8) {
                                    Text(status)
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(status == "A" ? t3.doneTint : t3.warningTint)
                                        .frame(width: 14)
                                    Text(file)
                                        .font(.system(size: 12))
                                        .foregroundStyle(t3.foreground)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 6)
                                    HStack(spacing: 4) {
                                        if added > 0 {
                                            Text("+\(added)")
                                                .foregroundStyle(t3.doneTint)
                                        }
                                        if removed > 0 {
                                            Text("−\(removed)")
                                                .foregroundStyle(t3.failedTint)
                                        }
                                    }
                                    .font(.system(size: 11, design: .monospaced))
                                    .fixedSize()
                                }
                                .padding(.horizontal, 12)
                                .frame(height: 30)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.top, 6)
                    )
                },
                onSelectTab: { _ in },
                onClose: {}
            )
            .frame(width: WarrenLayoutMetrics.inspectorMinimumWidth)
        }
    }
}

/// Chrome popovers: External IDE picker and Notice Center panel side by side.
private struct PopoverGallery: View {
    @State private var isMuted = false

    private var sampleIDEOptions: [WarrenDesktopExternalIDEOption] {
        let appURL = URL(fileURLWithPath: "/Applications/Cursor.app")
        let wsURL = URL(fileURLWithPath: "/Users/dev/warren")
        return [
            WarrenDesktopExternalIDEOption(id: "cursor", name: "Cursor", applicationURL: appURL, workspaceURL: wsURL, icon: nil),
            WarrenDesktopExternalIDEOption(id: "vscode", name: "Visual Studio Code", applicationURL: appURL, workspaceURL: wsURL, icon: nil),
            WarrenDesktopExternalIDEOption(id: "zed", name: "Zed", applicationURL: appURL, workspaceURL: wsURL, icon: nil),
        ]
    }

    private var sampleNotices: [WarrenDesktopNotice] {
        [
            WarrenDesktopNotice(
                id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
                kind: .error,
                title: "Update failed",
                message: "Warren could not prepare the update. Click to retry."
            ),
            WarrenDesktopNotice(
                id: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
                kind: .success,
                title: "Workspace created",
                message: "feat/sidebar-redesign is ready."
            ),
        ]
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            WarrenGalleryBackdrop()
            HStack(alignment: .top, spacing: 32) {
                WarrenDesktopExternalIDEMenu(
                    options: sampleIDEOptions,
                    currentID: "cursor",
                    onOpen: { _ in },
                    onManageEditors: {},
                    onDismiss: {}
                )
                WarrenDesktopNoticePopover(
                    notices: sampleNotices,
                    onRead: { _ in },
                    onDismissNotice: { _ in },
                    isMuted: $isMuted,
                    onMarkAllRead: {},
                    onDismiss: {}
                )
                .warrenMenuSurface(width: WarrenDesktopNoticeBell.panelWidth)
            }
            .padding(56)
        }
    }
}

/// Split-pane drop overlay highlighting the right split target over a pane.
private struct SplitOverlayGallery: View {
    @StateObject private var drag: WarrenDesktopTabDrag = {
        let d = WarrenDesktopTabDrag()
        d.setSplitTarget(WarrenDesktopSplitTarget(paneID: "pane-shot", target: .right))
        return d
    }()

    var body: some View {
        ZStack {
            WarrenDesktopT3Theme(colorScheme: .dark).canvasBackground
            WarrenDesktopSplitDropOverlay(paneID: "pane-shot", canSplit: true)
                .environmentObject(drag)
                .padding(24)
        }
    }
}

/// Top tab bar in expanded and collapsed-sidebar states.
private struct TabsGallery: View {
    let projection: WarrenDesktopProjection
    @State private var bellOpen = false

    private var sampleTabs: [ClientTab] {
        [
            ClientTab(id: "tab-1", title: "Claude Code", sessionID: TerminalSessionID(), kind: .claude),
            ClientTab(id: "tab-2", title: "Codex", sessionID: TerminalSessionID(), kind: .codex),
            ClientTab(id: "tab-3", title: "zsh", sessionID: TerminalSessionID(), kind: .shell),
            ClientTab(id: "tab-4", title: "Pi", sessionID: TerminalSessionID(), kind: .pi),
        ]
    }

    private func bar(collapsed: Bool) -> some View {
        let presentation = WarrenDesktopPaneBarPresentation(
            listings: sampleTabs,
            showsTrack: true,
            solo: nil
        )
        return WarrenDesktopTabBar(
            presentation: presentation,
            tabTitles: [
                "tab-1": "Audit settings UI",
                "tab-2": "Migrate schema",
                "tab-3": "zsh",
                "tab-4": "Build docs",
            ],
            tabMarks: [:],
            pinnedSessionIDs: [],
            selectedTabID: "tab-1",
            splitGroups: [],
            isSidebarCollapsed: collapsed,
            onToggleSidebar: {},
            sidebarAttentionMark: collapsed ? .approvalNeeded : nil,
            onChromePopover: { _ in },
            rightSidebarOpen: false,
            rightSidebarAvailable: true,
            onToggleRightSidebar: {},
            collapsedHost: collapsed ? WarrenDesktopCollapsedHost(
                name: "mbp14-m3",
                reachability: nil,
                isPublicAccessOn: true,
                isPickerPresented: false,
                toggle: {}
            ) : nil,
            onSelectTab: { _ in },
            onMoveTab: { _, _ in },
            onSplitDrop: { _, _, _ in },
            sessionMoveTargets: [],
            sessionMoveDestinations: [:],
            onMoveSession: { _, _ in },
            canAddTab: true,
            isAddingTab: false,
            onAddTab: {},
            hasNewSessionMenu: true,
            onCloseTab: { _ in },
            onCloseOtherTabs: { _ in },
            onCloseAllTabs: { _ in },
            onRequestRename: { _ in },
            onToggleSessionPin: { _, _ in },
            onDismissActivity: { _, _ in },
            zoomedTabID: nil,
            onToggleZoom: { _ in },
            onSplitGroup: {},
            onUngroup: {},
            onMergeIntoGroup: { _ in },
            trailingAccessory: nil,
            noticeBell: AnyView(
                WarrenDesktopNoticeBell(
                    notices: [],
                    isPresented: $bellOpen,
                    onRead: { _ in },
                    onDismissNotice: { _ in },
                    onMarkAllRead: {}
                )
            )
        )
        .frame(height: WarrenLayoutMetrics.tabBarHeight)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(WarrenDesktopT3Theme(colorScheme: .dark).hairline)
                .frame(height: 1)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Sidebar expanded")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(WarrenColorTokens.dark.ink4)
                    .padding(.horizontal, 24)
                bar(collapsed: false)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Sidebar collapsed (with host rail & attention dot)")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(WarrenColorTokens.dark.ink4)
                    .padding(.horizontal, 24)
                bar(collapsed: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(WarrenDesktopT3Theme(colorScheme: .dark).canvasBackground)
    }
}

/// Sidebar footer bar rendered at its production 256pt sidebar width.
private struct FooterGallery: View {
    @State private var bellOpen = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: .dark)
        VStack(alignment: .leading, spacing: 24) {
            Text("Sidebar footer (256pt width, hosts attention + update available)")
                .font(WarrenTypography.caption)
                .foregroundStyle(WarrenColorTokens.dark.ink4)
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                WarrenDesktopSidebarFooterBar(
                    onSettings: {},
                    onHosts: {},
                    hostsNeedAttention: true,
                    onOpenUsage: {},
                    updateStatus: .available(version: "0.36.0"),
                    onUpdateAction: {},
                    noticeBell: AnyView(
                        WarrenDesktopNoticeBell(
                            notices: [
                                WarrenDesktopNotice(
                                    id: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!,
                                    kind: .info,
                                    title: "Host connected",
                                    message: "mbp14-m3 is online."
                                ),
                            ],
                            isPresented: $bellOpen,
                            onRead: { _ in },
                            onDismissNotice: { _ in },
                            onMarkAllRead: {},
                            panelEdge: .above
                        )
                    )
                )
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
            .frame(width: 256, height: 120)
            .background(t3.sidebarBackground)
            .overlay {
                Rectangle().strokeBorder(t3.hairline, lineWidth: 1)
            }
            Spacer(minLength: 0)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(t3.canvasBackground)
    }
}

/// Standalone rename dialog over the window backdrop.
private struct RenameDialogGallery: View {
    @State private var workspaceName = "feat/sidebar-redesign"
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme)
        ZStack {
            tokens.windowBackdrop
            WarrenDialog("Rename Workspace", width: .s) {
                WarrenInputField("Name", text: $workspaceName)
            } footer: {
                WarrenDialogFooter(
                    confirmLabel: "Rename",
                    onCancel: {},
                    onConfirm: {}
                )
            }
        }
    }
}

/// Standalone destructive confirmation dialog over the window backdrop.
private struct ConfirmDialogGallery: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme)
        ZStack {
            tokens.windowBackdrop
            WarrenDialog(
                "Delete Workspace?",
                message: "The Git worktree stays on disk. Its Sessions end, and Warren stops tracking this checkout.",
                width: .m
            ) {
                EmptyView()
            } footer: {
                WarrenDialogFooter(
                    confirmLabel: "Delete",
                    isDestructive: true,
                    onCancel: {},
                    onConfirm: {}
                )
            }
        }
    }
}

/// The split group's fan at rest, three members wide, on the bar it sits on.
private struct FanGallery: View {
    @StateObject private var hover = WarrenDesktopPaneGroupHover()

    private func member(_ index: Int, kind: TerminalSessionKind, title: String) -> WarrenDesktopPaneGroupPresentation.Member {
        WarrenDesktopPaneGroupPresentation.Member(
            tab: ClientTab(id: "tab-\(index)", title: title, kind: kind),
            title: title,
            mark: nil,
            activity: "Running",
            icon: WarrenDesktopAppIcon(kind: kind),
            unitFrame: CGRect(x: 0, y: 0, width: 0.5, height: 1)
        )
    }

    private var group: WarrenDesktopPaneGroupPresentation {
        WarrenDesktopPaneGroupPresentation(
            scopeKey: "gallery",
            title: "warren",
            context: "warren · feat/workbench-cards",
            members: [
                member(0, kind: .claude, title: "Claude Code"),
                member(1, kind: .codex, title: "Codex"),
                member(2, kind: .pi, title: "Pi"),
            ],
            currentTabID: "tab-0",
            containsSelection: true,
            canSplit: true
        )
    }

    private static let noop = WarrenDesktopPaneGroupActions(
        selectMember: { _ in },
        selectGroup: {},
        toggleZoom: { _ in },
        isZoomed: { _ in false },
        closeMember: { _ in },
        split: {},
        ungroup: {},
        merge: { _ in },
        splitDrop: { _, _, _ in },
        contextMenu: { _ in [] }
    )

    var body: some View {
        ZStack {
            WarrenColorTokens.dark.windowBackdrop
            VStack(alignment: .leading, spacing: 20) {
                WarrenDesktopPaneGroupPill(group: group, actions: Self.noop, hover: hover)
                Text("At rest, three members")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(WarrenColorTokens.dark.ink4)
            }
            .padding(40)
        }
    }
}

/// The dialog family side by side: a rename, a destructive confirmation, and a
/// form. Each dialog paints its own scrim and centres itself, so each one gets
/// its own band of the board.
private struct DialogGallery: View {
    @State private var workspaceName = "warren"
    @State private var taskName = "Ship the new chrome"
    @State private var externalID = "tapd-8842"

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme)
        HStack(spacing: 0) {
            band {
                WarrenDialog("Rename Workspace", width: .s) {
                    WarrenInputField("Name", text: $workspaceName)
                } footer: {
                    WarrenDialogFooter(
                        confirmLabel: "Rename",
                        onCancel: {},
                        onConfirm: {}
                    )
                }
            }
            band {
                WarrenDialog(
                    "Delete Workspace?",
                    message: "The Git worktree stays on disk. Its Sessions end, and Warren stops tracking this checkout.",
                    width: .m
                ) {
                    EmptyView()
                } footer: {
                    WarrenDialogFooter(
                        // The title already names the object; the button's job
                        // is the verb. "Delete Workspace" is what wrapped this
                        // footer into two lines.
                        confirmLabel: "Delete",
                        isDestructive: true,
                        onCancel: {},
                        onConfirm: {}
                    )
                }
            }
            band {
                WarrenDialog(
                    "New Task",
                    message: "A Task groups Workspaces from more than one project.",
                    width: .s
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        WarrenInputField("Name", text: $taskName)
                        WarrenInputField("External ID", text: $externalID, monospaced: true)
                    }
                } footer: {
                    WarrenDialogFooter(
                        confirmLabel: "Create Task",
                        onCancel: {},
                        onConfirm: {}
                    )
                }
            }
        }
        .background(tokens.windowBackdrop)
    }

    private func band<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The notice toast stack, primed the way the app primes it: empty on appear,
/// then filled by an arrival.
private struct ToastGallery: View {
    @State private var notices: [WarrenDesktopNotice] = []

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            WarrenGalleryBackdrop()
            WarrenDesktopNoticeToastStack(
                notices: notices,
                isMuted: false,
                onOpen: {}
            )
            // The app pins the stack to the sidebar's width in the window's
            // bottom-left corner; a shot at full width is not the same surface.
            .frame(width: 288)
            .padding(16)
        }
        .task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            notices = [
                WarrenDesktopNotice(
                    id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
                    kind: .error,
                    title: "Update failed",
                    message: "Warren could not prepare the update. Click to retry."
                ),
                WarrenDesktopNotice(
                    id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
                    kind: .success,
                    title: "Workspace created",
                    message: "feat/overlay-polish is ready."
                ),
            ]
        }
    }
}

/// The window behind a floating surface, for shots that need one.
struct WarrenGalleryBackdrop: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            WarrenColorTokens.dark.windowBackdrop
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(WarrenColorTokens.dark.workbenchCardFill)
                    .frame(width: 300)
                RoundedRectangle(cornerRadius: 12)
                    .fill(WarrenColorTokens.dark.workbenchCardFill)
            }
            .padding(8)
        }
    }
}
