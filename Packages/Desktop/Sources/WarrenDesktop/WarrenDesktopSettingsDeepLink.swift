import Foundation

/// Stable section identifiers used by Warren settings deep links.
///
/// The display labels remain a UI concern; these values are intentionally
/// lowercase and stable so links can survive copy changes and localization.
public enum WarrenDesktopSettingsSection: String, CaseIterable, Identifiable, Sendable {
    case appearance = "Appearance"
    case terminal = "Terminal"
    case splits = "Splits"
    case presets = "Launch Commands"
    case externalIDEs = "Editors"
    case notifications = "Notifications"
    case workspaces = "Workspaces"
    case terminalRuntime = "Terminal Runtime"
    case aiTitles = "AI Titles"
    case usage = "Usage"
    case relay = "Relay"
    case lanPairing = "LAN Pairing"
    case publicAccess = "Public Access"
    case remoteAccess = "Remote Access"
    /// One page for every way another device reaches this Host: the serverless
    /// relay, the enrolled Relay, the LAN PIN window, and the public Web route.
    case access = "Access"

    public var id: String { rawValue }

    /// The pages the navigation lists. Splits and Terminal Runtime live inside
    /// Terminal, Editors lives inside Workspaces, Notifications lives inside
    /// Appearance, and Relay/LAN/Public/Remote live inside Access. Every older
    /// case stays for deep-link compatibility.
    public static var allCases: [WarrenDesktopSettingsSection] {
        [.appearance, .terminal, .presets, .aiTitles, .usage, .workspaces, .access]
    }

    /// Whether the page edits a preference on this Mac or a value stored on the
    /// selected Host. The navigation reads the two scopes as separate groups,
    /// which is what keeps "which machine am I editing" answerable at a glance.
    public var scope: WarrenDesktopSettingsScope {
        switch self {
        case .appearance, .terminal, .splits, .presets, .externalIDEs, .notifications:
            .thisMac
        case .workspaces, .terminalRuntime, .aiTitles, .usage, .relay, .lanPairing, .publicAccess,
             .remoteAccess, .access:
            .host
        }
    }

    public var deepLinkValue: String {
        switch self {
        case .appearance: "appearance"
        case .terminal: "terminal"
        case .splits: "splits"
        case .presets: "presets"
        case .externalIDEs: "external-ides"
        case .notifications: "notifications"
        case .workspaces: "workspaces"
        case .terminalRuntime: "terminal-runtime"
        case .aiTitles: "ai-titles"
        case .usage: "usage"
        case .relay: "relay"
        case .lanPairing: "lan-pairing"
        case .publicAccess: "public-access"
        case .remoteAccess: "remote-access"
        case .access: "access"
        }
    }

    /// Parses a deep-link value. `terminal-font` and `terminal-title` still
    /// resolve to the merged Terminal page, and `usage-overview` to Usage, so
    /// links copied before the redesign keep working.
    public init?(deepLinkValue: String) {
        switch deepLinkValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "appearance", "theme", "light", "dark", "notifications", "notification": self = .appearance
        case "terminal", "terminal-font", "terminal-title", "font", "title",
             "splits", "split", "panes", "terminal-runtime", "runtime": self = .terminal
        case "presets", "launch-commands", "launch": self = .presets
        case "workspaces", "workspace", "external-ides", "external-ide", "ides", "editors": self = .workspaces
        case "ai-titles", "ai-title", "openai", "openai-titles": self = .aiTitles
        case "usage", "usage-overview", "overview", "usage-summary", "stats", "usage-stats", "cost":
            self = .usage
        // The four older pages are blocks of Access now; their links still land
        // on the page that holds them.
        case "access", "reach", "remote-access", "remote", "serverless", "bolthole",
             "relay", "lan-pairing", "lan-pairing-window", "pairing",
             "public-access", "publicaccess", "public": self = .access
        default: return nil
        }
    }
}

/// Semantic navigation group in the Settings sidebar, modeled after T3 Code's
/// `ALL_SETTINGS_NAV_GROUPS`. Groups with `headingHidden == true` are set apart
/// by vertical spacing alone.
public struct WarrenDesktopSettingsNavGroup: Identifiable, Equatable, Sendable {
    public let id: String
    public let heading: String
    public let headingHidden: Bool
    public let sections: [WarrenDesktopSettingsSection]

    public init(
        id: String,
        heading: String,
        headingHidden: Bool = false,
        sections: [WarrenDesktopSettingsSection]
    ) {
        self.id = id
        self.heading = heading
        self.headingHidden = headingHidden
        self.sections = sections
    }

    public static let allGroups: [WarrenDesktopSettingsNavGroup] = [
        WarrenDesktopSettingsNavGroup(
            id: "preferences",
            heading: "Preferences",
            headingHidden: true,
            sections: [.appearance, .terminal]
        ),
        WarrenDesktopSettingsNavGroup(
            id: "agents",
            heading: "Agents",
            sections: [.presets, .aiTitles, .usage]
        ),
        WarrenDesktopSettingsNavGroup(
            id: "workspace",
            heading: "Workspace",
            sections: [.workspaces]
        ),
        WarrenDesktopSettingsNavGroup(
            id: "connections",
            heading: "Connections",
            sections: [.access]
        ),
    ]
}

