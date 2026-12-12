import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

struct WarrenDesktopNoticeTitleActions: View {
    let unreadCount: Int
    @Binding var isMuted: Bool
    let onMarkAllRead: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        HStack(spacing: 4) {
            if unreadCount > 0 {
                WarrenDesktopNoticeHeaderPillButton(
                    isEmphasized: false,
                    tokens: tokens,
                    action: onMarkAllRead
                ) {
                    Text("Mark read")
                }
                .accessibilityLabel("Mark all notifications as read")
                .accessibilityHint("Mark every unread notification as read")
            }

            WarrenDesktopNoticeHeaderPillButton(
                isEmphasized: isMuted,
                tokens: tokens,
                action: { isMuted.toggle() }
            ) {
                HStack(spacing: 4) {
                    WarrenKubaiIcon(systemName: isMuted ? "bell.slash" : "bell")
                        .font(.system(size: 10.5, weight: .medium))
                    Text(isMuted ? "Muted" : "Mute")
                }
            }
            .accessibilityLabel(isMuted ? "Unmute all notifications" : "Mute all notifications")
        }
    }
}

private struct WarrenDesktopNoticeHeaderPillButton<Label: View>: View {
    let isEmphasized: Bool
    let tokens: WarrenColorTokens
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    var body: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        Button(action: action) {
            label()
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(
                    isEmphasized
                        ? tokens.warning
                        : (isHovered ? palette.rowHoverText : palette.meta)
                )
                .padding(.horizontal, 6)
                .frame(height: 20)
                .background(
                    isHovered ? palette.pressFill : .clear,
                    in: RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

struct WarrenDesktopNoticePopover: View {
    let notices: [WarrenDesktopNotice]
    let onRead: (WarrenDesktopNotice.ID) -> Void
    let onDismissNotice: (WarrenDesktopNotice.ID) -> Void
    @Binding var isMuted: Bool
    let onMarkAllRead: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var selectedID: WarrenDesktopNotice.ID?

    private var selectedNotice: WarrenDesktopNotice? {
        guard let selectedID else { return nil }
        return notices.first { $0.id == selectedID }
    }

    private var unreadCount: Int {
        notices.filter(\.isUnread).count
    }

    /// Bare content: the window's menu layer owns the surface, so the panel
    /// does not draw one of its own.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if selectedNotice == nil {
                WarrenDesktopMenuGroupHeader(
                    title: unreadCount > 0 ? "Notifications · \(unreadCount)" : "Notifications"
                ) {
                    WarrenDesktopNoticeTitleActions(
                        unreadCount: unreadCount,
                        isMuted: $isMuted,
                        onMarkAllRead: onMarkAllRead
                    )
                    .padding(.trailing, 2)
                }
            } else {
                WarrenDesktopMenuBackRow(
                    title: "Notification",
                    backLabel: "Back to notifications",
                    onBack: { selectedID = nil }
                )
                WarrenDesktopMenuDivider()
            }

            WarrenDesktopNoticeContent(
                notices: notices,
                isMuted: isMuted,
                selectedID: $selectedID,
                onRead: onRead,
                onDismissNotice: onDismissNotice,
                onDismiss: onDismiss
            )
        }
        .onChange(of: notices) { current in
            if let selectedID, !current.contains(where: { $0.id == selectedID }) {
                self.selectedID = nil
            }
        }
    }
}

/// Content shared by the standalone notice popover and More's inline detail
/// view. The outer surface owns the title, border and close affordance.
struct WarrenDesktopNoticeContent: View {
    let notices: [WarrenDesktopNotice]
    var isMuted: Bool = false
    @Binding var selectedID: WarrenDesktopNotice.ID?
    let onRead: (WarrenDesktopNotice.ID) -> Void
    let onDismissNotice: (WarrenDesktopNotice.ID) -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    private var selectedNotice: WarrenDesktopNotice? {
        guard let selectedID else { return nil }
        return notices.first { $0.id == selectedID }
    }

    @ViewBuilder
    var body: some View {
        if let selectedNotice {
            detailView(selectedNotice)
        } else {
            listView
        }
    }

