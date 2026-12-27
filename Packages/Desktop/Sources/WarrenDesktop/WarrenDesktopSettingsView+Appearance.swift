import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

extension WarrenDesktopSettingsView {
    // MARK: - Appearance

    func appearanceSection(palette: WarrenSettingsPalette) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            WarrenSettingsGroup("Theme") {
                HStack(spacing: 12) {
                    ForEach(WarrenAppearanceMode.allCases, id: \.self) { mode in
                        AppearanceThemeCard(
                            mode: mode,
                            subtitle: Self.appearanceSublabel(mode),
                            isSelected: appearanceSelection.wrappedValue == mode,
                            palette: palette
                        ) {
                            appearanceSelection.wrappedValue = mode
                        }
                    }
                }
                .padding(14)
                .accessibilityIdentifier("settings.appearance.mode")

                WarrenSettingsRowDivider()

                WarrenSettingsToggleRow(
                    title: "Translucent Window",
                    description: reduceTransparency
                        ? "Locked while Reduce Transparency is on in macOS Accessibility settings."
                        : "Lets the desktop show through the window, including behind terminals.",
                    isOn: $liquidGlassEnabled,
                    isEnabled: !reduceTransparency,
                    accessibilityID: "settings.appearance.liquid-glass"
                )
            }

            WarrenSettingsGroup("Interface Font") {
                WarrenSettingsRow(
                    "Font",
                    description: "Geist is bundled with Warren. System follows macOS SF Pro. Custom lets you pick any font installed on this Mac."
                ) {
                    WarrenSettingsSegmented(
                        options: WarrenInterfaceFontPreset.allCases.map { ($0, $0.displayName) },
                        selection: interfaceFontPresetSelection,
                        accessibilityID: "settings.appearance.interface-font"
                    )
                }

                if interfaceFontPresetSelection.wrappedValue == .custom {
                    WarrenSettingsRowDivider()

                    WarrenSettingsRow("Font family") {
                        WarrenSettingsPicker(
                            label: "Interface font family",
                            value: interfaceFontCustomFamily.isEmpty ? "System (SF Pro)" : interfaceFontCustomFamily,
                            options: availableInterfaceFontFamilies.map { ($0, $0, nil) },
                            selection: interfaceFontCustomFamilySelection,
                            sourceNote: "Fonts installed on this Mac",
                            accessibilityID: "settings.appearance.interface-font-family"
                        )
                    }
                }

                WarrenSettingsRowDivider()

                VStack(alignment: .leading, spacing: 4) {
                    Text("Warren — Workspace & Agent Sessions")
                        .font(WarrenTypography.ui(size: 13.5, weight: .medium, preference: activeInterfaceFontPreference))
                        .foregroundStyle(palette.inkBody)
                    Text("The quick brown fox jumps over the lazy dog · 0123456789")
                        .font(WarrenTypography.ui(size: 12, weight: .regular, preference: activeInterfaceFontPreference).monospacedDigit())
                        .foregroundStyle(palette.meta)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("settings.appearance.interface-font-preview")
            }

            WarrenSettingsGroup("App Icon") {
                HStack(spacing: 14) {
                    ForEach(WarrenAppIconColorway.allCases, id: \.self) { colorway in
                        AppIconChoice(
                            colorway: colorway,
                            isSelected: appIconSelection.wrappedValue == colorway
                        ) {
                            appIconSelection.wrappedValue = colorway
                        }
                        .accessibilityIdentifier("settings.appearance.app-icon.\(colorway.rawValue)")
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)

                Text("Changes the icon in the Dock and app switcher while Warren is running. Finder keeps the Charcoal icon.")
                    .font(WarrenTypography.settingsMeta)
                    .foregroundStyle(palette.meta)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            }

            WarrenSettingsGroup("Sidebar") {
                WarrenSettingsToggleRow(
                    title: "Show Tasks",
                    description: "Keep Tasks above Projects in the sidebar.",
                    isOn: $showsTasks,
                    accessibilityID: "settings.appearance.show-tasks"
                )
            }

            WarrenSettingsGroup("Notifications") {
                WarrenSettingsToggleRow(
                    title: "Notify While in the Background",
                    description: "Send a macOS notification when an Agent stops for an approval or question.",
                    isOn: $agentAttentionAlertsEnabled,
                    accessibilityID: "settings.notifications.agent-attention-alerts"
                )
                WarrenSettingsRowDivider()
                WarrenSettingsToggleRow(
                    title: "Dock Badge for Waiting Sessions",
                    description: "Show how many Sessions on this Host are waiting on you.",
                    isOn: $agentAttentionDockBadgeEnabled,
                    accessibilityID: "settings.notifications.agent-attention-dock-badge"
                )
                WarrenSettingsRowDivider()
                WarrenSettingsToggleRow(
                    title: "Play Completion Sound",
                    description: "Play a subtle system sound when an Agent turn finishes in a background pane.",
                    isOn: $agentCompletionSoundEnabled,
                    accessibilityID: "settings.notifications.agent-completion-sound"
                )
            }
        }
    }

