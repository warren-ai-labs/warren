import AppKit
import QuartzCore
import SwiftUI
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

/// The window's whole top chrome is this one row,
/// `WarrenLayoutMetrics.tabBarHeight` tall. Leading controls only appear when
/// the left rail is collapsed; an expanded sidebar owns its own header
/// controls, so there is no second top bar above it.
struct WarrenDesktopTabBar: View {
    /// What the bar draws, resolved once from the display mode and the layout.
    ///
    /// The bar renders this value and decides nothing itself: which surface
    /// lists Sessions is a mode question, and answering it in one place is what
    /// keeps the pane control and the Session switcher from drifting apart.
    let presentation: WarrenDesktopPaneBarPresentation
    let tabTitles: [String: String]
    let tabMarks: [TerminalSessionID: WarrenActivityMark]
    /// A plain shell's running or failed state, which its Tab's icon carries.
    var shellMarks: [TerminalSessionID: WarrenActivityMark] = [:]
    /// The command a shell's Tab appends to its title, by Tab id.
    var tabCommands: [String: String] = [:]
    /// The Conversation Sessions this Host's client reads as Leads.
    var leadSessionIDs: Set<TerminalSessionID> = []
    /// The Sessions whose runtime is gone. Their Tabs stay, drawn quiet.
    var stoppedSessionIDs: Set<TerminalSessionID> = []
    let pinnedSessionIDs: Set<TerminalSessionID>
    let selectedTabID: String?
    /// Every pane group the track draws. Compact mode lists a scope's panes, so
    /// it draws one run per arrangement; rich mode hands over only the activen
    /// one.
    let splitGroups: [WarrenDesktopSplitGroup]
    var onCopyPaneTitle: () -> Void = {}
    /// The solo pill's title menu, built from the bar's own rename request and
    /// the current editor list. Nil leaves the menu empty.
    var soloTitleActions: ((WarrenDesktopSoloPaneIdentity.Model) -> [WarrenDesktopContextMenuAction])? = nil
    let isSidebarCollapsed: Bool
    let onToggleSidebar: () -> Void
    /// The dot the collapsed sidebar button carries, or nil.
    var sidebarAttentionMark: WarrenActivityMark? = nil
    /// Reports the pointer over the collapsed sidebar button, for the peek
    /// gesture.
    var onSidebarButtonHover: ((Bool) -> Void)? = nil
    let onChromePopover: (WarrenDesktopChromePopover) -> Void
    /// The right sidebar's state and its toggle. The icon is the sidebar's own,
    /// so it opens and closes the sidebar rather than a menu of panels.
    let rightSidebarOpen: Bool
    let rightSidebarAvailable: Bool
    let onToggleRightSidebar: () -> Void
    /// The Host picker entry while the rail is collapsed, or nil when the rail
    /// is expanded.
    let collapsedHost: WarrenDesktopCollapsedHost?
    let onSelectTab: (String) -> Void
    let onMoveTab: (String, String?) -> Void
    let onSplitDrop: (String, String, SplitDropTarget) -> Void
    let sessionMoveTargets: [WarrenDesktopSessionMoveTarget]
    let sessionMoveDestinations: [TerminalSessionID: WarrenDesktopSessionMoveDestination]
    let onMoveSession: (TerminalSessionID, WarrenDesktopSessionMoveDestination) -> Void
    let canAddTab: Bool
    let isAddingTab: Bool
    let onAddTab: () -> Void
    /// Whether "+" opens the preset menu. Without one, "+" starts the
    /// default Session directly.
    let hasNewSessionMenu: Bool
    let onCloseTab: (String) -> Void
    let onCloseOtherTabs: (String) -> Void
    /// Closes every pane of the layout the named Tab belongs to.
    let onCloseAllTabs: (String) -> Void
    let onRequestRename: (WarrenDesktopRenameRequest) -> Void
    let onToggleSessionPin: (TerminalSessionID, Bool) -> Void
    let onDismissActivity: (TerminalSessionID, AgentActivityState) -> Void
    /// The group pill's own commands. A Tab id names the member each applies to.
    let zoomedTabID: String?
    let onToggleZoom: (String) -> Void
    let onSplitGroup: () -> Void
    let onUngroup: () -> Void
    let onMergeIntoGroup: (String) -> Void
    /// Window-level chrome that sits just before the trailing capsule: the
    /// approval tray's pill. It draws nothing while it has nothing to say.
    let trailingAccessory: AnyView?
    /// The notice center's bell, first in the trailing capsule. Nil leaves it
    /// out, for a bar mounted without a notice center.
    let noticeBell: AnyView?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pendingTabID: String?
    @Namespace private var tabSelection
    /// The width the track's viewport was given, so every Tab can be sized to
    /// fill it evenly down to the floor.
    @State private var trackViewport: CGFloat = 0
    /// Whether the selection plate travels to the newly selected Tab. It does
    /// not when the Tab is more than a viewport away: a plate sweeping across
    /// several screens' worth of track reads as a stray highlight rather than as
    /// "this one moved there".
    @State private var plateTravels = true
    @State private var previousSelectedIndex: Int?
    @State private var plateTravelReset: Task<Void, Never>?
    @Environment(\.warrenPaneGroupHover) private var injectedGroupHover
    @StateObject private var ownGroupHover = WarrenDesktopPaneGroupHover()

    /// The window shares its hover with the pane cards; a bar mounted on its
    /// own keeps one of its own.
    private var groupHover: WarrenDesktopPaneGroupHover {
        injectedGroupHover ?? ownGroupHover
    }

