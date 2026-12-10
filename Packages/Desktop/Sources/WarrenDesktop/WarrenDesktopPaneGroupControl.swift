import AppKit
import SwiftUI
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

/// The split group's two-stage hover gesture, shared by the group pill, its
/// control shelf and the pane cards below them.
///
/// Light: the pointer rests on the pill and the stacked icons lift apart, so a
/// click picks a pane. Heavy: a longer dwell, or a pull toward the pill's bottom
/// edge, drops the shelf. Both stages share one aimed member, which is why the
/// icon, its shelf row and its pane card always light up together.
@MainActor
final class WarrenDesktopPaneGroupHover: ObservableObject {
    enum Phase: Equatable {
        case rest
        case lifted
        case pulled
    }

    @Published private(set) var phase: Phase = .rest
    /// The member under the pointer (or the keyboard), nil while the title or
    /// nothing is aimed at.
    @Published private(set) var hotTabID: String?
    /// The shelf was opened from the keyboard, so ↑↓ ⏎ ⌫ Esc act on it.
    @Published private(set) var isKeyboardDriven = false

    static let liftDelay = WarrenDesktopHoverIntent.liftDelay
    static let pullDelay = WarrenDesktopHoverIntent.pullDelay
    static let dropDelay = WarrenDesktopHoverIntent.dropDelay
    /// How long a ⌥N focus keeps the pill lifted as a hint.
    static let hintDuration: TimeInterval = 0.6

    private var isPillHovered = false
    private var isShelfHovered = false
    private var liftWork: DispatchWorkItem?
    private var pullWork: DispatchWorkItem?
    private var dropWork: DispatchWorkItem?

    init(phase: Phase = .rest, hotTabID: String? = nil) {
        self.phase = phase
        self.hotTabID = hotTabID
    }

    /// The member the pane area previews; nothing at rest.
    var peekTabID: String? { phase == .rest ? nil : hotTabID }

    var isLifted: Bool { phase != .rest }

    func pillHover(_ inside: Bool) {
        isPillHovered = inside
        if inside {
            dropWork?.cancel()
            // A Tab drag passes over the pill with the button held. Neither
            // stage may start under it, or the drop target would move away.
            guard NSEvent.pressedMouseButtons & 1 == 0 else { return }
            guard phase == .rest else { return }
            schedule(&liftWork, after: Self.liftDelay) { [weak self] in
                self?.lift()
            }
            schedule(&pullWork, after: Self.pullDelay) { [weak self] in
                self?.pull()
            }
        } else {
            liftWork?.cancel()
            pullWork?.cancel()
            scheduleDropIfLeft()
        }
    }

    func shelfHover(_ inside: Bool) {
        isShelfHovered = inside
        if inside {
            dropWork?.cancel()
        } else {
            scheduleDropIfLeft()
        }
    }

    /// Aims at a member, or at the group itself with nil.
    func aim(_ tabID: String?) {
        guard phase != .rest else { return }
        hotTabID = tabID
    }

    /// Opens the shelf at once: the pointer was carried toward the bottom edge.
    func pull() {
        guard phase != .rest || isPillHovered else { return }
        liftWork?.cancel()
        pullWork?.cancel()
        phase = .pulled
    }

    func drop() {
        liftWork?.cancel()
        pullWork?.cancel()
        dropWork?.cancel()
        phase = .rest
        hotTabID = nil
        isKeyboardDriven = false
    }

    /// A drag started from one of the group's members; both stages stand down.
    func dragBegan() {
        drop()
    }

    /// Lifts the pill briefly, the hint a ⌥N focus gives.
    func hint() {
        guard phase == .rest else { return }
        lift()
        schedule(&dropWork, after: Self.hintDuration) { [weak self] in
            guard let self, !self.isPillHovered, !self.isShelfHovered else { return }
            self.drop()
        }
    }

    func openFromKeyboard(aiming tabID: String?) {
        liftWork?.cancel()
        pullWork?.cancel()
        dropWork?.cancel()
        phase = .pulled
        isKeyboardDriven = true
        hotTabID = tabID
    }

