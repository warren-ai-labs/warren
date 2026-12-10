import SwiftUI
import WarrenDesignSystem

/// Settings → Access: every way another device reaches this Host, grouped by
/// where that device is.
///
/// From anywhere there are two relays, and both can be on at once:
/// - Serverless relay: Bolthole, end-to-end encrypted, with an official relay
///   so it works with no setup. Recommended.
/// - Server relay: a Warren Relay the user runs. There is no official one; it
///   trades setup for steadier, lower-latency sessions. Its Public Web link
///   lives inside it because it only works through that Relay.
///
/// On this network, a PIN pairs an iPhone without any relay.
extension WarrenDesktopSettingsView {
    /// How to run your own Bolthole relay (Cloudflare Workers, a binary, or Docker).
    static let serverlessRelayDeployGuide = URL(string: "https://github.com/abcdlsj/bolthole/blob/main/docs/deploy.md")!
    /// How to run a Warren Relay service.
    static let serverRelayDeployGuide = URL(string: "https://github.com/warren-ai-labs/warren/blob/main/RelayService/README.md")!

    func accessSection(palette: WarrenSettingsPalette) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            accessStatusStrip(palette: palette)

            WarrenSettingsSegmented(
                options: AccessTab.allCases.map { ($0, $0.rawValue) },
                selection: $accessTab,
                accessibilityID: "settings.access.tabs"
            )

            switch accessTab {
            case .serverless:
                VStack(alignment: .leading, spacing: 20) {
                    accessHeading(
                        "Serverless relay",
                        tag: "Recommended",
                        detail: "End-to-end encrypted through a relay that cannot read your traffic. The official relay needs no setup.",
                        guide: Self.serverlessRelayDeployGuide,
                        guideLabel: "Run your own",
                        palette: palette
                    )
                    remoteAccessSection(palette: palette)
                }

            case .serverRelay:
                VStack(alignment: .leading, spacing: 20) {
                    accessHeading(
                        "Server relay",
                        detail: "A Relay you run on your own server for steadier sessions and lower latency.",
                        guide: Self.serverRelayDeployGuide,
                        guideLabel: "Deploy guide",
                        palette: palette
                    )
                    relaySection(palette: palette)

                    accessHeading(
                        "Public Web link",
                        detail: "Anyone with the link opens this Host's Web UI. Works through Server relay only.",
                        palette: palette
                    )
                    if relaySettings.isEnrolled {
                        publicAccessSection(palette: palette)
                    } else {
                        WarrenSettingsGroup {
                            WarrenSettingsEmptyRow(text: "Set up Server relay above to enable a Public Web link.")
                                .accessibilityIdentifier("settings.public-access.needs-relay")
                        }
                    }
                }

            case .lan:
                VStack(alignment: .leading, spacing: 20) {
                    accessHeading(
                        "Pair on this network",
                        detail: "Pair an iPhone on the same Wi‑Fi with a temporary PIN. No relay involved.",
                        palette: palette
                    )
                    lanPairingSection(palette: palette)
                }
            }
        }
    }

    /// Compact summary row showing which access paths are currently active.
    /// Clicking any pill jumps directly to that tab.
    func accessStatusStrip(palette: WarrenSettingsPalette) -> some View {
        HStack(spacing: 8) {
            accessStatusPill(
                tab: .serverless,
                title: "Serverless",
                status: remoteAccess.enabled ? "On" : "Off",
                isActive: remoteAccess.enabled,
                palette: palette
            )
            accessStatusPill(
                tab: .serverRelay,
                title: "Relay",
                status: relaySettings.isEnrolled ? (relaySettings.enabled ? "Connected" : "Paused") : "Off",
                isActive: relaySettings.isEnrolled && relaySettings.enabled,
                palette: palette
            )
            accessStatusPill(
                tab: .lan,
                title: "LAN PIN",
                status: lanPairingIsOpen(at: Date()) ? "Open" : "Closed",
                isActive: lanPairingIsOpen(at: Date()),
                palette: palette
            )
        }
    }

    func accessStatusPill(
        tab: AccessTab,
        title: String,
        status: String,
        isActive: Bool,
        palette: WarrenSettingsPalette
    ) -> some View {
        let isSelected = accessTab == tab
        return Button {
            accessTab = tab
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(isActive ? palette.success : palette.inkFaint.opacity(0.45))
                    .frame(width: 6, height: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(WarrenTypography.ui(size: 12, weight: .medium))
                        .foregroundStyle(isSelected ? palette.ink : palette.inkBody)
                    Text(status)
                        .font(WarrenTypography.ui(size: 11, weight: .regular))
                        .foregroundStyle(palette.meta)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? palette.selected : palette.box)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isSelected ? palette.controlSelectedBorder : palette.boxBorder, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title): \(status)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .warrenSemanticElement(
            id: "settings.access.tab.\(tab.rawValue)",
            role: .button,
            label: tab.rawValue,
            value: status,
            isSelected: isSelected,
            action: { accessTab = tab }
        )
    }

    func accessGroupLabel(_ title: String, palette: WarrenSettingsPalette) -> some View {
        Text(title.uppercased())
            .font(WarrenTypography.settingsNavigationLabel)
            .tracking(1.1)
            .foregroundStyle(palette.meta)
            .accessibilityAddTraits(.isHeader)
    }

    /// A block label inside the Access page. It matches a group title so the
    /// blocks read as one page rather than as several pages stapled together.
    func accessHeading(
        _ title: String,
        tag: String? = nil,
        detail: String,
        guide: URL? = nil,
        guideLabel: String = "",
        palette: WarrenSettingsPalette
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(WarrenTypography.settingsGroupTitle)
                        .foregroundStyle(palette.inkBody)
                    if let tag {
                        Text(tag)
                            .font(WarrenTypography.badge)
                            .foregroundStyle(palette.meta)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .overlay {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(palette.controlBorder, lineWidth: 1)
                            }
                    }
                }
                Text(detail)
                    .font(WarrenTypography.settingsMeta)
                    .foregroundStyle(palette.meta)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let guide {
                Link(destination: guide) {
                    HStack(spacing: 2) {
                        Text(guideLabel)
                        WarrenKubaiIcon(systemName: "arrow.up.right").font(.system(size: 9, weight: .semibold))
                    }
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.inkBody)
                }
                .warrenTooltip(guide.absoluteString)
                .accessibilityIdentifier("settings.access.guide.\(title)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .warrenSemanticElement(id: "settings.access.\(title)", role: .text, label: title)
    }
}