    init(
        presentation: WarrenDesktopPaneBarPresentation,
        tabTitles: [String: String],
        tabMarks: [TerminalSessionID: WarrenActivityMark],
        shellMarks: [TerminalSessionID: WarrenActivityMark] = [:],
        tabCommands: [String: String] = [:],
        leadSessionIDs: Set<TerminalSessionID> = [],
        stoppedSessionIDs: Set<TerminalSessionID> = [],
        pinnedSessionIDs: Set<TerminalSessionID>,
        selectedTabID: String?,
        splitGroups: [WarrenDesktopSplitGroup] = [],
        onCopyPaneTitle: @escaping () -> Void = {},
        soloTitleActions: ((WarrenDesktopSoloPaneIdentity.Model) -> [WarrenDesktopContextMenuAction])? = nil,
        isSidebarCollapsed: Bool,
        onToggleSidebar: @escaping () -> Void,
        sidebarAttentionMark: WarrenActivityMark? = nil,
        onSidebarButtonHover: ((Bool) -> Void)? = nil,
        onChromePopover: @escaping (WarrenDesktopChromePopover) -> Void,
        rightSidebarOpen: Bool = false,
        rightSidebarAvailable: Bool = false,
        onToggleRightSidebar: @escaping () -> Void = {},
        collapsedHost: WarrenDesktopCollapsedHost? = nil,
        onSelectTab: @escaping (String) -> Void,
        onMoveTab: @escaping (String, String?) -> Void,
        onSplitDrop: @escaping (String, String, SplitDropTarget) -> Void = { _, _, _ in },
        sessionMoveTargets: [WarrenDesktopSessionMoveTarget],
        sessionMoveDestinations: [TerminalSessionID: WarrenDesktopSessionMoveDestination],
        onMoveSession: @escaping (TerminalSessionID, WarrenDesktopSessionMoveDestination) -> Void,
        canAddTab: Bool,
        isAddingTab: Bool,
        onAddTab: @escaping () -> Void,
        hasNewSessionMenu: Bool = false,
        onCloseTab: @escaping (String) -> Void,
        onCloseOtherTabs: @escaping (String) -> Void,
        onCloseAllTabs: @escaping (String) -> Void,
        onRequestRename: @escaping (WarrenDesktopRenameRequest) -> Void,
        onToggleSessionPin: @escaping (TerminalSessionID, Bool) -> Void,
        onDismissActivity: @escaping (TerminalSessionID, AgentActivityState) -> Void,
        zoomedTabID: String? = nil,
        onToggleZoom: @escaping (String) -> Void = { _ in },
        onSplitGroup: @escaping () -> Void = {},
        onUngroup: @escaping () -> Void = {},
        onMergeIntoGroup: @escaping (String) -> Void = { _ in },
        trailingAccessory: AnyView? = nil,
        noticeBell: AnyView? = nil
    ) {
        self.presentation = presentation
        self.tabTitles = tabTitles
        self.tabMarks = tabMarks
        self.shellMarks = shellMarks
        self.tabCommands = tabCommands
        self.leadSessionIDs = leadSessionIDs
        self.stoppedSessionIDs = stoppedSessionIDs
        self.pinnedSessionIDs = pinnedSessionIDs
        self.selectedTabID = selectedTabID
        self.splitGroups = splitGroups
        self.onCopyPaneTitle = onCopyPaneTitle
        self.soloTitleActions = soloTitleActions
        self.isSidebarCollapsed = isSidebarCollapsed
        self.onToggleSidebar = onToggleSidebar
        self.sidebarAttentionMark = sidebarAttentionMark
        self.onSidebarButtonHover = onSidebarButtonHover
        self.onChromePopover = onChromePopover
        self.rightSidebarOpen = rightSidebarOpen
        self.rightSidebarAvailable = rightSidebarAvailable
        self.onToggleRightSidebar = onToggleRightSidebar
        self.collapsedHost = collapsedHost
        self.onSelectTab = onSelectTab
        self.onMoveTab = onMoveTab
        self.onSplitDrop = onSplitDrop
        self.sessionMoveTargets = sessionMoveTargets
        self.sessionMoveDestinations = sessionMoveDestinations
        self.onMoveSession = onMoveSession
        self.canAddTab = canAddTab
        self.isAddingTab = isAddingTab
        self.onAddTab = onAddTab
        self.hasNewSessionMenu = hasNewSessionMenu
        self.onCloseTab = onCloseTab
        self.onCloseOtherTabs = onCloseOtherTabs
        self.onCloseAllTabs = onCloseAllTabs
        self.onRequestRename = onRequestRename
        self.onToggleSessionPin = onToggleSessionPin
        self.onDismissActivity = onDismissActivity
        self.zoomedTabID = zoomedTabID
        self.onToggleZoom = onToggleZoom
        self.onSplitGroup = onSplitGroup
        self.onUngroup = onUngroup
        self.onMergeIntoGroup = onMergeIntoGroup
        self.trailingAccessory = trailingAccessory
        self.noticeBell = noticeBell
    }

    private var tabs: [ClientTab] { presentation.listings }

    private func addAction() {
        if hasNewSessionMenu {
            onChromePopover(.newSession)
        } else {
            onAddTab()
        }
    }

