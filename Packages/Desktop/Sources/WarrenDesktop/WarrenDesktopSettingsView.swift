import AppKit
import CoreImage
import SwiftUI
import UniformTypeIdentifiers
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

public struct WarrenDesktopRelayDevice: Identifiable, Equatable, Sendable {
    public let id: String
    public let clientID: String
    public let createdAt: Date?
    public let lastSeenAt: Date?

    public init(id: String, clientID: String, createdAt: Date?, lastSeenAt: Date?) {
        self.id = id
        self.clientID = clientID
        self.createdAt = createdAt
        self.lastSeenAt = lastSeenAt
    }
}

enum WarrenSetupScriptContract {
    struct EnvironmentVariable: Identifiable {
        let name: String
        let description: String

        var id: String { name }
    }

    static let environmentVariables = [
        EnvironmentVariable(name: "WARREN_PROJECT_ID", description: "The Warren project ID."),
        EnvironmentVariable(name: "WARREN_PROJECT_NAME", description: "The project name."),
        EnvironmentVariable(name: "WARREN_PROJECT_PATH", description: "The main repository path."),
        EnvironmentVariable(name: "WARREN_MAIN_REPO_PATH", description: "Alias for the main repository path."),
        EnvironmentVariable(name: "WARREN_WORKSPACE_ID", description: "The newly created Workspace ID."),
        EnvironmentVariable(name: "WARREN_WORKSPACE_NAME", description: "The newly created Workspace name."),
        EnvironmentVariable(name: "WARREN_WORKSPACE_PATH", description: "The new Worktree path."),
        EnvironmentVariable(name: "WARREN_WORKTREE_PATH", description: "Alias for the new Worktree path."),
        EnvironmentVariable(name: "WARREN_WORKSPACE_BRANCH", description: "The new Worktree branch."),
        EnvironmentVariable(name: "WARREN_TASK_ID", description: "The Task ID, or empty when unattached."),
        EnvironmentVariable(name: "WARREN_SETUP_SCRIPT", description: "The resolved setup script path."),
    ]
}

extension WarrenDesktopSettingsSection {
    /// A monochrome SF Symbol for the navigation item. The design drops the
    /// coloured tile: colour means status in Warren, so settings navigation
    /// stays grey and only a status dot carries a colour.
    /// One family of single-colour outlines at one weight: each names the
    /// thing the page governs (a palette, a Terminal window, a chip) rather
    /// than a generic shape, so the rail reads at a glance without colour.
    /// Crisp 24×24 Lucide icon matching T3 Code's `SETTINGS_SECTION_ICONS`.
    var lucideGlyph: WarrenDesktopLucideGlyph.Kind {
        switch self {
        case .appearance: .palette
        case .terminal: .terminal
        case .splits: .columns2
        case .presets: .zap
        case .externalIDEs: .code2
        case .notifications: .bell
        case .workspaces: .folderTree
        case .terminalRuntime: .cpu
        case .aiTitles: .sparkles
        case .usage: .chartNoAxesColumn
        case .relay: .radio
        case .lanPairing: .smartphone
        case .publicAccess: .globe
        case .remoteAccess: .shieldCheck
        case .access: .shieldCheck
        }
    }

    var symbol: String {
        switch self {
        case .appearance: "paintpalette"
        case .terminal: "apple.terminal"
        case .splits: "square.split.2x1"
        case .presets: "bolt"
        case .externalIDEs: "curlybraces"
        case .notifications: "bell"
        case .workspaces: "square.stack.3d.up"
        case .terminalRuntime: "cpu"
        case .aiTitles: "wand.and.sparkles"
        case .usage: "chart.line.uptrend.xyaxis"
        case .relay: "dot.radiowaves.left.and.right"
        case .lanPairing: "laptopcomputer.and.iphone"
        case .publicAccess: "network"
        case .remoteAccess: "checkmark.shield"
        case .access: "checkmark.shield"
        }
    }

    /// The sentence beside the scope chip: what this page governs.
    var detail: String {
        switch self {
        case .appearance: "Theme, typography, app icon, and background notifications."
        case .terminal: "Font, pane title, split shortcuts, and session runtime."
        case .splits: "Split panes and their keyboard shortcuts."
        case .presets: "Which presets show, in what order, and what each one runs."
        case .externalIDEs: "What the IDE button opens, and which editors it lists."
        case .notifications: "How Warren tells you an Agent needs you or finished."
        case .workspaces: "Empty-workspace behavior, default editor, and per-project setup scripts."
        case .terminalRuntime: "The engine that owns new sessions on the daemon."
        case .aiTitles: "Naming sessions from their opening exchange."
        case .usage: "Token consumption and its equivalent API cost."
        case .relay: "Enroll this Host and share it with iPhone."
        case .lanPairing: "A temporary PIN window for a trusted iPhone."
        case .publicAccess: "Share this Host's Web UI at a public address."
        case .remoteAccess: "Reach this Host from anywhere without running a Relay."
        case .access: "How your phone or a browser reaches this Mac."
        }
    }

    /// Standard form pages sit at a tight 660pt reading column so label and
    /// control stay within one glance; Usage widens to 820pt for charts.
    var contentMaxWidth: CGFloat {
        self == .usage ? 820 : 660
    }