    /// Steps the keyboard's aim through the members, wrapping at both ends.
    func moveKeyboardAim(in tabIDs: [String], by delta: Int) {
        guard !tabIDs.isEmpty else { return }
        let index = hotTabID.flatMap(tabIDs.firstIndex(of:)) ?? (delta > 0 ? -1 : 0)
        let next = ((index + delta) % tabIDs.count + tabIDs.count) % tabIDs.count
        hotTabID = tabIDs[next]
    }

    private func lift() {
        guard phase == .rest else { return }
        phase = .lifted
        hotTabID = nil
    }

    private func scheduleDropIfLeft() {
        guard !isKeyboardDriven else { return }
        schedule(&dropWork, after: Self.dropDelay) { [weak self] in
            guard let self, !self.isPillHovered, !self.isShelfHovered else { return }
            self.drop()
        }
    }

    private func schedule(
        _ slot: inout DispatchWorkItem?,
        after delay: TimeInterval,
        _ body: @escaping @MainActor () -> Void
    ) {
        slot?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { body() } }
        slot = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}

private struct WarrenDesktopPaneGroupHoverKey: EnvironmentKey {
    static let defaultValue: WarrenDesktopPaneGroupHover? = nil
}

extension EnvironmentValues {
    /// The window's group hover, read by the pane cards to preview the aimed
    /// member.
    var warrenPaneGroupHover: WarrenDesktopPaneGroupHover? {
        get { self[WarrenDesktopPaneGroupHoverKey.self] }
        set { self[WarrenDesktopPaneGroupHoverKey.self] = newValue }
    }
}

/// Everything the group pill and its shelf draw, resolved once by the bar.
struct WarrenDesktopPaneGroupPresentation {
    struct Member: Identifiable {
        let tab: ClientTab
        let title: String
        let mark: WarrenActivityMark?
        /// What the Session is doing, one line.
        let activity: String
        let icon: WarrenDesktopAppIcon
        /// The pane's place in the layout, in unit coordinates.
        let unitFrame: CGRect

        var id: String { tab.id }
        var needsPerson: Bool { mark?.tier == .actionable }
    }

    let scopeKey: String
    let title: String
    /// Where the group lives, e.g. "warren · feat/workbench-cards".
    let context: String
    let members: [Member]
    /// The member focus lands on: the selected Tab when it is a member,
    /// otherwise the pane the layout last had active.
    let currentTabID: String?
    let containsSelection: Bool
    /// Whether "Split" can add a pane.
    let canSplit: Bool

    var tabIDs: [String] { members.map(\.id) }
    var needsPerson: Bool { members.contains(where: \.needsPerson) }

    func member(_ tabID: String?) -> Member? {
        tabID.flatMap { id in members.first { $0.id == id } }
    }
}

/// What a group's controls ask the window to do.
struct WarrenDesktopPaneGroupActions {
    /// Focus one member's pane.
    let selectMember: (String) -> Void
    /// Switch to the group without changing which of its panes has focus.
    let selectGroup: () -> Void
    /// Show one pane alone until it is restored; the group stays.
    let toggleZoom: (String) -> Void
    let isZoomed: (String) -> Bool
    let closeMember: (String) -> Void
    let split: () -> Void
    let ungroup: () -> Void
    /// A Tab dropped on the pill joins the group.
    let merge: (String) -> Void
    let splitDrop: (String, String, SplitDropTarget) -> Void
    let contextMenu: (ClientTab) -> [WarrenDesktopContextMenuAction]
}

/// A split group in the top bar: one fixed-width pill holding the members'
/// stacked icons, the group's name and its pane count.
struct WarrenDesktopPaneGroupPill: View {
    let group: WarrenDesktopPaneGroupPresentation
    let actions: WarrenDesktopPaneGroupActions
    @ObservedObject var hover: WarrenDesktopPaneGroupHover

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var keyMonitor: Any?
    /// The window this pill is mounted in, so the app-wide key monitor only
    /// answers keys aimed at it.
    @State private var hostWindow = WarrenDesktopPaneGroupWindowBox()