    private var listView: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        return Group {
            if notices.isEmpty {
                VStack(spacing: 6) {
                    Group {
                        if isMuted {
                            WarrenKubaiIcon(systemName: "bell.slash")
                                .font(.system(size: 15, weight: .regular))
                        } else {
                            WarrenDesktopLucideGlyph(kind: .bell, size: 16, lineWidth: 1.5)
                        }
                    }
                    .foregroundStyle(palette.meta.opacity(0.75))
                    .accessibilityHidden(true)

                    Text(isMuted ? "Notifications muted" : "No notifications")
                        .font(WarrenTypography.popoverItem)
                        .foregroundStyle(palette.rowText)
                    Text(
                        isMuted
                            ? "Unmute to receive alerts and system messages."
                            : "Errors and system messages will appear here."
                    )
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 230)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .padding(.horizontal, 16)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 1) {
                        ForEach(notices) { notice in
                            WarrenDesktopNoticeRow(
                                notice: notice,
                                relativeTime: relativeDate(notice.createdAt),
                                onSelect: {
                                    onRead(notice.id)
                                    selectedID = notice.id
                                },
                                onDismiss: {
                                    onDismissNotice(notice.id)
                                }
                            )
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 400)
            }
        }
    }

    private func detailView(_ notice: WarrenDesktopNotice) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                WarrenNoticeToneIcon(kind: notice.kind, size: 20)
                Text(relativeDate(notice.createdAt))
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(tokens.mutedForeground)
                Spacer(minLength: 0)
            }
            Text(notice.title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(tokens.foreground)
            Text(notice.message)
                .font(WarrenTypography.popoverItem)
                .foregroundStyle(tokens.foreground.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
            if !notice.detail.isEmpty {
                ScrollView {
                    Text(notice.detail)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(tokens.mutedForeground)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .frame(maxHeight: 220)
                .background(
                    tokens.foreground.opacity(0.04),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(tokens.foreground.opacity(0.08), lineWidth: 1)
                }
            }
            HStack {
                Button("Dismiss") {
                    onDismissNotice(notice.id)
                    selectedID = nil
                }
                .buttonStyle(WarrenSecondaryButtonStyle(font: WarrenTypography.popoverMeta))
                Spacer(minLength: 0)
                Button("Done") { onDismiss() }
                    .buttonStyle(WarrenPrimaryButtonStyle(font: WarrenTypography.popoverMeta))
            }
            .padding(.top, 2)
        }
        .padding(12)
    }

    private static let relativeDateFormatter: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter
    }()

    private func relativeDate(_ date: Date) -> String {
        Self.relativeDateFormatter.localizedString(for: date, relativeTo: Date())
    }
}

private struct WarrenDesktopNoticeRow: View {
    let notice: WarrenDesktopNotice
    let relativeTime: String
    let onSelect: () -> Void
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var isHovered = false

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        HStack(alignment: .top, spacing: 10) {
            WarrenNoticeToneIcon(kind: notice.kind, size: 20)
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(notice.title)
                        .font(.system(size: 12.5, weight: notice.isUnread ? .semibold : .medium))
                        .foregroundStyle(notice.isUnread ? palette.rowText : palette.rowText.opacity(0.8))
                        .lineLimit(1)
                    if notice.isUnread {
                        Circle()
                            .fill(tokens.info)
                            .frame(width: 5.5, height: 5.5)
                            .accessibilityHidden(true)
                    }
                    Spacer(minLength: 6)
                    if isHovered {
                        WarrenDesktopMenuInlineButton(
                            systemImage: "xmark",
                            label: "Dismiss \(notice.title)",
                            action: onDismiss
                        )
                    } else {
                        Text(relativeTime)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.meta.opacity(0.85))
                    }
                }
                Text(notice.message)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.meta)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
        .padding(.vertical, 6)
        .background(
            isHovered ? palette.hoverFill : .clear,
            in: RoundedRectangle(cornerRadius: WarrenDesktopMenuMetrics.rowRadius, style: .continuous)
        )
        .contentShape(.rect)
        .onHover { isHovered = $0 }
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(notice.title)
        .accessibilityValue(notice.isUnread ? "Unread" : "Read")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Open", onSelect)
    }
}

/// A notice's tone: a solid rounded-square tile in the tone's colour with a
/// crisp glyph knocked out of it. The toast, the list and the detail all draw
/// this one mark, so a notice looks the same wherever it is met.
struct WarrenNoticeToneIcon: View {
    let kind: WarrenDesktopNotice.Kind
    var size: CGFloat = 20

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        WarrenKubaiIcon(
            systemName: Self.glyph(of: kind),
            size: size * 0.58,
            lineWidth: 2.2
        )
            .foregroundStyle(Color.white)
            .frame(width: size, height: size)
            .background(Self.tone(of: kind, tokens: tokens), in: shape)
            .overlay {
                shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1 / displayScale)
            }
            .accessibilityHidden(true)
    }

    static func glyph(of kind: WarrenDesktopNotice.Kind) -> String {
        switch kind {
        case .error: "exclamationmark"
        case .warning: "exclamationmark"
        case .info: "info"
        case .success: "checkmark"
        }
    }

    static func tone(of kind: WarrenDesktopNotice.Kind, tokens: WarrenColorTokens) -> Color {
        switch kind {
        case .error: tokens.destructive
        case .warning: tokens.warning
        case .info: tokens.info
        case .success: tokens.success
        }
    }
}

