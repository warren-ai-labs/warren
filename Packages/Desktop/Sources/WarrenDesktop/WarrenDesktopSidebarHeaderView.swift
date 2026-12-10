import SwiftUI
import WarrenDesignSystem

struct WarrenDesktopSidebarHeader: View {
    let updateStatus: WarrenDesktopUpdateStatus
    let onUpdateAction: () -> Void
    let onToggle: () -> Void
    let onCommandPalette: () -> Void
    /// The Host this window is working on, named at the top of the sidebar.
    var host: WarrenDesktopSidebarHostIdentity? = nil
    /// Whether the Host panel is open. The window root presents it, hanging
    /// from this row, like every other chrome surface. It offers this Host's
    /// own controls; other Hosts live at the sidebar's foot.
    var isHostPickerPresented: Bool = false
    /// Opens or closes the Host panel, or `nil` when it is not offered.
    var onToggleHostPicker: (() -> Void)? = nil
    /// Anchored Host panel content presented directly below the Warren button
    /// via `warrenMenuPanel`. When provided, this view owns the panel's
    /// presentation state so the popover always anchors to this button.
    var hostPanel: (() -> AnyView)? = nil
    /// Whether Public Access is serving this Host, for the globe beside the
    /// Host name.
    var isPublicAccessOn: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHostRowHovered = false
    @State private var isToggleHovered = false
    @State private var isLocalHostPanelPresented = false

    init(
        updateStatus: WarrenDesktopUpdateStatus,
        onUpdateAction: @escaping () -> Void,
        onToggle: @escaping () -> Void,
        onCommandPalette: @escaping () -> Void,
        host: WarrenDesktopSidebarHostIdentity? = nil,
        isHostPickerPresented: Bool = false,
        isPublicAccessOn: Bool = false,
        onToggleHostPicker: (() -> Void)? = nil,
        hostPanel: (() -> AnyView)? = nil
    ) {
        self.updateStatus = updateStatus
        self.onUpdateAction = onUpdateAction
        self.onToggle = onToggle
        self.onCommandPalette = onCommandPalette
        self.host = host
        self.isHostPickerPresented = isHostPickerPresented
        self.isPublicAccessOn = isPublicAccessOn
        self.onToggleHostPicker = onToggleHostPicker
        self.hostPanel = hostPanel
    }

    private var showsHostPanelActive: Bool {
        hostPanel != nil ? isLocalHostPanelPresented : isHostPickerPresented
    }

    private var canOpenHostPanel: Bool {
        hostPanel != nil || onToggleHostPicker != nil
    }

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        workspaceHeader
            .background(t3.sidebarBackground)
    }

    /// Single-row 40pt header matching T3 Code: traffic lights, sidebar close
    /// toggle, product/host title, and window drag region on one aligned strip.
    private var workspaceHeader: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let showsRemoteHost = host.map { !$0.isLocal && !$0.name.isEmpty } ?? false

        return HStack(spacing: 6) {
            WarrenDesktopTrafficLights()
                .fixedSize()

            Button(action: onToggle) {
                WarrenDesktopLucideGlyph(kind: .panelLeftClose, size: 14, lineWidth: 1.5)
                    .foregroundStyle(isToggleHovered ? t3.foreground : t3.iconIdle)
                    .frame(width: 28, height: 28)
                    .background(
                        isToggleHovered ? t3.rowHover : .clear,
                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                    )
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { isToggleHovered = $0 }
            .warrenTooltip("Toggle Sidebar (⌘B)")
            .accessibilityLabel("Toggle Sidebar")

            Button {
                if hostPanel != nil {
                    isLocalHostPanelPresented.toggle()
                } else {
                    onToggleHostPicker?()
                }
            } label: {
                HStack(spacing: 6) {
                    Text("Warren")
                        .font(WarrenTypography.ui(size: 14, weight: .medium))
                        .tracking(-0.2)
                        .foregroundStyle(t3.foreground)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    if showsRemoteHost, let host {
                        Text(host.name)
                            .font(WarrenTypography.ui(size: 13, weight: .regular))
                            .foregroundStyle(t3.secondaryLabel)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    } else if let host, !host.connectionState.isConnected {
                        Text(host.connectionLabel)
                            .font(WarrenTypography.ui(size: 12, weight: .regular))
                            .foregroundStyle(Self.toneColor(host.connectionTone, tokens: tokens))
                            .lineLimit(1)
                    }
                    if isPublicAccessOn {
                        publicAccessGlobe(tokens: tokens)
                    }
                }
                .padding(.horizontal, 4)
                .frame(height: 26, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(
                            showsHostPanelActive
                                ? t3.rowActive
                                : (isHostRowHovered && canOpenHostPanel ? t3.rowHover : .clear)
                        )
                )
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { isHostRowHovered = $0 }
            .warrenMenuPanel(
                isPresented: Binding(
                    get: { hostPanel != nil && isLocalHostPanelPresented },
                    set: { isLocalHostPanelPresented = $0 }
                ),
                width: WarrenDesktopMenuMetrics.hostPickerWidth,
                edge: .below
            ) {
                if let hostPanel {
                    hostPanel()
                }
            }
            .accessibilityLabel("Host \(host?.name ?? "")")
            .accessibilityValue(hostAccessibilityValue)
            .warrenSemanticElement(
                id: "sidebar.host",
                role: .button,
                label: "Host \(host?.name ?? "")",
                value: hostAccessibilityValue,
                isEnabled: canOpenHostPanel,
                isSelected: showsHostPanelActive,
                action: {
                    if hostPanel != nil {
                        if !isLocalHostPanelPresented { isLocalHostPanelPresented = true }
                    } else if !isHostPickerPresented {
                        onToggleHostPicker?()
                    }
                }
            )

            WarrenDesktopWindowDragRegion()
                .frame(minWidth: 0, maxWidth: .infinity)
                .accessibilityHidden(true)

            if WarrenBuildVariant.isBuild {
                ViewThatFits(in: .horizontal) {
                    buildMarker()
                    buildMarker(isCompact: true)
                    EmptyView()
                }
            }
        }
        .padding(.trailing, 8)
        .frame(height: WarrenDesktopSidebarMetrics.topBarHeight)
    }

    private var hostAccessibilityValue: String {
        let connection = host?.connectionLabel ?? ""
        guard isPublicAccessOn else { return connection }
        return connection.isEmpty ? "Public Access on" : "\(connection), Public Access on"
    }

    /// The Public Access indicator: a quiet globe with the green dot at its
    /// corner, shown only while Public Access is on.
    private func publicAccessGlobe(tokens: WarrenColorTokens) -> some View {
        WarrenDesktopLucideGlyph(kind: .globe, size: WarrenLayoutMetrics.chromeIconSize, lineWidth: 1.55)
            .foregroundStyle(tokens.treeQuietText)
            .overlay(alignment: .bottomTrailing) {
                Circle()
                    .fill(tokens.success)
                    .frame(width: 6, height: 6)
                    .padding(1)
                    .background(Circle().fill(tokens.workbenchCardFill))
                    .offset(x: 3, y: 3)
            }
            .padding(.leading, 4)
            .warrenTooltip("Public Access is on")
            .accessibilityLabel("Public Access on")
            .accessibilityHidden(true)
    }

    static func toneColor(_ tone: WarrenDesktopConnectionTone, tokens: WarrenColorTokens) -> Color {
        switch tone {
        case .success: tokens.success
        case .info: tokens.treeQuietText
        case .warning: tokens.warning
        case .destructive: tokens.destructive
        }
    }

    private func buildMarker(isCompact: Bool = false) -> some View {
        WarrenDesktopBuildBadge(
            updateStatus: .none,
            showsBuildMarker: true,
            isCompact: isCompact,
            onUpdateAction: onUpdateAction
        )
    }
}

