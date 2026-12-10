import SwiftUI
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

struct WarrenDesktopTabItem: View {
    let tab: ClientTab
    let displayTitle: String
    let mark: WarrenActivityMark?
    /// A plain shell's running or failed state, drawn on the icon like the
    /// sidebar row's dot.
    var shellMark: WarrenActivityMark? = nil
    /// A shell's running command, appended to the title in the quieter ink.
    var shellCommand: String = ""
    /// Whether this Tab's Conversation Session is a Lead. The title carries the
    /// outlined word; a pending Lead request also raises the icon's dot.
    var isLead: Bool = false
    let isSelected: Bool
    /// A stopped Tab's Session has no runtime. It keeps its place and its name,
    /// but it reads as quiet: the same grey a resting row uses, never a live
    /// pill's contrast.
    var isStopped: Bool = false
    /// Whether this Tab can start a drag.
    var canStartDrag: Bool = true
    let isPinned: Bool
    /// The bar's selection namespace, so the plate slides between Tabs.
    let selectionNamespace: Namespace.ID
    /// This Tab's width. The bar gives every Tab the same width, so the track's
    /// origin math stays `index * width`.
    var width: CGFloat = WarrenLayoutMetrics.tabWidth
    /// Whether the plate travels here. A Tab more than a viewport away appears
    /// with the plate already on it instead of sweeping the whole track.
    var plateTravels = true
    let onSelect: () -> Void
    let onClose: () -> Void
    let onCloseOthers: () -> Void
    let onCloseAll: () -> Void
    let onMoveBefore: (String) -> Void
    let onSplitDrop: (String, String, SplitDropTarget) -> Void
    let onRename: () -> Void
    let onTogglePin: () -> Void
    let onDismissActivity: () -> Void
    let sessionMoveTargets: [WarrenDesktopSessionMoveTarget]
    let onMoveSession: (TerminalSessionID, WarrenDesktopSessionMoveDestination) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.warrenForceHover) private var forceHover
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isTabFocused: Bool
    @FocusState private var isCloseFocused: Bool
    @State private var isHovered = false

    private var exposesClose: Bool {
        tab.sessionID != nil && (isHovered || isCloseFocused || forceHover)
    }

    private var contextMenuActions: [WarrenDesktopContextMenuAction] {
        guard let sessionID = tab.sessionID else { return [] }
        return Self.contextMenuActions(
            sessionID: sessionID,
            isPinned: isPinned,
            hasActivity: mark != nil,
            workspaceMoveTargets: sessionMoveTargets,
            onMoveSession: onMoveSession,
            onTogglePin: onTogglePin,
            onDismissActivity: onDismissActivity,
            onRename: onRename,
            onClose: onClose,
            onCloseOthers: onCloseOthers,
            onCloseAll: onCloseAll
        )
    }

    /// The bar is a pane control, so its close actions are view operations only.
    /// Ending a Session lives on its sidebar leaf, which is also the only place
    /// the workspace's other Sessions are reachable.
    static func contextMenuActions(
        sessionID: TerminalSessionID,
        isPinned: Bool,
        hasActivity: Bool,
        workspaceMoveTargets: [WarrenDesktopSessionMoveTarget],
        onMoveSession: @escaping (TerminalSessionID, WarrenDesktopSessionMoveDestination) -> Void,
        onTogglePin: @escaping () -> Void,
        onDismissActivity: @escaping () -> Void,
        onRename: @escaping () -> Void,
        onClose: @escaping () -> Void,
        onCloseOthers: @escaping () -> Void,
        onCloseAll: @escaping () -> Void
    ) -> [WarrenDesktopContextMenuAction] {
        var actions: [WarrenDesktopContextMenuAction] = []
        var moveActions: [WarrenDesktopContextMenuAction] = []
        if !workspaceMoveTargets.isEmpty {
            moveActions.append(.menu(title: "Workspace", actions: workspaceMoveTargets.map { target in
                .button(title: target.title, action: { onMoveSession(sessionID, target.destination) })
            }))
        }
        if !moveActions.isEmpty {
            actions.append(.menu(title: "Move Session To", actions: moveActions))
        }
        actions.append(.button(title: isPinned ? "Unpin Session" : "Pin Session", action: onTogglePin))
        if hasActivity {
            actions.append(.button(title: "Dismiss Activity", action: onDismissActivity))
        }
        actions.append(.button(title: "Rename Session", action: onRename))
        actions.append(.divider)
        actions.append(.button(title: "Close Pane", action: onClose))
        actions.append(.button(title: "Close Other Panes", action: onCloseOthers))
        actions.append(.button(title: "Close All Panes", action: onCloseAll))
        return actions
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let pillShape = RoundedRectangle(
            cornerRadius: WarrenLayoutMetrics.tabPillRadius,
            style: .continuous
        )
        let chromeWidth: CGFloat = 8 + 16 + 8 + (WarrenLayoutMetrics.tabAccessoryColumnWidth - 4)
            + (isPinned ? 17 : 0)
            + (isLead ? 36 : 0)
        let maxTitleWidth = max(36, width - chromeWidth)
        ZStack(alignment: .trailing) {
            Button(action: onSelect) {
                HStack(spacing: 8) {
                    badge(tokens: tokens)
                        .opacity(isStopped ? 0.55 : 1)
                    if isPinned {
                        WarrenKubaiIcon(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(tokens.mutedForeground)
                            .accessibilityHidden(true)
                    }
                    HStack(spacing: 6) {
                        titleText(tokens: tokens)
                            .font(.system(size: 13, weight: .medium))
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .frame(maxWidth: maxTitleWidth, alignment: .leading)
                        if isLead {
                            WarrenDesktopLeadMark(tokens: tokens, height: 14)
                                .fixedSize()
                        }
                    }
                    .contentShape(.rect)
                    // The drag source is native because SwiftUI's `.draggable`
                    // does not reliably complete a drop over the AppKit
                    // terminal. The handle forwards a plain click to selection
                    // and resolves a split itself once the pointer crosses the
                    // movement threshold. See `WarrenDesktopTabDrag`.
                    .overlay {
                        WarrenDesktopTabDragHandle(
                            tabID: tab.id,
                            isEnabled: isEnabled && tab.sessionID != nil && canStartDrag,
                            // The handle owns the title press now, so it has
                            // to restore the keyboard focus the Button used to
                            // take on click.
                            onSelect: {
                                isTabFocused = true
                                onSelect()
                            },
                            onSplitDrop: onSplitDrop
                        )
                    }
                }
                .padding(.leading, 8)
                .padding(.trailing, WarrenLayoutMetrics.tabAccessoryColumnWidth - 4)
                .frame(height: WarrenLayoutMetrics.tabPillHeight, alignment: .leading)
                .fixedSize(horizontal: true, vertical: false)
                .contentShape(.rect)
            }
            // Selection and hover fills are owned by the pill below. The inner
            // button only adds focus and press feedback.
            .buttonStyle(WarrenTabButtonStyle(isFocused: isTabFocused))
            .focused($isTabFocused)
            .disabled(tab.sessionID == nil)
            .foregroundStyle(
                isStopped
                    ? tokens.treeQuietText
                    : (
                        isSelected
                            ? tokens.foreground.opacity(0.95)
                            : (isHovered ? tokens.foreground.opacity(0.83) : tokens.mutedForeground)
                    )
            )
            .accessibilityLabel("Tab \(displayTitle)")
            .accessibilityValue(isSelected ? "Selected" : "Not selected")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityActions {
                if tab.sessionID != nil {
                    Button("Close pane \(displayTitle)", action: onClose)
                }
            }
            .warrenSemanticElement(
                id: "tab.\(tab.id)",
                role: .tab,
                label: "Tab \(displayTitle)",
                value: isSelected ? "Selected" : "Not selected",
                isSelected: isSelected,
                action: onSelect
            )

            Button(action: onClose) {
                WarrenKubaiIcon(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .frame(width: 18, height: 18)
                    .contentShape(.rect)
                    .accessibilityHidden(true)
            }
            .buttonStyle(WarrenChromeButtonStyle(isFocused: isCloseFocused))
            .foregroundStyle(tokens.mutedForeground)
            .opacity(exposesClose ? 1 : 0)
            .allowsHitTesting(exposesClose)
            .focused($isCloseFocused)
            .accessibilityHidden(tab.sessionID == nil)
            .accessibilityLabel("Close pane \(displayTitle)")
            .warrenSemanticElement(
                id: "tab.\(tab.id).close",
                role: .button,
                label: "Close pane \(displayTitle)",
                isEnabled: exposesClose,
                action: onClose
            )
            .padding(.trailing, 4)
        }
        .frame(height: WarrenLayoutMetrics.tabPillHeight)
        .fixedSize(horizontal: true, vertical: false)
        .background {
            if isSelected {
                // The plate is the anchor: it slides to the newly selected Tab
                // rather than fading in place.
                // The same plate as the single pane's pill and the split
                // group's, so a selected Tab reads one way at any count.
                pillShape
                    .fill(tokens.selectedTabPillFill)
                    .matchedGeometryEffect(
                        id: plateTravels ? "tab-selection" : "tab-selection-here",
                        in: selectionNamespace
                    )
                    .transition(.opacity)
            } else if isHovered {
                pillShape.fill(tokens.fillHover)
            }
        }
        .animation(
            WarrenMotion.animation(.feedback, reduceMotion: reduceMotion),
            value: isHovered
        )
        .animation(
            WarrenMotion.selection(reduceMotion: reduceMotion),
            value: isSelected
        )
        .contentShape(.rect)
        .dropDestination(for: String.self) { tabIDs, _ in
            guard let sourceID = tabIDs.first else { return false }
            onMoveBefore(sourceID)
            return true
        }
        .onHover { isHovered = $0 }
        .warrenContextMenu(tab.sessionID == nil ? [] : contextMenuActions)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab \(displayTitle)")
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
    }

    /// The Tab's name, with a shell's running command after it in the quieter
    /// ink: two shells in one Workspace share a location, so the command is
    /// what tells their Tabs apart.
    private func titleText(tokens: WarrenColorTokens) -> Text {
        guard !shellCommand.isEmpty else { return Text(displayTitle) }
        return Text(displayTitle)
            + Text(" · \(shellCommand)").foregroundColor(tokens.mutedForeground)
    }

    /// The Session's kind badge. A Tab with no Session yet shows a placeholder
    /// tile.
    @ViewBuilder
    private func badge(tokens: WarrenColorTokens) -> some View {
        if tab.sessionID == nil {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(tokens.info.opacity(0.6))
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        } else {
            // An Agent's status lives in the sidebar's dots; the Tab names the
            // Session. Two exceptions carry a dot here too: a Lead's unanswered
            // request, which may be waiting in a pane the person has not looked
            // at, and a plain shell's running or failed command, the same dot
            // its row draws.
            WarrenDesktopSessionKindBadge(kind: tab.kind, size: 16)
                .overlay(alignment: .bottomTrailing) {
                    if let mark = isLead && mark?.tier == .actionable ? mark : shellMark {
                        WarrenDesktopStatusDot(
                            mark: mark,
                            size: 6,
                            ring: isSelected ? tokens.selectedTabPillFill : tokens.workbenchCardFill,
                            tokens: tokens
                        )
                        .offset(x: 3, y: 3)
                    }
                }
        }
    }
}

/// Tab-specific button feedback: focus ring and press opacity only.
///
/// Unlike the shared row style, this never paints a hover background.
/// Selection and hover washes are drawn once by `WarrenDesktopTabItem`'s
/// outer surface so the active tab keeps its pure background.
private struct WarrenTabButtonStyle: ButtonStyle {
    var isFocused: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.82 : 1) : 0.42)
            .overlay {
                RoundedRectangle(
                    cornerRadius: WarrenLayoutMetrics.tabPillRadius,
                    style: .continuous
                )
                .stroke(isFocused ? tokens.focusRing : .clear, lineWidth: isFocused ? 1 : 0)
            }
            .animation(
                WarrenMotion.animation(.feedback, reduceMotion: reduceMotion),
                value: configuration.isPressed
            )
    }
}

