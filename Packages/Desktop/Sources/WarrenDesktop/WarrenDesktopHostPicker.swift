import SwiftUI
import WarrenDesignSystem
import WarrenObservation

/// The measurements shared by the Host picker and the panels menu, from the
/// adopted Workbench spec: one floating surface, one row shape.
enum WarrenDesktopMenuMetrics {
    static let radius: CGFloat = 10
    static let inset: CGFloat = 4
    static let rowRadius: CGFloat = 7
    /// A one-line row (matches T3 Code `sm:min-h-7`).
    static let rowHeight: CGFloat = 28
    /// A row with a title and a second line.
    static let twoLineRowHeight: CGFloat = 40
    static let rowHorizontalPadding: CGFloat = 10
    static let iconSize: CGFloat = 15
    /// The column a leading glyph occupies: a tile is 20 wide, an SF Symbol is
    /// centered in the same 20 so rows never shift their text column.
    static let glyphSlot: CGFloat = 20
    static let iconSpacing: CGFloat = 8
    static let dividerSpacing: CGFloat = 4
    static let headerHeight: CGFloat = 24
    static let headerTracking: CGFloat = 0.3
    static let actionSize: CGFloat = 22
    static let statusDotSize: CGFloat = 7
    /// Between the control that opens a surface and the surface (T3 `sideOffset = 4`).
    static let anchorGap: CGFloat = 4


    /// The leading column a single-choice list keeps for its checkmark.
    static let checkColumnWidth: CGFloat = 14
    static let checkSpacing: CGFloat = 7

    /// A Host's tile.
    static let tileSize: CGFloat = 20
    static let tileRadius: CGFloat = 5

    /// The default width of a menu list.
    static let menuWidth: CGFloat = 228
    /// Host picker popover width.
    static let hostPickerWidth: CGFloat = 268
}

/// How every floating chrome surface comes and goes: it fades in while it
/// drops the last few points into place on a quick spring, and only fades
/// when Reduce Motion is on.
enum WarrenDesktopPopMotion {
    static let travel: CGFloat = 6
    static let scale: CGFloat = 0.98
    static let spring = Animation.spring(response: 0.22, dampingFraction: 0.78)
    static let fade = Animation.easeOut(duration: 0.14)

    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : spring
    }

    /// `edge` is the side the surface hangs from: it grows out of that edge.
    static func transition(edge: VerticalEdge = .top, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let anchor: UnitPoint = edge == .top ? .top : .bottom
        let offset = edge == .top ? -travel : travel
        return .asymmetric(
            insertion: .modifier(
                active: WarrenDesktopPopModifier(offset: offset, scale: scale, opacity: 0, anchor: anchor),
                identity: WarrenDesktopPopModifier(offset: 0, scale: 1, opacity: 1, anchor: anchor)
            ),
            // Leaving is quicker and travels less, so a dismissed surface
            // gets out of the way rather than performing.
            removal: .modifier(
                active: WarrenDesktopPopModifier(offset: offset / 2, scale: 1, opacity: 0, anchor: anchor),
                identity: WarrenDesktopPopModifier(offset: 0, scale: 1, opacity: 1, anchor: anchor)
            )
        )
    }

    /// A drilled-in page slides in from the trailing side; going back slides
    /// it out the way it came.
    static func pageTransition(isForward: Bool, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        let distance: CGFloat = 16
        return .asymmetric(
            insertion: .offset(x: isForward ? distance : -distance).combined(with: .opacity),
            removal: .offset(x: isForward ? -distance : distance).combined(with: .opacity)
        )
    }
}

struct WarrenDesktopPopModifier: ViewModifier {
    let offset: CGFloat
    let scale: CGFloat
    let opacity: Double
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: anchor)
            .offset(y: offset)
            .opacity(opacity)
    }
}

/// The floating surface of a chrome menu: the Host picker and the panels
/// menu. A plain list with no title bar, like a native menu.
struct WarrenDesktopMenuSurface<Content: View>: View {
    let width: CGFloat
    let content: Content

    init(width: CGFloat, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    var body: some View {
        content
            .warrenMenuSurface(width: width)
    }
}

/// The hairline between groups of a menu.
struct WarrenDesktopMenuDivider: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        Rectangle()
            .fill(WarrenDesktopMenuPalette.resolved(for: colorScheme).divider)
            .frame(height: 1)
            // Inset to the row's own margin rather than full-bleed. A hairline
            // that reaches the surface edge cuts the card in two; one that
            // starts where the rows start names the group and leaves the
            // surface whole.
            .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
            .padding(.vertical, WarrenDesktopMenuMetrics.dividerSpacing)
            .accessibilityHidden(true)
    }
}

