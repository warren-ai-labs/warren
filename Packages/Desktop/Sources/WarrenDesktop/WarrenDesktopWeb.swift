import SwiftUI
import Foundation
import WarrenDesignSystem

/// Stable user-facing terminology for the Relay-owned public route.
public enum WarrenPublicAccessCopy {
    public static let title = "Public Access"
    public static let relayURL = "Relay URL"
    public static let publicHostname = "Public hostname"
    public static let pathPrefix = "Path prefix"
    public static let publicEndpoint = "Public URL"
    public static let resetLocalSetup = "Reset local route"
}

/// The non-secret Relay enrollment metadata reported by a Host daemon.
///
/// The daemon token remains in the Host credential store and is never part of
/// this projection. `relayPublicKey` is a pinned public signing key reported by
/// the daemon for diagnostics and route trust decisions.
public struct WarrenDesktopRelaySettings: Hashable, Sendable {
    public var enabled: Bool
    public var relayURL: String
    public var hostID: String
    public var routeID: String
    public var relayKeyID: String
    public var relayPublicKey: String
    public var lastError: String

    public init(
        enabled: Bool = false,
        relayURL: String = "",
        hostID: String = "",
        routeID: String = "",
        relayKeyID: String = "",
        relayPublicKey: String = "",
        lastError: String = ""
    ) {
        self.enabled = enabled
        self.relayURL = relayURL
        self.hostID = hostID
        self.routeID = routeID
        self.relayKeyID = relayKeyID
        self.relayPublicKey = relayPublicKey
        self.lastError = lastError
    }