    var searchTerms: [String] {
        switch self {
        case .appearance:
            [rawValue, detail, "appearance", "theme", "light", "dark", "system", "color", "colour",
             "palette", "contrast", "glass", "translucent window", "transparency", "translucent",
             "blur", "sidebar", "tasks", "app icon", "icon", "dock", "caramel", "charcoal", "ember",
             "paper", "cream", "font", "interface font", "typography", "geist", "custom font",
             "notifications", "notification", "sound", "audio", "chime", "complete", "background",
             "approval", "badge", "alert", "waiting"]
        case .terminal:
            [rawValue, detail, "terminal", "font", "family", "size", "typography", "title", "template",
             "placeholder", "preview", "auxiliary", "split", "pane", "emacs", "chord", "C-x",
             "keyboard", "shortcut", "ghostline", "tmux", "runtime", "engine", "headless"]
        case .splits:
            [rawValue, detail, "split", "pane", "emacs", "chord", "C-x", "keyboard", "shortcut"]
        case .presets:
            [rawValue, detail, "preset", "command", "launch", "shell", "claude", "codex", "opencode",
             "pi", "qoder", "antigravity", "trae", "agent", "visible", "hidden", "acp", "chat", "cli",
             "interface"]
        case .externalIDEs:
            [rawValue, detail, "ide", "editor", "embedded", "code-server", "default", "vscode", "goland",
             "android", "custom", "path", "open"]
        case .notifications:
            [rawValue, detail, "sound", "audio", "chime", "agent", "complete", "background", "approval",
             "badge", "dock", "alert", "waiting"]
        case .workspaces:
            [rawValue, detail, "workspace", "project", "git", "worktree", "import", "checkout", "setup",
             "script", "environment", "env", "variables", "WARREN", "shell", "AI", "Claude", "Codex",
             "sidebar", "tasks", "visibility", "ide", "editor", "default", "vscode", "goland",
             "android", "custom", "open"]
        case .terminalRuntime:
            [rawValue, detail, "ghostline", "tmux", "runtime", "engine", "session", "headless"]
        case .aiTitles:
            [rawValue, detail, "openai", "api", "model", "base", "key", "summary", "automatic"]
        case .usage:
            [rawValue, detail, "usage", "overview", "token", "tokens", "cost", "spend", "price",
             "pricing", "stats", "statistics", "heatmap", "quota", "budget", "cache", "models.dev",
             "claude", "codex", "rebuild", "history"]
        case .relay:
            [rawValue, detail, "relay", "connect", "enrollment", "ticket", "host", "remote", "iphone", "qr"]
        case .lanPairing:
            [rawValue, detail, "pairing", "pin", "lan", "bonjour", "iphone", "mobile", "discovery", "security"]
        case .publicAccess:
            [rawValue, detail, "relay", "route", "hostname", "path", "endpoint", "tunnel", "internet", "web"]
        case .remoteAccess:
            [rawValue, detail, "remote", "serverless", "bolthole", "relay", "iphone", "qr", "share",
             "pair", "encrypted", "self-hosted", "code", "rotate"]
        case .access:
            [rawValue, detail, "access", "reach", "remote", "serverless", "bolthole", "relay",
             "enrollment", "ticket", "lan", "pin", "pairing", "bonjour", "iphone", "mobile", "qr",
             "share", "encrypted", "self-hosted", "public", "hostname", "path", "tunnel", "web",
             "internet", "device", "revoke"]
        }
    }
}

/// The redesigned Settings surface: a 256pt navigation card and a content card
/// on the window's black ground. The navigation is split into the preferences
/// that belong to this Mac and the values that belong to the selected Host, so
/// "which machine am I editing" is answered before a page is read.
struct WarrenDesktopSettingsView: View {
    let onBack: () -> Void
    let hostName: String
    let webStatus: WarrenDesktopWebStatus
    let onWebTest: ((String, String) -> Void)?
    let onWebStop: (() -> Void)?
    let onWebReset: (() -> Void)?
    let onRelayEnroll: ((String, String, @escaping (Result<Void, Error>) -> Void) -> Void)?
    let onRelayPairing: ((@escaping (Result<WarrenDesktopRelayInvite, Error>) -> Void) -> Void)?
    let lanPairing: WarrenDesktopLANPairing
    let onLANPairing: ((Bool, @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void) -> Void)?
    let relaySettings: WarrenDesktopRelaySettings
    /// Turns the enrolled Relay on or off. Enrollment is kept either way, so
    /// this is the switch on the connection row, not a lifecycle command.
    let onSetRelayEnabled: ((Bool) -> Void)?
    let onResetRelay: ((@escaping (Result<Void, Error>) -> Void) -> Void)?
    let relayDevices: [WarrenDesktopRelayDevice]
    let onLoadRelayDevices: (() -> Void)?
    let onRevokeRelayDevice: ((String, @escaping (Result<Void, Error>) -> Void) -> Void)?
    /// Serverless remote access (Bolthole) as the Host reports it.
    var remoteAccess: WarrenDesktopRemoteAccess = .init()
    var onLoadRemoteAccess: (() -> Void)?
    var onSetRemoteEnabled: ((Bool) -> Void)?
    /// Switches the serverless relay: "default" for the official one, or a URL.
    var onSetRemoteRelay: ((String) -> Void)?
    var onRemoteShare: ((@escaping (Result<WarrenDesktopRemoteShare, Error>) -> Void) -> Void)?
    var onRotateRemote: ((@escaping (Result<Void, Error>) -> Void) -> Void)?
    let defaultRuntime: String?
    let onSetRuntime: (String) -> Void
    let autoOpenShell: Bool
    let onSetAutoOpenShell: (Bool) -> Void
    let autoStartAI: Bool
    let onSetAutoStartAI: (Bool) -> Void
    let openAIBaseURL: String
    let openAIModel: String
    let openAITitleEnabled: Bool
    let titleProvider: String
    let onSetOpenAISetting: (String, String) -> Void
    let onTestOpenAI: @MainActor (String, String, String?) async throws -> Void
    let onTestCloudflareTitle: (@MainActor () async throws -> Void)?
    let projects: [Project]
    let projectGroups: [WarrenDesktopProjectGroup]
    let onSetProjectSetupScript: (ProjectID, String) -> Void
    let usageStats: WarrenUsageStats
    let usageState: WarrenUsageLoadState
    let onLoadUsage: ((Int, String?, Bool) -> Void)?
    let onRebuildUsage: ((@escaping (Result<WarrenUsageRebuildSummary, Error>) -> Void) -> Void)?