/// The bell: the way into the notice center.
///
/// It sits at the sidebar's bottom-left corner, and in the top bar's trailing
/// capsule while the sidebar is hidden, so it is always on screen. A dot on its shoulder says something is unread; muting
/// swaps the glyph for the struck-through bell so the state reads without
/// opening the panel. A notice that arrives while unmuted swings the bell
/// once, which is the only motion it makes.
struct WarrenDesktopNoticeBell: View {
    let notices: [WarrenDesktopNotice]
    @Binding var isPresented: Bool
    let onRead: (WarrenDesktopNotice.ID) -> Void
    let onDismissNotice: (WarrenDesktopNotice.ID) -> Void
    let onMarkAllRead: () -> Void
    /// Which way the notice center opens: up from the sidebar's foot, down
    /// from the top bar.
    var panelEdge: WarrenDesktopMenuEdge = .below

    @AppStorage(WarrenPreferenceKey.noticeMuted)
    private var isMuted = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.warrenMenuCenter) private var menuCenter: WarrenDesktopMenuCenter?
    @State private var swing: Double = 0

    static let panelWidth: CGFloat = 360

    private var unreadCount: Int {
        notices.filter(\.isUnread).count
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let label = accessibilityLabel
        Button(action: toggle) {
            Group {
                if isMuted {
                    WarrenKubaiIcon(systemName: "bell.slash")
                        .font(.system(size: 13.5, weight: .regular))
                } else {
                    WarrenDesktopLucideGlyph(kind: .bell, size: 15)
                }
            }
            .rotationEffect(.degrees(swing), anchor: .top)
            .frame(width: 28, height: WarrenLayoutMetrics.tabPillHeight)
            .overlay(alignment: .topTrailing) {
                if unreadCount > 0 {
                    Circle()
                        .fill(isMuted ? tokens.mutedForeground : tokens.info)
                        .frame(width: 6, height: 6)
                        .padding(1.5)
                        .background(Circle().fill(tokens.workbenchCardFill))
                        .offset(x: -6, y: 5)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .contentShape(.rect)
            .accessibilityHidden(true)
        }
        .buttonStyle(WarrenChromeButtonStyle())
        .frame(width: 28, height: WarrenLayoutMetrics.tabPillHeight)
        .background(
            isPresented ? t3.rowActive : .clear,
            in: RoundedRectangle(cornerRadius: 7, style: .continuous)
        )
        .foregroundStyle(isPresented ? t3.foreground : t3.iconIdle)
        .animation(WarrenMotion.animation(.feedback, reduceMotion: reduceMotion), value: unreadCount > 0)
        .warrenTooltip(isMuted ? "Notifications (muted)" : "Notifications")
        .accessibilityLabel(label)
        .accessibilityHint("Show notifications")
        .warrenSemanticElement(
            id: "notifications.bell",
            role: .button,
            label: label,
            value: "\(unreadCount)",
            isSelected: isPresented,
            action: toggle
        )
        .warrenMenuPanel(
            isPresented: $isPresented,
            width: Self.panelWidth,
            edge: panelEdge
        ) {
            WarrenDesktopNoticePopover(
                notices: notices,
                onRead: onRead,
                onDismissNotice: onDismissNotice,
                isMuted: $isMuted,
                onMarkAllRead: onMarkAllRead,
                onDismiss: dismiss
            )
        }
        .onChange(of: unreadCount) { [oldCount = unreadCount] newCount in
            guard newCount > oldCount, !isMuted, !reduceMotion else { return }
            ring()
        }
    }

    private var accessibilityLabel: String {
        let base = isMuted ? "Notifications, muted" : "Notifications"
        switch unreadCount {
        case 0: return base
        case 1: return "\(base), 1 unread"
        default: return "\(base), \(unreadCount) unread"
        }
    }

    private func toggle() {
        withAnimation(WarrenMotion.animation(.overlay, reduceMotion: reduceMotion)) {
            isPresented.toggle()
        }
    }

    private func dismiss() {
        isPresented = false
        menuCenter?.dismiss()
    }

    /// One damped swing about the bell's crown: out, back past centre, rest.
    private func ring() {
        let step = Animation.easeInOut(duration: 0.09)
        withAnimation(step) { swing = 14 }
        withAnimation(step.delay(0.09)) { swing = -10 }
        withAnimation(step.delay(0.18)) { swing = 5 }
        withAnimation(.easeOut(duration: 0.12).delay(0.27)) { swing = 0 }
    }
}