/// Which store a Settings page writes to.
public enum WarrenDesktopSettingsScope: Sendable {
    /// `@AppStorage` preferences that belong to this Mac alone.
    case thisMac
    /// Values kept on the selected Host's daemon.
    case host
}

/// Relay join values carried by a Warren settings link. The enrollment key is
/// a short-lived bearer credential; callers must not log or persist the URL.
/// Host identity and the long-lived daemon credential are created locally by
/// Headless after the key is claimed.
public struct WarrenDesktopRelayPrefill: Equatable, Sendable {
    public let relayURL: String?
    public let enrollmentKey: String?

    public init(
        relayURL: String? = nil,
        enrollmentKey: String? = nil
    ) {
        self.relayURL = Self.nonEmpty(relayURL)
        self.enrollmentKey = Self.nonEmpty(enrollmentKey)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// Values that may be carried by a Public Access route setup link.
public struct WarrenDesktopPublicAccessPrefill: Equatable, Sendable {
    public let publicHostname: String?
    public let pathPrefix: String?

    public init(
        publicHostname: String? = nil,
        pathPrefix: String? = nil
    ) {
        self.publicHostname = Self.nonEmpty(publicHostname)
        self.pathPrefix = Self.nonEmpty(pathPrefix)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// The canonical `warren://settings` deep link.
///
/// Public Access and Relay links carry different setup values. They remain
/// separate sections so a route address cannot be mistaken for an enrollment
/// ticket.
public struct WarrenDesktopSettingsDeepLink: Equatable, Sendable {
    public static let scheme = "warren"
    public static let host = "settings"

    public let section: WarrenDesktopSettingsSection
    public let publicAccess: WarrenDesktopPublicAccessPrefill?
    public let relay: WarrenDesktopRelayPrefill?

    public init(
        section: WarrenDesktopSettingsSection,
        publicAccess: WarrenDesktopPublicAccessPrefill? = nil,
        relay: WarrenDesktopRelayPrefill? = nil
    ) {
        self.section = section
        self.publicAccess = section == .access ? publicAccess : nil
        self.relay = section == .access ? relay : nil
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              url.host?.lowercased() == Self.host else {
            return nil
        }

        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        // Keep the first value for duplicate keys. A malformed link should
        // be ignored or handled deterministically, never crash URL opening.
        var query: [String: String] = [:]
        for item in components?.queryItems ?? [] {
            guard let value = item.value else { continue }
            let key = item.name.lowercased()
            if query[key] == nil {
                query[key] = value
            }
        }
        let pathSection = url.path
            .split(separator: "/")
            .first
            .map(String.init)
        guard let sectionValue = query["section"] ?? pathSection,
              let section = WarrenDesktopSettingsSection(deepLinkValue: sectionValue) else {
            return nil
        }

        self.section = section
        guard section == .access else {
            self.publicAccess = nil
            self.relay = nil
            return
        }

        if query["relayurl"] != nil || query["enrollmentkey"] != nil || query["key"] != nil {
            let relayURL = Self.nonEmpty(query["relayurl"])
            let enrollmentKey = Self.nonEmpty(query["enrollmentkey"] ?? query["key"])
            let hasRelayValues = [relayURL, enrollmentKey].contains { $0 != nil }
            self.relay = hasRelayValues
                ? WarrenDesktopRelayPrefill(
                    relayURL: relayURL,
                    enrollmentKey: enrollmentKey
                )
                : nil
            self.publicAccess = nil
            return
        }

        self.relay = nil

        let publicHostname = Self.nonEmpty(query["publichostname"] ?? query["hostname"])
        let pathPrefix = Self.nonEmpty(query["pathprefix"] ?? query["path"])
        let hasPublicAccessValues = [publicHostname, pathPrefix].contains { $0 != nil }
        self.publicAccess = hasPublicAccessValues
            ? WarrenDesktopPublicAccessPrefill(
                publicHostname: publicHostname,
                pathPrefix: pathPrefix
            )
            : nil
    }

    public var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = Self.host
        var items = [URLQueryItem(name: "section", value: section.deepLinkValue)]

        if let relay {
            if let relayURL = relay.relayURL {
                items.append(URLQueryItem(name: "relayUrl", value: relayURL))
            }
            if let enrollmentKey = relay.enrollmentKey {
                items.append(URLQueryItem(name: "enrollmentKey", value: enrollmentKey))
            }
        } else if let publicAccess {
            if let publicHostname = publicAccess.publicHostname {
                items.append(URLQueryItem(name: "publicHostname", value: publicHostname))
            }
            if let pathPrefix = publicAccess.pathPrefix {
                items.append(URLQueryItem(name: "pathPrefix", value: pathPrefix))
            }
        }

        components.queryItems = items
        return components.url
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
