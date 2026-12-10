import AppKit
import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

enum WarrenDesktopPresetLaunchFeedback {
    static func isDisabled(
        hasScope: Bool,
        isBusy: Bool,
        isPending: Bool
    ) -> Bool {
        !hasScope || isBusy || isPending
    }

    static func label(isPending: Bool) -> String {
        isPending ? "Starting…" : "Ready"
    }
}

/// The command launchers behind the top bar's "+" button.
///
/// They used to be a bar of their own under the tabs. They now live in the
/// "+" menu so the chrome above the terminal is one row. Warren keeps its
/// executable built-ins in one catalog; custom commands continue through the
/// full session creator. Every row emits a typed intent and creates a real
/// Host-owned session.
struct WarrenDesktopPresetBar: View {
    let workspace: Workspace?
    let isBusy: Bool
    /// Whether this endpoint can show the page a browser Session owns. A remote
    /// Host runs its Chromium on its own machine, so launching one from here
    /// would create a Session with nothing to look at.
    let canUseEmbeddedBrowser: Bool
    let onLaunch: (TerminalSessionLaunchRequest) -> Void

    /// Closes the "+" menu once a launch is on its way.
    var onDismiss: () -> Void = {}
    /// Opens Settings at the launch commands. Nil leaves the footer out.
    var onCustomize: (() -> Void)? = nil
    /// The Agent Session a handoff would start from. Nil leaves the Handoff
    /// row out.
    var handoffSource: TerminalSessionID? = nil
    /// The source Agent's name, for "Written by Claude".
    var handoffSourceName = "the agent"
    var loadHandoffStatus: @MainActor (TerminalSessionID) async -> WarrenDesktopHandoffStatus? = { _ in nil }
    var onHandoff: (TerminalSessionLaunchRequest, WarrenDesktopHandoffMode) -> Void = { _, _ in }
    /// Copies the brief the chosen mode writes instead of starting a Session
    /// from it, for a person who wants to create one from the text themselves.
    var onCopyHandoff: (WarrenDesktopHandoffMode) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focusedPresetID: String?
    @State private var pendingPresetID: String?
    /// The ACP-capable preset whose inline Terminal/Chat choice is open.
    @State private var choosingPresetID: String?
    /// The row under the pointer, which shows its quick Terminal/Chat pair.
    @State private var hoveredPresetID: String?
    @State private var choosingHandoff = false
    @State private var handoffStatus: WarrenDesktopHandoffStatus?
    /// The brief the person picked; nil follows the cache.
    @State private var handoffModeChoice: WarrenDesktopHandoffMode?
    @AppStorage(WarrenPreferenceKey.presetCommandShell)
    private var shellCommand = ""
    @AppStorage(WarrenPreferenceKey.presetCommandClaude)
    private var claudeCommand = "claude"
    @AppStorage(WarrenPreferenceKey.presetCommandCodex)
    private var codexCommand = "codex --dangerously-bypass-hook-trust"
    @AppStorage(WarrenPreferenceKey.presetCommandOpenCode)
    private var opencodeCommand = "opencode"
    @AppStorage(WarrenPreferenceKey.presetCommandPi)
    private var piCommand = "pi"
    @AppStorage(WarrenPreferenceKey.presetCommandQoder)
    private var qoderCommand = "qoder"
    @AppStorage(WarrenPreferenceKey.presetCommandAntigravity)
    private var antigravityCommand = "agy"
    @AppStorage(WarrenPreferenceKey.presetCommandTrae)
    private var traeCommand = "trae-cli interactive"
    @AppStorage(WarrenPreferenceKey.sessionPresetOrder)
    private var presetOrder = WarrenDesktopSessionPreset.defaultOrderRawValue
    @AppStorage(WarrenPreferenceKey.hiddenSessionPresets)
    private var hiddenPresets = WarrenDesktopSessionPreset.defaultHiddenRawValue
    @AppStorage(WarrenPreferenceKey.agentInterface)
    private var agentInterfaceRawValue = WarrenAgentInterface.defaultValue.rawValue