    /// The Hosts the window knows about, and the one its values currently come
    /// from. Empty means a single-Host window: the host row is a read-out.
    var hostOptions: [WarrenDesktopEndpointOption]
    var selectedHostID: String?
    var onSelectHost: ((String) -> Void)?

    @AppStorage(WarrenPreferenceKey.terminalTitleTemplate)
    var titleTemplate = TerminalDisplayTitleTemplate.defaultValue.rawValue
    @AppStorage(WarrenPreferenceKey.terminalFontFamily)
    var fontFamily = TerminalFontPreference.defaultFamily
    @AppStorage(WarrenPreferenceKey.terminalFontSize)
    var fontSize = TerminalFontPreference.defaultSize
    @AppStorage(WarrenPreferenceKey.presetCommandShell)
    var shellCommand = ""
    @AppStorage(WarrenPreferenceKey.presetCommandClaude)
    var claudeCommand = "claude"
    @AppStorage(WarrenPreferenceKey.presetCommandCodex)
    var codexCommand = "codex --dangerously-bypass-hook-trust"
    @AppStorage(WarrenPreferenceKey.presetCommandOpenCode)
    var opencodeCommand = "opencode"
    @AppStorage(WarrenPreferenceKey.presetCommandPi)
    var piCommand = "pi"
    @AppStorage(WarrenPreferenceKey.presetCommandQoder)
    var qoderCommand = "qoder"
    @AppStorage(WarrenPreferenceKey.presetCommandAntigravity)
    var antigravityCommand = "agy"
    @AppStorage(WarrenPreferenceKey.presetCommandTrae)
    var traeCommand = "trae-cli interactive"
    @AppStorage(WarrenPreferenceKey.sessionPresetOrder)
    var presetOrder = WarrenDesktopSessionPreset.defaultOrderRawValue
    @AppStorage(WarrenPreferenceKey.hiddenSessionPresets)
    var hiddenPresets = WarrenDesktopSessionPreset.defaultHiddenRawValue
    @AppStorage(WarrenPreferenceKey.agentInterface)
    var agentInterfaceRawValue = WarrenAgentInterface.defaultValue.rawValue
    @AppStorage(WarrenPreferenceKey.agentCompletionSoundEnabled)
    var agentCompletionSoundEnabled = true
    @AppStorage(WarrenPreferenceKey.agentAttentionAlertsEnabled)
    var agentAttentionAlertsEnabled = true
    @AppStorage(WarrenPreferenceKey.agentAttentionDockBadgeEnabled)
    var agentAttentionDockBadgeEnabled = true
    @AppStorage(WarrenPreferenceKey.usageRange)
    var usageRange = WarrenUsageRange.month
    @AppStorage(WarrenPreferenceKey.sidebarShowTasks)
    var showsTasks = true
    @AppStorage(WarrenPreferenceKey.terminalSplitChordsEnabled)
    var splitChordsEnabled = false
    @AppStorage(WarrenPreferenceKey.appearanceMode)
    var appearanceModeRawValue = WarrenAppearanceMode.defaultValue.rawValue
    @AppStorage(WarrenPreferenceKey.appearanceLiquidGlass)
    var liquidGlassEnabled = false
    @AppStorage(WarrenPreferenceKey.appearanceAppIcon)
    var appIconRawValue = WarrenAppIconColorway.defaultValue.rawValue
    @AppStorage(WarrenPreferenceKey.appearanceInterfaceFont)
    var interfaceFontRawValue = WarrenInterfaceFontPreset.defaultValue.rawValue
    @AppStorage(WarrenPreferenceKey.appearanceInterfaceFontCustomFamily)
    var interfaceFontCustomFamily = ""
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace var selectionNamespace
    @State var openAIBaseURLDraft = ""
    @State var openAIModelDraft = ""
    @State var openAIKeyDraft = ""
    @State var openAITestStatus: OpenAITestStatus = .idle
    @State var publicAccessHostname = ""
    @State var publicAccessPathPrefix = ""
    @State var relayRegistrationURL = ""
    @State var relayEnrollmentKey = ""
    @State var relayResetBusy = false
    @State var relayResetError: String?
    @State var relayEnrollmentBusy = false
    @State var relayEnrollmentError: String?
    @State var relayInvite: WarrenDesktopRelayInvite?
    /// The invite's QR code, made once when the invite arrives. Generated in
    /// the body, Core Image ran again on every render of the Relay page.
    @State var relayInviteQRCode: NSImage?
    @State var relayInviteBusy = false
    @State var relayInviteError: String?
    @State var lanPairingBusy = false
    @State var lanPairingError: String?
    @State var remoteShare: WarrenDesktopRemoteShare?
    /// The share link's QR code, made once when the link arrives.
    @State var remoteShareQRCode: NSImage?
    @State var remoteShareBusy = false
    @State var remoteShareError: String?
    @State var remoteRotateBusy = false
    @State var remoteRotateError: String?
    @State var remoteEnabledBusy = false
    /// The relay URL typed under "My own", before it is applied.
    @State var remoteCustomRelayURL = ""
    /// Whether "My own" is chosen while the Host still reports the official relay.
    @State var remoteRelayChoosingOwn = false
    /// The one blocking confirmation the page is showing, if any.
    @State var confirmation: SettingsConfirmation?
    /// Why the last Revoke of a Relay device failed, by device.
    @State var relayRevokeErrors: [String: String] = [:]
    @State var hostPickerPresented = false
    @State var usageRebuildBusy = false
    @State var usageRebuildError: String?
    @State var usageRebuildSummary: WarrenUsageRebuildSummary?
    @State var usageSelectedDay: String?
    @State var usageShowsDetail = false
    @State var accessTab: AccessTab = .serverless
    @ObservedObject var copyFeedback = WarrenCopyFeedback.shared
    @Environment(\.colorScheme) var colorScheme

