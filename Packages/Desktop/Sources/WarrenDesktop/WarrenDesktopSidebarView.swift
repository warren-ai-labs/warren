import SwiftUI
import WarrenDesignSystem
import WarrenDomain

struct WarrenDesktopSidebar: View {
    let projection: WarrenDesktopProjection
    /// Whether this card is the docked column or the floating peek copy.
    var presentation: WarrenDesktopSidebarPresentation = .docked
    @Binding var sidebarState: WarrenDesktopSidebarState
    @Binding var sidebarTree: WarrenDesktopSidebarTreeState
    let selection: WarrenDesktopSidebarSelection?
    let selectedTabID: String?
    let updateStatus: WarrenDesktopUpdateStatus
    let onUpdateAction: () -> Void
    let showsTasks: Bool
    let deletingProjectIDs: Set<ProjectID>
    let deletingWorkspaceIDs: Set<WorkspaceID>
    let onRequestTaskCreate: () -> Void
    let endpointCapabilities: WarrenDesktopEndpointCapabilities
    let onAction: (WarrenDesktopAction) -> Void
    let onCommandPalette: () -> Void
    let onSettings: () -> Void
    var onOpenUsage: (() -> Void)? = nil
    /// Inline search filter in the sidebar search bar.
    @State private var searchQuery = ""
    let onRequestRename: (WarrenDesktopRenameRequest) -> Void
    let onRequestDeletion: (WarrenDesktopDeletionRequest) -> Void
    let activeEndpointID: String
    let displayConfigurationError: String?
    /// Optional ordered Host sections. When present, the Projects/Workspaces
    /// portion uses the endpoint-scoped read model while the footer and
    /// current-host controls remain unchanged.
    let sidebarHostProjections: [WarrenDesktopSidebarHostProjection]?
    /// An explicit display configuration uses the Host-scoped tree even for
    /// one Host. A missing configuration retains the legacy current-Host
    /// sidebar instead.
    let usesSidebarHostSections: Bool
    /// Selection with the endpoint scope owned by the navigation controller.
    /// It is supplied separately from `activeEndpointID` because a Host switch
    /// can briefly render the old navigation state under a new requested Host.
    let sidebarResourceSelection: WarrenDesktopSidebarResourceSelection?
    let onSelectSidebarResource: (WarrenDesktopSidebarResourceSelection) -> Void
    let onOpenSidebarWorkspace: (WarrenDesktopHostResourceRef<WorkspaceID>) -> Void
    let onOpenSidebarSession: (WarrenDesktopHostResourceRef<TerminalSessionID>) -> Void
    let onRetrySidebarHost: (String) -> Void
    /// Drops a Session from the tree onto a pane.
    var onSplitDropSession: ((String, String, SplitDropTarget) -> Void)? = nil
    /// The Host this window works on, for the row at the top of the card.
    var hostSummary: WarrenDesktopSidebarHostIdentity? = nil
    /// Whether Public Access is serving this Host. A quiet globe with a green
    /// dot follows the Host name while it is, so it stays visible with the
    /// right sidebar closed.
    var isPublicAccessOn: Bool = false
    /// Whether the Host picker is open, and what clicking the Host row does.
    /// The window root owns the picker, like every other chrome surface.
    var isHostPickerPresented: Bool = false
    var onToggleHostPicker: (() -> Void)? = nil
    /// Anchored Host panel for the top Warren button.
    var hostPanel: (() -> AnyView)? = nil
    /// Anchored Hosts panel for the bottom Hosts icon.
    var hostsFooterPanel: (() -> AnyView)? = nil
    /// The Hosts listed at the foot of the card, and what picking one does.
    var otherHosts: [WarrenDesktopSidebarOtherHost] = []
    var onSelectHost: (String) -> Void = { _ in }
    /// The window's own Host, selected first in the foot's panel.
    var currentHost: WarrenDesktopSidebarOtherHost? = nil
    /// Opens the flow that adds a Host; offered at the foot of the Hosts'
    /// panel, and as the foot itself while there is no other Host.
    var onAddHost: (() -> Void)? = nil
    var onSetHostSidebarVisibility: ((String, Bool) -> Void)? = nil
    var onRenameHost: ((String) -> Void)? = nil
    var onDeleteHost: ((String) -> Void)? = nil
    var isCheckingHosts: Bool = false
    /// The notice center's bell, at the card's bottom-left corner.
    var noticeBell: AnyView? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        // The rail owns the column's width. A child that cannot compress widens
        // the column instead of truncating, and SwiftUI then centres that
        // over-wide column inside the rail's frame — every row would lose its
        // leading edge off the window. Pinning the column to the rail and
        // clipping keeps overflow on the trailing edge, where it is harmless.
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopSidebarHeader(
                updateStatus: updateStatus,
                onUpdateAction: onUpdateAction,
                onToggle: toggleSidebar,
                onCommandPalette: onCommandPalette,
                host: hostSummary,
                isHostPickerPresented: isHostPickerPresented,
                isPublicAccessOn: isPublicAccessOn,
                onToggleHostPicker: onToggleHostPicker,
                hostPanel: hostPanel
            )
            if let displayConfigurationError {
                displayConfigurationNotice(displayConfigurationError, tokens: tokens)
            }
            WarrenDesktopSidebarSearchBar(
                searchQuery: $searchQuery,
                canAddProject: projection.isConnected && endpointCapabilities.canAddProject,
                canCreateSession: projection.isConnected && newSessionTargetWorkspaceID != nil,
                onAddProject: { onAction(.addProject) },
                onNewSession: createNewSessionFromToolbar
            )
            WarrenDesktopSidebarFeedView(
                items: feedItems,
                idleWorkspaces: idleWorkspaceItems,
                searchQuery: searchQuery,
                showsActiveOnly: sidebarTree.showsActiveOnly,
                isConnected: projection.isConnected,
                connectionState: projection.connectionState,
                isInteractionDisabled: !projection.isConnected,
                onSelectSession: handleSelectFeedSession,
                onSelectIdleWorkspace: handleSelectIdleWorkspace,
                onOpenIdleWorkspace: handleOpenIdleWorkspace,
                onAddProject: { onAction(.addProject) },
                onAction: onAction,
                onRequestRename: onRequestRename,
                onSplitDropSession: onSplitDropSession
            )
            sidebarFooter(tokens: tokens)
            if presentation == .peek {
                peekPinRow(tokens: tokens)
            }
        }
        .frame(width: renderedWidth, alignment: .leading)
        .clipped()
        .frame(maxHeight: .infinity)
        .modifier(WarrenDesktopSidebarPresentationStyle(
            presentation: presentation,
            tokens: tokens
        ))
    }

    /// The docked column takes the dragged width; the peek copy ignores the
    /// collapse entirely and reuses the width the user chose.
    private var renderedWidth: CGFloat {
        presentation == .peek ? sidebarState.width : sidebarState.renderedWidth
    }

    /// The peek's foot: the hint that it will move away, and clicking it pins
    /// the sidebar open (matching ⌘B).
    private func peekPinRow(tokens: WarrenColorTokens) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        return Button(action: toggleSidebar) {
            HStack(spacing: 6) {
                Text("Pin sidebar")
                    .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                    .foregroundStyle(t3.secondaryLabel)
                    .lineLimit(1)
                Spacer(minLength: 0)
                WarrenDesktopMenuKeycaps(keys: "\u{2318}B")
            }
            .padding(.horizontal, 16)
            .frame(height: 32)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(t3.hairline)
                .frame(height: 1)
                .accessibilityHidden(true)
        }
        .accessibilityLabel("Pin sidebar")
        .accessibilityHint("Keep the sidebar open (Command-B)")
    }

    @ViewBuilder
    private func displayConfigurationNotice(
        _ message: String,
        tokens: WarrenColorTokens
    ) -> some View {
        HStack(alignment: .top, spacing: WarrenSpacing.xs) {
            WarrenKubaiIcon(systemName: "exclamationmark.triangle")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(tokens.warning)
                .accessibilityHidden(true)
            Text(message)
                .font(WarrenTypography.navigationMeta)
                .foregroundStyle(tokens.warning)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, WarrenSpacing.compact)
        .padding(.vertical, WarrenSpacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Display configuration warning")
        .accessibilityValue(message)
    }

    private func toggleSidebar() {
        sidebarState.toggleCollapsed()
        onAction(.toggleSidebar)
    }

    /// The foot of the card: Settings / Hosts / Usage on the left, notice bell
    /// and Update on the right.
    private func sidebarFooter(tokens: WarrenColorTokens) -> some View {
        WarrenDesktopSidebarFooterBar(
            onSettings: onSettings,
            onHosts: onToggleHostPicker ?? onAddHost,
            hostsPanel: hostsFooterPanel,
            hostsNeedAttention: otherHosts.contains(where: \.needsAttention),
            onOpenUsage: onOpenUsage ?? onSettings,
            updateStatus: updateStatus,
            onUpdateAction: onUpdateAction,
            noticeBell: noticeBell
        )
        .frame(maxWidth: .infinity)
    }

    private var newSessionTargetWorkspaceID: WorkspaceID? {
        switch selection {
        case .workspace(let workspaceID):
            return workspaceID
        case .project(let projectID):
            return projection.firstWorkspace(in: projectID)?.id
        case nil:
            return projection.firstWorkspace?.id
        }
    }

    private func createNewSessionFromToolbar() {
        guard let workspaceID = newSessionTargetWorkspaceID else { return }
        onAction(.requestNewSession(workspaceID, token: UUID()))
    }

    private var feedItems: [WarrenDesktopSidebarFeedItem] {
        var result: [WarrenDesktopSidebarFeedItem] = []
        if let sidebarHostProjections, usesSidebarHostSections {
            for host in sidebarHostProjections {
                let isCurrentHost = host.endpointID == activeEndpointID
                for group in host.projectGroups {
                    for workspace in group.workspaces {
                        let sessions = host.activeSessionsByWorkspaceID[workspace.id] ?? []
                        for session in sessions {
                            let isSelected = isCurrentHost
                                && session.tabID != nil
                                && session.tabID == selectedTabID
                            result.append(WarrenDesktopSidebarFeedItem(
                                id: "\(host.endpointID).\(session.id.description)",
                                endpointID: host.endpointID,
                                project: group.project,
                                workspace: workspace,
                                session: session,
                                isSelected: isSelected,
                                isMultiHost: true
                            ))
                        }
                    }
                }
                for workspace in host.standaloneWorkspaces {
                    let sessions = host.activeSessionsByWorkspaceID[workspace.id] ?? []
                    for session in sessions {
                        let isSelected = isCurrentHost
                            && session.tabID != nil
                            && session.tabID == selectedTabID
                        result.append(WarrenDesktopSidebarFeedItem(
                            id: "\(host.endpointID).\(session.id.description)",
                            endpointID: host.endpointID,
                            project: nil,
                            workspace: workspace,
                            session: session,
                            isSelected: isSelected,
                            isMultiHost: true
                        ))
                    }
                }
            }
        } else {
            for group in projection.groups {
                for workspace in group.workspaces {
                    let sessions = projection.listedSessionsByWorkspaceID[workspace.id] ?? []
                    for session in sessions {
                        let isSelected = session.tabID != nil && session.tabID == selectedTabID
                        result.append(WarrenDesktopSidebarFeedItem(
                            id: "\(activeEndpointID).\(session.id.description)",
                            endpointID: activeEndpointID,
                            project: group.project,
                            workspace: workspace,
                            session: session,
                            isSelected: isSelected,
                            isMultiHost: false
                        ))
                    }
                }
            }
            for workspace in projection.standaloneWorkspaces {
                let sessions = projection.listedSessionsByWorkspaceID[workspace.id] ?? []
                for session in sessions {
                    let isSelected = session.tabID != nil && session.tabID == selectedTabID
                    result.append(WarrenDesktopSidebarFeedItem(
                        id: "\(activeEndpointID).\(session.id.description)",
                        endpointID: activeEndpointID,
                        project: nil,
                        workspace: workspace,
                        session: session,
                        isSelected: isSelected,
                        isMultiHost: false
                    ))
                }
            }
        }
        return result
    }

    private var idleWorkspaceItems: [WarrenDesktopSidebarIdleItem] {
        var result: [WarrenDesktopSidebarIdleItem] = []
        if let sidebarHostProjections, usesSidebarHostSections {
            for host in sidebarHostProjections {
                for group in host.projectGroups {
                    for workspace in group.workspaces {
                        let sessions = host.activeSessionsByWorkspaceID[workspace.id] ?? []
                        guard sessions.isEmpty else { continue }
                        let isSelected = sidebarResourceSelection
                            == .workspace(WarrenDesktopHostResourceRef(
                                endpointID: host.endpointID,
                                id: workspace.id
                            ))
                        result.append(WarrenDesktopSidebarIdleItem(
                            id: "\(host.endpointID).idle.\(workspace.id.description)",
                            endpointID: host.endpointID,
                            project: group.project,
                            workspace: workspace,
                            isSelected: isSelected,
                            isMultiHost: true
                        ))
                    }
                }
                for workspace in host.standaloneWorkspaces {
                    let sessions = host.activeSessionsByWorkspaceID[workspace.id] ?? []
                    guard sessions.isEmpty else { continue }
                    let isSelected = sidebarResourceSelection
                        == .workspace(WarrenDesktopHostResourceRef(
                            endpointID: host.endpointID,
                            id: workspace.id
                        ))
                    result.append(WarrenDesktopSidebarIdleItem(
                        id: "\(host.endpointID).idle.\(workspace.id.description)",
                        endpointID: host.endpointID,
                        project: nil,
                        workspace: workspace,
                        isSelected: isSelected,
                        isMultiHost: true
                    ))
                }
            }
        } else {
            for group in projection.groups {
                for workspace in group.workspaces {
                    let sessions = projection.listedSessionsByWorkspaceID[workspace.id] ?? []
                    guard sessions.isEmpty else { continue }
                    let isSelected = selection == .workspace(workspace.id)
                    result.append(WarrenDesktopSidebarIdleItem(
                        id: "\(activeEndpointID).idle.\(workspace.id.description)",
                        endpointID: activeEndpointID,
                        project: group.project,
                        workspace: workspace,
                        isSelected: isSelected,
                        isMultiHost: false
                    ))
                }
            }
            for workspace in projection.standaloneWorkspaces {
                let sessions = projection.listedSessionsByWorkspaceID[workspace.id] ?? []
                guard sessions.isEmpty else { continue }
                let isSelected = selection == .workspace(workspace.id)
                result.append(WarrenDesktopSidebarIdleItem(
                    id: "\(activeEndpointID).idle.\(workspace.id.description)",
                    endpointID: activeEndpointID,
                    project: nil,
                    workspace: workspace,
                    isSelected: isSelected,
                    isMultiHost: false
                ))
            }
        }
        return result
    }

    private func handleSelectFeedSession(_ item: WarrenDesktopSidebarFeedItem) {
        if item.isMultiHost {
            onOpenSidebarSession(WarrenDesktopHostResourceRef(
                endpointID: item.endpointID,
                id: item.session.id
            ))
        } else {
            onAction(.openSession(item.session.id))
        }
    }

    private func handleSelectIdleWorkspace(_ item: WarrenDesktopSidebarIdleItem) {
        if item.isMultiHost {
            onSelectSidebarResource(.workspace(WarrenDesktopHostResourceRef(
                endpointID: item.endpointID,
                id: item.workspace.id
            )))
        } else {
            onAction(.selectWorkspace(item.workspace.id))
        }
    }

    private func handleOpenIdleWorkspace(_ item: WarrenDesktopSidebarIdleItem) {
        if item.isMultiHost {
            onOpenSidebarWorkspace(WarrenDesktopHostResourceRef(
                endpointID: item.endpointID,
                id: item.workspace.id
            ))
        } else {
            onAction(.openWorkspace(item.workspace.id))
        }
    }
}

/// The two fills one sidebar view can wear.
///
/// The docked card's fill and corners are drawn by the root view's card
/// modifier. The peek copy draws its own, because it floats over the content
/// card rather than sitting on the window backdrop: it is one step brighter,
/// carries a hairline, and is lifted by a long, offset shadow.
private struct WarrenDesktopSidebarPresentationStyle: ViewModifier {
    let presentation: WarrenDesktopSidebarPresentation
    let tokens: WarrenColorTokens

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    func body(content: Content) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        switch presentation {
        case .docked:
            content.background(t3.sidebarBackground)
        case .peek:
            content
                .background(t3.sidebarBackground)
                .overlay(alignment: .trailing) {
                    Rectangle()
                        .fill(t3.hairline)
                        .frame(width: 1)
                        .allowsHitTesting(false)
                }
                .shadow(
                    color: .black.opacity(colorScheme == .light ? 0.12 : 0.55),
                    radius: 28,
                    x: 10,
                    y: 0
                )
        }
    }
}