/// Refreshes every Host's probe; spins while one is running.
struct WarrenDesktopHostRefreshButton: View {
    let isChecking: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var isHovered = false

    var body: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        Button(action: refresh) {
            Group {
                // The shared spinner rather than a `repeatForever` rotation:
                // it is frame-limited, and it follows Reduce Motion as the
                // setting changes instead of reading it once on appear.
                if isChecking {
                    WarrenLoadingIndicator(size: 12, accessibilityLabel: "Checking hosts")
                } else {
                    WarrenKubaiIcon(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                }
            }
            .frame(width: WarrenDesktopMenuMetrics.actionSize, height: WarrenDesktopMenuMetrics.actionSize)
            // The menu spec's inline action: #8A8A8A at rest, a press
            // wash under the pointer, like every other header action.
            .foregroundStyle(isHovered ? palette.iconHover : palette.actionGlyph)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovered ? palette.pressFill : .clear)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .warrenTooltip("Check all hosts")
        .accessibilityLabel("Check all hosts")
        .accessibilityValue(isChecking ? "Checking" : "")
        .warrenSemanticElement(
            id: "endpoint.check",
            role: .button,
            label: "Check all hosts",
            action: refresh
        )
    }

    private func refresh() {
        WarrenDesktopEndpointOption.requestProbe(force: true)
    }
}

/// Public Access as the Host panel shows it: whether the public route is up,
/// its address while it is, and the Web panel page to drill into.
struct WarrenDesktopHostPanelPublicAccess {
    let isOn: Bool
    let url: URL?
    /// The Web panel content, shown behind a return row when the row is opened.
    let content: AnyView
    let copy: (URL) -> Void

    /// The public address without its scheme, as it is read aloud and shown.
    static func displayAddress(_ url: URL) -> String {
        var text = url.absoluteString
        for scheme in ["https://", "http://"] where text.hasPrefix(scheme) {
            text.removeFirst(scheme.count)
        }
        if text.hasSuffix("/") { text.removeLast() }
        return text
    }
}

/// The panel under the sidebar's Host row: what this window's Host offers,
/// and nothing about other Hosts, which are switched and managed at the
/// sidebar's foot.
///
/// Retry or stop while the connection is failing or still trying, then
/// Public Access, which drills into the Web panel, and Settings.
struct WarrenDesktopCurrentHostPanel: View {
    var hostIdentity: WarrenDesktopSidebarHostIdentity? = nil
    let connectionState: WarrenDesktopConnectionState
    let onRetry: () -> Void
    let onStop: () -> Void
    let onDismiss: () -> Void
    var publicAccess: WarrenDesktopHostPanelPublicAccess? = nil
    var onSettings: (() -> Void)? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredID: String?
    @State private var showsPublicAccess = false

