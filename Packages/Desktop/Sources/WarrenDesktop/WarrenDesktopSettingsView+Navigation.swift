import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

extension WarrenDesktopSettingsView {
    // MARK: - Navigation

    func navigationPanel(palette: WarrenSettingsPalette) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let sidebarBg = t3.sidebarBackground
        let mutedText = t3.sidebarSecondaryLabel
        return VStack(alignment: .leading, spacing: 0) {
            // Minimal clearance for macOS window traffic lights while keeping the rail full-bleed.
            WarrenDesktopWindowDragRegion()
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .accessibilityHidden(true)

            searchField(palette: palette)
                .padding(.horizontal, 8)
                .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if isSearching {
                        if visibleSections.isEmpty {
                            VStack(spacing: 8) {
                                WarrenDesktopLucideGlyph(kind: .search, size: 18)
                                    .foregroundStyle(mutedText.opacity(0.6))
                                Text("No settings found")
                                    .font(WarrenTypography.ui(size: 12, weight: .regular))
                                    .foregroundStyle(mutedText)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                        } else {
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(visibleSections) { section in
                                    navigationItem(section, palette: palette)
                                }
                            }
                        }
                    } else {
                        ForEach(visibleNavGroups) { group in
                            sectionGroup(group: group, palette: palette)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 2)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if hostOptions.count > 1 && onSelectHost != nil {
                hostRow(palette: palette)
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
            }

            versionFooter(palette: palette)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(sidebarBg)
    }

    /// The running bundle's version at the foot of the navigation, so a
    /// screenshot of Settings says which build is being configured without
    /// opening About.
    func versionFooter(palette: WarrenSettingsPalette) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        return HStack(spacing: 4) {
            Text("Version")
                .foregroundStyle(t3.secondaryLabel.opacity(0.75))
            Text(Self.appVersion)
                .foregroundStyle(t3.secondaryLabel)
            Spacer(minLength: 0)
        }
        .font(WarrenTypography.ui(size: 11.5, weight: .regular))
        .lineLimit(1)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("settings.version")
        .warrenSemanticElement(
            id: "settings.version",
            role: .text,
            label: "Warren version \(Self.appVersion)"
        )
    }