/// What the sidebar's Host row says about the Host this window works on.
struct WarrenDesktopSidebarHostIdentity: Equatable {
    let name: String
    /// "This Mac", "Remote · Studio" and the like.
    let subtitle: String
    let isLocal: Bool
    let connectionState: WarrenDesktopConnectionState
    /// How the window reaches the Host (`127.0.0.1:8789`, an SSH alias),
    /// shown on the hover card only.
    var address: String? = nil

    var connectionLabel: String {
        WarrenDesktopConnectionPresentation(connectionState).label
    }

    /// The Host's hover card.
    var detailRows: [WarrenDesktopDetailCard.Row] {
        var rows: [WarrenDesktopDetailCard.Row] = [
            .init(label: "Host", value: name, style: .text),
            .init(label: "Where", value: isLocal ? "This Mac" : "Remote", style: .text),
        ]
        if let address = address?.trimmingCharacters(in: .whitespacesAndNewlines), !address.isEmpty {
            rows.append(.init(label: "Address", value: address))
        }
        rows.append(.init(label: "Status", value: connectionLabel, style: .text))
        return rows
    }

    var connectionTone: WarrenDesktopConnectionTone {
        WarrenDesktopConnectionPresentation(connectionState).tone
    }

    /// The row's title is the Host's own name, so the row names the machine
    /// rather than the connection. The endpoint's label moves to the subtitle
    /// when it says something the name does not. Its address never does: an
    /// `ip:port` under the name was noise, and the hover card carries it.
    static func names(
        hostName: String,
        endpointLabel: String?,
        endpointDetail: String?
    ) -> (name: String, detail: String?) {
        var host = hostName.trimmingCharacters(in: .whitespacesAndNewlines)
        if host.lowercased().hasSuffix(".local") {
            host = String(host.dropLast(".local".count))
        }
        let label = endpointLabel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !host.isEmpty else {
            return (label.isEmpty ? "This Mac" : label, nil)
        }
        let labelIsDistinct = !label.isEmpty
            && label.caseInsensitiveCompare(host) != .orderedSame
            && !["local", "remote"].contains(label.lowercased())
        return (host, labelIsDistinct ? label : nil)
    }

    /// The subtitle: where the Host is, then what it is, or how the
    /// connection is doing while it is not connected.
    static func subtitle(
        isLocal: Bool,
        detail: String?,
        connectionState: WarrenDesktopConnectionState
    ) -> String {
        let place = isLocal ? "This Mac" : "Remote"
        guard connectionState.isConnected else {
            return "\(place) · \(WarrenDesktopConnectionPresentation(connectionState).label)"
        }
        let trimmed = detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? place : "\(place) · \(trimmed)"
    }
}

/// The Host row's second line, split so only its detail can truncate. A
/// connection that is not up draws its state in the state's tone.
private struct HostSubtitleLine: View {
    let subtitle: String
    let color: Color
    var stateColor: Color? = nil

    private var parts: (place: String, detail: String?) {
        let pieces = subtitle.components(separatedBy: " · ")
        guard pieces.count > 1 else { return (subtitle, nil) }
        return (pieces[0], pieces.dropFirst().joined(separator: " · "))
    }

    var body: some View {
        let parts = parts
        HStack(spacing: 4) {
            Text(parts.place)
                .fixedSize(horizontal: true, vertical: false)
            if let detail = parts.detail {
                Text("·")
                    .opacity(0.7)
                    .fixedSize(horizontal: true, vertical: false)
                Text(detail)
                    .foregroundStyle(stateColor ?? color)
                    .truncationMode(.tail)
            }
        }
        .font(WarrenTypography.hostHeaderMeta)
        .foregroundStyle(color)
        .lineLimit(1)
    }
}