    private typealias Metrics = WarrenDesktopMenuMetrics

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        Group {
            if showsPublicAccess, let publicAccess {
                VStack(alignment: .leading, spacing: 0) {
                    WarrenDesktopMenuBackRow(
                        title: "Public Access",
                        backLabel: "Back to host",
                        onBack: {
                            withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                                showsPublicAccess = false
                            }
                        }
                    )
                    WarrenDesktopMenuDivider()
                    publicAccess.content
                }
                .transition(
                    WarrenDesktopPopMotion.pageTransition(isForward: true, reduceMotion: reduceMotion)
                )
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    if let hostIdentity {
                        hostHeader(hostIdentity, tokens: tokens, palette: palette)
                        WarrenDesktopMenuDivider()
                    }
                    connectionAction(tokens: tokens)
                    if let publicAccess {
                        publicAccessRow(publicAccess, tokens: tokens)
                    }
                    if let onSettings {
                        settingsRow(onSettings, tokens: tokens)
                    }
                }
                .transition(
                    WarrenDesktopPopMotion.pageTransition(isForward: false, reduceMotion: reduceMotion)
                )
            }
        }
    }

    private func hostHeader(
        _ identity: WarrenDesktopSidebarHostIdentity,
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let toneColor = WarrenDesktopSidebarHeader.toneColor(identity.connectionTone, tokens: tokens)
        let subtitle = identity.address?.isEmpty == false ? identity.address! : identity.subtitle
        return HStack(spacing: Metrics.iconSpacing) {
            WarrenKubaiIcon(systemName: identity.isLocal ? "laptopcomputer" : "server.rack")
                .font(WarrenTypography.popoverGlyph)
                .foregroundStyle(palette.iconHover)
                .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(toneColor)
                        .frame(width: 6, height: 6)
                        .background(Circle().fill(palette.surface).padding(-1.5))
                        .offset(x: 1, y: 1)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(identity.name.isEmpty ? "Local" : identity.name)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(palette.rowHoverText)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(WarrenTypography.popoverMeta)
                        .foregroundStyle(palette.meta.opacity(0.82))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: 6)

            Text(identity.connectionLabel)
                .font(WarrenTypography.popoverMeta)
                .foregroundStyle(identity.connectionState.isConnected ? palette.meta.opacity(0.75) : toneColor)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .padding(.vertical, 6)
    }

    /// The Host-level Public Access entry. Two lines while it is on, so the
    /// address is visible; the copy control appears on hover, as the spec draws
    /// it.
    private func publicAccessRow(
        _ publicAccess: WarrenDesktopHostPanelPublicAccess,
        tokens: WarrenColorTokens
    ) -> some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let isHot = hoveredID == "public-access"
        let open: () -> Void = {
            withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                showsPublicAccess = true
            }
        }
        return Button(action: open) {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "globe")
                    .font(WarrenTypography.popoverGlyph)
                    .foregroundStyle(
                        publicAccess.isOn
                            ? tokens.success
                            : (isHot ? palette.iconHover : palette.icon)
                    )
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                    .overlay(alignment: .bottomTrailing) {
                        if publicAccess.isOn {
                            Circle()
                                .fill(tokens.success)
                                .frame(width: 6, height: 6)
                                .padding(1.5)
                                .background(Circle().fill(isHot ? palette.hotRing : palette.surface))
                                .offset(x: 3, y: 3)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Public Access")
                        .font(WarrenTypography.popoverItem)
                        .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                    if publicAccess.isOn, let url = publicAccess.url {
                        Text(WarrenDesktopHostPanelPublicAccess.displayAddress(url))
                            .font(WarrenTypography.monoSmall)
                            .foregroundStyle(palette.meta)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                Spacer(minLength: 6)
                if !(isHot && publicAccess.isOn && publicAccess.url != nil) {
                    Text(publicAccess.isOn ? "On" : "Off")
                        .font(WarrenTypography.popoverMeta)
                        .foregroundStyle(publicAccess.isOn ? tokens.success : palette.meta.opacity(0.75))
                    WarrenDesktopMenuChevron()
                }
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(
                maxWidth: .infinity,
                minHeight: publicAccess.isOn && publicAccess.url != nil
                    ? Metrics.twoLineRowHeight
                    : Metrics.rowHeight,
                alignment: .leading
            )
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? "public-access" : (hoveredID == "public-access" ? nil : hoveredID) }
        .accessibilityLabel("Public Access")
        .accessibilityValue(publicAccess.isOn ? "On" : "Off")
        // The inline copy button only exists under the pointer, so assistive
        // technology reaches the same command as an action on the row.
        .accessibilityActions {
            if publicAccess.isOn, let url = publicAccess.url {
                Button("Copy public address") { publicAccess.copy(url) }
            }
        }
        .warrenSemanticElement(
            id: "endpoint.public-access",
            role: .button,
            label: "Public Access",
            value: publicAccess.isOn ? "On" : "Off",
            action: open
        )
        .overlay(alignment: .trailing) {
            if publicAccess.isOn, let url = publicAccess.url {
                let copy: () -> Void = { publicAccess.copy(url) }
                WarrenDesktopMenuInlineButton(
                    systemImage: "doc.on.doc",
                    label: "Copy public address",
                    isActive: false,
                    action: copy
                )
                .opacity(isHot ? 1 : 0)
                .accessibilityHidden(!isHot)
                .padding(.trailing, Metrics.rowHorizontalPadding - 2)
                .warrenTooltip("Copy public address")
                .warrenSemanticElement(
                    id: "endpoint.public-access.copy",
                    role: .button,
                    label: "Copy public address",
                    action: copy
                )
            }
        }
    }

    /// The Settings entry, with the key cap the app menu also uses.
    private func settingsRow(
        _ onSettings: @escaping () -> Void,
        tokens: WarrenColorTokens
    ) -> some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let isHot = hoveredID == "settings"
        let action: () -> Void = {
            onSettings()
            onDismiss()
        }
        return Button(action: action) {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "gearshape")
                    .font(WarrenTypography.popoverGlyph)
                    .foregroundStyle(isHot ? palette.iconHover : palette.icon)
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text("Settings…")
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                Spacer(minLength: 0)
                WarrenDesktopMenuKeycaps(keys: "⌘,")
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? "settings" : (hoveredID == "settings" ? nil : hoveredID) }
        .accessibilityLabel("Settings")
        .warrenSemanticElement(
            id: "endpoint.settings",
            role: .button,
            label: "Settings",
            action: action
        )
    }

    /// Retry or stop for the window's own connection, when it has failed or
    /// is still trying. Everything else about it is the first row's dot.
    @ViewBuilder
    private func connectionAction(tokens: WarrenColorTokens) -> some View {
        if connectionState == .failed || connectionState == .disconnected {
            actionRow(
                systemImage: "arrow.clockwise",
                title: "Retry connection",
                hint: "Try the selected Host again",
                tokens: tokens,
                action: onRetry
            )
        } else if connectionState == .connecting || connectionState == .reconnecting {
            actionRow(
                systemImage: "stop.circle",
                title: "Stop connection",
                hint: "Stop connecting to the selected Host",
                tokens: tokens,
                action: onStop
            )
        }
    }

    private func actionRow(
        systemImage: String,
        title: String,
        hint: String,
        tokens: WarrenColorTokens,
        action: @escaping () -> Void
    ) -> some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let rowID = "action.\(systemImage)"
        let isHot = hoveredID == rowID
        // Drawn like the Public Access and Settings rows below it: the same
        // glyph size, and the same hover colours.
        return Button(action: action) {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: systemImage)
                    .font(WarrenTypography.popoverGlyph)
                    .foregroundStyle(isHot ? palette.iconHover : palette.icon)
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text(title)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? rowID : (hoveredID == rowID ? nil : hoveredID) }
        .accessibilityHint(hint)
    }

}

