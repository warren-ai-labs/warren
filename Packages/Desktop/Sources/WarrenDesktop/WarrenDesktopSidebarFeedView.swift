import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

/// Which list layout the left sidebar displays.
///
/// Feed is Warren's flat session stream where all live sessions stay in place
/// with inline status badges (no bouncing between drawers on command runs),
/// paired with a collapsible `Settled` drawer for stopped sessions and idle
/// workspaces. Tree preserves Warren's classic Host/Project/Worktree hierarchy
/// for power users managing large project trees.
public enum WarrenDesktopSidebarDisplayMode: String, Equatable, Sendable {
    case feed
    case tree
}

/// One live or stopped Session projected for the flat sidebar feed.
struct WarrenDesktopSidebarFeedItem: Identifiable, Equatable {
    enum Bucket: Equatable {
        case feed
        case settled
    }

    enum StatusKind: Equatable {
        case waiting(since: Date?)
        case working(since: Date?)
        case done
        case failed
        case age(Date?)
    }

    let id: String
    let endpointID: String
    let project: Project?
    let workspace: Workspace
    let session: WarrenDesktopSession
    let isSelected: Bool
    let isMultiHost: Bool

    var bucket: Bucket {
        if session.isStopped {
            return .settled
        }
        return .feed
    }

    var isWorkingOrWaiting: Bool {
        if session.leadNeedsAttention { return true }
        if let mark = session.rowStatusMark {
            if mark == .working || mark.tier == .actionable {
                return true
            }
        }
        if let activity = session.activity, activity == .working || activity == .blocked {
            return true
        }
        return false
    }

    var statusKind: StatusKind {
        let elapsedSince = session.turnStartedAt ?? session.activityUpdatedAt
        if session.rowStatusMark == .failed || session.activity == .failed {
            return .failed
        }
        if session.leadNeedsAttention
            || session.rowStatusMark == .approvalNeeded
            || session.rowStatusMark == .inputNeeded
            || session.rowStatusMark == .attentionUnspecified
            || session.activity == .blocked
        {
            return .waiting(since: elapsedSince)
        }
        if session.rowStatusMark == .working || session.activity == .working {
            return .working(since: elapsedSince)
        }
        if session.isAgentSession {
            if session.activity == .ready && session.hasCompletedAgentTurn {
                return .done
            }
            return .age(session.activityUpdatedAt ?? session.createdAt ?? workspace.lastActiveAt)
        }
        if session.rowStatusMark == .ready
            || (session.activity == .ready && session.acknowledgedActivity == nil && session.unacknowledgedActivityMark == .ready)
        {
            return .done
        }
        return .age(session.activityUpdatedAt ?? session.createdAt ?? workspace.lastActiveAt)
    }

    /// Warren-native prominence rule for the unified live feed:
    /// - Selected, working, and waiting/actionable cards stay prominent in place.
    /// - `done` (`ready`) and `failed` stay prominent while unread and recede
    ///   once acknowledged.
    /// - Idle (`.age`) cards recede so active work stands out without moving
    ///   rows between drawers.
    var isReceded: Bool {
        if isSelected { return false }
        if session.leadNeedsAttention || session.rowStatusMark == .inputNeeded {
            return false
        }
        switch statusKind {
        case .working:
            return false
        case .waiting:
            if session.rowStatusMark == .approvalNeeded {
                return session.acknowledgedActivity == .blocked
            }
            return false
        case .done:
            return session.acknowledgedActivity == .ready
        case .failed:
            return session.acknowledgedActivity == .failed
        case .age:
            return true
        }
    }

    var isWorkingReceded: Bool {
        false
    }

    /// Stable sort timestamp so running a shell command or finishing an agent
    /// turn updates the inline status badge in place instead of jumping the
    /// card to a different row.
    var sortDate: Date {
        session.createdAt
            ?? workspace.lastActiveAt
            ?? .distantPast
    }

    var branchDisplayName: String {
        let branch = workspace.branch?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !branch.isEmpty { return branch }
        if workspace.isDirectoryWorkspace {
            let abbreviated = (workspace.path as NSString).abbreviatingWithTildeInPath
            if !abbreviated.isEmpty { return abbreviated }
        }
        let name = workspace.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "main" : name
    }