    var body: some View {
        let palette = WarrenDesktopMenuPalette.resolved(for: colorScheme)
        let presets = WarrenDesktopSessionPreset.orderedLaunchable(
            by: presetOrder,
            hidden: hiddenPresets,
            embeddedBrowser: canUseEmbeddedBrowser
        )
        ZStack(alignment: .topLeading) {
            if choosingHandoff, let handoffSource {
                handoffPage(presets.filter(\.isAI), source: handoffSource, palette: palette)
                    .transition(
                        WarrenDesktopPopMotion.pageTransition(isForward: true, reduceMotion: reduceMotion)
                    )
            } else if let choosingPresetID,
               let preset = presets.first(where: { $0.id == choosingPresetID }) {
                interfaceChoice(for: preset, palette: palette)
                    .transition(
                        WarrenDesktopPopMotion.pageTransition(isForward: true, reduceMotion: reduceMotion)
                    )
                    .id(choosingPresetID)
            } else {
                presetList(presets, palette: palette)
                    .transition(
                        WarrenDesktopPopMotion.pageTransition(isForward: false, reduceMotion: reduceMotion)
                    )
            }
        }
        .onChange(of: isBusy) { busy in
            if !busy { pendingPresetID = nil }
        }
        .onChange(of: workspace?.id) { _ in
            pendingPresetID = nil
            choosingPresetID = nil
            choosingHandoff = false
        }
        .task(id: handoffSource) {
            handoffStatus = nil
            handoffModeChoice = nil
            guard let handoffSource else { return }
            handoffStatus = await loadHandoffStatus(handoffSource)
        }
        .onChange(of: agentInterfaceRawValue) { _ in
            choosingPresetID = nil
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Command presets")
        // Named so tests and probes can find the menu once "+" opens it.
        .warrenSemanticElement(
            id: "preset-bar",
            role: .group,
            label: "Command presets"
        )
    }

    /// The menu's first page, in three groups: the plain launchers (Shell),
    /// the Agents, and anything else (Browser). The header names where the
    /// Session will land, so the menu never launches into a surprise.
    @ViewBuilder
    private func presetList(
        _ presets: [WarrenDesktopSessionPreset],
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let groups = Self.groups(presets)
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopMenuGroupHeader(title: "New session") {
                scopeAccessory(palette: palette)
            }

            if handoffSource != nil {
                handoffRow(palette: palette)
                WarrenDesktopMenuDivider()
            }

            ForEach(Array(groups.enumerated()), id: \.offset) { index, group in
                if index > 0 {
                    WarrenDesktopMenuDivider()
                }
                if let title = group.title {
                    WarrenDesktopMenuGroupHeader(title: title)
                }
                ForEach(group.presets) { preset in
                    presetButton(preset, tokens: palette)
                }
            }

            if let onCustomize {
                WarrenDesktopMenuDivider()
                customizeRow(onCustomize, palette: palette)
            }
        }
    }