    var initialSettingsSection: WarrenDesktopSettingsSection?
    var publicAccessPrefill: WarrenDesktopPublicAccessPrefill?
    var relayPrefill: WarrenDesktopRelayPrefill?
    var deepLinkActivation: Int = 0

    enum OpenAITestStatus {
        case idle
        case testing
        case succeeded
        case failed(String)

        var isTesting: Bool {
            if case .testing = self { return true }
            return false
        }

        var failure: String? {
            if case .failed(let message) = self { return message }
            return nil
        }
    }

    typealias SettingsSection = WarrenDesktopSettingsSection

    /// The running bundle's marketing version. Read once: it cannot change
    /// while the process runs, and the page redraws on every settings event.
    static let appVersion: String = {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              !version.isEmpty else { return "development" }
        return version
    }()

    @State var selectedSection: SettingsSection = .appearance
    @State var searchQuery = ""
    @FocusState var searchFocused: Bool
    @State var installedIDEs: [InstalledIDE] = []
    /// Read when the External IDEs page appears. A `@State` default runs on
    /// every initialisation of this view, which the root view repeats on each
    /// render, so decoding the store there cost a defaults read and a JSON
    /// decode per frame.
    @State var customIDEs: [WarrenDesktopCustomIDE] = []
    /// The editor the IDE button opens. The same key the root view uses, so
    /// the checkmark here and the button's action can never disagree.
    @AppStorage("warren.desktop.externalIDEID") var externalIDEID = ""
    @State var setupScriptValues: [ProjectID: String] = [:]
    @State var editingSetupScriptProjectID: ProjectID?
    @State var setupScriptDraft = ""
    @State var editingPresetID: String?
    /// The preset being dragged, so it can be lifted while the pointer carries
    /// it and the row it is over can take it.
    @State var draggedPresetID: String?
    /// The preset row that holds the keyboard, which is what makes ⌥↑ / ⌥↓
    /// unambiguous: they act on the row the user is standing on.
    @FocusState var focusedPresetID: String?