/// The Hosts popover anchored directly above the sidebar footer's Hosts icon.
/// Shows the current host, other configured hosts to switch between, and inline
/// drill-in pages for adding an SSH host or managing Public Access.
struct WarrenDesktopHostsFooterPanel: View {
    enum Page: Equatable {
        case list
        case addSSHHost
        case publicAccess
    }

    let currentHost: WarrenDesktopSidebarOtherHost?
    let otherHosts: [WarrenDesktopSidebarOtherHost]
    let connectionState: WarrenDesktopConnectionState
    let isCheckingHosts: Bool
    let onSelectHost: (String) -> Void
    let onRetry: () -> Void
    let onStop: () -> Void
    let onDismiss: () -> Void
    var onRenameHost: ((String) -> Void)? = nil
    var onDeleteHost: ((String) -> Void)? = nil
    var sshHostPage: WarrenDesktopSSHHostPageModel? = nil
    var onAddHostFallback: (() -> Void)? = nil
    var publicAccess: WarrenDesktopHostPanelPublicAccess? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page: Page = .list
    @State private var hoveredID: String?

    private typealias Metrics = WarrenDesktopMenuMetrics

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        Group {
            switch page {
            case .list:
                listPage(tokens: tokens, palette: palette)
                    .transition(WarrenDesktopPopMotion.pageTransition(isForward: false, reduceMotion: reduceMotion))
            case .addSSHHost:
                if let sshHostPage {
                    VStack(alignment: .leading, spacing: 0) {
                        WarrenDesktopMenuBackRow(
                            title: "Add SSH Host",
                            backLabel: "Back to hosts",
                            onBack: {
                                withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                                    page = .list
                                }
                            }
                        )
                        WarrenDesktopMenuDivider()
                        WarrenDesktopSSHHostListView(model: WarrenDesktopSSHHostPageModel(
                            load: sshHostPage.load,
                            onAdd: { option in
                                sshHostPage.onAdd(option)
                                onDismiss()
                            },
                            onCopyFallback: sshHostPage.onCopyFallback,
                            onOpenConfig: sshHostPage.onOpenConfig
                        ))
                    }
                    .transition(WarrenDesktopPopMotion.pageTransition(isForward: true, reduceMotion: reduceMotion))
                }
            case .publicAccess:
                if let publicAccess {
                    VStack(alignment: .leading, spacing: 0) {
                        WarrenDesktopMenuBackRow(
                            title: "Public Access",
                            backLabel: "Back to hosts",
                            onBack: {
                                withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                                    page = .list
                                }
                            }
                        )
                        WarrenDesktopMenuDivider()
                        publicAccess.content
                    }
                    .transition(WarrenDesktopPopMotion.pageTransition(isForward: true, reduceMotion: reduceMotion))
                }
            }
        }
    }

    private func listPage(
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopMenuGroupHeader(title: "Hosts") {
                WarrenDesktopHostRefreshButton(isChecking: isCheckingHosts)
            }

            VStack(alignment: .leading, spacing: 1) {
                if let currentHost {
                    hostRow(currentHost, isCurrent: true, tokens: tokens, palette: palette)
                }
                ForEach(otherHosts) { host in
                    hostRow(host, isCurrent: false, tokens: tokens, palette: palette)
                }
            }

            connectionAction(tokens: tokens, palette: palette)

            WarrenDesktopMenuDivider()

            if sshHostPage != nil || onAddHostFallback != nil {
                addHostRow(palette: palette)
            }
            if let publicAccess {
                publicAccessRow(publicAccess, tokens: tokens, palette: palette)
            }
        }
    }

    private func hostRow(
        _ host: WarrenDesktopSidebarOtherHost,
        isCurrent: Bool,
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let isHot = hoveredID == host.id
        let dotColor = host.isOnline ? tokens.success : tokens.destructive
        let rowContent = HStack(spacing: Metrics.iconSpacing) {
            WarrenKubaiIcon(systemName: host.isLocal ? "laptopcomputer" : "server.rack")
                .font(WarrenTypography.popoverGlyph)
                .foregroundStyle(isHot || isCurrent ? palette.iconHover : palette.icon)
                .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                .overlay(alignment: .bottomTrailing) {
                    Circle()
                        .fill(dotColor)
                        .frame(width: 6, height: 6)
                        .background(Circle().fill(isHot ? palette.hotRing : palette.surface).padding(-1.5))
                        .offset(x: 1, y: 1)
                }

            VStack(alignment: .leading, spacing: 1) {
                Text(host.name)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot || isCurrent ? palette.rowHoverText : palette.rowText.opacity(0.86))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text(host.panelSubtitle)
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta.opacity(0.82))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 6)

            if !isCurrent && !host.marks.isEmpty {
                WarrenDesktopTreeFoldDots(marks: host.marks)
            }

            if isCurrent {
                WarrenKubaiIcon(systemName: "checkmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.check.opacity(0.75))
            }
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
        .contentShape(.rect)

        return Button {
            if !isCurrent {
                onSelectHost(host.id)
            }
            onDismiss()
        } label: {
            rowContent
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? host.id : (hoveredID == host.id ? nil : hoveredID) }
        .warrenContextMenu(contextActions(for: host))
        .accessibilityLabel(isCurrent ? "\(host.name), current host" : "Switch to \(host.name)")
    }

    private func contextActions(for host: WarrenDesktopSidebarOtherHost) -> [WarrenDesktopContextMenuAction] {
        var actions: [WarrenDesktopContextMenuAction] = []
        if let onRenameHost {
            actions.append(.button(title: "Rename…") {
                onDismiss()
                onRenameHost(host.id)
            })
        }
        if host.canDelete, let onDeleteHost {
            if !actions.isEmpty { actions.append(.divider) }
            actions.append(.button(title: "Delete Host…", destructive: true) {
                onDismiss()
                onDeleteHost(host.id)
            })
        }
        return actions
    }

    @ViewBuilder
    private func connectionAction(
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        if connectionState == .failed || connectionState == .disconnected {
            footerActionRow(
                id: "retry",
                systemImage: "arrow.clockwise",
                title: "Retry connection",
                tint: tokens.warning,
                palette: palette,
                action: {
                    onRetry()
                    onDismiss()
                }
            )
        } else if connectionState == .connecting || connectionState == .reconnecting {
            footerActionRow(
                id: "stop",
                systemImage: "stop.circle",
                title: "Stop connection",
                tint: tokens.destructive,
                palette: palette,
                action: {
                    onStop()
                    onDismiss()
                }
            )
        }
    }

    private func footerActionRow(
        id: String,
        systemImage: String,
        title: String,
        tint: Color,
        palette: WarrenDesktopMenuPalette,
        action: @escaping () -> Void
    ) -> some View {
        let isHot = hoveredID == id
        return Button(action: action) {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: systemImage)
                    .font(WarrenTypography.popoverGlyph)
                    .foregroundStyle(tint)
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text(title)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? id : (hoveredID == id ? nil : hoveredID) }
    }

    private func addHostRow(palette: WarrenDesktopMenuPalette) -> some View {
        let isHot = hoveredID == "add-host"
        return Button {
            if sshHostPage != nil {
                withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                    page = .addSSHHost
                }
            } else {
                onDismiss()
                onAddHostFallback?()
            }
        } label: {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "plus")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isHot ? palette.iconHover : palette.icon)
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text("Add SSH Host…")
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                Spacer(minLength: 6)
                if sshHostPage != nil {
                    WarrenDesktopMenuChevron()
                }
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? "add-host" : (hoveredID == "add-host" ? nil : hoveredID) }
        .accessibilityLabel("Add SSH Host")
    }

    private func publicAccessRow(
        _ publicAccess: WarrenDesktopHostPanelPublicAccess,
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let isHot = hoveredID == "footer-public-access"
        return Button {
            withAnimation(WarrenDesktopPopMotion.animation(reduceMotion: reduceMotion)) {
                page = .publicAccess
            }
        } label: {
            HStack(spacing: Metrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "globe")
                    .font(WarrenTypography.popoverGlyph)
                    .foregroundStyle(
                        publicAccess.isOn
                            ? tokens.success
                            : (isHot ? palette.iconHover : palette.icon)
                    )
                    .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                Text("Public Access")
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                Spacer(minLength: 6)
                Text(publicAccess.isOn ? "On" : "Off")
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(publicAccess.isOn ? tokens.success : palette.meta.opacity(0.75))
                WarrenDesktopMenuChevron()
            }
            .padding(.horizontal, Metrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .onHover { hoveredID = $0 ? "footer-public-access" : (hoveredID == "footer-public-access" ? nil : hoveredID) }
        .accessibilityLabel("Public Access")
        .accessibilityValue(publicAccess.isOn ? "On" : "Off")
    }
}