    static func appearanceSublabel(_ mode: WarrenAppearanceMode) -> String {
        switch mode {
        case .system: "Follows macOS"
        case .light: "Ember Paper"
        case .dark: "Ember"
        }
    }

    // MARK: - Splits

    func splitsSection(palette: WarrenSettingsPalette) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            WarrenSettingsGroup("Shortcuts") {
                let shortcuts: [(String, [String])] = [
                    ("Split Right", ["⌘", "D"]),
                    ("Split Below", ["⇧", "⌘", "D"]),
                    ("Close Pane", ["⌘", "W"]),
                    ("Maximize Pane", ["⇧", "⌘", "⏎"]),
                    ("Cycle Pane Focus", ["⌘", "]"]),
                ]
                ForEach(Array(shortcuts.enumerated()), id: \.offset) { index, item in
                    if index > 0 { WarrenSettingsRowDivider() }
                    WarrenSettingsRow(item.0) {
                        WarrenSettingsKeycaps(keys: item.1)
                    }
                }
            }

            WarrenSettingsGroup("Emacs chords") {
                WarrenSettingsToggleRow(
                    title: "C-x Split Chords",
                    description: "Adds C-x 2, C-x 3, C-x 0, C-x 1 and C-x o. While on, Warren takes C-x instead of the terminal. C-g cancels; C-x C-x sends a literal C-x.",
                    isOn: $splitChordsEnabled,
                    accessibilityID: "settings.splits.emacs-chords"
                )
            }
        }
    }

    // MARK: - Notifications

    func notificationsSection(palette: WarrenSettingsPalette) -> some View {
        VStack(alignment: .leading, spacing: 32) {
            WarrenSettingsGroup("Agent needs you") {
                WarrenSettingsToggleRow(
                    title: "Notify While Warren Is in the Background",
                    description: "A macOS notification when an Agent stops for an approval or a question. An approval can be allowed or rejected from the notification. Muting the notice center silences these too.",
                    isOn: $agentAttentionAlertsEnabled,
                    accessibilityID: "settings.notifications.agent-attention-alerts"
                )
                WarrenSettingsRowDivider()
                WarrenSettingsToggleRow(
                    title: "Count Waiting Sessions on the Dock Icon",
                    description: "The Dock badge shows how many Sessions on this Host are waiting on you.",
                    isOn: $agentAttentionDockBadgeEnabled,
                    accessibilityID: "settings.notifications.agent-attention-dock-badge"
                )
            }
            WarrenSettingsGroup("Agent completion") {
                WarrenSettingsToggleRow(
                    title: "Play Completion Sound",
                    description: "A short system sound when an Agent turn finishes in a background pane. The active window and aborted turns stay silent.",
                    isOn: $agentCompletionSoundEnabled,
                    accessibilityID: "settings.notifications.agent-completion-sound"
                )
            }
        }
    }

    // MARK: - Deep links

    func copySettingsDeepLink(for section: SettingsSection) {
        let publicAccess: WarrenDesktopPublicAccessPrefill?
        let relay: WarrenDesktopRelayPrefill?
        if section == .publicAccess {
            let publicHostname = publicAccessHostname.trimmingCharacters(in: .whitespacesAndNewlines)
            let pathPrefix = publicAccessPathPrefix.trimmingCharacters(in: .whitespacesAndNewlines)
            publicAccess = WarrenDesktopPublicAccessPrefill(
                publicHostname: publicHostname.isEmpty ? webStatus.publicHostname : publicHostname,
                pathPrefix: pathPrefix.isEmpty ? webStatus.pathPrefix : pathPrefix
            )
        } else {
            publicAccess = nil
        }

        if section == .relay {
            relay = relayPrefill ?? WarrenDesktopRelayPrefill(relayURL: relaySettings.relayURL)
        } else {
            relay = nil
        }

        guard let url = WarrenDesktopSettingsDeepLink(
            section: section,
            publicAccess: publicAccess,
            relay: relay
        ).url else { return }
        copyFeedback.copy(url.absoluteString, confirmingIn: Self.deepLinkCopySource(section))
    }

    static func deepLinkCopySource(_ section: SettingsSection) -> String {
        "settings.deeplink.\(section.rawValue)"
    }

    struct DeepLinkState: Equatable {
        let section: WarrenDesktopSettingsSection?
        let publicAccess: WarrenDesktopPublicAccessPrefill?
        let relay: WarrenDesktopRelayPrefill?
        let activation: Int
    }

    var deepLinkState: DeepLinkState {
        DeepLinkState(
            section: initialSettingsSection,
            publicAccess: publicAccessPrefill,
            relay: relayPrefill,
            activation: deepLinkActivation
        )
    }

    func applyDeepLinkState(_ state: DeepLinkState) {
        if let section = state.section {
            selectedSection = section
            updateAccessTab(for: section, relayPrefill: state.relay, publicAccessPrefill: state.publicAccess)
        }
        if let prefill = state.publicAccess {
            if let publicHostname = prefill.publicHostname {
                publicAccessHostname = publicHostname
            }
            if let pathPrefix = prefill.pathPrefix {
                publicAccessPathPrefix = pathPrefix
            }
        }

        if let prefill = state.relay {
            if let relayURL = prefill.relayURL { relayRegistrationURL = relayURL }
            if let enrollmentKey = prefill.enrollmentKey { relayEnrollmentKey = enrollmentKey }
        } else {
            seedRelayFields()
        }
    }

    func applyDeepLink(_ request: WarrenDesktopSettingsDeepLink) {
        applyDeepLinkState(
            DeepLinkState(
                section: request.section,
                publicAccess: request.publicAccess,
                relay: request.relay,
                activation: deepLinkActivation
            )
        )
    }

    private func updateAccessTab(
        for section: SettingsSection,
        relayPrefill: WarrenDesktopRelayPrefill?,
        publicAccessPrefill: WarrenDesktopPublicAccessPrefill?
    ) {
        if relayPrefill != nil || publicAccessPrefill != nil || section == .relay || section == .publicAccess {
            accessTab = .serverRelay
        } else if section == .lanPairing {
            accessTab = .lan
        }
    }

    func seedPublicAccessFields() {
        if publicAccessHostname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let publicHostname = webStatus.publicHostname,
           !publicHostname.isEmpty {
            publicAccessHostname = publicHostname
        }
        if publicAccessPathPrefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let pathPrefix = webStatus.pathPrefix,
           !pathPrefix.isEmpty {
            publicAccessPathPrefix = pathPrefix
        }
    }

    func clearPublicAccessFieldsIfReset() {
        guard !webStatus.publicAccessEnabled,
              !webStatus.publicAccessAuthenticated,
              webStatus.relayURL == nil,
              webStatus.relayHostID == nil,
              webStatus.routeID == nil else {
            return
        }
        publicAccessHostname = ""
        publicAccessPathPrefix = ""
    }

    // MARK: - Custom IDEs

    func addCustomIDE() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle, .executable]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Add"
        panel.message = "Choose an editor app bundle or executable"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let ide = WarrenDesktopCustomIDE(name: Self.displayName(for: url), path: url.path)
        customIDEs.append(ide)
        WarrenDesktopCustomIDEStore.save(customIDEs)
    }

    func removeCustomIDE(_ ide: WarrenDesktopCustomIDE) {
        customIDEs.removeAll { $0.id == ide.id }
        WarrenDesktopCustomIDEStore.save(customIDEs)
    }

    static func displayName(for url: URL) -> String {
        if let bundle = Bundle(url: url),
           let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
           !name.isEmpty {
            return name
        }
        return url.deletingPathExtension().lastPathComponent
    }

    static func probeInstalledIDEs() -> [InstalledIDE] {
        WarrenDesktopExternalIDE.supported.compactMap { ide in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: ide.bundleIdentifier) else {
                return nil
            }
            return InstalledIDE(
                id: ide.id.rawValue,
                name: ide.name,
                path: url.path,
                icon: WarrenDesktopExternalIDEIcon.normalized(
                    NSWorkspace.shared.icon(forFile: url.path),
                    opticalScale: WarrenDesktopExternalIDEIcon.opticalScale(for: ide.id.rawValue)
                )
            )
        }
    }
}