    private typealias Metrics = WarrenLayoutMetrics

    private var lifted: Bool { hover.isLifted }
    private var pulled: Bool { hover.phase == .pulled }

    private var liftAnimation: Animation? {
        WarrenDesktopHoverIntent.animation(reduceMotion: reduceMotion)
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let surface = group.containsSelection ? tokens.selectedTabPillFill : tokens.workbenchCardFill
        let primary = group.member(group.currentTabID) ?? group.members.first
        let isActiveSurface = isHovered || pulled
        HStack(spacing: 8) {
            if let primary {
                primaryIcon(primary, tokens: tokens, surface: surface)
            }
            titleArea(tokens: tokens)
            HStack(spacing: 4) {
                Text("\(group.members.count)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                WarrenDesktopLucideGlyph(kind: .chevronDown, size: 9, lineWidth: 1.7)
                    .rotationEffect(.degrees(pulled ? 180 : 0))
            }
            .foregroundStyle(isActiveSurface ? tokens.foreground.opacity(0.84) : tokens.treeQuietText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                tokens.foreground.opacity(pulled ? 0.10 : (isHovered ? 0.08 : 0.06)),
                in: RoundedRectangle(cornerRadius: 4, style: .continuous)
            )
            .accessibilityHidden(true)
        }
        .padding(.leading, 8)
        .padding(.trailing, 6)
        .frame(width: Metrics.tabGroupPillWidth, height: Metrics.tabPillHeight, alignment: .leading)
        .background(
            group.containsSelection
                ? tokens.selectedTabPillFill
                : (isActiveSurface ? tokens.fillHover : .clear),
            in: RoundedRectangle(cornerRadius: Metrics.tabPillRadius, style: .continuous)
        )
        .overlay {
            if group.containsSelection || pulled {
                RoundedRectangle(cornerRadius: Metrics.tabPillRadius, style: .continuous)
                    .strokeBorder(tokens.border.opacity(pulled ? 0.9 : 0.65), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .topTrailing) {
            if group.needsPerson {
                Circle()
                    .fill(tokens.highlight)
                    .frame(width: 6, height: 6)
                    // The ring is the pill's own fill, so it does not show as
                    // a darker halo on the selected pill.
                    .background(Circle().fill(surface).padding(-1.5))
                    .padding(.top, 2)
                    .padding(.trailing, 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .animation(liftAnimation, value: pulled)
        .animation(liftAnimation, value: isHovered)
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onContinuousHover { phase in
            switch phase {
            case .active(let point):
                hover.pillHover(true)
                // Carrying the pointer to the bottom edge opens the shelf right away.
                if lifted, point.y > Metrics.tabPillHeight - 5 {
                    hover.pull()
                }
            case .ended:
                hover.pillHover(false)
            }
        }
        .onTapGesture {
            if group.containsSelection {
                if pulled {
                    hover.drop()
                } else {
                    hover.pull()
                }
            } else {
                hover.drop()
                actions.selectGroup()
            }
        }
        .warrenContextMenu(primary.map { actions.contextMenu($0.tab) } ?? [])
        .dropDestination(for: String.self) { tabIDs, _ in
            guard let tabID = tabIDs.first, !group.tabIDs.contains(tabID) else { return false }
            actions.merge(tabID)
            return true
        }
        .background(WarrenDesktopPaneGroupWindowProbe(box: hostWindow))
        .focusable()
        .focused($isFocused)
        .warrenFocusRing(isFocused, cornerRadius: Metrics.tabPillRadius)
        .onAppear(perform: installKeyMonitor)
        .onDisappear(perform: removeKeyMonitor)
        .warrenSemanticElement(
            id: "tabgroup.\(group.scopeKey)",
            role: .group,
            label: "Split group \(group.title)",
            value: "\(group.members.count) panes",
            isSelected: group.containsSelection,
            action: actions.selectGroup
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Split group \(group.title), \(group.members.count) panes")
    }

    // MARK: - Primary Icon

    private func primaryIcon(
        _ member: WarrenDesktopPaneGroupPresentation.Member,
        tokens: WarrenColorTokens,
        surface: Color
    ) -> some View {
        WarrenDesktopSessionKindBadge(icon: member.icon, size: Metrics.tabGroupIconSize)
            .overlay(alignment: .bottomTrailing) {
                if let mark = member.mark, mark.isDrawn, member.needsPerson {
                    Circle()
                        .fill(WarrenDesktopStatusDot.color(for: mark, tokens: tokens))
                        .frame(width: 6, height: 6)
                        .background(Circle().fill(surface).padding(-1.5))
                        .offset(x: 2.5, y: 2.5)
                }
            }
            .accessibilityHidden(true)
    }

    // MARK: - Title

    private func titleArea(tokens: WarrenColorTokens) -> some View {
        let color = group.containsSelection
            ? tokens.foreground.opacity(0.95)
            : ((isHovered || pulled) ? tokens.foreground.opacity(0.83) : tokens.mutedForeground)
        return Color.clear
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                WarrenDesktopFadingLine {
                    Text(group.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(color)
                }
            }
            .clipped()
    }

    private func select(_ tabID: String) {
        hover.drop()
        actions.selectMember(tabID)
    }

    // MARK: - Keyboard

    /// ⌥1–⌥9 focus the group's Nth pane from anywhere in the window; with the
    /// pill focused, ↓ opens the shelf and the shelf takes ↑↓ ⏎ ⌫ Esc.
    ///
    /// Only keys that name an existing member are taken, so every other ⌥ chord
    /// still reaches the terminal. The monitor is app-wide, so it also lets
    /// through every key aimed at another window (Settings, a sheet) or at
    /// this window while it is not key, and leaves ⌥-digits to a focused text
    /// control (the command palette, a search field, the composer), where
    /// they type characters.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { handleKey(event) } ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }

    private func handleKey(_ event: NSEvent) -> Bool {
        guard let window = hostWindow.window,
              event.window === window,
              window.isKeyWindow else { return false }
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            .subtracting([.numericPad, .function, .capsLock])
        if modifiers == .option,
           !(window.firstResponder is NSText),
           let number = WarrenDesktopPaneGroupKeys.memberNumber(keyCode: event.keyCode),
           number <= group.members.count {
            actions.selectMember(group.members[number - 1].id)
            hover.hint()
            return true
        }
        guard modifiers.isEmpty || modifiers == .numericPad else { return false }
        if hover.isKeyboardDriven, hover.phase == .pulled {
            switch event.keyCode {
            case WarrenDesktopPaneGroupKeys.down:
                hover.moveKeyboardAim(in: group.tabIDs, by: 1)
            case WarrenDesktopPaneGroupKeys.up:
                hover.moveKeyboardAim(in: group.tabIDs, by: -1)
            case WarrenDesktopPaneGroupKeys.returnKey, WarrenDesktopPaneGroupKeys.enter:
                if let tabID = hover.hotTabID { select(tabID) }
            case WarrenDesktopPaneGroupKeys.delete:
                if let tabID = hover.hotTabID {
                    hover.drop()
                    actions.closeMember(tabID)
                }
            case WarrenDesktopPaneGroupKeys.escape:
                hover.drop()
            default:
                return false
            }
            return true
        }
        if isFocused, event.keyCode == WarrenDesktopPaneGroupKeys.down {
            hover.openFromKeyboard(aiming: group.currentTabID ?? group.tabIDs.first)
            return true
        }
        return false
    }
}

/// A weak reference to the pill's window, held in `@State` so the key
/// monitor's closure reads the current value without capturing the view.
final class WarrenDesktopPaneGroupWindowBox {
    weak var window: NSWindow?
}

/// Reports the window it is mounted in to a `WarrenDesktopPaneGroupWindowBox`.
private struct WarrenDesktopPaneGroupWindowProbe: NSViewRepresentable {
    let box: WarrenDesktopPaneGroupWindowBox

    func makeNSView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.box = box
        return view
    }

    func updateNSView(_ view: ProbeView, context: Context) {
        view.box = box
        box.window = view.window
    }

    final class ProbeView: NSView {
        var box: WarrenDesktopPaneGroupWindowBox?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            box?.window = window
        }
    }
}

enum WarrenDesktopPaneGroupKeys {
    static let up: UInt16 = 126
    static let down: UInt16 = 125
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let delete: UInt16 = 51
    static let escape: UInt16 = 53

    /// Key codes of the top-row digits 1–9, which stay put whatever ⌥ turns
    /// them into on the active layout.
    private static let digitKeyCodes: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28, 25]

    static func memberNumber(keyCode: UInt16) -> Int? {
        digitKeyCodes.firstIndex(of: keyCode).map { $0 + 1 }
    }
}

/// The control shelf the group pill drops: one row per pane, then Split and
/// Ungroup, styled on the shared T3 floating menu surface.
struct WarrenDesktopPaneGroupShelf: View {
    let group: WarrenDesktopPaneGroupPresentation
    let actions: WarrenDesktopPaneGroupActions
    @ObservedObject var hover: WarrenDesktopPaneGroupHover

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    private typealias Metrics = WarrenDesktopMenuMetrics

    var body: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopMenuGroupHeader(title: "Panes") {
                if !group.context.isEmpty {
                    Text(group.context)
                        .font(.system(size: 11, weight: .regular))
                        .foregroundStyle(palette.meta.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.trailing, Metrics.rowHorizontalPadding - 2)
                }
            }

            VStack(alignment: .leading, spacing: 1) {
                ForEach(Array(group.members.enumerated()), id: \.element.id) { index, member in
                    WarrenDesktopPaneGroupShelfRow(
                        member: member,
                        number: index + 1,
                        isHot: member.id == hover.hotTabID,
                        isCurrent: member.id == group.currentTabID,
                        isZoomed: actions.isZoomed(member.id),
                        hover: hover,
                        actions: actions,
                        scopeKey: group.scopeKey
                    )
                }
            }

            WarrenDesktopMenuDivider()

            VStack(alignment: .leading, spacing: 0) {
                actionRow(
                    title: "Split pane",
                    accessibilityLabel: "Split",
                    id: "split",
                    isEnabled: group.canSplit,
                    palette: palette,
                    action: actions.split
                ) {
                    WarrenDesktopViewBoxGlyph(
                        shape: WarrenDesktopViewBoxShape { path in
                            path.addRoundedRect(
                                in: CGRect(x: 1.5, y: 2.5, width: 13, height: 11),
                                cornerSize: CGSize(width: 2, height: 2)
                            )
                            path.move(to: CGPoint(x: 8, y: 2.5))
                            path.addLine(to: CGPoint(x: 8, y: 13.5))
                        },
                        size: 13,
                        lineWidth: 1.35
                    )
                }
                actionRow(
                    title: "Ungroup panes",
                    accessibilityLabel: "Ungroup",
                    id: "ungroup",
                    isEnabled: true,
                    palette: palette,
                    action: actions.ungroup
                ) {
                    WarrenDesktopViewBoxGlyph(
                        shape: WarrenDesktopViewBoxShape { path in
                            path.addRoundedRect(
                                in: CGRect(x: 1.5, y: 2.5, width: 5.5, height: 11),
                                cornerSize: CGSize(width: 1.5, height: 1.5)
                            )
                            path.addRoundedRect(
                                in: CGRect(x: 9, y: 2.5, width: 5.5, height: 11),
                                cornerSize: CGSize(width: 1.5, height: 1.5)
                            )
                        },
                        size: 13,
                        lineWidth: 1.35
                    )
                }
            }
        }
        .warrenMenuSurface(width: WarrenLayoutMetrics.tabGroupShelfWidth)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Panes in this group")
    }

    private func actionRow<Icon: View>(
        title: String,
        accessibilityLabel: String,
        id: String,
        isEnabled: Bool,
        palette: WarrenDesktopMenuPalette,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        let run = {
            hover.drop()
            action()
        }
        return Button(action: run) {
            HStack(spacing: Metrics.iconSpacing) {
                icon()
                    .foregroundStyle(palette.icon)
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text(title)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(palette.rowText)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(height: Metrics.rowHeight)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(accessibilityLabel)
        .warrenSemanticElement(
            id: "tabgroup.\(group.scopeKey).\(id)",
            role: .button,
            label: accessibilityLabel,
            isEnabled: isEnabled,
            action: run
        )
    }
}

private struct WarrenDesktopPaneGroupShelfRow: View {
    let member: WarrenDesktopPaneGroupPresentation.Member
    let number: Int
    let isHot: Bool
    let isCurrent: Bool
    let isZoomed: Bool
    @ObservedObject var hover: WarrenDesktopPaneGroupHover
    let actions: WarrenDesktopPaneGroupActions
    let scopeKey: String

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private typealias Metrics = WarrenDesktopMenuMetrics

    private var subtitle: String {
        let trimmed = member.activity.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let title = member.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.caseInsensitiveCompare(title) == .orderedSame {
            return ""
        }
        return trimmed
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let detail = subtitle
        let hasSubtitle = !detail.isEmpty
        let shape = RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous)

        HStack(spacing: Metrics.iconSpacing) {
            WarrenDesktopSessionKindBadge(icon: member.icon, size: Metrics.iconSize)
                .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                .overlay(alignment: .bottomTrailing) {
                    if let mark = member.mark, mark.isDrawn {
                        Circle()
                            .fill(WarrenDesktopStatusDot.color(for: mark, tokens: tokens))
                            .frame(width: Metrics.statusDotSize, height: Metrics.statusDotSize)
                            .background(Circle().fill(isHot ? palette.hotRing : palette.surface).padding(-1.5))
                            .offset(x: 1, y: 1)
                    }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(member.title)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot || isCurrent ? palette.rowHoverText : palette.rowText.opacity(0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if hasSubtitle {
                    let isPath = detail.hasPrefix("~/") || detail.hasPrefix("/")
                    Text(detail)
                        .font(.system(size: 11.5, weight: .regular))
                        .foregroundStyle(palette.meta.opacity(0.82))
                        .lineLimit(1)
                        .truncationMode(isPath ? .middle : .tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                WarrenDesktopTabDragHandle(
                    tabID: member.id,
                    isEnabled: member.tab.sessionID != nil,
                    onSelect: select,
                    onSplitDrop: actions.splitDrop,
                    onDragStarted: { hover.dragBegan() }
                )
            }

            if isHot {
                HStack(spacing: 2) {
                    actionButton(
                        help: isZoomed ? "Restore Pane" : "Maximize Pane",
                        id: "maximize",
                        action: { actions.toggleZoom(member.id) }
                    ) {
                        WarrenDesktopViewBoxGlyph(
                            shape: WarrenDesktopViewBoxShape { path in
                                path.move(to: CGPoint(x: 9.5, y: 2.5))
                                path.addLine(to: CGPoint(x: 13.5, y: 2.5))
                                path.addLine(to: CGPoint(x: 13.5, y: 6.5))
                                path.move(to: CGPoint(x: 6.5, y: 13.5))
                                path.addLine(to: CGPoint(x: 2.5, y: 13.5))
                                path.addLine(to: CGPoint(x: 2.5, y: 9.5))
                                path.move(to: CGPoint(x: 13.5, y: 2.5))
                                path.addLine(to: CGPoint(x: 9, y: 7))
                                path.move(to: CGPoint(x: 2.5, y: 13.5))
                                path.addLine(to: CGPoint(x: 7, y: 9))
                            },
                            size: 11.5,
                            lineWidth: 1.4,
                            lineCap: .round
                        )
                    }
                    actionButton(
                        help: "Close Pane",
                        id: "close",
                        action: {
                            hover.drop()
                            actions.closeMember(member.id)
                        }
                    ) {
                        WarrenDesktopViewBoxGlyph(
                            shape: WarrenDesktopViewBoxShape { path in
                                path.move(to: CGPoint(x: 4, y: 4))
                                path.addLine(to: CGPoint(x: 12, y: 12))
                                path.move(to: CGPoint(x: 12, y: 4))
                                path.addLine(to: CGPoint(x: 4, y: 12))
                            },
                            size: 10.5,
                            lineWidth: 1.6,
                            lineCap: .round
                        )
                    }
                }
            } else {
                HStack(spacing: 6) {
                    if isCurrent {
                        WarrenKubaiIcon(systemName: "checkmark")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.check.opacity(0.75))
                            .accessibilityHidden(true)
                    }
                    if number <= 9 {
                        WarrenDesktopMenuKeycaps(keys: "⌥\(number)")
                    }
                }
            }
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .padding(.vertical, hasSubtitle ? 5 : 0)
        .frame(minHeight: hasSubtitle ? 38 : Metrics.rowHeight)
        .background(shape.fill(isHot ? palette.hoverFill : .clear))
        .contentShape(shape)
        .animation(WarrenMotion.animation(.feedback, reduceMotion: reduceMotion), value: isHot)
        .onHover { inside in
            if inside {
                hover.aim(member.id)
            } else if isHot {
                hover.aim(nil)
            }
        }
        .warrenContextMenu(actions.contextMenu(member.tab))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pane \(member.title)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .warrenSemanticElement(
            id: "tabgroup.\(scopeKey).row.\(member.id)",
            role: .button,
            label: "Pane \(member.title)",
            value: detail,
            isSelected: isCurrent,
            action: select
        )
    }

    private func select() {
        hover.drop()
        actions.selectMember(member.id)
    }

    private func actionButton<Icon: View>(
        help: String,
        id: String,
        action: @escaping () -> Void,
        @ViewBuilder icon: () -> Icon
    ) -> some View {
        Button(action: action) {
            icon()
                .frame(width: Metrics.actionSize, height: Metrics.actionSize)
                .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopPaneGroupShelfInlineButtonStyle())
        .warrenTooltip(help)
        .accessibilityLabel(help)
        .warrenSemanticElement(
            id: "tabgroup.\(scopeKey).row.\(member.id).\(id)",
            role: .button,
            label: help,
            action: action
        )
    }
}

/// Inline row action buttons matching `WarrenDesktopMenuInlineButton`.
private struct WarrenDesktopPaneGroupShelfInlineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        BodyView(configuration: configuration)
    }

    private struct BodyView: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.colorScheme) private var colorScheme
        @State private var isHovered = false

        var body: some View {
            let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
            configuration.label
                .foregroundStyle(isHovered ? palette.iconHover : palette.actionGlyph)
                .background(
                    RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                        .fill(isHovered ? palette.pressFill : .clear)
                )
                .opacity(configuration.isPressed ? 0.8 : 1)
                .onHover { isHovered = $0 }
        }
    }
}

/// A pane's place in its layout, as a miniature of the whole arrangement with
/// that pane lit.
struct WarrenDesktopPanePositionGlyph: View {
    let unitFrame: CGRect
    let tokens: WarrenColorTokens
    /// Every pane of the layout, so the miniature draws the whole grid.
    var allUnitFrames: [CGRect] = []

    var body: some View {
        Canvas { context, size in
            let outer = Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2)
            context.stroke(outer, with: .color(tokens.foreground.opacity(0.12)), lineWidth: 1)
            let innerSize = CGSize(width: size.width - 3, height: size.height - 3)
            let frames = allUnitFrames.isEmpty ? [unitFrame] : allUnitFrames
            for frame in frames {
                let rect = CGRect(
                    x: 1.5 + frame.minX * innerSize.width,
                    y: 1.5 + frame.minY * innerSize.height,
                    width: frame.width * innerSize.width,
                    height: frame.height * innerSize.height
                ).insetBy(dx: 0.75, dy: 0.75)
                let path = Path(roundedRect: rect, cornerRadius: 1.5)
                context.fill(
                    path,
                    with: .color(frame == unitFrame ? tokens.foreground.opacity(0.85) : tokens.foreground.opacity(0.14))
                )
            }
        }
        .frame(width: 20, height: 14)
        .accessibilityHidden(true)
    }
}

extension SplitLayoutTree {
    /// Every pane's frame as a share of the whole layout, keyed by Tab.
    func unitFrames() -> [String: CGRect] {
        let side: CGFloat = 1000
        let placement = placement(in: CGSize(width: side, height: side), dividerThickness: 0)
        var frames: [String: CGRect] = [:]
        for pane in placement.panes {
            frames[pane.item.tabID] = CGRect(
                x: pane.frame.minX / side,
                y: pane.frame.minY / side,
                width: pane.frame.width / side,
                height: pane.frame.height / side
            )
        }
        return frames
    }
}

/// Previews the aimed group member on its pane card: the card lights up and
/// its siblings dim.
private struct WarrenDesktopPanePeekModifier: ViewModifier {
    let tabID: String
    @ObservedObject var hover: WarrenDesktopPaneGroupHover

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    func body(content: Content) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let peek = hover.peekTabID
        let isPeeked = peek == tabID
        let shape = RoundedRectangle(cornerRadius: WarrenLayoutMetrics.cardRadius, style: .continuous)
        content
            .opacity(peek == nil || isPeeked ? 1 : 0.55)
            .overlay {
                if isPeeked {
                    shape
                        .strokeBorder(tokens.mutedForeground, lineWidth: 1)
                        .background(
                            shape
                                .stroke(tokens.foreground.opacity(0.06), lineWidth: 6)
                        )
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.15), value: peek)
    }
}