struct WarrenDesktopTabAddSlot: View {
    let action: () -> Void
    let isEnabled: Bool
    let isLoading: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        HStack {
            Button(action: action) {
                Group {
                    if isLoading {
                        WarrenLoadingIndicator(size: 14, accessibilityLabel: "Starting session")
                    } else {
                        WarrenKubaiIcon(systemName: "plus")
                            .font(.system(size: 13, weight: .regular))
                    }
                }
                .frame(width: 28, height: WarrenLayoutMetrics.tabPillHeight)
                .contentShape(.rect)
                .accessibilityHidden(true)
            }
            // Drawn like the panels button beside it: two plain glyphs at the
            // trailing edge, not a boxed control competing with the Tabs.
            .buttonStyle(WarrenChromeButtonStyle())
            .disabled(!isEnabled || isLoading)
            .foregroundStyle(tokens.mutedForeground)
            .accessibilityLabel(isLoading ? "Starting session" : "New session")
            .warrenTooltip("New session", shortcut: "⌘T")
            .warrenSemanticElement(
                id: "tab.new",
                role: .button,
                label: "New session",
                isEnabled: isEnabled && !isLoading,
                action: action
            )
        }
        .frame(height: WarrenLayoutMetrics.tabPillHeight)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tab actions")
    }
}