/// What one Host row says, worked out from the endpoint: the name, the route
/// line, the dot, and the tooltip that carries everything the row leaves out.
struct WarrenDesktopHostPickerRow: Equatable {
    let name: String
    let initial: String
    let route: String?
    let state: WarrenDesktopEndpointOption.ProbeState
    let tooltip: String

    init(endpoint: WarrenDesktopEndpointOption, isSelected: Bool) {
        let name = Self.name(for: endpoint)
        self.name = name
        initial = String(name.prefix(1)).lowercased()
        route = Self.route(for: endpoint)
        // The window's own connection outranks a probe: a Host that fails to
        // attach is red whatever its health endpoint says.
        if isSelected, endpoint.connectionError != nil {
            state = .failed
        } else {
            state = endpoint.probeState
        }
        tooltip = ([name, route] + Self.probeLines(endpoint.probeStatus) + [endpoint.connectionError])
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// The machine's name for this Mac's own endpoint while it still carries
    /// the default "Local" label, so the row and the sidebar's Host row name
    /// the same thing. "Local" moves to the route line.
    static func name(
        for endpoint: WarrenDesktopEndpointOption,
        machineName: String = WarrenDesktopHostPickerRow.machineName
    ) -> String {
        let label = endpoint.label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard endpoint.isLocal, label.isEmpty || label.lowercased() == "local" else {
            return label.isEmpty ? endpoint.id : label
        }
        var machine = machineName.trimmingCharacters(in: .whitespacesAndNewlines)
        if machine.lowercased().hasSuffix(".local") {
            machine = String(machine.dropLast(".local".count))
        }
        return machine.isEmpty || machine == "localhost" ? "Local" : machine
    }

    /// Read once: resolving the host name can block on the network.
    static let machineName = ProcessInfo.processInfo.hostName

    /// One line on where the Host is: "Local · 127.0.0.1:8789",
    /// "SSH · beelink", or the address.
    static func route(for endpoint: WarrenDesktopEndpointOption) -> String? {
        let detail = endpoint.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if endpoint.isLocal {
            return detail.isEmpty ? "Local" : "Local · \(detail)"
        }
        return detail.isEmpty ? nil : detail
    }

    private static func probeLines(_ status: String?) -> [String?] {
        guard let status else { return [] }
        return status.split(separator: "\n").map { String($0) }
    }
}