    public var isEnrolled: Bool {
        !relayURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !hostID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// A safe client-facing Relay invite produced by the local Host daemon. The
/// URL contains no Host ID or access capability; those are resolved by Relay
/// only after the recipient opens the invite.
public struct WarrenDesktopRelayInvite: Hashable, Sendable {
    public let url: URL
    public let expiresAt: Date?
    public let expiresIn: Int

    public init(url: URL, expiresAt: Date? = nil, expiresIn: Int = 0) {
        self.url = url
        self.expiresAt = expiresAt
        self.expiresIn = expiresIn
    }
}

/// The short-lived LAN pairing window exposed by the selected Host daemon.
/// The PIN is intentionally held only in memory by the Desktop settings UI;
/// the daemon expires it automatically and persists only issued token hashes.
public struct WarrenDesktopLANPairing: Hashable, Sendable {
    public var enabled: Bool
    public var pin: String
    public var expiresAt: Date?
    public var expiresIn: Int

    public init(
        enabled: Bool = false,
        pin: String = "",
        expiresAt: Date? = nil,
        expiresIn: Int = 0
    ) {
        self.enabled = enabled
        self.pin = pin
        self.expiresAt = expiresAt
        self.expiresIn = expiresIn
    }
}

public struct WarrenDesktopWebStatus: Hashable, Sendable {
    public var isRunning: Bool
    public var localURL: URL?
    /// The same Web UI reachable from devices on the local network.
    public var lanURL: URL?
    public var secureURL: URL?
    /// Relay origin used for the public route.
    public var relayURL: URL?
    /// Relay Host identity and route metadata.
    public var relayHostID: String?
    public var routeID: String?
    public var publicHostname: String?
    public var pathPrefix: String?
    public var authMode: String?
    /// The persisted user intent reported by the headless daemon. This is
    /// distinct from `canControl`, which only gates the Desktop controls.
    public var publicAccessEnabled: Bool
    /// True after Warren has authenticated to Relay and read the route.
    public var publicAccessAuthenticated: Bool
    public var canControl: Bool
    /// True while Relay reports an enabled public route. Independent of
    /// `isRunning`, which only reflects local Web reachability.
    public var tunnelRunning: Bool
    public var publicAccessBusy: Bool
    public var publicAccessError: String?

    public init(
        isRunning: Bool = false,
        localURL: URL? = nil,
        lanURL: URL? = nil,
        secureURL: URL? = nil,
        canControl: Bool = true,
        tunnelRunning: Bool = false,
        relayURL: URL? = nil,
        relayHostID: String? = nil,
        routeID: String? = nil,
        publicHostname: String? = nil,
        pathPrefix: String? = nil,
        authMode: String? = nil,
        publicAccessEnabled: Bool = false,
        publicAccessAuthenticated: Bool = false,
        publicAccessBusy: Bool = false,
        publicAccessError: String? = nil
    ) {
        self.isRunning = isRunning
        self.localURL = localURL
        self.lanURL = lanURL
        self.secureURL = secureURL
        self.relayURL = relayURL
        self.relayHostID = relayHostID
        self.routeID = routeID
        self.publicHostname = publicHostname
        self.pathPrefix = pathPrefix
        self.authMode = authMode
        self.publicAccessEnabled = publicAccessEnabled
        self.publicAccessAuthenticated = publicAccessAuthenticated
        self.canControl = canControl
        self.tunnelRunning = tunnelRunning
        self.publicAccessBusy = publicAccessBusy
        self.publicAccessError = publicAccessError
    }
}

enum WarrenDesktopWebAddressKind: String, Hashable, Sendable {
    case local
    case lan
    case publicAccess

    var title: String {
        switch self {
        case .local: "Local"
        case .lan: "LAN"
        case .publicAccess: WarrenPublicAccessCopy.publicEndpoint
        }
    }

    var accessibilityTitle: String {
        switch self {
        case .local: "Local Web"
        case .lan: "LAN Web"
        case .publicAccess: WarrenPublicAccessCopy.publicEndpoint
        }
    }

    var canOpenInBrowser: Bool {
        self == .local || self == .publicAccess
    }
}

struct WarrenDesktopWebAddress: Identifiable, Hashable, Sendable {
    let kind: WarrenDesktopWebAddressKind
    let url: URL

    var id: String {
        "\(kind.rawValue):\(url.absoluteString)"
    }
}

/// Keeps link selection separate from the SwiftUI layout so every reported
/// address remains visible and duplicate local/LAN links do not waste space.
enum WarrenDesktopWebAddressPresentation {
    static func addresses(
        for status: WarrenDesktopWebStatus,
        includeLocalURL: Bool = true
    ) -> [WarrenDesktopWebAddress] {
        var addresses: [WarrenDesktopWebAddress] = []

        if includeLocalURL {
            append(.local, url: status.localURL, to: &addresses)
        }
        append(.lan, url: status.lanURL, to: &addresses)
        append(.publicAccess, url: status.secureURL, to: &addresses)

        return addresses
    }

    private static func append(
        _ kind: WarrenDesktopWebAddressKind,
        url: URL?,
        to addresses: inout [WarrenDesktopWebAddress]
    ) {
        guard let url, !addresses.contains(where: { $0.url == url }) else { return }
        addresses.append(.init(kind: kind, url: url))
    }
}

public struct WarrenDesktopWebPanel: View {
    public let status: WarrenDesktopWebStatus
    public let canControl: Bool
    public let canCopyLocalWebURL: Bool
    public let onStart: () -> Void
    /// Opens the canonical Public Access setup page in Settings.
    public let onOpenSettings: (() -> Void)?
    public let onStop: () -> Void
    public let onOpenURL: (URL) -> Void
    public let onCopyURL: (URL) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    public init(
        status: WarrenDesktopWebStatus,
        canControl: Bool = true,
        canCopyLocalWebURL: Bool = true,
        onStart: @escaping () -> Void,
        onOpenSettings: (() -> Void)? = nil,
        onStop: @escaping () -> Void,
        onOpenURL: @escaping (URL) -> Void,
        onCopyURL: @escaping (URL) -> Void
    ) {
        self.status = status
        self.canControl = canControl
        self.canCopyLocalWebURL = canCopyLocalWebURL
        self.onStart = onStart
        self.onOpenSettings = onOpenSettings
        self.onStop = onStop
        self.onOpenURL = onOpenURL
        self.onCopyURL = onCopyURL
    }

    private typealias Metrics = WarrenDesktopMenuMetrics

    /// The Host panel's Public Access page. The outer surface owns the
    /// title, back affordance and elevation, so the panel draws only its
    /// addresses and the Public Access row, with no second border or title.
    public var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let addresses = presentedAddresses
        VStack(alignment: .leading, spacing: 0) {
            header(tokens: tokens, palette: palette)
            panelContent(addresses: addresses, tokens: tokens, palette: palette)
        }
    }

    /// Names what the rows below are, with the Web server's state beside it,
    /// so the state is never a lone word at the edge of an empty row.
    private func header(
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let dotColor = status.isRunning ? tokens.success : palette.meta.opacity(0.6)
        return WarrenDesktopMenuGroupHeader(title: "Web addresses") {
            HStack(spacing: 4) {
                Circle()
                    .fill(dotColor)
                    .frame(width: 6, height: 6)
                Text(status.isRunning ? "Running" : "Stopped")
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(status.isRunning ? tokens.success : palette.meta)
            }
            .padding(.trailing, Metrics.rowHorizontalPadding - 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(status.isRunning ? "Web is running" : "Web is stopped")
        }
    }

    @ViewBuilder
    private func panelContent(
        addresses: [WarrenDesktopWebAddress],
        tokens: WarrenColorTokens,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        if addresses.isEmpty {
            unavailableContent(palette: palette)
        } else {
            content(addresses: addresses, tokens: tokens)
        }
    }

    private var presentedAddresses: [WarrenDesktopWebAddress] {
        WarrenDesktopWebAddressPresentation.addresses(
            for: status,
            includeLocalURL: canCopyLocalWebURL
        )
    }

    private func content(
        addresses: [WarrenDesktopWebAddress],
        tokens: WarrenColorTokens
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(addresses) { address in
                    WarrenDesktopWebAddressRow(
                        address: address,
                        onOpen: address.kind.canOpenInBrowser
                            ? { onOpenURL(address.url) }
                            : nil,
                        onCopy: onCopyURL
                    )
                }
            }

            WarrenDesktopMenuDivider()

            // One row: its button already opens Settings when Public Access
            // is not set up, so no separate setup hint repeats it.
            WarrenDesktopWebPublicAccessRow(
                isActive: status.secureURL != nil,
                isAuthenticated: status.publicAccessAuthenticated,
                isEnabled: canControl && status.canControl && !status.publicAccessBusy,
                isBusy: status.publicAccessBusy,
                hasError: status.publicAccessError != nil,
                onStart: {
                    if status.publicAccessAuthenticated {
                        onStart()
                    } else if let onOpenSettings {
                        onOpenSettings()
                    }
                },
                onStop: onStop
            )

            if let error = status.publicAccessError, !error.isEmpty {
                Text(error)
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(tokens.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Metrics.rowHorizontalPadding)
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                    .accessibilityLabel("Public Access error: \(error)")
            }
        }
    }