    func matches(query: String) -> Bool {
        guard !query.isEmpty else { return true }
        let haystack = [
            session.displayTitle,
            session.title,
            project?.name ?? "",
            workspace.name,
            workspace.path,
            workspace.branch ?? "",
            session.presentedKind.displayName,
        ]
        return haystack.contains { $0.localizedCaseInsensitiveContains(query) }
    }
}

/// An idle workspace (no listed Sessions) kept reachable inside the `Settled` drawer.
struct WarrenDesktopSidebarIdleItem: Identifiable, Equatable {
    let id: String
    let endpointID: String
    let project: Project?
    let workspace: Workspace
    let isSelected: Bool
    let isMultiHost: Bool

    var sortDate: Date {
        workspace.lastActiveAt ?? .distantPast
    }

    var branchDisplayName: String {
        let branch = workspace.branch?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !branch.isEmpty { return branch }
        if workspace.isDirectoryWorkspace {
            let abbreviated = (workspace.path as NSString).abbreviatingWithTildeInPath
            if !abbreviated.isEmpty { return abbreviated }
        }
        let name = workspace.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "main" : name
    }

    func matches(query: String) -> Bool {
        guard !query.isEmpty else { return true }
        return (project?.name.localizedCaseInsensitiveContains(query) ?? false)
            || workspace.name.localizedCaseInsensitiveContains(query)
            || workspace.path.localizedCaseInsensitiveContains(query)
            || (workspace.branch?.localizedCaseInsensitiveContains(query) ?? false)
    }
}

/// Search field + compact action buttons (Add Project, New Session)
/// directly below the sidebar header, aligned 1:1 with T3 Code.
struct WarrenDesktopSidebarSearchBar: View {
    @Binding var searchQuery: String
    let canAddProject: Bool
    let canCreateSession: Bool
    let onAddProject: () -> Void
    let onNewSession: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                WarrenDesktopLucideGlyph(kind: .search, size: 14, lineWidth: 1.5)
                    .foregroundStyle(t3.secondaryLabel)

                ZStack(alignment: .leading) {
                    if searchQuery.isEmpty {
                        Text("Search")
                            .font(WarrenTypography.ui(size: 13, weight: .regular))
                            .foregroundStyle(t3.secondaryLabel)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $searchQuery)
                        .textFieldStyle(.plain)
                        .font(WarrenTypography.ui(size: 13, weight: .regular))
                        .foregroundStyle(t3.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityLabel("Search sessions and projects")
                }

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        WarrenDesktopLucideGlyph(kind: .x, size: 12, lineWidth: 1.5)
                            .foregroundStyle(t3.secondaryLabel)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 2) {
                SidebarToolbarIconButton(
                    icon: .lucide(.folder),
                    label: "Add Project…",
                    iconSize: 14,
                    isEnabled: canAddProject,
                    action: onAddProject
                )

                SidebarToolbarIconButton(
                    icon: .lucide(.squarePen),
                    label: "New Session",
                    iconSize: 14,
                    isEnabled: canCreateSession,
                    action: onNewSession
                )
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .frame(height: 32)
        .padding(.vertical, 8)
    }
}

/// The flat 3-line session feed with bottom collapsible `Working` and `Settled` drawers.
struct WarrenDesktopSidebarFeedView: View {
    let items: [WarrenDesktopSidebarFeedItem]
    let idleWorkspaces: [WarrenDesktopSidebarIdleItem]
    let searchQuery: String
    let showsActiveOnly: Bool
    let isConnected: Bool
    let connectionState: WarrenDesktopConnectionState
    let isInteractionDisabled: Bool
    let onSelectSession: (WarrenDesktopSidebarFeedItem) -> Void
    let onSelectIdleWorkspace: (WarrenDesktopSidebarIdleItem) -> Void
    let onOpenIdleWorkspace: (WarrenDesktopSidebarIdleItem) -> Void
    let onAddProject: () -> Void
    let onAction: (WarrenDesktopAction) -> Void
    let onRequestRename: (WarrenDesktopRenameRequest) -> Void
    var onOpenEditor: (WorkspaceID) -> Void = { _ in }
    var onSplitDropSession: ((String, String, SplitDropTarget) -> Void)? = nil