    private var rowElements: [WarrenDesktopTabRowElement] {
        WarrenDesktopPaneBar.rowElements(listings: tabs, groups: splitGroups)
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        // Full-bleed 40pt T3-aligned top bar: breadcrumb or flat tabs on the
        // leading side, drag filler in the middle, minimal ghost icons on the
        // trailing side — no floating capsules.
        HStack(spacing: 8) {
            if isSidebarCollapsed {
                WarrenDesktopCollapsedWorkspaceLeading(
                    onToggleSidebar: onToggleSidebar,
                    host: collapsedHost,
                    attentionMark: sidebarAttentionMark,
                    onSidebarButtonHover: onSidebarButtonHover
                )
            }

            if let solo = presentation.solo {
                WarrenDesktopSoloPaneIdentity(
                    identity: solo,
                    menuActions: soloTitleActions?(solo) ?? [],
                    onCopyTitle: onCopyPaneTitle,
                    onClose: { onCloseTab(solo.tabID) }
                )
                .layoutPriority(1)
            }

            if presentation.showsTrack {
                HStack(spacing: 2) {
                    ForEach(rowElements.filter(\.drawsGroupMark)) { element in
                        groupPill(element)
                    }
                    if !rowElements.trackTabs.isEmpty {
                        track(tokens: tokens)
                    }
                }
                .layoutPriority(1)
            }

            WarrenDesktopWindowDragRegion(identifier: "warren.tab-bar-drag-region")
                .frame(minWidth: WarrenSpacing.standard, maxWidth: .infinity)
                .frame(height: WarrenDesktopSidebarMetrics.topBarHeight)
                .accessibilityHidden(true)
                .dropDestination(for: String.self) { tabIDs, _ in
                    guard let tabID = tabIDs.first else { return false }
                    onMoveTab(tabID, nil)
                    return true
                }

            if let trailingAccessory {
                trailingAccessory
            }

            HStack(spacing: 4) {
                if let noticeBell {
                    noticeBell
                }
                if presentation.showsTrack, trackOverflows {
                    overflowButton(tokens: tokens)
                }
                WarrenDesktopTabAddSlot(
                    action: addAction,
                    isEnabled: canAddTab,
                    isLoading: isAddingTab
                )
                if rightSidebarAvailable {
                    WarrenDesktopRightSidebarToggle(
                        isOpen: rightSidebarOpen,
                        action: onToggleRightSidebar
                    )
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.leading, isSidebarCollapsed ? 0 : 16)
        .padding(.trailing, 8)
        .frame(height: WarrenDesktopSidebarMetrics.topBarHeight)
        .background(t3.canvasBackground)
        .onChange(of: selectedTabID) { selectedID in
            pendingTabID = nil
            updatePlateTravel(to: selectedID)
        }
        .onChange(of: tabs) { _ in
            // Workspace changes can remove or reuse a pending target without
            // publishing a matching selection. Clear the visual gate
            // immediately so the next workspace's selection is never
            // blocked for the timeout.
            guard let pendingTabID,
                  !tabs.contains(where: { $0.id == pendingTabID }) else { return }
            self.pendingTabID = nil
        }
        .task(id: pendingTabID) {
            // A rejected selection should not leave the tab rail looking
            // busy. The normal path clears this as soon as selectedTabID
            // publishes, which also cancels this wait.
            guard pendingTabID != nil else { return }
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard !Task.isCancelled else { return }
            pendingTabID = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workspace tab bar")
    }

    /// One Tab of the track, with the pending feedback the bar owns.
    ///
    /// `dropBeforeTabID` is the Tab a drop on this one moves its source in
    /// front of.
    @ViewBuilder
    private func tabItem(
        _ tab: ClientTab,
        dropBeforeTabID: String?
    ) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let mark = tab.sessionID.flatMap { tabMarks[$0] }
        WarrenDesktopTabItem(
            tab: tab,
            displayTitle: tabTitles[tab.id] ?? tab.title,
            mark: mark,
            shellMark: tab.sessionID.flatMap { shellMarks[$0] },
            shellCommand: tabCommands[tab.id] ?? "",
            isLead: tab.sessionID.map(leadSessionIDs.contains) ?? false,
            isSelected: selectedTabID == tab.id,
            isStopped: tab.sessionID.map(stoppedSessionIDs.contains) ?? false,
            isPinned: tab.sessionID.map(pinnedSessionIDs.contains) ?? false,
            selectionNamespace: tabSelection,
            width: trackTabWidth,
            plateTravels: plateTravels,
            onSelect: { selectTab(tab.id) },
            onClose: { onCloseTab(tab.id) },
            onCloseOthers: { onCloseOtherTabs(tab.id) },
            onCloseAll: { onCloseAllTabs(tab.id) },
            onMoveBefore: { sourceID in
                guard let dropBeforeTabID else { return }
                onMoveTab(sourceID, dropBeforeTabID)
            },
            onSplitDrop: { paneID, droppedTabID, target in
                onSplitDrop(paneID, droppedTabID, target)
            },
            onRename: {
                guard let sessionID = tab.sessionID else { return }
                onRequestRename(.session(
                    sessionID,
                    title: tabTitles[tab.id] ?? tab.title
                ))
            },
            onTogglePin: {
                guard let sessionID = tab.sessionID else { return }
                onToggleSessionPin(
                    sessionID,
                    !pinnedSessionIDs.contains(sessionID)
                )
            },
            onDismissActivity: {
                // The dismiss intent is defined over the lifecycle state,
                // which is what the Host tracks per Session; the mark only adds
                // what was being asked on top of it.
                guard let sessionID = tab.sessionID,
                      let mark else { return }
                onDismissActivity(sessionID, mark.activityState)
            },
            sessionMoveTargets: tab.sessionID.map { sessionID in
                sessionMoveTargets.filter {
                    $0.destination != sessionMoveDestinations[sessionID]
                }
            } ?? [],
            onMoveSession: { sessionID, destination in
                onMoveSession(sessionID, destination)
            }
        )
        // Only the target reads as pending. The rest of the bar stays live —
        // close buttons and context menus included — and `selectTab` guards
        // against a second selection while this one is in flight. Disabling
        // every Tab used to dim the whole bar on each click.
        .opacity(pendingTabID == tab.id ? 0.72 : 1)
        .overlay(alignment: .bottom) {
            // Keep the pending state visible while the selection itself
            // stays a plain pill.
            Capsule()
                .fill(pendingTabID == tab.id ? tokens.info : .clear)
                .frame(width: 24, height: pendingTabID == tab.id ? 2 : 0)
                .allowsHitTesting(false)
        }
    }

    /// Decides whether the plate slides to `selectedID`, and lets it slide again
    /// once this change has settled.
    private func updatePlateTravel(to selectedID: String?) {
        let ids = rowElements.trackTabs.map(\.id)
        guard let selectedID,
              let target = ids.firstIndex(of: selectedID),
              let previous = previousSelectedIndex,
              trackViewport > 0 else {
            previousSelectedIndex = selectedID.flatMap(ids.firstIndex(of:))
            plateTravels = true
            return
        }
        plateTravels = WarrenDesktopTabTrack.plateTravels(
            from: previous,
            to: target,
            tabWidth: trackTabWidth,
            viewport: trackViewport
        )
        previousSelectedIndex = target
        // The next move should slide again.
        plateTravelReset?.cancel()
        plateTravelReset = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 350_000_000)
            guard !Task.isCancelled else { return }
            plateTravels = true
        }
    }

    /// The track's overflow control: how many Tabs there are, and every one of
    /// them, so a Tab scrolled off the end is still one click away.
    private func overflowButton(tokens: WarrenColorTokens) -> some View {
        let actions: [WarrenDesktopContextMenuAction] = tabs.map { tab in
            .check(
                title: tabTitles[tab.id] ?? tab.title,
                isOn: selectedTabID == tab.id
            ) {
                onSelectTab(tab.id)
            }
        }
        return HStack(spacing: 2) {
            WarrenDesktopLucideGlyph(kind: .chevronDown, size: 11, lineWidth: 1.7)
            Text("\(tabs.count)")
                .font(.system(size: 11))
                .monospacedDigit()
        }
        .foregroundStyle(tokens.mutedForeground)
        .padding(.horizontal, 4)
        .frame(height: 20)
        .contentShape(.rect)
        .warrenMenuButton(actions, title: "All tabs")
        .warrenTooltip("All \(tabs.count) tabs")
        .accessibilityLabel("All \(tabs.count) tabs")
        .accessibilityIdentifier("tab.overflow")
    }