    /// Where the Session lands, or that it is on its way.
    @ViewBuilder
    private func scopeAccessory(palette: WarrenDesktopMenuPalette) -> some View {
        if isBusy && pendingPresetID == nil {
            HStack(spacing: 4) {
                WarrenLoadingIndicator(size: 11, accessibilityLabel: "Starting session")
                Text("Starting…")
            }
            .font(WarrenTypography.popoverMeta)
            .foregroundStyle(palette.meta)
            .padding(.trailing, WarrenDesktopMenuMetrics.rowHorizontalPadding - 2)
        } else if let workspace {
            HStack(spacing: 4) {
                WarrenKubaiIcon(systemName: "folder")
                    .font(.system(size: 9.5, weight: .medium))
                Text(workspace.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .font(WarrenTypography.popoverMeta)
            .foregroundStyle(palette.meta)
            .frame(maxWidth: 140, alignment: .trailing)
            .padding(.trailing, WarrenDesktopMenuMetrics.rowHorizontalPadding - 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("In \(workspace.name)")
        }
    }

    struct PresetGroup {
        let title: String?
        let presets: [WarrenDesktopSessionPreset]
    }

    /// Splits the ordered presets into the menu's groups, keeping the
    /// person's order inside each one and dropping a group that ends up
    /// empty.
    static func groups(_ presets: [WarrenDesktopSessionPreset]) -> [PresetGroup] {
        let agents = presets.filter(\.isAI)
        let browsers = presets.filter { $0.request.kind == .browser }
        let launchers = presets.filter { !$0.isAI && $0.request.kind != .browser }
        return [
            PresetGroup(title: nil, presets: launchers),
            PresetGroup(title: "Agents", presets: agents),
            PresetGroup(title: nil, presets: browsers),
        ]
        .filter { !$0.presets.isEmpty }
    }

    /// The way to the commands behind each row, in the quiet add-row style
    /// the Host panels use.
    private func customizeRow(
        _ onCustomize: @escaping () -> Void,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let action: () -> Void = {
            onDismiss()
            onCustomize()
        }
        return Button(action: action) {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "slider.horizontal.3")
                    .font(.system(size: 12, weight: .regular))
                    .frame(width: WarrenDesktopMenuMetrics.glyphSlot, height: WarrenDesktopMenuMetrics.glyphSlot)
                Text("Launch commands…")
                    .font(WarrenTypography.popoverItem)
                Spacer(minLength: 0)
            }
            .foregroundStyle(palette.addText)
            .padding(.horizontal, Self.rowHorizontalInset)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .accessibilityLabel("Edit launch commands")
        .warrenSemanticElement(
            id: "preset.customize",
            role: .button,
            label: "Edit launch commands",
            action: action
        )
    }

    private var isLaunchDisabled: Bool {
        WarrenDesktopPresetLaunchFeedback.isDisabled(
            hasScope: workspace != nil,
            isBusy: isBusy,
            isPending: pendingPresetID != nil
        )
    }

    static let menuWidth: CGFloat = 248
    static let rowHeight: CGFloat = WarrenDesktopMenuMetrics.rowHeight
    static let rowHorizontalInset: CGFloat = WarrenDesktopMenuMetrics.rowHorizontalPadding

    /// The key the app menu binds to a preset: "New Session" (⌘T) starts
    /// the default Shell.
    static func shortcut(for preset: WarrenDesktopSessionPreset) -> String? {
        preset.id == "shell" ? "⌘T" : nil
    }

    private func presetButton(
        _ preset: WarrenDesktopSessionPreset,
        tokens palette: WarrenDesktopMenuPalette
    ) -> some View {
        let isPending = pendingPresetID == preset.id
        let isHot = hoveredPresetID == preset.id && !isLaunchDisabled
        let showsQuickChoice = preset.supportsConversation && isHot
        return Button {
            press(preset)
        } label: {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                // The same app icon the Session will wear in the tree and on
                // its Tab.
                // A starting row trades it for the spinner, as the menu spec
                // draws a loading row.
                if isPending {
                    WarrenLoadingIndicator(size: 12, accessibilityLabel: "Starting \(preset.title)")
                        .frame(width: WarrenDesktopMenuMetrics.glyphSlot, height: WarrenDesktopMenuMetrics.glyphSlot)
                } else {
                    WarrenDesktopSessionKindBadge(kind: preset.request.kind, size: WarrenDesktopMenuMetrics.iconSize)
                        .frame(width: WarrenDesktopMenuMetrics.glyphSlot, height: WarrenDesktopMenuMetrics.glyphSlot)
                }

                Text(preset.presetBarTitle)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                    .lineLimit(1)

                Spacer(minLength: 0)

                if isPending {
                    EmptyView()
                } else if showsQuickChoice {
                    // The quick pair overlays this end of the row; keep its
                    // width so the title does not run under it.
                    Color.clear
                        .frame(width: WarrenDesktopMenuMetrics.actionSize * 2 + 2, height: 1)
                } else if let shortcut = Self.shortcut(for: preset) {
                    WarrenDesktopMenuKeycaps(keys: shortcut)
                } else if preset.supportsConversation, interface == .ask {
                    // "Ask each time" opens a second page for these.
                    WarrenDesktopMenuChevron()
                }
            }
            .padding(.horizontal, Self.rowHorizontalInset)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .focused($focusedPresetID, equals: preset.id)
        .disabled(isLaunchDisabled)
        .overlay(alignment: .trailing) {
            if showsQuickChoice && !isPending {
                quickChoice(for: preset)
                    .padding(.trailing, Self.rowHorizontalInset - 4)
                    .transition(.opacity)
            }
        }
        // After the overlay, so moving onto the quick pair keeps the row hot.
        .onHover { inside in
            if inside {
                hoveredPresetID = preset.id
            } else if hoveredPresetID == preset.id {
                hoveredPresetID = nil
            }
        }
        .animation(WarrenMotion.animation(.feedback, reduceMotion: reduceMotion), value: showsQuickChoice)
        .accessibilityValue(WarrenDesktopPresetLaunchFeedback.label(isPending: isPending))
        .accessibilityLabel("Start \(preset.title)")
        .accessibilityHint("Create a session in \(scopeLabel)")
        .warrenSemanticElement(
            id: "preset.\(preset.id)",
            role: .button,
            label: "Start \(preset.title)",
            isEnabled: !isLaunchDisabled,
            isSelected: choosingPresetID == preset.id,
            action: { press(preset) }
        )
    }

    /// Terminal and Chat side by side on an ACP-capable row's hover, so
    /// either interface is one click away whatever Settings says the row
    /// itself does.
    private func quickChoice(
        for preset: WarrenDesktopSessionPreset,
        semanticPrefix: String = "preset",
        start launchAs: ((Bool) -> Void)? = nil
    ) -> some View {
        HStack(spacing: 2) {
            ForEach([false, true], id: \.self) { conversation in
                let label = conversation
                    ? "Start \(preset.presetBarTitle) as Chat"
                    : "Start \(preset.presetBarTitle) in Terminal"
                let start = {
                    guard pendingPresetID == nil, !isBusy else { return }
                    if let launchAs {
                        launchAs(conversation)
                    } else {
                        launch(preset, conversation: conversation)
                    }
                }
                WarrenDesktopMenuInlineButton(
                    systemImage: conversation ? "bubble.left" : "terminal",
                    label: label,
                    action: start
                )
                .warrenSemanticElement(
                    id: "\(semanticPrefix).\(preset.id).quick.\(conversation ? "chat" : "terminal")",
                    role: .button,
                    label: label,
                    isEnabled: !isLaunchDisabled,
                    action: start
                )
            }
        }
    }

    private var interface: WarrenAgentInterface {
        WarrenAgentInterface(storedValue: agentInterfaceRawValue)
    }

    private func press(_ preset: WarrenDesktopSessionPreset) {
        guard pendingPresetID == nil, !isBusy else { return }
        if preset.supportsConversation, interface == .ask {
            // A second click on the same preset folds the choice away.
            choosingPresetID = choosingPresetID == preset.id ? nil : preset.id
            return
        }
        launch(preset, conversation: interface == .acp)
    }

    /// The second step for "Ask each time": the same preset as its terminal
    /// CLI or as a Chat over ACP, stacked under the clicked preset.
    private func interfaceChoice(
        for preset: WarrenDesktopSessionPreset,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopMenuBackRow(
                title: preset.presetBarTitle,
                backLabel: "Back to presets",
                onBack: { choosingPresetID = nil }
            ) {
                WarrenDesktopSessionKindBadge(kind: preset.request.kind, size: 14)
                    .padding(.trailing, 2)
            }

            WarrenDesktopMenuDivider()

            ForEach([false, true], id: \.self) { conversation in
                let label = conversation ? "Chat" : "Terminal"
                let hint = conversation ? "Conversation over ACP, with approvals" : "The provider's own CLI"
                let id = "\(preset.id).\(conversation ? "chat" : "terminal")"
                let choose = {
                    guard pendingPresetID == nil, !isBusy else { return }
                    launch(preset, conversation: conversation)
                }
                Button(action: choose) {
                    HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                        WarrenKubaiIcon(systemName: conversation ? "bubble.left" : "terminal")
                            .font(.system(size: 13, weight: .regular))
                            .foregroundStyle(palette.icon)
                            .frame(
                                width: WarrenDesktopMenuMetrics.glyphSlot,
                                height: WarrenDesktopMenuMetrics.glyphSlot
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(label)
                                .font(WarrenTypography.popoverItem)
                                .foregroundStyle(palette.rowText)
                            Text(hint)
                                .font(WarrenTypography.popoverMeta)
                                .foregroundStyle(palette.meta)
                        }
                        Spacer(minLength: 0)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
                    .frame(
                        maxWidth: .infinity,
                        minHeight: WarrenDesktopMenuMetrics.twoLineRowHeight,
                        alignment: .leading
                    )
                    .contentShape(.rect)
                }
                .buttonStyle(WarrenDesktopMenuRowStyle())
                .focused($focusedPresetID, equals: id)
                .disabled(isLaunchDisabled)
                .accessibilityLabel("Start \(preset.title) as \(label)")
                .warrenSemanticElement(
                    id: "preset.\(preset.id).\(conversation ? "chat" : "terminal")",
                    role: .button,
                    label: "Start \(preset.title) as \(label)",
                    isEnabled: !isLaunchDisabled,
                    action: choose
                )
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(preset.presetBarTitle) interface")
    }

    // MARK: Handoff

    private var handoffMode: WarrenDesktopHandoffMode {
        if let handoffModeChoice { return handoffModeChoice }
        return handoffStatus?.recommendedMode(at: Date()) ?? .extract
    }

    /// The first page's way into a handoff: a fresh Agent Session that starts
    /// from a brief of this one, with how warm this one's cache is beside it.
    private func handoffRow(palette: WarrenDesktopMenuPalette) -> some View {
        let open = {
            guard !isLaunchDisabled else { return }
            choosingHandoff = true
        }
        return Button(action: open) {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "arrowshape.turn.up.right")
                    .font(.system(size: 12, weight: .regular))
                    .foregroundStyle(palette.icon)
                    .frame(width: WarrenDesktopMenuMetrics.iconSize, height: WarrenDesktopMenuMetrics.iconSize)
                Text("Handoff")
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(palette.rowText)
                Spacer(minLength: 4)
                handoffCacheText(palette: palette, compact: true)
                WarrenDesktopMenuChevron()
            }
            .lineLimit(1)
            .padding(.horizontal, Self.rowHorizontalInset)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .disabled(isLaunchDisabled)
        .accessibilityLabel("Handoff to a new session")
        .accessibilityHint("Start a fresh agent session from a brief of this one")
        .warrenSemanticElement(
            id: "preset.handoff",
            role: .button,
            label: "Handoff to a new session",
            isEnabled: !isLaunchDisabled,
            action: open
        )
    }

    /// The cache countdown, redrawn each second while the menu is open.
    private func handoffCacheText(palette: WarrenDesktopMenuPalette, compact: Bool = false) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let label = compact
                ? handoffStatus?.compactCacheLabel(at: context.date)
                : handoffStatus?.cacheLabel(at: context.date) {
                Text(label)
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta)
                    .monospacedDigit()
            }
        }
    }

    /// The handoff page: who writes the brief, then the Agent to continue in.
    private func handoffPage(
        _ agents: [WarrenDesktopSessionPreset],
        source: TerminalSessionID,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WarrenDesktopMenuBackRow(
                title: "Handoff",
                backLabel: "Back to presets",
                onBack: { choosingHandoff = false }
            ) {
                EmptyView()
            }

            WarrenDesktopMenuDivider()
            WarrenDesktopMenuGroupHeader(title: "Brief") {
                handoffCacheText(palette: palette)
                    .padding(.trailing, WarrenDesktopMenuMetrics.rowHorizontalPadding - 2)
            }
            handoffModeRow(
                .agent,
                title: "Written by \(handoffSourceName)",
                hint: agentBriefHint,
                isEnabled: handoffStatus?.canAsk == true,
                palette: palette
            )
            handoffModeRow(
                .extract,
                title: "Extracted by Warren",
                hint: "No model call",
                isEnabled: true,
                palette: palette
            )
            copyHandoffRow(palette: palette)

            WarrenDesktopMenuDivider()
            WarrenDesktopMenuGroupHeader(title: "Continue in")
            ForEach(agents) { preset in
                handoffAgentButton(preset, palette: palette)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Handoff")
    }

    /// Copies the brief the page's mode writes, without creating a Session, so
    /// the person can start one from the text wherever they like.
    private func copyHandoffRow(palette: WarrenDesktopMenuPalette) -> some View {
        // The Agent's brief is a turn in the source Session, so it is offered
        // only where that Session can take one.
        let isAvailable = handoffMode != .agent || handoffStatus?.canAsk == true
        let copy = {
            guard !isLaunchDisabled, isAvailable else { return }
            let mode = handoffMode
            choosingHandoff = false
            defer { onDismiss() }
            onCopyHandoff(mode)
        }
        return Button(action: copy) {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                WarrenKubaiIcon(systemName: "doc.on.doc")
                    .font(.system(size: 11, weight: .regular))
                    .foregroundStyle(palette.icon)
                    .frame(width: WarrenDesktopMenuMetrics.iconSize, height: WarrenDesktopMenuMetrics.iconSize)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Copy as Markdown")
                        .font(WarrenTypography.popoverItem)
                        .foregroundStyle(palette.rowText)
                    Text("Paste it into your own session")
                        .font(WarrenTypography.popoverMeta)
                        .foregroundStyle(palette.meta)
                }
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: WarrenDesktopMenuMetrics.twoLineRowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .disabled(isLaunchDisabled || !isAvailable)
        .accessibilityLabel("Copy the brief as Markdown")
        .accessibilityHint("Copies the brief to the clipboard without starting a session")
        .warrenSemanticElement(
            id: "handoff.copy",
            role: .button,
            label: "Copy as Markdown",
            isEnabled: !isLaunchDisabled && isAvailable,
            action: copy
        )
    }

    private var agentBriefHint: String {
        guard let handoffStatus else { return "Asks the agent in its own session" }
        guard handoffStatus.canAsk else { return "The agent is busy or not running" }
        switch handoffStatus.cache(at: Date()) {
        case .warm:
            return "Cheap while the cache is warm"
        case .cold:
            return "Reads " + (handoffStatus.contextLabel ?? "the whole context") + " again"
        case .unknown:
            return "Asks the agent in its own session"
        }
    }

    private func handoffModeRow(
        _ mode: WarrenDesktopHandoffMode,
        title: String,
        hint: String,
        isEnabled: Bool,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let choose = { handoffModeChoice = mode }
        let isChecked = handoffMode == mode
        return Button(action: choose) {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                WarrenDesktopMenuCheckColumn(isChecked: isChecked)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(WarrenTypography.popoverItem)
                        .foregroundStyle(palette.rowText)
                    Text(hint)
                        .font(WarrenTypography.popoverMeta)
                        .foregroundStyle(palette.meta)
                }
                Spacer(minLength: 0)
            }
            .lineLimit(1)
            .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
            .frame(maxWidth: .infinity, minHeight: WarrenDesktopMenuMetrics.twoLineRowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(title)
        .accessibilityValue(isChecked ? "Selected" : "")
        .warrenSemanticElement(
            id: "handoff.mode.\(mode.rawValue)",
            role: .button,
            label: title,
            isEnabled: isEnabled,
            isSelected: isChecked,
            action: choose
        )
    }

    private func handoffAgentButton(
        _ preset: WarrenDesktopSessionPreset,
        palette: WarrenDesktopMenuPalette
    ) -> some View {
        let isHot = hoveredPresetID == "handoff.\(preset.id)" && !isLaunchDisabled
        let showsQuickChoice = preset.supportsConversation && isHot
        let start = { launchHandoff(preset, conversation: interface == .acp) }
        return Button(action: start) {
            HStack(spacing: WarrenDesktopMenuMetrics.iconSpacing) {
                WarrenDesktopSessionKindBadge(kind: preset.request.kind, size: WarrenDesktopMenuMetrics.iconSize)
                Text(preset.presetBarTitle)
                    .font(WarrenTypography.popoverItem)
                    .foregroundStyle(isHot ? palette.rowHoverText : palette.rowText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if showsQuickChoice {
                    Color.clear.frame(width: WarrenDesktopMenuMetrics.actionSize * 2 + 2, height: 1)
                }
            }
            .padding(.horizontal, Self.rowHorizontalInset)
            .frame(maxWidth: .infinity, minHeight: Self.rowHeight, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(WarrenDesktopMenuRowStyle())
        .disabled(isLaunchDisabled)
        .overlay(alignment: .trailing) {
            if showsQuickChoice {
                quickChoice(for: preset, semanticPrefix: "handoff") { conversation in
                    launchHandoff(preset, conversation: conversation)
                }
                .padding(.trailing, Self.rowHorizontalInset - 4)
                .transition(.opacity)
            }
        }
        .onHover { inside in
            let id = "handoff.\(preset.id)"
            if inside {
                hoveredPresetID = id
            } else if hoveredPresetID == id {
                hoveredPresetID = nil
            }
        }
        .accessibilityLabel("Hand off to \(preset.title)")
        .warrenSemanticElement(
            id: "handoff.\(preset.id)",
            role: .button,
            label: "Hand off to \(preset.title)",
            isEnabled: !isLaunchDisabled,
            action: start
        )
    }

    private func launchHandoff(_ preset: WarrenDesktopSessionPreset, conversation: Bool) {
        guard pendingPresetID == nil, !isBusy else { return }
        let mode = handoffMode
        choosingHandoff = false
        defer { onDismiss() }
        pendingPresetID = preset.id
        onHandoff(
            preset.resolvedRequest(
                commandOverride: command(for: preset.id),
                conversation: conversation && preset.supportsConversation
            ),
            mode
        )
    }

    private func launch(_ preset: WarrenDesktopSessionPreset, conversation: Bool) {
        choosingPresetID = nil
        defer { onDismiss() }
        // The double-click guard. The menu closes on launch, which drops
        // this state with it, so nothing has to time it out.
        pendingPresetID = preset.id
        onLaunch(preset.resolvedRequest(
            commandOverride: command(for: preset.id),
            conversation: conversation
        ))
    }

    private func command(for presetID: String) -> String {
        switch presetID {
        case "shell": shellCommand
        case "claude": claudeCommand
        case "codex": codexCommand
        case "opencode": opencodeCommand
        case "pi": piCommand
        case "qoder": qoderCommand
        case "antigravity": antigravityCommand
        case "trae": traeCommand
        default: ""
        }
    }

    private var scopeLabel: String {
        workspace?.name ?? "the selected workspace"
    }
}

@MainActor
final class WarrenPresetIconCache {
    typealias Loader = @MainActor (String) -> NSImage?

    static let shared = WarrenPresetIconCache { name in
        let url = WarrenDesktopResources.bundle?.url(forResource: name, withExtension: "svg")
        return url.flatMap(NSImage.init(contentsOf:))
    }

    private let loader: Loader
    private var images: [String: NSImage] = [:]
    private var missing: Set<String> = []

    init(loader: @escaping Loader) {
        self.loader = loader
    }

    /// - Parameter template: Marks the image as a tintable mask. `isTemplate`
    ///   is a property of the instance, so the template and the as-authored
    ///   copies of one artwork are cached apart: a brand mark drawn white on
    ///   its tile is the same file the preset menu draws in colour.
    func image(named name: String, template: Bool = false) -> NSImage? {
        let key = template ? name + "#template" : name
        if let image = images[key] { return image }
        guard !missing.contains(name) else { return nil }
        guard let image = loader(name) else {
            missing.insert(name)
            return nil
        }
        image.isTemplate = template
        images[key] = image
        return image
    }
}