    @State private var isSettledExpanded = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var trimmedQuery: String {
        searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var filteredItems: [WarrenDesktopSidebarFeedItem] {
        items
            .filter { $0.matches(query: trimmedQuery) }
            .sorted { lhs, rhs in
                if lhs.session.pinned != rhs.session.pinned {
                    return lhs.session.pinned && !rhs.session.pinned
                }
                if lhs.sortDate != rhs.sortDate {
                    return lhs.sortDate > rhs.sortDate
                }
                return lhs.session.displayTitle.localizedCaseInsensitiveCompare(rhs.session.displayTitle) == .orderedAscending
            }
    }

    private var filteredIdleWorkspaces: [WarrenDesktopSidebarIdleItem] {
        guard !showsActiveOnly else { return [] }
        return idleWorkspaces
            .filter { $0.matches(query: trimmedQuery) }
            .sorted { $0.sortDate > $1.sortDate }
    }

    private var feedItems: [WarrenDesktopSidebarFeedItem] {
        filteredItems.filter { $0.bucket == .feed }
    }

    private var settledSessionItems: [WarrenDesktopSidebarFeedItem] {
        guard !showsActiveOnly else { return [] }
        return filteredItems.filter { $0.bucket == .settled }
    }

    private var settledCount: Int {
        settledSessionItems.count + filteredIdleWorkspaces.count
    }

    private var isCompletelyEmpty: Bool {
        feedItems.isEmpty && settledCount == 0
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            WarrenOverflowFadeScrollView(
                .vertical,
                fadeLength: WarrenLayoutMetrics.sidebarScrollFadeLength,
                surface: t3.sidebarBackground,
                suspendsHitTestingWhileScrolling: true
            ) {
                VStack(alignment: .leading, spacing: 1) {
                    if isCompletelyEmpty {
                        emptyState(tokens: tokens)
                    } else {
                        ForEach(feedItems) { item in
                            WarrenDesktopSidebarFeedCard(
                                item: item,
                                isInteractionDisabled: isInteractionDisabled,
                                onSelect: { onSelectSession(item) },
                                onAction: onAction,
                                onRequestRename: onRequestRename,
                                onOpenEditor: onOpenEditor
                            )
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 10)
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if settledCount > 0 {
                VStack(alignment: .leading, spacing: 0) {
                    if settledCount > 0 {
                        WarrenDesktopSidebarDrawerHeader(
                            title: "Settled",
                            count: settledCount,
                            isExpanded: isSettledExpanded || !trimmedQuery.isEmpty,
                            semanticID: "sidebar.drawer.settled"
                        ) {
                            withAnimation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion)) {
                                isSettledExpanded.toggle()
                            }
                        }

                        if isSettledExpanded || !trimmedQuery.isEmpty {
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(alignment: .leading, spacing: 1) {
                                    ForEach(settledSessionItems) { item in
                                        WarrenDesktopSidebarSettledRow(
                                            item: item,
                                            isInteractionDisabled: isInteractionDisabled,
                                            onSelect: { onSelectSession(item) },
                                            onAction: onAction,
                                            onRequestRename: onRequestRename
                                        )
                                    }
                                    ForEach(filteredIdleWorkspaces) { idle in
                                        WarrenDesktopSidebarIdleRow(
                                            item: idle,
                                            isInteractionDisabled: isInteractionDisabled,
                                            onSelect: { onSelectIdleWorkspace(idle) },
                                            onDoubleClick: { onOpenIdleWorkspace(idle) }
                                        )
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.bottom, 6)
                            }
                            .frame(maxHeight: 220)
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private func emptyState(tokens: WarrenColorTokens) -> some View {
        if !trimmedQuery.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("No matching sessions")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(tokens.sidebarInk.t2)
                Text("Try a different project, branch, or title.")
                    .font(.system(size: 12))
                    .foregroundStyle(tokens.treeFaintText)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 16)
        } else if connectionState.isSettling {
            WarrenDesktopSidebarSkeleton()
        } else if !isConnected {
            WarrenDesktopSidebarEmptyState(
                reason: .hostUnavailable(
                    isFailed: connectionState == .failed,
                    detail: nil
                )
            )
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("No sessions yet")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(tokens.sidebarInk.t2)
                Button(action: onAddProject) {
                    HStack(spacing: 6) {
                        WarrenKubaiIcon(systemName: "folder.badge.plus")
                        Text("Add Project…")
                    }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(tokens.foreground)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 16)
        }
    }
}

/// A 3-line session card matching the T3 Code sidebar layout:
/// Line 1: [Project badge] [Project name]                   [Age / Status]
/// Line 2: [Session title]
/// Line 3: [Branch / worktree]                              [Provider glyph]
struct WarrenDesktopSidebarFeedCard: View {
    let item: WarrenDesktopSidebarFeedItem
    let isInteractionDisabled: Bool
    let onSelect: () -> Void
    let onAction: (WarrenDesktopAction) -> Void
    let onRequestRename: (WarrenDesktopRenameRequest) -> Void
    var onOpenEditor: (WorkspaceID) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.warrenForceHover) private var forceHover
    @Environment(\.warrenForcedHoverSessionID) private var forcedHoverSessionID
    @State private var isHovered = false

    private var effectiveHovered: Bool {
        if isHovered { return true }
        if let forcedHoverSessionID {
            return forcedHoverSessionID == item.session.id
        }
        return forceHover && !item.isSelected
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let isReceded = item.isReceded
        let isEmphasized = item.isSelected || effectiveHovered
        let titleColor: Color = (item.isSelected || !isReceded || effectiveHovered)
            ? t3.foreground
            : t3.recededTitle
        let projectColor: Color = isEmphasized
            ? t3.mutedLabel
            : t3.secondaryLabel
        let rowOpacity: Double = (item.isWorkingReceded && !effectiveHovered) ? 0.70 : 1.0

        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 0) {
                // Line 1 (20pt fixed): project badge + project name | age or live status
                HStack(spacing: 6) {
                    if let project = item.project {
                        WarrenDesktopProjectAvatar(
                            name: project.name,
                            identity: project.id.description,
                            size: 16,
                            cornerRadius: 4,
                            monogramLength: 2
                        )
                        Text(project.name)
                            .font(WarrenTypography.ui(size: 12, weight: .regular))
                            .foregroundStyle(projectColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else if item.workspace.isDirectoryWorkspace {
                        WarrenDesktopLucideGlyph(kind: .folder, size: 12, lineWidth: 1.5)
                            .foregroundStyle(projectColor)
                            .frame(width: 16, height: 16)
                            .accessibilityHidden(true)
                        Text(item.workspace.name.isEmpty ? "Folder" : item.workspace.name)
                            .font(WarrenTypography.ui(size: 12, weight: .regular))
                            .foregroundStyle(projectColor)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(
                                t3.secondaryLabel.opacity(0.65),
                                style: StrokeStyle(lineWidth: 1, dash: [2.5, 2])
                            )
                            .frame(width: 16, height: 16)
                            .accessibilityHidden(true)
                        Text("No project")
                            .font(WarrenTypography.ui(size: 12, weight: .regular))
                            .foregroundStyle(projectColor)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    statusBadge(tokens: tokens, t3: t3)
                        .frame(height: 20, alignment: .trailing)
                }
                .frame(height: 20)

                // Line 2 (24pt fixed): session title
                Text(item.session.displayTitle)
                    // Regular in every state: Medium (and its PingFang
                    // fallback for CJK) reads as bold at 14pt. Emphasis comes
                    // from `titleColor` instead.
                    .font(WarrenTypography.ui(size: 14, weight: .regular))
                    .foregroundStyle(titleColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(height: 24, alignment: .leading)

                // Line 3 (18pt fixed): branch / worktree path (no leading icon) | provider glyph
                HStack(spacing: 6) {
                    Text(item.branchDisplayName)
                        .font(WarrenTypography.ui(size: 12, weight: .regular))
                        .foregroundStyle(t3.secondaryLabel)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 8)

                    WarrenDesktopProviderGlyph(
                        session: item.session,
                        size: 14,
                        isEmphasized: isEmphasized
                    )
                }
                .frame(height: 18)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 78)
            .background(
                cardFill(t3: t3),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay {
                if item.isSelected && colorScheme == .light {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(t3.rowActiveBorder, lineWidth: 1)
                }
            }
            .opacity(rowOpacity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isInteractionDisabled)
        .onHover { isHovered = $0 }
        .warrenContextMenu(isInteractionDisabled ? [] : contextMenuActions)
        .accessibilityLabel(item.session.displayTitle)
        .accessibilityValue(accessibilitySummary)
        .accessibilityAddTraits(item.isSelected ? .isSelected : [])
        .warrenSemanticElement(
            id: "sidebar.feed.session.\(item.session.id.description)",
            role: .button,
            label: item.session.displayTitle,
            value: accessibilitySummary,
            isEnabled: !isInteractionDisabled,
            isSelected: item.isSelected,
            action: { if !isInteractionDisabled { onSelect() } }
        )
    }

    private var accessibilitySummary: String {
        let scope = item.project?.name ?? (item.workspace.isDirectoryWorkspace ? item.workspace.name : "No project")
        return "\(scope), \(item.branchDisplayName)"
    }

    private func cardFill(t3: WarrenDesktopT3Theme) -> Color {
        if item.isSelected {
            return t3.rowActive
        }
        if effectiveHovered {
            return t3.rowHover
        }
        return .clear
    }

    @ViewBuilder
    private func statusBadge(tokens: WarrenColorTokens, t3: WarrenDesktopT3Theme) -> some View {
        switch item.statusKind {
        case .done:
            QuietStatusGlyph(
                icon: .circleCheck,
                label: "Done",
                since: nil,
                shellState: item.session.shellState,
                color: t3.quietDoneTint,
                spins: false
            )

        case .waiting(let since):
            QuietStatusGlyph(
                icon: .circleDotDashed,
                label: "Waiting",
                since: since,
                shellState: nil,
                color: t3.quietWaitingTint,
                spins: false
            )

        case .working(let since):
            QuietStatusGlyph(
                icon: .circleDashed,
                label: "Working",
                since: since,
                shellState: item.session.shellState,
                color: t3.quietWorkingTint,
                spins: true
            )

        case .failed:
            QuietStatusGlyph(
                icon: .circleAlert,
                label: "Failed",
                since: nil,
                shellState: item.session.shellState,
                color: t3.quietFailedTint,
                spins: false
            )

        case .age(let date):
            if let date {
                TimelineView(.everyMinute) { context in
                    Text(WarrenDesktopActivityAge.label(since: date, now: context.date))
                        .font(WarrenTypography.ui(size: 12, weight: .regular).monospacedDigit())
                        .foregroundStyle(t3.secondaryLabel)
                        .fixedSize()
                }
                .accessibilityHidden(true)
            }
        }
    }

    private var contextMenuActions: [WarrenDesktopContextMenuAction] {
        var actions: [WarrenDesktopContextMenuAction] = [
            .button(title: "Rename Session…") {
                onRequestRename(.session(item.session.id, title: item.session.displayTitle))
            },
            .button(title: item.session.pinned ? "Unpin Session" : "Pin Session") {
                onAction(.setSessionPinned(item.session.id, !item.session.pinned))
            },
        ]
        if item.session.titleRegeneratable {
            actions.append(
                .button(title: "Regenerate Title") {
                    onAction(.regenerateSessionTitle(item.session.id))
                }
            )
        }
        actions.append(.divider)
        actions.append(
            .button(title: "Close Session", destructive: true) {
                onAction(.deleteSession(item.session.id))
            }
        )
        return actions
    }
}

/// Whisper-light single-icon status glyph for active sidebar session rows.
/// Keeps the row free of noisy status words and saturated pills; hovering
/// reveals the full status text (and elapsed duration when active).
private struct QuietStatusGlyph: View {
    let icon: WarrenDesktopLucideGlyph.Kind
    let label: String
    let since: Date?
    var shellState: WarrenDesktopShellState? = nil
    let color: Color
    var spins: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    var body: some View {
        let glyph = WarrenDesktopLucideGlyph(kind: icon, size: 13, lineWidth: 1.45)
            .rotationEffect(.degrees(spins && isSpinning ? 360 : 0))
            .animation(
                (!spins || reduceMotion) ? nil : .linear(duration: 3.5).repeatForever(autoreverses: false),
                value: isSpinning
            )
            .onAppear {
                if spins && !reduceMotion {
                    isSpinning = true
                }
            }
            .foregroundStyle(color)
            .frame(width: 16, height: 16)
            .contentShape(Rectangle())

        if let shellState, shellState.isRunningCommand {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let tip = shellState.statusTooltip(baseLabel: label, now: context.date)
                glyph
                    .warrenTooltip(tip)
                    .accessibilityLabel(tip)
            }
        } else if let shellState {
            let tip = shellState.statusTooltip(baseLabel: label)
            glyph
                .warrenTooltip(tip)
                .accessibilityLabel(tip)
        } else if let since {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                let tip = "\(label) · \(Self.formattedElapsed(since: since, now: context.date))"
                glyph
                    .warrenTooltip(tip)
                    .accessibilityLabel(tip)
            }
        } else {
            glyph
                .warrenTooltip(label)
                .accessibilityLabel(label)
        }
    }

    static func formattedElapsed(since: Date, now: Date) -> String {
        let total = max(0, Int(now.timeIntervalSince(since)))
        if total < 60 { return "\(total)s" }
        let minutes = total / 60
        if minutes < 60 { return "\(minutes)m" }
        let hours = minutes / 60
        let remainingMinutes = minutes % 60
        return "\(hours)h \(remainingMinutes)m"
    }
}

/// Compact 1-line slim row for a settled session inside the `Settled` drawer,
/// matching T3 Code's quiet monochrome badge + title + age strip.
struct WarrenDesktopSidebarSettledRow: View {
    let item: WarrenDesktopSidebarFeedItem
    let isInteractionDisabled: Bool
    let onSelect: () -> Void
    let onAction: (WarrenDesktopAction) -> Void
    let onRequestRename: (WarrenDesktopRenameRequest) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var monogram: String {
        WarrenDesktopProjectAvatar.monogram(for: item.project?.name ?? "S", length: 2)
    }

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        Button(action: onSelect) {
            HStack(spacing: 8) {
                Text(monogram)
                    .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(isHovered || item.isSelected ? t3.mutedLabel : t3.settledBadgeText)
                    .frame(width: 15, height: 15)
                    .background(
                        t3.settledBadgeFill,
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
                    .accessibilityHidden(true)

                Text(item.session.displayTitle)
                    .font(WarrenTypography.ui(size: 12, weight: item.isSelected ? .medium : .regular))
                    .foregroundStyle(item.isSelected || isHovered ? t3.foreground : t3.secondaryLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                WarrenDesktopActivityAgeText(date: item.sortDate, color: t3.secondaryLabel)
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                item.isSelected ? t3.rowActive : (isHovered ? t3.rowHover : .clear),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay {
                if item.isSelected && colorScheme == .light {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(t3.rowActiveBorder, lineWidth: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isInteractionDisabled)
        .onHover { isHovered = $0 }
        .warrenContextMenu(isInteractionDisabled ? [] : [
            .button(title: "Rename Session…") {
                onRequestRename(.session(item.session.id, title: item.session.displayTitle))
            },
            .divider,
            .button(title: "Close Session", destructive: true) {
                onAction(.deleteSession(item.session.id))
            },
        ])
        .accessibilityLabel(item.session.displayTitle)
    }
}

/// Compact 1-line row for an idle workspace inside the `Settled` drawer.
struct WarrenDesktopSidebarIdleRow: View {
    let item: WarrenDesktopSidebarIdleItem
    let isInteractionDisabled: Bool
    let onSelect: () -> Void
    let onDoubleClick: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    private var monogram: String {
        WarrenDesktopProjectAvatar.monogram(
            for: item.project?.name ?? item.workspace.name,
            length: 2
        )
    }

    private var rowTitle: String {
        if let project = item.project {
            return "\(project.name) · \(item.branchDisplayName)"
        }
        return item.workspace.name.isEmpty ? item.branchDisplayName : item.workspace.name
    }

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        Button(action: onSelect) {
            HStack(spacing: 8) {
                if item.project == nil && item.workspace.isDirectoryWorkspace {
                    WarrenDesktopLucideGlyph(kind: .folder, size: 11, lineWidth: 1.5)
                        .foregroundStyle(isHovered || item.isSelected ? t3.mutedLabel : t3.settledBadgeText)
                        .frame(width: 15, height: 15)
                        .background(
                            t3.settledBadgeFill,
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                        .accessibilityHidden(true)
                } else {
                    Text(monogram)
                        .font(.system(size: 7.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(isHovered || item.isSelected ? t3.mutedLabel : t3.settledBadgeText)
                        .frame(width: 15, height: 15)
                        .background(
                            t3.settledBadgeFill,
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                        .accessibilityHidden(true)
                }

                Text(rowTitle)
                    .font(WarrenTypography.ui(size: 12, weight: item.isSelected ? .medium : .regular))
                    .foregroundStyle(item.isSelected || isHovered ? t3.foreground : t3.secondaryLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 6)

                if let lastActiveAt = item.workspace.lastActiveAt {
                    WarrenDesktopActivityAgeText(date: lastActiveAt, color: t3.secondaryLabel)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                item.isSelected ? t3.rowActive : (isHovered ? t3.rowHover : .clear),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay {
                if item.isSelected && colorScheme == .light {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(t3.rowActiveBorder, lineWidth: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(isInteractionDisabled)
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            if !isInteractionDisabled { onDoubleClick() }
        })
        .onHover { isHovered = $0 }
    }
}

/// Collapsible section drawer header (`Working  1 >`, `Settled  43 v`).
struct WarrenDesktopSidebarDrawerHeader: View {
    let title: String
    let count: Int
    let isExpanded: Bool
    let semanticID: String
    let onToggle: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        Button(action: onToggle) {
            HStack(spacing: 8) {
                Text(title)
                    .font(WarrenTypography.ui(size: 12, weight: .medium))
                    .foregroundStyle(isHovered ? t3.foreground : t3.secondaryLabel)
                    .lineLimit(1)
                Rectangle()
                    .fill(t3.hairline.opacity(0.5))
                    .frame(minWidth: 8, maxWidth: .infinity, maxHeight: 1)
                    .opacity(count > 0 ? 0 : 1)
                    .accessibilityHidden(true)
                if count > 0 {
                    Text("\(count)")
                        .font(WarrenTypography.ui(size: 12, weight: .regular).monospacedDigit())
                        .foregroundStyle(t3.secondaryLabel)
                }
                WarrenDesktopLucideGlyph(kind: .chevronDown, size: 12, lineWidth: 1.5)
                    .foregroundStyle(t3.secondaryLabel)
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                isHovered ? t3.rowHover : .clear,
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .padding(.horizontal, 8)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityValue("\(count), \(isExpanded ? "Expanded" : "Collapsed")")
        .warrenSemanticElement(
            id: semanticID,
            role: .button,
            label: title,
            value: "\(count), \(isExpanded ? "Expanded" : "Collapsed")",
            isEnabled: true,
            action: onToggle
        )
    }
}

/// Raw brand glyph stack aligned 1:1 with T3 Code's `SidebarProviderStack`:
/// when a session has switched agent providers, prior providers sit behind the
/// current icon at `12pt` / grayscale / `0.35` opacity with a `-6pt` overlap
/// and circular cutout mask.
struct WarrenDesktopProviderGlyph: View {
    let session: WarrenDesktopSession
    var size: CGFloat = 14
    var isEmphasized: Bool = false

    var body: some View {
        let stack = WarrenDesktopAppIcon.resolveStack(session)
        let currentOpacity = isEmphasized ? 0.90 : 0.60
        if stack.count <= 1, let icon = stack.last {
            WarrenDesktopAppIconGlyph(icon: icon, size: size)
                .opacity(currentOpacity)
        } else {
            let historicalSize = max(12, size - 2)
            HStack(spacing: -6) {
                ForEach(Array(stack.dropLast().enumerated()), id: \.offset) { _, prior in
                    WarrenDesktopAppIconGlyph(icon: prior, size: historicalSize)
                        .saturation(0)
                        .opacity(0.35)
                        .mask {
                            ZStack {
                                Rectangle()
                                Circle()
                                    .frame(width: historicalSize + 4, height: historicalSize + 4)
                                    .offset(x: historicalSize - 2)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                        }
                }
                if let current = stack.last {
                    WarrenDesktopAppIconGlyph(icon: current, size: size)
                        .opacity(currentOpacity)
                }
            }
            .fixedSize()
        }
    }
}

/// Bottom icon toolbar matching T3 Code's footer `[gear] [hosts] [usage]   [bell] [update]`.
struct WarrenDesktopSidebarFooterBar: View {
    let onSettings: () -> Void
    let onHosts: (() -> Void)?
    var hostsPanel: (() -> AnyView)? = nil
    let hostsNeedAttention: Bool
    let onOpenUsage: () -> Void
    let updateStatus: WarrenDesktopUpdateStatus
    let onUpdateAction: () -> Void
    let noticeBell: AnyView?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var isHostsPanelPresented = false

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                SidebarToolbarIconButton(
                    icon: .lucide(.settings),
                    label: "Settings",
                    iconSize: 14,
                    action: onSettings
                )

                if hostsPanel != nil || onHosts != nil {
                    SidebarToolbarIconButton(
                        icon: .lucide(.server),
                        label: "Hosts",
                        iconSize: 14,
                        isActive: hostsPanel != nil && isHostsPanelPresented,
                        showsDot: hostsNeedAttention,
                        dotColor: tokens.highlight,
                        action: {
                            if hostsPanel != nil {
                                isHostsPanelPresented.toggle()
                            } else {
                                onHosts?()
                            }
                        }
                    )
                    .warrenMenuPanel(
                        isPresented: Binding(
                            get: { hostsPanel != nil && isHostsPanelPresented },
                            set: { isHostsPanelPresented = $0 }
                        ),
                        width: WarrenDesktopMenuMetrics.hostPickerWidth,
                        edge: .above
                    ) {
                        if let hostsPanel {
                            hostsPanel()
                        }
                    }
                }

                SidebarToolbarIconButton(
                    icon: .lucide(.chartNoAxesColumn),
                    label: "Usage",
                    iconSize: 14,
                    action: onOpenUsage
                )
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                if let noticeBell {
                    noticeBell
                }
                if updateStatus != .none {
                    WarrenDesktopUpdateIcon(status: updateStatus, onAction: onUpdateAction)
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: WarrenDesktopSidebarMetrics.footerHeight)
    }
}

private struct SidebarToolbarIconButton: View {
    enum Icon {
        case symbol(String)
        case lucide(WarrenDesktopLucideGlyph.Kind)
    }

    let icon: Icon
    let label: String
    var iconSize: CGFloat = 14
    var isEnabled: Bool = true
    var isActive: Bool = false
    var showsDot: Bool = false
    var dotColor: Color = .clear
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        Button(action: action) {
            Group {
                switch icon {
                case .symbol(let name):
                    WarrenKubaiIcon(systemName: name)
                        .font(.system(size: iconSize, weight: .regular))
                case .lucide(let kind):
                    WarrenDesktopLucideGlyph(kind: kind, size: iconSize, lineWidth: 1.5)
                }
            }
            .foregroundStyle((isActive || isHovered) ? t3.foreground : t3.iconIdle)
            .frame(width: 28, height: 28)
            .background(
                isActive ? t3.rowActive : (isHovered ? t3.rowHover : .clear),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(alignment: .topTrailing) {
                if showsDot {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 5, height: 5)
                        .offset(x: -2, y: 2)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { isHovered = $0 }
        .warrenTooltip(label)
        .accessibilityLabel(label)
    }
}