    /// The width every Tab takes in the track at the measured viewport.
    private var trackTabWidth: CGFloat {
        WarrenDesktopTabTrack.tabWidth(
            count: rowElements.trackTabs.count,
            viewport: trackViewport,
            groupMarkTotalWidth: rowElements.groupMarkTotalWidth
        )
    }

    /// Whether the Tabs no longer fit at the floor width.
    private var trackOverflows: Bool {
        WarrenDesktopTabTrack.overflows(
            count: rowElements.trackTabs.count,
            tabWidth: trackTabWidth,
            viewport: trackViewport,
            groupMarkTotalWidth: rowElements.groupMarkTotalWidth
        )
    }

    /// The scrolling run of Tabs outside the group.
    private func track(tokens: WarrenColorTokens) -> some View {
        let trackTabs = rowElements.trackTabs
        let tabWidth = trackTabWidth
        return WarrenOverflowFadeScrollView(
            .horizontal,
            fadeLength: WarrenLayoutMetrics.tabScrollFadeLength,
            surface: tokens.workbenchCardFill,
            showsEdgeChevrons: false
        ) {
            HStack(spacing: 4) {
                ForEach(trackTabs) { tab in
                    tabItem(tab, dropBeforeTabID: tab.id)
                }
            }
            .background {
                WarrenDesktopTabScrollFollower(
                    selectedTabID: selectedTabID,
                    tabIDs: trackTabs.map(\.id),
                    tabWidth: tabWidth,
                    reduceMotion: reduceMotion
                )
            }
            .frame(height: WarrenLayoutMetrics.tabPillHeight)
            .animation(
                WarrenMotion.selection(reduceMotion: reduceMotion),
                value: selectedTabID
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            GeometryReader { geo in
                Color.clear.preference(
                    key: WarrenDesktopTabTrackWidthKey.self,
                    value: geo.size.width
                )
            }
        }
        .onPreferenceChange(WarrenDesktopTabTrackWidthKey.self) { width in
            guard abs(width - trackViewport) > 0.5 else { return }
            trackViewport = width
        }
    }

    /// The pane group's pill, and the shelf it drops.
    ///
    /// The pill is pinned in front of the scrolling track: the group is one
    /// placement that leads the strip, and its icons lift above the pill's
    /// bounds, which a scroll view would clip.
    @ViewBuilder
    private func groupPill(_ element: WarrenDesktopTabRowElement) -> some View {
        if case .groupRun(let group, let runTabs, _) = element {
            let model = groupPresentation(group: group, tabs: runTabs)
            let actions = groupActions(model)
            let hover = groupHover
            WarrenDesktopPaneGroupPill(group: model, actions: actions, hover: hover)
                .overlay(alignment: .topLeading) {
                    WarrenDesktopPaneGroupShelfLayer(group: model, actions: actions, hover: hover)
                }
                .zIndex(1)
        }
    }

    private func groupPresentation(
        group: WarrenDesktopSplitGroup,
        tabs runTabs: [ClientTab]
    ) -> WarrenDesktopPaneGroupPresentation {
        let frames = group.tree.unitFrames()
        let members = runTabs.map { tab in
            WarrenDesktopPaneGroupPresentation.Member(
                tab: tab,
                title: tabTitles[tab.id] ?? tab.title,
                mark: tab.sessionID.flatMap { tabMarks[$0] },
                activity: group.activity[tab.id] ?? "",
                icon: group.icons[tab.id] ?? WarrenDesktopAppIcon(kind: tab.kind),
                unitFrame: frames[tab.id] ?? CGRect(x: 0, y: 0, width: 1, height: 1)
            )
        }
        let ids = Set(runTabs.map(\.id))
        let selectedMember = selectedTabID.flatMap { ids.contains($0) ? $0 : nil }
        return WarrenDesktopPaneGroupPresentation(
            scopeKey: group.scopeKey,
            title: group.title.isEmpty ? "Split group" : group.title,
            context: group.context,
            members: members,
            currentTabID: selectedMember ?? group.activeTabID ?? runTabs.first?.id,
            containsSelection: selectedMember != nil,
            canSplit: group.tree.count < SplitLayoutTree.maxPanes
        )
    }

    private func groupActions(_ model: WarrenDesktopPaneGroupPresentation) -> WarrenDesktopPaneGroupActions {
        WarrenDesktopPaneGroupActions(
            selectMember: { selectTab($0) },
            selectGroup: {
                guard !model.containsSelection, let tabID = model.currentTabID else { return }
                selectTab(tabID)
            },
            toggleZoom: onToggleZoom,
            isZoomed: { $0 == zoomedTabID },
            closeMember: onCloseTab,
            split: onSplitGroup,
            ungroup: onUngroup,
            merge: onMergeIntoGroup,
            splitDrop: onSplitDrop,
            contextMenu: contextMenuActions(for:)
        )
    }

    /// One Tab's context menu, shared by the track's pills and the group's
    /// members.
    private func contextMenuActions(for tab: ClientTab) -> [WarrenDesktopContextMenuAction] {
        guard let sessionID = tab.sessionID else { return [] }
        let mark = tabMarks[sessionID]
        let targets = sessionMoveTargets.filter {
            $0.destination != sessionMoveDestinations[sessionID]
        }
        return WarrenDesktopTabItem.contextMenuActions(
            sessionID: sessionID,
            isPinned: pinnedSessionIDs.contains(sessionID),
            hasActivity: mark != nil,
            workspaceMoveTargets: targets,
            onMoveSession: onMoveSession,
            onTogglePin: {
                onToggleSessionPin(sessionID, !pinnedSessionIDs.contains(sessionID))
            },
            onDismissActivity: {
                guard let mark else { return }
                onDismissActivity(sessionID, mark.activityState)
            },
            onRename: {
                onRequestRename(.session(sessionID, title: tabTitles[tab.id] ?? tab.title))
            },
            onClose: { onCloseTab(tab.id) },
            onCloseOthers: { onCloseOtherTabs(tab.id) },
            onCloseAll: { onCloseAllTabs(tab.id) }
        )
    }

    private func selectTab(_ tabID: String) {
        guard selectedTabID != tabID else {
            pendingTabID = nil
            onSelectTab(tabID)
            return
        }
        pendingTabID = tabID
        onSelectTab(tabID)
    }
}

/// Where the native tab track must sit to keep the active Session readable.
///
/// The bar mirrors the sidebar's reveal contract instead of centering. A
/// selection already inside the visible band is left alone; one that crosses an
/// edge moves the track by the smallest distance that brings it back. Centering
/// on every change made an adjacent, fully visible tab slide the whole strip
/// sideways for no reason, which read as a jump rather than navigation.
enum WarrenDesktopTabScrollPosition {
    /// The margin kept clear at each end of the track.
    ///
    /// The track draws a fade and an overlaid chevron at both edges, so a tab
    /// revealed flush against the clip edge would sit under them. Reusing the
    /// fade length clears the whole band with one existing token.
    static let defaultRevealInset = WarrenLayoutMetrics.tabScrollFadeLength