    func searchField(palette: WarrenSettingsPalette) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let fg = t3.foreground
        let muted = t3.sidebarSecondaryLabel
        let kbdFill = t3.settledBadgeFill
        let idleFill = colorScheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.04)
        let focusFill = t3.rowActive
        return HStack(spacing: 8) {
            WarrenDesktopLucideGlyph(kind: .search, size: 14, lineWidth: 1.6)
                .foregroundStyle(muted.opacity(0.8))
                .accessibilityHidden(true)

            ZStack(alignment: .leading) {
                if searchQuery.isEmpty {
                    Text("Search")
                        .font(WarrenTypography.ui(size: 13, weight: .regular))
                        .foregroundStyle(muted)
                        .allowsHitTesting(false)
                }
                TextField("", text: $searchQuery)
                    .textFieldStyle(.plain)
                    .font(WarrenTypography.ui(size: 13, weight: .regular))
                    .foregroundStyle(fg)
                    .focused($searchFocused)
                    .accessibilityLabel("Search settings")
            }

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    WarrenDesktopLucideGlyph(kind: .x, size: 12, lineWidth: 1.8)
                        .foregroundStyle(muted)
                        .frame(width: 18, height: 18)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear settings search")
            } else {
                Text("/")
                    .font(WarrenTypography.ui(size: 11, weight: .medium))
                    .foregroundStyle(muted)
                    .frame(minWidth: 18, minHeight: 18)
                    .padding(.horizontal, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(kbdFill)
                    )
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(searchFocused ? focusFill : idleFill)
        }
        .overlay {
            if searchFocused {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(palette.controlBorder, lineWidth: 1)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { searchFocused = true }
    }

    var visibleNavGroups: [WarrenDesktopSettingsNavGroup] {
        let allowed = Set(visibleSections)
        return WarrenDesktopSettingsNavGroup.allGroups.compactMap { group in
            let filtered = group.sections.filter { allowed.contains($0) }
            guard !filtered.isEmpty else { return nil }
            return WarrenDesktopSettingsNavGroup(
                id: group.id,
                heading: group.heading,
                headingHidden: group.headingHidden,
                sections: filtered
            )
        }
    }

    func sectionGroup(
        group: WarrenDesktopSettingsNavGroup,
        palette: WarrenSettingsPalette
    ) -> some View {
        let headingColor = WarrenDesktopT3Theme(colorScheme: colorScheme).sidebarHeadingLabel
        return VStack(alignment: .leading, spacing: 2) {
            if !group.headingHidden {
                Text(group.heading)
                    .font(WarrenTypography.ui(size: 11, weight: .medium))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(headingColor)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 4)
            }
            VStack(alignment: .leading, spacing: 2) {
                ForEach(group.sections) { section in
                    navigationItem(section, palette: palette)
                }
            }
        }
    }

    @ViewBuilder
    func navigationItem(_ section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        if section == .lanPairing, lanPairing.enabled {
            // An open pairing window expires on a clock, not on a state
            // change, so its tile re-reads the time while it is open.
            TimelineView(.periodic(from: .now, by: 1)) { timeline in
                navigationItem(section, status: navigationStatus(for: section, at: timeline.date), palette: palette)
            }
        } else {
            navigationItem(section, status: navigationStatus(for: section), palette: palette)
        }
    }

    func navigationItem(
        _ section: SettingsSection,
        status: WarrenStatusTone?,
        palette: WarrenSettingsPalette
    ) -> some View {
        WarrenSettingsNavItem(
            section: section,
            status: status,
            isSelected: selectedSection == section,
            palette: palette,
            selectionNamespace: selectionNamespace,
            // A search flattens the two groups into one list of matches, so each
            // row has to say which scope it belongs to again.
            scopeLabel: isSearching ? (section.scope == .thisMac ? "This Mac" : currentHostLabel) : nil,
            onSelect: { selectedSection = section }
        )
    }

    var isSearching: Bool {
        !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The one status a page can carry on its navigation tile, as of `date`.
    func navigationStatus(for section: SettingsSection, at date: Date = Date()) -> WarrenStatusTone? {
        switch section {
        case .relay:
            guard relaySettings.isEnrolled else { return nil }
            return relaySettings.enabled ? .ok : .warning
        case .publicAccess:
            if webStatus.publicAccessBusy { return .busy }
            return webStatus.tunnelRunning || webStatus.publicAccessAuthenticated ? .ok : nil
        case .lanPairing:
            // The window closes on its own; the dot goes with it rather than
            // waiting for the next roster update to clear `enabled`.
            return lanPairingIsOpen(at: date) ? .warning : nil
        case .aiTitles:
            if openAITestStatus.isTesting { return .busy }
            if openAITestStatus.failure != nil { return .failed }
            return nil
        default:
            return nil
        }
    }

    var currentHostLabel: String {
        hostOptions.first { $0.id == selectedHostID }?.label ?? hostName
    }

    func hostRow(palette: WarrenSettingsPalette) -> some View {
        let headingColor = WarrenDesktopT3Theme(colorScheme: colorScheme).sidebarHeadingLabel
        let hasChoices = hostOptions.count > 1 && onSelectHost != nil
        // Sentence-case group heading matching T3 Code `SettingsSidebarNav`.
        let row = HStack(spacing: 6) {
            Text(currentHostLabel)
                .font(WarrenTypography.ui(size: 12, weight: .medium))
                .foregroundStyle(headingColor)
                .lineLimit(1)
                .truncationMode(.middle)
            connectionDot(hostOptions.first { $0.id == selectedHostID }?.probeState, palette: palette)
            Spacer(minLength: 6)
            if hasChoices {
                WarrenKubaiIcon(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(headingColor)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 20)
        .contentShape(Rectangle())

        return Group {
            if hasChoices {
                Button {
                    hostPickerPresented.toggle()
                } label: {
                    row
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings apply to")
                .accessibilityValue(currentHostLabel)
                .warrenMenuPanel(isPresented: $hostPickerPresented, width: WarrenDesktopMenuMetrics.hostPickerWidth) {
                    hostPickerPanel(palette: palette)
                }
            } else {
                row
            }
        }
    }

    func hostPickerPanel(palette: WarrenSettingsPalette) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(hostOptions) { option in
                Button {
                    onSelectHost?(option.id)
                    // A choice ends the menu, as in every other picker.
                    hostPickerPresented = false
                } label: {
                    HStack(spacing: WarrenDesktopMenuMetrics.checkSpacing) {
                        // The menu's leading check column, so the tiles and
                        // names line up whichever Host is current.
                        WarrenDesktopMenuCheckColumn(isChecked: option.id == selectedHostID)
                        // The Host's initial, in the quiet tier and in no box:
                        // the menu's own rows name a Host the same way.
                        Text(String(option.label.prefix(1)).lowercased())
                            .font(WarrenTypography.monoSmall.weight(.medium))
                            .foregroundStyle(palette.inkFaint)
                            .frame(width: 20, height: 20)
                            .overlay(alignment: .bottomTrailing) {
                                connectionDot(option.probeState, palette: palette)
                            }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.label)
                                .font(WarrenTypography.popoverItem)
                                .foregroundStyle(palette.inkBody)
                                .lineLimit(1)
                            if let detail = option.detail {
                                Text(detail)
                                    .font(WarrenTypography.popoverMeta)
                                    .foregroundStyle(palette.meta)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.leading, WarrenDesktopMenuMetrics.iconSpacing - WarrenDesktopMenuMetrics.checkSpacing)
                        Spacer(minLength: 8)
                    }
                    .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: option.detail == nil
                            ? WarrenDesktopMenuMetrics.rowHeight
                            : WarrenDesktopMenuMetrics.twoLineRowHeight,
                        alignment: .leading
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(WarrenDesktopMenuRowStyle())
                .accessibilityAddTraits(option.id == selectedHostID ? .isSelected : [])
            }
        }
    }

    @ViewBuilder
    func connectionDot(
        _ state: WarrenDesktopEndpointOption.ProbeState?,
        palette: WarrenSettingsPalette
    ) -> some View {
        switch state {
        case .reachable:
            dot(palette.success, ring: palette.card)
        case .failed:
            dot(palette.dangerText, ring: palette.card)
        case .checking:
            dot(palette.inkQuiet, ring: palette.card)
        case .unknown, .none:
            EmptyView()
        }
    }

    func dot(_ color: Color, ring: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .overlay { Circle().strokeBorder(ring, lineWidth: 1.5) }
            .accessibilityHidden(true)
    }

    // MARK: - Shared plumbing

    var orderedPresets: [WarrenDesktopSessionPreset] {
        WarrenDesktopSessionPreset.orderedPinned(by: presetOrder)
    }

    func presetVisibilityBinding(for preset: WarrenDesktopSessionPreset) -> Binding<Bool> {
        Binding(
            get: { !WarrenDesktopSessionPreset.normalizedHidden(hiddenPresets).contains(preset.id) },
            set: { visible in
                hiddenPresets = WarrenDesktopSessionPreset.settingVisibility(
                    of: preset.id,
                    visible: visible,
                    in: hiddenPresets
                )
            }
        )
    }

    var agentInterfaceSelection: Binding<WarrenAgentInterface> {
        Binding(
            get: { WarrenAgentInterface(storedValue: agentInterfaceRawValue) },
            set: { agentInterfaceRawValue = $0.rawValue }
        )
    }

    var appearanceSelection: Binding<WarrenAppearanceMode> {
        Binding(
            get: { WarrenAppearanceMode(storedValue: appearanceModeRawValue) },
            set: { mode in
                appearanceModeRawValue = mode.rawValue
                WarrenDesktopAppearance.apply(mode)
            }
        )
    }

    var appIconSelection: Binding<WarrenAppIconColorway> {
        Binding(
            get: { WarrenAppIconColorway(storedValue: appIconRawValue) },
            set: { colorway in
                appIconRawValue = colorway.rawValue
                WarrenDesktopDockIcon.apply(colorway)
            }
        )
    }

    var activeInterfaceFontPreference: WarrenInterfaceFontPreference {
        WarrenInterfaceFontPreference(
            preset: WarrenInterfaceFontPreset(storedValue: interfaceFontRawValue),
            customFamily: interfaceFontCustomFamily
        )
    }

    var interfaceFontPresetSelection: Binding<WarrenInterfaceFontPreset> {
        Binding(
            get: { WarrenInterfaceFontPreset(storedValue: interfaceFontRawValue) },
            set: { preset in
                interfaceFontRawValue = preset.rawValue
                if preset == .custom, interfaceFontCustomFamily.isEmpty,
                   let first = availableInterfaceFontFamilies.first {
                    interfaceFontCustomFamily = first
                }
                WarrenInterfaceFontStore.shared.update(
                    WarrenInterfaceFontPreference(preset: preset, customFamily: interfaceFontCustomFamily)
                )
            }
        )
    }

    var interfaceFontCustomFamilySelection: Binding<String> {
        Binding(
            get: { interfaceFontCustomFamily },
            set: { family in
                interfaceFontCustomFamily = family
                WarrenInterfaceFontStore.shared.update(
                    WarrenInterfaceFontPreference(
                        preset: WarrenInterfaceFontPreset(storedValue: interfaceFontRawValue),
                        customFamily: family
                    )
                )
            }
        )
    }

    var availableInterfaceFontFamilies: [String] {
        Self.cachedInterfaceFontFamilies
    }

    private static let cachedInterfaceFontFamilies: [String] = {
        NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }()

    var normalizedFont: TerminalFontPreference {
        TerminalFontPreference(family: fontFamily, size: fontSize)
    }

    var renderedTitle: String {
        TerminalDisplayTitleTemplate(rawValue: titleTemplate).render(.init(
            session: "Claude", command: "claude", directory: "/Users/me/Workspace/warren",
            workspace: "warren", branch: "main", host: "MacBook Pro", user: "me", os: "macOS"
        ))
    }

    /// The title line under a pane's header, shown in the Terminal preview bar.
    var preview: String {
        renderedTitle
    }

    /// Every installed family opened as an `NSFont` to test its pitch. Done
    /// once per launch: as a computed property it ran on every render of the
    /// Terminal page, which is the page Settings opens on.
    @MainActor static let installedMonospacedFamilies: [String] = {
        NSFontManager.shared.availableFontFamilies.filter { family in
            guard let font = NSFont(name: family, size: 12) else { return false }
            return font.isFixedPitch
        }
        .sorted()
    }()

    var monospacedFamilies: [String] {
        var result = Self.installedMonospacedFamilies
        if !result.contains(fontFamily) {
            result.insert(fontFamily, at: 0)
        }
        return result
    }

}