    @MainActor
    init(
        onBack: @escaping () -> Void,
        hostName: String,
        webStatus: WarrenDesktopWebStatus,
        onWebTest: ((String, String) -> Void)?,
        onWebStop: (() -> Void)?,
        onWebReset: (() -> Void)?,
        onRelayEnroll: ((String, String, @escaping (Result<Void, Error>) -> Void) -> Void)?,
        onRelayPairing: ((@escaping (Result<WarrenDesktopRelayInvite, Error>) -> Void) -> Void)? = nil,
        lanPairing: WarrenDesktopLANPairing = .init(),
        onLANPairing: ((Bool, @escaping (Result<WarrenDesktopLANPairing, Error>) -> Void) -> Void)? = nil,
        relaySettings: WarrenDesktopRelaySettings = .init(),
        onSetRelayEnabled: ((Bool) -> Void)? = nil,
        onResetRelay: ((@escaping (Result<Void, Error>) -> Void) -> Void)? = nil,
        relayDevices: [WarrenDesktopRelayDevice] = [],
        onLoadRelayDevices: (() -> Void)? = nil,
        onRevokeRelayDevice: ((String, @escaping (Result<Void, Error>) -> Void) -> Void)? = nil,
        remoteAccess: WarrenDesktopRemoteAccess = .init(),
        onLoadRemoteAccess: (() -> Void)? = nil,
        onSetRemoteEnabled: ((Bool) -> Void)? = nil,
        onSetRemoteRelay: ((String) -> Void)? = nil,
        onRemoteShare: ((@escaping (Result<WarrenDesktopRemoteShare, Error>) -> Void) -> Void)? = nil,
        onRotateRemote: ((@escaping (Result<Void, Error>) -> Void) -> Void)? = nil,
        defaultRuntime: String?,
        onSetRuntime: @escaping (String) -> Void,
        autoOpenShell: Bool,
        onSetAutoOpenShell: @escaping (Bool) -> Void,
        autoStartAI: Bool,
        onSetAutoStartAI: @escaping (Bool) -> Void,
        openAIBaseURL: String,
        openAIModel: String,
        openAITitleEnabled: Bool,
        titleProvider: String = "",
        onSetOpenAISetting: @escaping (String, String) -> Void,
        onTestOpenAI: @escaping @MainActor (String, String, String?) async throws -> Void,
        onTestCloudflareTitle: (@MainActor () async throws -> Void)? = nil,
        projects: [Project] = [],
        projectGroups: [WarrenDesktopProjectGroup] = [],
        onSetProjectSetupScript: @escaping (ProjectID, String) -> Void = { _, _ in },
        usageStats: WarrenUsageStats = WarrenUsageStats(),
        usageState: WarrenUsageLoadState = .idle,
        onLoadUsage: ((Int, String?, Bool) -> Void)? = nil,
        onRebuildUsage: ((@escaping (Result<WarrenUsageRebuildSummary, Error>) -> Void) -> Void)? = nil,
        initialSettingsSection: WarrenDesktopSettingsSection? = nil,
        publicAccessPrefill: WarrenDesktopPublicAccessPrefill? = nil,
        relayPrefill: WarrenDesktopRelayPrefill? = nil,
        deepLinkActivation: Int = 0,
        hostOptions: [WarrenDesktopEndpointOption] = [],
        selectedHostID: String? = nil,
        onSelectHost: ((String) -> Void)? = nil
    ) {
        self.onBack = onBack
        self.hostName = hostName
        self.webStatus = webStatus
        self.onWebTest = onWebTest
        self.onWebStop = onWebStop
        self.onWebReset = onWebReset
        self.onRelayEnroll = onRelayEnroll
        self.onRelayPairing = onRelayPairing
        self.lanPairing = lanPairing
        self.onLANPairing = onLANPairing
        self.relaySettings = relaySettings
        self.onSetRelayEnabled = onSetRelayEnabled
        self.onResetRelay = onResetRelay
        self.relayDevices = relayDevices
        self.onLoadRelayDevices = onLoadRelayDevices
        self.onRevokeRelayDevice = onRevokeRelayDevice
        self.remoteAccess = remoteAccess
        self.onLoadRemoteAccess = onLoadRemoteAccess
        self.onSetRemoteEnabled = onSetRemoteEnabled
        self.onSetRemoteRelay = onSetRemoteRelay
        self.onRemoteShare = onRemoteShare
        self.onRotateRemote = onRotateRemote
        self.defaultRuntime = defaultRuntime
        self.onSetRuntime = onSetRuntime
        self.autoOpenShell = autoOpenShell
        self.onSetAutoOpenShell = onSetAutoOpenShell
        self.autoStartAI = autoStartAI
        self.onSetAutoStartAI = onSetAutoStartAI
        self.openAIBaseURL = openAIBaseURL
        self.openAIModel = openAIModel
        self.openAITitleEnabled = openAITitleEnabled
        self.titleProvider = titleProvider
        self.onSetOpenAISetting = onSetOpenAISetting
        self.onTestOpenAI = onTestOpenAI
        self.onTestCloudflareTitle = onTestCloudflareTitle
        if !projectGroups.isEmpty {
            self.projectGroups = projectGroups
            self.projects = projectGroups.map(\.project)
        } else {
            self.projects = projects
            self.projectGroups = projects.map { WarrenDesktopProjectGroup(project: $0) }
        }
        self.onSetProjectSetupScript = onSetProjectSetupScript
        self.usageStats = usageStats
        self.usageState = usageState
        self.onLoadUsage = onLoadUsage
        self.onRebuildUsage = onRebuildUsage
        self.initialSettingsSection = initialSettingsSection
        self.publicAccessPrefill = publicAccessPrefill
        self.relayPrefill = relayPrefill
        self.deepLinkActivation = deepLinkActivation
        self.hostOptions = hostOptions
        self.selectedHostID = selectedHostID ?? hostOptions.first?.id
        self.onSelectHost = onSelectHost
        _selectedSection = State(initialValue: initialSettingsSection ?? .appearance)
        let defaultAccessTab: AccessTab =
            if relayPrefill != nil || publicAccessPrefill != nil
                || initialSettingsSection == .relay || initialSettingsSection == .publicAccess
                || (relaySettings.isEnrolled && !remoteAccess.enabled) {
                .serverRelay
            } else if initialSettingsSection == .lanPairing {
                .lan
            } else {
                .serverless
            }
        _accessTab = State(initialValue: defaultAccessTab)
    }