    /// The origin that reveals a Tab starting at `selectedMinX` with the
    /// smallest movement, or the current origin when the Tab is already fully
    /// visible.
    ///
    /// The Tab's own origin is passed in rather than derived from its index:
    /// a drawn group's mark is a slot that is not a Tab, so the track's origins
    /// stop being `index * tabWidth` the moment a group exists.
    static func revealOriginX(
        selectedMinX: CGFloat,
        tabWidth: CGFloat,
        trackWidth: CGFloat,
        viewportWidth: CGFloat,
        currentOriginX: CGFloat,
        revealInset: CGFloat = WarrenDesktopTabScrollPosition.defaultRevealInset
    ) -> CGFloat {
        let maximumOriginX = max(trackWidth - viewportWidth, 0)
        let origin = min(max(currentOriginX, 0), maximumOriginX)
        guard viewportWidth > 0 else { return origin }

        // A viewport narrower than both insets would invert the visible band,
        // so the margin yields before the band does.
        let inset = min(max(revealInset, 0), viewportWidth / 2)
        let selectedMaxX = selectedMinX + tabWidth
        let visibleMinX = origin + inset
        let visibleMaxX = origin + viewportWidth - inset

        if selectedMinX < visibleMinX {
            return min(max(selectedMinX - inset, 0), maximumOriginX)
        }
        if selectedMaxX > visibleMaxX {
            return min(max(selectedMaxX - viewportWidth + inset, 0), maximumOriginX)
        }
        return origin
    }
}

/// Keeps the native horizontal track aligned with the active tab. SwiftUI's
/// `ScrollViewProxy` cannot reliably cross WarrenOverflowFadeScrollView's
/// nested reader on macOS, so this leaf scrolls its enclosing AppKit view.
private struct WarrenDesktopTabScrollFollower: NSViewRepresentable {
    let selectedTabID: String?
    let tabIDs: [String]
    /// Every Tab's width, so the follower's origins match what the track drew.
    let tabWidth: CGFloat
    let reduceMotion: Bool

    func makeNSView(context: Context) -> WarrenDesktopTabScrollFollowerView {
        let view = WarrenDesktopTabScrollFollowerView()
        view.update(
            selectedTabID: selectedTabID,
            tabIDs: tabIDs,
            tabWidth: tabWidth,
            reduceMotion: reduceMotion
        )
        return view
    }

    func updateNSView(_ nsView: WarrenDesktopTabScrollFollowerView, context: Context) {
        nsView.update(
            selectedTabID: selectedTabID,
            tabIDs: tabIDs,
            tabWidth: tabWidth,
            reduceMotion: reduceMotion
        )
    }
}

private final class WarrenDesktopTabScrollFollowerView: NSView {
    private var selectedTabID: String?
    private var tabIDs: [String] = []
    private var tabWidth = WarrenLayoutMetrics.tabWidth
    private var reduceMotion = false
    private var lastViewportWidth: CGFloat?
    private var scrollScheduled = false

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        scheduleScroll()
    }

    override func layout() {
        super.layout()
        guard let scrollView = enclosingScrollView else { return }
        let viewportWidth = scrollView.contentView.bounds.width
        guard viewportWidth != lastViewportWidth else { return }
        lastViewportWidth = viewportWidth
        scheduleScroll()
    }

    func update(
        selectedTabID: String?,
        tabIDs: [String],
        tabWidth: CGFloat,
        reduceMotion: Bool
    ) {
        self.reduceMotion = reduceMotion
        guard self.selectedTabID != selectedTabID
            || self.tabIDs != tabIDs
            || self.tabWidth != tabWidth else { return }
        self.selectedTabID = selectedTabID
        self.tabIDs = tabIDs
        self.tabWidth = tabWidth
        scheduleScroll()
    }

    /// Where a Tab starts on the track.
    private func originX(forTabIndex index: Int) -> CGFloat {
        CGFloat(index) * tabWidth
    }

    private func scheduleScroll() {
        guard !scrollScheduled else { return }
        scrollScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrollScheduled = false
            self.scrollToSelectedTab()
        }
    }

    private func scrollToSelectedTab() {
        guard let selectedTabID,
              let selectedIndex = tabIDs.firstIndex(of: selectedTabID),
              let scrollView = enclosingScrollView else { return }

        let viewport = scrollView.contentView.bounds
        guard viewport.width > 0 else { return }

        let trackWidth = max(originX(forTabIndex: tabIDs.count), bounds.width)
        let originX = WarrenDesktopTabScrollPosition.revealOriginX(
            selectedMinX: self.originX(forTabIndex: selectedIndex),
            tabWidth: tabWidth,
            trackWidth: trackWidth,
            viewportWidth: viewport.width,
            currentOriginX: viewport.minX
        )
        guard abs(viewport.minX - originX) > 0.5 else { return }

        var origin = viewport.origin
        origin.x = originX
        // Revealing an off-screen tab is the only movement left, so spending an
        // animation on it is what makes the track feel continuous rather than
        // snapped. Reduce Motion — and a view that is not in a window yet, whose
        // animation would never advance — keeps the change instant.
        guard !reduceMotion, window != nil else {
            scrollView.contentView.scroll(to: origin)
            scrollView.reflectScrolledClipView(scrollView.contentView)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = WarrenMotion.stateChangeDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            scrollView.contentView.animator().setBoundsOrigin(origin)
        }
        scrollView.reflectScrolledClipView(scrollView.contentView)
    }
}

/// The pane bar's resolved content.
///
/// The display mode answers exactly one question — does the sidebar tree list
/// Sessions — and this value carries both of its consequences: the entries the
/// track draws and the lone pane's identity. They are mutually exclusive by
/// construction, so the bar cannot draw both and cannot silently draw neither.
struct WarrenDesktopPaneBarPresentation {
    /// Entries the track iterates, in the order the bar draws them.
    let listings: [ClientTab]
    /// Whether the track is drawn at all.
    let showsTrack: Bool
    /// The lone pane's identity, non-nil only when no track is drawn.
    let solo: WarrenDesktopSoloPaneIdentity.Model?
}