extension View {
    /// Lights this pane when its group member is aimed at in the top bar.
    @ViewBuilder
    func warrenPanePeek(tabID: String, hover: WarrenDesktopPaneGroupHover?) -> some View {
        if let hover {
            modifier(WarrenDesktopPanePeekModifier(tabID: tabID, hover: hover))
        } else {
            self
        }
    }
}

/// Places the shelf under the group pill, with the invisible bridge between
/// them that keeps a pointer moving down from dropping the shelf.
struct WarrenDesktopPaneGroupShelfLayer: View {
    let group: WarrenDesktopPaneGroupPresentation
    let actions: WarrenDesktopPaneGroupActions
    @ObservedObject var hover: WarrenDesktopPaneGroupHover

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// From the pill's bottom edge to the shelf: the rest of the bar, then the
    /// shelf's own gap below it.
    private static let bridgeHeight = (WarrenLayoutMetrics.tabBarHeight - WarrenLayoutMetrics.tabPillHeight) / 2
        + WarrenLayoutMetrics.tabGroupShelfGap

    var body: some View {
        ZStack(alignment: .topLeading) {
            if hover.phase == .pulled {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear
                        .frame(width: WarrenLayoutMetrics.tabGroupPillWidth, height: Self.bridgeHeight)
                        .contentShape(.rect)
                    WarrenDesktopPaneGroupShelf(group: group, actions: actions, hover: hover)
                }
                .onHover { hover.shelfHover($0) }
                .transition(
                    reduceMotion
                        ? .opacity
                        : .opacity.combined(with: .offset(y: -4))
                )
            }
        }
        .animation(
            .easeOut(duration: 0.16),
            value: hover.phase == .pulled
        )
        .fixedSize()
        .offset(y: WarrenLayoutMetrics.tabPillHeight)
    }
}