    var visibleSections: [SettingsSection] {
        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return SettingsSection.allCases }
        return SettingsSection.allCases.filter { section in
            section.searchTerms.contains { $0.lowercased().contains(needle) }
        }
    }

    var thisMacSections: [SettingsSection] {
        visibleSections.filter { $0.scope == .thisMac }
    }

    var hostSections: [SettingsSection] {
        visibleSections.filter { $0.scope == .host }
    }

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        HStack(spacing: 0) {
            navigationPanel(palette: palette)
                .frame(width: 220)
            Rectangle()
                .fill(t3.hairline)
                .frame(width: 1)
                .ignoresSafeArea()
                .accessibilityHidden(true)
            detailPanel(palette: palette)
        }
        .ignoresSafeArea(.container, edges: .top)
        .background { t3.canvasBackground.ignoresSafeArea() }
        .font(WarrenTypography.ui(size: 13.5, weight: .regular))
        .overlay { setupScriptDialogLayer }
        .overlay { confirmationDialogLayer }
        .onExitCommand(perform: onBack)
        .onAppear { applyDeepLinkState(deepLinkState) }
        .onChange(of: deepLinkState) { newState in
            applyDeepLinkState(newState)
        }
        .onReceive(NotificationCenter.default.publisher(for: WarrenDesktopCommand.openSettings)) { note in
            if let request = note.object as? WarrenDesktopSettingsDeepLink {
                applyDeepLink(request)
            }
        }
        .onChange(of: searchQuery) { _ in
            if !visibleSections.contains(selectedSection), let first = visibleSections.first {
                selectedSection = first
            }
        }
    }

    // MARK: - Detail

    func detailPanel(palette: WarrenSettingsPalette) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        return VStack(spacing: 0) {
            // Invisible drag strip for the frameless macOS window — no redundant
            // breadcrumb bar or close button when traffic lights already own dismissal.
            WarrenDesktopWindowDragRegion()
                .frame(maxWidth: .infinity)
                .frame(height: 24)
                .accessibilityHidden(true)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    pageHeader(for: selectedSection, palette: palette)
                    pageContent(for: selectedSection, palette: palette)
                }
                .padding(.horizontal, 28)
                .padding(.top, 8)
                .padding(.bottom, 48)
                .frame(maxWidth: selectedSection.contentMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .center)
                .id(selectedSection)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t3.canvasBackground)
    }

    func pageHeader(for section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        return HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .center, spacing: 8) {
                    Text(section.rawValue)
                        .font(WarrenTypography.ui(size: 20, weight: .semibold))
                        .foregroundStyle(palette.ink)
                    if hostOptions.count > 1 && section.scope == .host {
                        Text(currentHostLabel)
                            .font(WarrenTypography.ui(size: 11, weight: .medium))
                            .foregroundStyle(t3.mutedLabel)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(t3.settledBadgeFill, in: Capsule())
                            .lineLimit(1)
                    }
                }
                Text(section.detail)
                    .font(WarrenTypography.ui(size: 12.5, weight: .regular))
                    .foregroundStyle(palette.meta)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 12)

            headerAccessory(for: section, palette: palette)
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    func scopeRow(for section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        HStack(spacing: 8) {
            if section.scope == .thisMac {
                Text("This Mac")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.inkQuiet)
            } else {
                hostScopeChip(palette: palette)
            }
            Text("·")
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.inkFaint)
            Text(section.detail)
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.inkQuiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The Host a page applies to, named the way "This Mac" is, with the
    /// connection dot after it.
    func hostScopeChip(palette: WarrenSettingsPalette) -> some View {
        HStack(spacing: 6) {
            Text(currentHostLabel)
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.inkBody)
                .lineLimit(1)
            connectionDot(hostOptions.first { $0.id == selectedHostID }?.probeState, palette: palette)
        }
    }

    @ViewBuilder
    func headerAccessory(for section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        switch section {
        case .usage:
            WarrenSettingsSegmented(
                options: WarrenUsageRange.allCases.map { ($0, $0.rawValue) },
                selection: $usageRange,
                accessibilityID: "settings.usage.range"
            )
        case .relay, .lanPairing:
            EmptyView()
        default:
            copyLinkButton(for: section, palette: palette)
        }
    }

    func copyLinkButton(for section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        let copied = copyFeedback.confirms(Self.deepLinkCopySource(section))
        return Button {
            copySettingsDeepLink(for: section)
        } label: {
            Group {
                if copied {
                    WarrenKubaiIcon(systemName: "checkmark")
                        .font(.system(size: 12, weight: .medium))
                } else {
                    WarrenDesktopLucideGlyph(kind: .link2, size: 14)
                }
            }
            .foregroundStyle(palette.inkQuiet)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .warrenTooltip(section == .publicAccess ? "Copy setup link" : "Copy link")
        .accessibilityLabel(section == .publicAccess ? "Copy Public Access setup link" : "Copy \(section.rawValue) settings link")
        .accessibilityIdentifier("settings.section.\(section.deepLinkValue).deeplink")
    }

    @ViewBuilder
    func pageContent(for section: SettingsSection, palette: WarrenSettingsPalette) -> some View {
        switch section {
        case .appearance: appearanceSection(palette: palette)
        case .terminal: terminalSection(palette: palette)
        case .splits: splitsSection(palette: palette)
        case .presets: presetsSection(palette: palette)
        case .externalIDEs: externalIDEsSection(palette: palette)
        case .notifications: notificationsSection(palette: palette)
        case .workspaces: workspacesSection(palette: palette)
        case .terminalRuntime: terminalRuntimeSection(palette: palette)
        case .aiTitles: aiTitlesSection(palette: palette)
        case .usage: usageSection(palette: palette)
        case .relay: relaySection(palette: palette)
        case .lanPairing: lanPairingSection(palette: palette)
        case .publicAccess: publicAccessSection(palette: palette)
        case .remoteAccess: accessSection(palette: palette)
        case .access: accessSection(palette: palette)
        }
    }

}