extension WarrenDesktopPaneBar {
    /// The track's elements for one listing.
    ///
    /// A pane group is one placement, so the track leads with it: the members
    /// are drawn as one run at the head of the strip, in the pane order the
    /// mark's glyph draws, and the rest of the listing follows in its own order.
    /// Nothing can sit between the members, which is what lets the mark and the
    /// rule say "these belong together".
    ///
    /// The stored Tab order is moved to match (`WarrenDesktopTabOrdering`), so
    /// each run's position is only the bar's business for the frames between a
    /// layout change and that reorder landing. A Tab's drop target is the first
    /// one that follows every run, since nothing can land inside a run.
    static func rowElements(
        listings: [ClientTab],
        groups: [WarrenDesktopSplitGroup]
    ) -> [WarrenDesktopTabRowElement] {
        let drawn = groups.filter(\.isDrawn)
        guard !drawn.isEmpty else {
            return listings.map { .tab(tab: $0) }
        }
        var claimed: Set<String> = []
        var runs: [(group: WarrenDesktopSplitGroup, tabs: [ClientTab])] = []
        for group in drawn {
            let paneOrder = Dictionary(
                uniqueKeysWithValues: group.tabIDs.enumerated().map { ($0.element, $0.offset) }
            )
            let members = listings
                .filter { paneOrder[$0.id] != nil && !claimed.contains($0.id) }
                .sorted { (paneOrder[$0.id] ?? 0) < (paneOrder[$1.id] ?? 0) }
            guard !members.isEmpty else { continue }
            claimed.formUnion(members.map(\.id))
            runs.append((group, members))
        }
        guard !runs.isEmpty else { return listings.map { .tab(tab: $0) } }
        let rest = listings.filter { !claimed.contains($0.id) }
        return runs.map { .groupRun(group: $0.group, tabs: $0.tabs, dropBeforeTabID: rest.first?.id) }
            + rest.map { WarrenDesktopTabRowElement.tab(tab: $0) }
    }

    /// Whether a scope's Sessions earn the bar a track.
    ///
    /// As a pane control the bar has nothing to do with one pane: the mark
    /// cannot switch anywhere and repeats a title the pane header carries and
    /// the sidebar leaf highlights. Panes earn their marks once there are two to
    /// choose between.
    ///
    /// As the Session switcher — which it becomes when the tree stops listing
    /// Sessions — one entry is not redundant: it may be the only way to reach a
    /// Session that is not currently in a pane.
    static func showsTrack(
        entryCount: Int,
        mode: WarrenDesktopWorkspaceDisplayMode
    ) -> Bool {
        mode.paneBarListsEverySession ? entryCount > 0 : entryCount > 1
    }

    /// Resolves the mode's one decision into everything the bar renders.
    ///
    /// `solo` is asked only when no track will be drawn, so a mode that lists
    /// Sessions in the bar never pays for an identity it will not show.
    static func presentation(
        visibleIn tree: SplitLayoutTree,
        from tabs: [ClientTab],
        selected: ClientTab?,
        mode: WarrenDesktopWorkspaceDisplayMode,
        solo: ([ClientTab]) -> WarrenDesktopSoloPaneIdentity.Model?
    ) -> WarrenDesktopPaneBarPresentation {
        let listings = self.tabs(
            visibleIn: tree,
            from: tabs,
            selected: selected,
            mode: mode
        )
        let drawsTrack = Self.showsTrack(
            entryCount: listings.count,
            mode: mode
        )
        return WarrenDesktopPaneBarPresentation(
            listings: listings,
            showsTrack: drawsTrack,
            solo: drawsTrack ? nil : solo(listings)
        )
    }
}

/// One drawn unit of the pane bar's track.
///
/// A track stops being a flat list of Tabs once a pane group exists: the
/// group's mark takes a slot of its own in front of its first member, and the
/// group's members are drawn as one run so that nothing can sit between them.
/// Resolving both here — and nowhere else — is what keeps the body, the track's
/// width, and the scroll follower agreeing about where each Tab starts.
enum WarrenDesktopTabRowElement: Identifiable, Equatable {
    case tab(tab: ClientTab)
    case groupRun(
        group: WarrenDesktopSplitGroup,
        tabs: [ClientTab],
        /// The Tab a drop on this run goes in front of, or nil for the end.
        dropBeforeTabID: String?
    )

    var id: String {
        switch self {
        case .tab(let tab):
            return tab.id
        case .groupRun(let group, _, _):
            return "tabgroup.\(group.id)"
        }
    }

    var drawsGroupMark: Bool {
        if case .groupRun = self { return true }
        return false
    }
}

extension Array where Element == WarrenDesktopTabRowElement {
    /// The drawn group, which is pinned in front of the track.
    var groupRunElement: WarrenDesktopTabRowElement? {
        first(where: \.drawsGroupMark)
    }

    /// The Tabs the scrolling track draws: everything outside the group.
    var trackTabs: [ClientTab] {
        compactMap { element in
            if case .tab(let tab) = element { return tab }
            return nil
        }
    }

    /// Every Tab in the order the bar draws them, the group's members first.
    var drawnTabIDs: [String] {
        flatMap { element -> [String] in
            switch element {
            case .tab(let tab):
                return [tab.id]
            case .groupRun(_, let tabs, _):
                return tabs.map(\.id)
            }
        }
    }

    /// The drawn-Tab index each group's mark sits in front of, in draw order.
    ///
    /// The track's width and every Tab origin behind a mark are computed from
    /// these, so they are the only reason a Tab's origin is not simply
    /// `index * tabWidth` once a group is drawn.
    var groupMarkAnchors: [Int] {
        var anchors: [Int] = []
        var tabCount = 0
        for element in self {
            switch element {
            case .tab:
                tabCount += 1
            case .groupRun(let group, let tabs, _):
                if group.isDrawn { anchors.append(tabCount) }
                tabCount += tabs.count
            }
        }
        return anchors
    }

    /// The extra track width every drawn group costs together.
    var groupMarkTotalWidth: CGFloat {
        WarrenLayoutMetrics.tabGroupMarkSlotWidth * CGFloat(groupMarkAnchors.count)
    }
}