    private func unavailableContent(palette: WarrenDesktopMenuPalette) -> some View {
        HStack(alignment: .top, spacing: Metrics.iconSpacing) {
            WarrenKubaiIcon(systemName: "globe.badge.xmark")
                .font(WarrenTypography.popoverGlyph)
                .foregroundStyle(palette.icon)
                .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Web is unavailable")
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(palette.rowText)
                Text("Connect to a local Web endpoint to get a link.")
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Web is unavailable. Connect to a local Web endpoint to get a link.")
    }
}

private struct WarrenDesktopWebAddressRow: View {
    let address: WarrenDesktopWebAddress
    let onOpen: (() -> Void)?
    let onCopy: (URL) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private typealias Metrics = WarrenDesktopMenuMetrics

    var body: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let displayURL = address.kind == .publicAccess
            ? endpointWithoutFragment(address.url)
            : address.url
        let shape = RoundedRectangle(cornerRadius: Metrics.rowRadius, style: .continuous)
        HStack(spacing: Metrics.iconSpacing) {
            VStack(alignment: .leading, spacing: 1) {
                Text(address.kind.title)
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta.opacity(0.85))
                Text(displayURL.absoluteString)
                    .font(WarrenTypography.monoSmall)
                    .foregroundStyle(isHovered ? palette.rowHoverText : palette.rowText.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 4)
            HStack(spacing: 2) {
                if let onOpen {
                    WarrenDesktopMenuInlineButton(
                        systemImage: "arrow.up.right.square",
                        label: "Open \(address.kind.accessibilityTitle) address",
                        action: onOpen
                    )
                }
                WarrenDesktopMenuInlineButton(
                    systemImage: "doc.on.doc",
                    label: "Copy \(address.kind.accessibilityTitle) address",
                    action: { onCopy(displayURL) }
                )
            }
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading)
        .background(shape.fill(isHovered ? palette.hoverFill : .clear))
        .contentShape(shape)
        .animation(WarrenMotion.animation(.feedback, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(address.kind.accessibilityTitle) address: \(displayURL.absoluteString)")
    }

    private func endpointWithoutFragment(_ url: URL) -> URL {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        components.fragment = nil
        return components.url ?? url
    }
}

private struct WarrenDesktopWebPublicAccessRow: View {
    let isActive: Bool
    let isAuthenticated: Bool
    let isEnabled: Bool
    let isBusy: Bool
    let hasError: Bool
    let onStart: () -> Void
    let onStop: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    private typealias Metrics = WarrenDesktopMenuMetrics

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        HStack(spacing: Metrics.iconSpacing) {
            WarrenKubaiIcon(systemName: "globe")
                .font(WarrenTypography.popoverGlyph)
                .foregroundStyle(isActive ? tokens.success : palette.icon)
                .frame(width: Metrics.glyphSlot, height: Metrics.glyphSlot)
                .accessibilityHidden(true)
            // The button's title already says the state (Start, Disable,
            // Working…), and the globe takes the success colour while it is on,
            // so no separate On/Off label competes with it for the row.
            Text(WarrenPublicAccessCopy.title)
                .font(WarrenTypography.popoverItem)
                .foregroundStyle(palette.rowText)
                .lineLimit(1)
            Spacer(minLength: WarrenSpacing.small)
            WarrenDesktopWebCommandButton(
                title: isBusy
                    ? "Working…"
                    : (hasError && !isActive
                        ? "Retry"
                        : (isActive ? "Disable" : (isAuthenticated ? "Start" : "Configure"))),
                isEnabled: isEnabled,
                isEmphasized: isActive,
                accessibilityLabel: isActive
                    ? "Disable Public Access"
                    : (isAuthenticated
                        ? (hasError ? "Retry Public Access" : "Start Public Access")
                        : (hasError ? "Retry Public Access" : "Configure Public Access"))
            ) {
                if isActive {
                    onStop()
                } else {
                    onStart()
                }
            }
        }
        .padding(.horizontal, Metrics.rowHorizontalPadding)
        .frame(maxWidth: .infinity, minHeight: Metrics.rowHeight, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(WarrenPublicAccessCopy.title)
        .accessibilityValue(isBusy ? "Working" : (isActive ? "On" : "Off"))
    }
}

/// Compact text action used for the one stateful control in the Web panel.
private struct WarrenDesktopWebCommandButton: View {
    let title: String
    var isEnabled = true
    var isEmphasized = false
    let accessibilityLabel: String
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @State private var isHovered = false

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        Button(action: action) {
            Text(title)
                .font(WarrenTypography.popoverMeta.weight(.medium))
                .foregroundStyle(
                    isEmphasized
                        ? tokens.info
                        : (isHovered ? palette.rowHoverText : palette.meta)
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(
                    isHovered ? palette.pressFill : .clear,
                    in: RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .onHover { isHovered = $0 }
        .accessibilityLabel(accessibilityLabel)
    }
}