// MARK: - Navigation item

struct WarrenSettingsNavItem: View {
    let section: WarrenDesktopSettingsSection
    let status: WarrenStatusTone?
    let isSelected: Bool
    let palette: WarrenSettingsPalette
    let selectionNamespace: Namespace.ID
    /// Which scope the page belongs to. Drawn only while a search flattens the
    /// two navigation groups.
    var scopeLabel: String? = nil
    let onSelect: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State var hovering = false

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        let sidebarBg = t3.sidebarBackground
        let activeFill = t3.rowActive
        let hoverFill = t3.rowHover
        let idleLabel = t3.sidebarSecondaryLabel
        let idleIcon = t3.sidebarSecondaryLabel
        let activeLabel = t3.foreground
        let ring: Color = isSelected ? activeFill : (hovering ? hoverFill : sidebarBg)
        Button(action: onSelect) {
            HStack(spacing: 8) {
                WarrenDesktopLucideGlyph(kind: section.lucideGlyph, size: 15, lineWidth: 1.55)
                    .foregroundStyle(isSelected || hovering ? activeLabel : idleIcon)
                    .frame(width: 16, height: 16)
                    .overlay(alignment: .topTrailing) {
                        if let status {
                            WarrenSettingsStatusDot(tone: status, ring: ring)
                                .offset(x: 3, y: -3)
                        }
                    }
                Text(section.rawValue)
                    .font(WarrenTypography.ui(size: 13, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected || hovering ? activeLabel : idleLabel)
                    .lineLimit(1)
                Spacer(minLength: 0)
                if let scopeLabel {
                    Text(scopeLabel)
                        .font(WarrenTypography.ui(size: 11, weight: .regular))
                        .foregroundStyle(idleIcon)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: 30)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isSelected ? activeFill : (hovering ? hoverFill : .clear))
            }
            .overlay {
                if isSelected && colorScheme == .light {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(t3.rowActiveBorder, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel(section.rawValue)
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityIdentifier("settings.section.\(section.id)")
        .warrenSemanticElement(
            id: "settings.section.\(section.id)",
            role: .button,
            label: section.rawValue,
            isSelected: isSelected,
            action: onSelect
        )
    }
}

/// Tabs inside the redesigned Access settings page.
enum AccessTab: String, CaseIterable, Hashable {
    case serverless = "Serverless"
    case serverRelay = "Self-hosted Relay"
    case lan = "LAN Pairing"
}

/// A blocking question the Settings page asks before an action that cannot
/// be taken back.
enum SettingsConfirmation: Equatable {
    case rebuildUsage
    case resetRelay
    case revokeDevice(id: String, name: String)
    case rotateRemoteCode
}

// MARK: - App icon choice

/// One colorway of the app icon, drawn at Dock size. Five of these share a
/// row, so the choice is the icon itself rather than a framed preview card.
struct AppIconChoice: View {
    let colorway: WarrenAppIconColorway
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) var colorScheme
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        Button(action: action) {
            VStack(spacing: 6) {
                Group {
                    if let image = WarrenDesktopDockIcon.image(for: colorway) {
                        Image(nsImage: image)
                            .resizable()
                            .interpolation(.high)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 56, height: 56)
                .padding(4)
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isSelected ? palette.primaryFill : (isHovered ? palette.controlBorder : .clear),
                            lineWidth: isSelected ? 2 : 1
                        )
                }
                .scaleEffect(isHovered && !reduceMotion ? 1.04 : 1)

                Text(colorway.displayName)
                    .font(WarrenTypography.ui(size: 11.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? palette.ink : palette.inkQuiet)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("\(colorway.displayName) app icon")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .animation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion), value: isSelected)
        .animation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion), value: isHovered)
    }
}

// MARK: - Appearance preview