/// Caps a view's width at `maxWidth` without stretching it to the cap.
///
/// A plain `frame(maxWidth:)` grows to whatever the row offers, so a two-letter
/// title would still take the whole cap. This measures the content's own width
/// and clamps that, while still letting the content shrink when the row is
/// narrower than the content itself.
struct WarrenDesktopClampedWidth: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let ideal = subview.sizeThatFits(.unspecified)
        let bounded = min(ideal.width, maxWidth)
        return CGSize(
            width: min(bounded, proposal.width ?? bounded),
            height: min(ideal.height, proposal.height ?? ideal.height)
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard let subview = subviews.first else { return }
        subview.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: Self.childProposal(bounds)
        )
    }

    // A layout without these answers every alignment query from its parent's
    // stack by asking its subview, and a `ViewThatFits` answers one by building
    // its candidates' subgraphs again. The pill aligns this by its centre, which
    // the default guides already give, so the query stops here.
    func explicitAlignment(
        of guide: HorizontalAlignment,
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? {
        nil
    }

    func explicitAlignment(
        of guide: VerticalAlignment,
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGFloat? {
        nil
    }

    private static func childProposal(_ bounds: CGRect) -> ProposedViewSize {
        ProposedViewSize(width: bounds.width, height: bounds.height)
    }
}

/// The lone pane's identity, rendered in the top chrome row.
///
/// With one pane there is no track to draw, so the row is free — and a separate
/// 28pt pane header below the presets was spending a third band to say what this
/// row now says in space it already occupies. Splits keep their per-pane headers,
/// because there the question is "which of these" rather than "what is this".
struct WarrenDesktopSoloPaneIdentity: View {
    struct Model: Equatable {
        let tabID: String
        let title: String
        /// Optional project breadcrumb prefix (`[PS] pixels / SessionTitle`).
        var projectName: String = ""
        var projectIdentity: String = ""
        /// A shell's foreground command, drawn beside the title. Empty for an
        /// idle shell and for every other kind.
        var runningCommand: String = ""
        let fullTitle: String
        /// The detail card's rows. The command is the full line, the directory
        /// the Session's working directory, and the branch its Workspace's.
        var commandLine: String = ""
        var directory: String = ""
        var branch: String = ""
        var kindName: String = "Shell"
        let providerPresetID: String?
        let mark: WarrenActivityMark?
        /// A plain shell's running or failed state, drawn on the icon.
        var shellMark: WarrenActivityMark? = nil
        /// A Lead's outlined word, and the reason its pill may carry the
        /// attention dot.
        var isLead: Bool = false
        let canClose: Bool
    }

    let identity: Model
    /// The title's click menu. The bar owns the actions because it owns the
    /// rename request and the editor list.
    var menuActions: [WarrenDesktopContextMenuAction] = []
    let onCopyTitle: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.warrenForceHover) private var forceHover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    /// The detail card trails the pointer by a beat so a title the pointer only
    /// passes over never makes one.

    private var preset: WarrenDesktopSessionPreset? {
        identity.providerPresetID.flatMap { id in
            WarrenDesktopSessionPreset.builtIns.first { $0.id == id }
        }
    }

    /// Hovering the title reveals only T3's subtle dropdown chevron when actions exist.
    private var showsMenuChevron: Bool {
        (isHovered || forceHover) && !menuActions.isEmpty
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        HStack(spacing: 0) {
            if !identity.projectName.isEmpty {
                HStack(spacing: 6) {
                    WarrenDesktopProjectAvatar(
                        name: identity.projectName,
                        identity: identity.projectIdentity.isEmpty ? identity.projectName : identity.projectIdentity,
                        size: 14,
                        cornerRadius: 4,
                        monogramLength: 2
                    )
                    Text(identity.projectName)
                        .font(WarrenTypography.ui(size: 13, weight: .regular))
                        .foregroundStyle(t3.mutedLabel)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)

                Text("/")
                    .font(WarrenTypography.ui(size: 13, weight: .regular))
                    .foregroundStyle(t3.secondaryLabel.opacity(0.45))
                    .padding(.horizontal, 6)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityHidden(true)
            } else {
                Group {
                    if let preset {
                        WarrenDesktopSessionKindBadge(kind: preset.request.kind, size: 14)
                    } else {
                        WarrenDesktopSessionKindBadge(kind: .shell, size: 14)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if let mark = identity.isLead && identity.mark?.tier == .actionable
                        ? identity.mark
                        : identity.shellMark {
                        WarrenDesktopStatusDot(
                            mark: mark,
                            size: 6,
                            ring: t3.canvasBackground,
                            tokens: tokens
                        )
                        .offset(x: 3, y: 3)
                    }
                }
                .padding(.trailing, 8)
            }

            HStack(spacing: 4) {
                titleArea(tokens: tokens, t3: t3)
                if !menuActions.isEmpty {
                    WarrenDesktopLucideGlyph(kind: .chevronDown, size: 12, lineWidth: 1.6)
                        .foregroundStyle(t3.secondaryLabel)
                        .opacity(showsMenuChevron ? 1 : 0)
                        .animation(
                            WarrenMotion.animation(.feedback, reduceMotion: reduceMotion),
                            value: showsMenuChevron
                        )
                }
            }
            .contentShape(.rect)
            .warrenMenuButton(menuActions)
            .onHover { isHovered = $0 }
        }
        .frame(height: 28)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pane \(identity.fullTitle)")
        .warrenSemanticElement(
            id: "pane.solo",
            role: .text,
            label: "Pane \(identity.fullTitle)",
            value: identity.title
        )
    }

    private func titleArea(tokens: WarrenColorTokens, t3: WarrenDesktopT3Theme) -> some View {
        WarrenDesktopClampedWidth(maxWidth: WarrenLayoutMetrics.soloPillTitleMaxWidth) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    titleText(t3: t3)
                    if identity.isLead {
                        WarrenDesktopLeadMark(tokens: tokens, height: 14)
                            .fixedSize()
                    }
                }
                fadingTitleText(t3: t3)
            }
        }
    }

    private func titleText(t3: WarrenDesktopT3Theme) -> some View {
        Text(identity.title)
            .font(WarrenTypography.ui(size: 13, weight: .medium))
            .foregroundStyle(t3.foreground)
            .lineLimit(1)
    }

    private func fadingTitleText(t3: WarrenDesktopT3Theme) -> some View {
        WarrenDesktopFadingLine(edge: .trailing) {
            titleText(t3: t3)
        }
    }

}

private struct WarrenDesktopCollapsedWorkspaceLeading: View {
    let onToggleSidebar: () -> Void
    let host: WarrenDesktopCollapsedHost?
    var attentionMark: WarrenActivityMark? = nil
    var onSidebarButtonHover: ((Bool) -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var isExpandHovered = false
    @State private var isHostPanelPresented = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        HStack(spacing: 8) {
            WarrenDesktopTrafficLights()
                .fixedSize()

            Button(action: onToggleSidebar) {
                WarrenDesktopLucideGlyph(kind: .panelLeft, size: 15.5)
                    .foregroundStyle(isExpandHovered ? t3.foreground : t3.iconIdle)
                    .frame(width: 26, height: 26)
                    .background(
                        isExpandHovered ? t3.rowHover : .clear,
                        in: RoundedRectangle(cornerRadius: 7, style: .continuous)
                    )
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .overlay(alignment: .topTrailing) {
                if let attentionMark {
                    WarrenDesktopSidebarAttentionDot(mark: attentionMark)
                }
            }
            .onHover { hovered in
                isExpandHovered = hovered
                onSidebarButtonHover?(hovered)
            }
            .warrenTooltip("Expand sidebar", shortcut: "⌘B")
            .accessibilityLabel("Expand sidebar")
            .accessibilityHint("Show the project and workspace list")

            if let host {
                hostButton(host)
            }
        }
        .padding(.trailing, 4)
        .frame(minHeight: WarrenDesktopSidebarMetrics.topBarHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Workspace navigation")
    }

    private func hostButton(_ host: WarrenDesktopCollapsedHost) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let flagsReachability = host.reachability.map { $0 != .reachable } ?? false
        let isSelected = host.panel != nil ? isHostPanelPresented : host.isPickerPresented
        return Button {
            if host.panel != nil {
                isHostPanelPresented.toggle()
            } else {
                host.toggle()
            }
        } label: {
            // The sidebar's own Host tile, so collapsing the rail does not
            // change how the Host reads. An unreachable Host keeps its red
            // dot here; a reachable one gives the corner to Public Access.
            WarrenDesktopHostInitialTile(
                name: host.name,
                size: 20,
                reachability: flagsReachability ? host.reachability : nil
            )
            .overlay(alignment: .bottomTrailing) {
                if host.isPublicAccessOn, !flagsReachability {
                    Circle()
                        .fill(tokens.success)
                        .frame(width: 6, height: 6)
                        .padding(1)
                        .background(Circle().fill(tokens.workbenchCardFill))
                        .offset(x: 3, y: 3)
                }
            }
            .frame(width: 28, height: WarrenLayoutMetrics.tabPillHeight)
            .background(
                isSelected ? tokens.selectedTabPillFill : .clear,
                in: RoundedRectangle(cornerRadius: WarrenLayoutMetrics.tabPillRadius, style: .continuous)
            )
            .contentShape(.rect)
        }
        .buttonStyle(WarrenChromeButtonStyle())
        .warrenMenuPanel(
            isPresented: Binding(
                get: { host.panel != nil && isHostPanelPresented },
                set: { isHostPanelPresented = $0 }
            ),
            width: WarrenDesktopMenuMetrics.hostPickerWidth,
            edge: .below
        ) {
            if let panel = host.panel {
                panel()
            }
        }
        .accessibilityLabel("Host \(host.name)")
        .accessibilityValue(host.accessibilityValue)
        .warrenSemanticElement(
            id: "collapsed-host",
            role: .button,
            label: "Host",
            value: host.name,
            isSelected: isSelected,
            action: {
                if host.panel != nil {
                    isHostPanelPresented.toggle()
                } else {
                    host.toggle()
                }
            }
        )
    }
}

/// The Host picker entry the collapsed rail keeps in the top bar.
struct WarrenDesktopCollapsedHost {
    let name: String
    /// `nil` while nothing has reported on the connection yet.
    var reachability: WarrenDesktopHostReachability? = nil
    let isPublicAccessOn: Bool
    let isPickerPresented: Bool
    let toggle: () -> Void
    var panel: (() -> AnyView)? = nil

    /// The pill's hover card, the same one the sidebar's Host row shows.
    var detailRows: [WarrenDesktopDetailCard.Row] {
        var rows: [WarrenDesktopDetailCard.Row] = [.init(label: "Host", value: name, style: .text)]
        let status = switch reachability {
        case .unreachable: "Not connected"
        case .connecting: "Connecting"
        default: "Connected"
        }
        rows.append(.init(label: "Status", value: status, style: .text))
        if isPublicAccessOn {
            rows.append(.init(label: "Access", value: "Public Access on", style: .text))
        }
        return rows
    }

    var accessibilityValue: String {
        var parts: [String] = []
        if reachability == .unreachable { parts.append("Not connected") }
        if reachability == .connecting { parts.append("Connecting") }
        if isPublicAccessOn { parts.append("Public Access on") }
        return parts.joined(separator: ", ")
    }
}

/// The right sidebar's toggle.
///
/// The icon is the sidebar's own (`sidebar.right`), and it used to open a menu
/// of panels instead of doing what it drew. It is a real switch now: selected
/// while the sidebar is up, and no Public Access dot — that moved to the Host
/// name, where it stays visible with the sidebar closed.
struct WarrenDesktopRightSidebarToggle: View {
    let isOpen: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        Button(action: action) {
            WarrenDesktopLucideGlyph(
                kind: isOpen ? .panelRightFilled : .panelRight,
                size: 15.5
            )
            .frame(width: 28, height: 28)
            .contentShape(.rect)
            .accessibilityHidden(true)
        }
        .buttonStyle(.plain)
        .frame(width: 28, height: 28)
        .background(
            isOpen ? t3.rowActive : (isHovered ? t3.rowHover : .clear),
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .foregroundStyle((isOpen || isHovered) ? t3.foreground : t3.iconIdle)
        .onHover { isHovered = $0 }
        .warrenTooltip(isOpen ? "Hide Right Sidebar" : "Show Right Sidebar", shortcut: "\u{2325}\u{2318}B")
        .accessibilityLabel("Right Sidebar")
        .accessibilityValue(isOpen ? "Shown" : "Hidden")
        .accessibilityHint("Toggle the right sidebar")
        .warrenSemanticElement(
            id: "right-sidebar.toggle",
            role: .button,
            label: "Right Sidebar",
            value: isOpen ? "Shown" : "Hidden",
            isSelected: isOpen,
            action: action
        )
    }
}