/// Miniature Warren window thumbnail for selecting System / Light / Dark
/// appearance directly instead of burying it inside a drop-down menu.
struct AppearanceThemeCard: View {
    let mode: WarrenAppearanceMode
    let subtitle: String
    let isSelected: Bool
    let palette: WarrenSettingsPalette
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                previewThumb
                    .frame(height: 68)
                    .frame(maxWidth: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                isSelected ? palette.primaryFill : (isHovered ? palette.inkFaint : palette.controlBorder),
                                lineWidth: isSelected ? 2 : 1
                            )
                    }

                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mode.displayName)
                            .font(WarrenTypography.ui(size: 12.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.ink : palette.inkBody)
                        Text(subtitle)
                            .font(WarrenTypography.ui(size: 11, weight: .regular))
                            .foregroundStyle(palette.meta)
                    }
                    Spacer(minLength: 0)
                    if isSelected {
                        WarrenDesktopLucideGlyph(kind: .circleCheck, size: 14, lineWidth: 1.75)
                            .foregroundStyle(palette.primaryFill)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("\(mode.displayName) appearance, \(subtitle)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("settings.appearance.mode.\(mode.rawValue)")
        .animation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion), value: isSelected)
        .animation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion), value: isHovered)
    }

    @ViewBuilder
    private var previewThumb: some View {
        switch mode {
        case .light:
            windowSkeleton(isLight: true)
        case .dark:
            windowSkeleton(isLight: false)
        case .system:
            HStack(spacing: 0) {
                windowSkeleton(isLight: true)
                windowSkeleton(isLight: false)
            }
        }
    }

    private func windowSkeleton(isLight: Bool) -> some View {
        let sidebar = isLight ? Color(warrenHex: 0xF5F4_F0) : Color(warrenHex: 0x1111_13)
        let canvas = isLight ? Color(warrenHex: 0xFDFC_F9) : Color(warrenHex: 0x0909_0B)
        let line = isLight ? Color.black.opacity(0.14) : Color.white.opacity(0.16)
        let faint = isLight ? Color.black.opacity(0.07) : Color.white.opacity(0.08)
        let accent = isLight ? Color(warrenHex: 0x1B4E_D8) : Color(warrenHex: 0x346B_F1)

        return HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 4) {
                    Circle().fill(faint).frame(width: 4, height: 4)
                    Circle().fill(faint).frame(width: 4, height: 4)
                    Circle().fill(faint).frame(width: 4, height: 4)
                }
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(accent.opacity(0.7))
                    .frame(width: 24, height: 4)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(line)
                    .frame(width: 20, height: 4)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(faint)
                    .frame(width: 16, height: 4)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(sidebar)

            Rectangle()
                .fill(faint)
                .frame(width: 1)

            VStack(alignment: .leading, spacing: 6) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(line)
                    .frame(width: 36, height: 4)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(faint)
                    .frame(maxWidth: .infinity)
                    .frame(height: 4)
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(faint)
                    .frame(width: 44, height: 4)
                Spacer(minLength: 0)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(canvas)
        }
    }
}

// MARK: - Terminal preview

struct TerminalFontPreview: View {
    let preference: TerminalFontPreference
    let palette: WarrenSettingsPalette
    let title: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let canvas = colorScheme == .dark ? Color(warrenHex: 0x0707_09) : Color(warrenHex: 0xFAF9_F6)
        let headerBg = colorScheme == .dark ? Color.white.opacity(0.03) : Color.black.opacity(0.025)
        let promptTint = colorScheme == .dark ? Color(warrenHex: 0x7E9B_BD) : Color(warrenHex: 0x3B5F_8A)
        let okTint = colorScheme == .dark ? Color(warrenHex: 0x6F9E_87) : Color(warrenHex: 0x3D7A_5E)
        let warnTint = colorScheme == .dark ? Color(warrenHex: 0xBFA2_70) : Color(warrenHex: 0x9C75_36)

        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Circle().fill(palette.inkFaint.opacity(0.35)).frame(width: 6, height: 6)
                    Circle().fill(palette.inkFaint.opacity(0.35)).frame(width: 6, height: 6)
                    Circle().fill(palette.inkFaint.opacity(0.35)).frame(width: 6, height: 6)
                }
                .accessibilityHidden(true)

                Text("zsh")
                    .font(WarrenTypography.ui(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkQuiet)

                Spacer(minLength: 8)

                Text(title)
                    .font(WarrenTypography.codeSmall)
                    .foregroundStyle(palette.meta)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(headerBg)

            Rectangle().fill(palette.rowDivider).frame(height: 1)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("~/warren").foregroundStyle(promptTint)
                    Text("main").foregroundStyle(palette.inkFaint)
                    Text("❯").foregroundStyle(okTint)
                    Text("swift test --filter Settings").foregroundStyle(palette.inkBody)
                }
                HStack(spacing: 6) {
                    Text("✓").foregroundStyle(okTint)
                    Text("43 tests passed · 0 failures (1.2s)").foregroundStyle(palette.inkQuiet)
                }
                HStack(spacing: 6) {
                    Text("~/warren").foregroundStyle(promptTint)
                    Text("main").foregroundStyle(palette.inkFaint)
                    Text("❯").foregroundStyle(okTint)
                    Text("git status --short").foregroundStyle(palette.inkBody)
                }
                HStack(spacing: 6) {
                    Text(" M").foregroundStyle(warnTint)
                    Text("Sources/WarrenDesktop/SettingsView.swift").foregroundStyle(palette.inkQuiet)
                }
                HStack(spacing: 6) {
                    Text("~/warren").foregroundStyle(promptTint)
                    Text("main").foregroundStyle(palette.inkFaint)
                    Text("❯").foregroundStyle(okTint)
                    Rectangle()
                        .fill(palette.inkQuiet.opacity(0.65))
                        .frame(width: 6, height: max(10, preference.size))
                }
            }
            .font(.custom(preference.family, size: preference.size))
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(minHeight: 136, maxHeight: 168, alignment: .topLeading)
            .clipped()
            .background(canvas)
        }
    }
}

// MARK: - Flowing chips

struct FlowingChips: View {
    let tokens: [(String, String)]
    let palette: WarrenSettingsPalette
    let onInsert: (String) -> Void

    let columns = [GridItem(.adaptive(minimum: 118), spacing: 6)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 6) {
            ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                WarrenSettingsTokenChip(token: token.0) {
                    onInsert(token.0)
                }
                .warrenTooltip(token.1)
            }
        }
    }

}

struct InstalledIDE: Identifiable {
    let id: String
    let name: String
    let path: String
    let icon: NSImage
}
