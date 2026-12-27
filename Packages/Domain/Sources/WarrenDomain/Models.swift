import Foundation

public struct Host: Identifiable, Codable, Hashable, Sendable {
    public let id: HostID
    public var name: String

    public init(id: HostID = HostID(), name: String) {
        self.id = id
        self.name = name
    }
}

public struct WarrenTask: Identifiable, Codable, Hashable, Sendable {
    public let id: TaskID
    public let hostID: HostID
    public var name: String
    public var source: String?
    public var externalID: String?
    public var url: URL?
    public var pinned: Bool
    public var order: Int

    public init(
        id: TaskID = TaskID(),
        hostID: HostID,
        name: String,
        source: String? = nil,
        externalID: String? = nil,
        url: URL? = nil,
        pinned: Bool = false,
        order: Int = 0
    ) {
        self.id = id
        self.hostID = hostID
        self.name = name
        self.source = source
        self.externalID = externalID
        self.url = url
        self.pinned = pinned
        self.order = order
    }
}

public struct Project: Identifiable, Codable, Hashable, Sendable {
    public let id: ProjectID
    public let hostID: HostID
    public var name: String
    public var rootPath: String
    /// Optional executable used to initialize newly created worktrees.
    public var setupScript: String?
    /// Whether this project automatically imports every existing Git
    /// worktree. The policy belongs to the project, not the Host.
    public var autoImportGitWorktrees: Bool
    public var pinned: Bool
    /// Host-owned sidebar order. Zero is the legacy fallback (creation order).
    public var order: Int
    /// When the Project last went from no running Session to one; `nil` while
    /// none runs, and on Hosts that predate the stamp.
    public var activeSince: Date?

    public init(
        id: ProjectID = ProjectID(),
        hostID: HostID,
        name: String,
        rootPath: String,
        setupScript: String? = nil,
        autoImportGitWorktrees: Bool = false,
        pinned: Bool = false,
        order: Int = 0,
        activeSince: Date? = nil
    ) {
        self.id = id
        self.hostID = hostID
        self.name = name
        self.rootPath = rootPath
        self.setupScript = setupScript
        self.autoImportGitWorktrees = autoImportGitWorktrees
        self.pinned = pinned
        self.order = order
        self.activeSince = activeSince
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case hostID
        case name
        case rootPath
        case setupScript
        case autoImportGitWorktrees
        case pinned
        case order
        case activeSince
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(ProjectID.self, forKey: .id)
        hostID = try container.decode(HostID.self, forKey: .hostID)
        name = try container.decode(String.self, forKey: .name)
        rootPath = try container.decode(String.self, forKey: .rootPath)
        setupScript = try container.decodeIfPresent(String.self, forKey: .setupScript)
        autoImportGitWorktrees = try container.decodeIfPresent(Bool.self, forKey: .autoImportGitWorktrees) ?? false
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0
        activeSince = try container.decodeIfPresent(Date.self, forKey: .activeSince)
    }
}

/// Live merge status projected by the Host for a workspace worktree.
///
/// The value is intentionally optional on `Workspace`: older Host snapshots
/// and root workspaces do not carry merge information.
public enum WorkspaceMergeState: String, Codable, CaseIterable, Hashable, Sendable {
    case merged
    case unmerged

    public var accessibilityLabel: String {
        switch self {
        case .merged: "Merged to default branch"
        case .unmerged: "Not merged to default branch"
        }
    }
}

/// Classification of a Workspace on a Host.
///
/// Git-backed projects own `root` and `worktree` workspaces; `directory`
/// workspaces point at an arbitrary local or remote directory without a
/// parent Project.
public enum WorkspaceKind: String, Codable, CaseIterable, Hashable, Sendable {
    case root
    case worktree
    case directory
}

public struct Workspace: Identifiable, Codable, Hashable, Sendable {
    public let id: WorkspaceID
    public let projectID: ProjectID?
    public var taskID: TaskID?
    public var kind: WorkspaceKind?
    public var name: String
    public var path: String
    public var branch: String?
    public var pinned: Bool
    /// Live merge status overlaid by the Host roster; it is absent for legacy
    /// snapshots and workspaces whose status is not currently known.
    public var mergeState: WorkspaceMergeState?
    /// True only when Warren created the Git worktree directory. Imported
    /// checkouts remain user-owned and must not be deleted by Warren.
    public var managedWorktree: Bool
    /// Git's lock marker for this worktree. Locked checkouts are preserved.
    public var worktreeLocked: Bool
    /// Host-owned sidebar order within its project (or among standalone
    /// directory workspaces when `projectID` is nil). Zero is the legacy
    /// fallback (creation order).
    public var order: Int
    public var createdAt: Date?
    /// When a Session here last started, ended, closed, or moved; `nil` until
    /// that first happens, when `createdAt` stands in.
    public var lastActivityAt: Date?

    public init(
        id: WorkspaceID = WorkspaceID(),
        projectID: ProjectID? = nil,
        taskID: TaskID? = nil,
        kind: WorkspaceKind? = nil,
        name: String,
        path: String,
        branch: String? = nil,
        pinned: Bool = false,
        mergeState: WorkspaceMergeState? = nil,
        managedWorktree: Bool = false,
        worktreeLocked: Bool = false,
        order: Int = 0,
        createdAt: Date? = nil,
        lastActivityAt: Date? = nil
    ) {
        self.id = id
        self.projectID = projectID
        self.taskID = taskID
        self.kind = kind
        self.name = name
        self.path = path
        self.branch = branch
        self.pinned = pinned
        self.mergeState = mergeState
        self.managedWorktree = managedWorktree
        self.worktreeLocked = worktreeLocked
        self.order = order
        self.createdAt = createdAt
        self.lastActivityAt = lastActivityAt
    }

    /// True when this Workspace is a standalone directory not owned by a Git
    /// Project.
    public var isDirectoryWorkspace: Bool {
        kind == .directory || projectID == nil
    }

    /// The moment this Workspace was last active, as far as the Host can say.
    public var lastActiveAt: Date? { lastActivityAt ?? createdAt }

    private enum CodingKeys: String, CodingKey {
        case id
        case projectID
        case taskID
        case kind
        case name
        case path
        case branch
        case pinned
        case mergeState
        case managedWorktree
        case worktreeLocked
        case order
        case createdAt
        case lastActivityAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(WorkspaceID.self, forKey: .id)
        projectID = try container.decodeIfPresent(ProjectID.self, forKey: .projectID)
        taskID = try container.decodeIfPresent(TaskID.self, forKey: .taskID)
        kind = try container.decodeIfPresent(WorkspaceKind.self, forKey: .kind)
        name = try container.decode(String.self, forKey: .name)
        path = try container.decode(String.self, forKey: .path)
        branch = try container.decodeIfPresent(String.self, forKey: .branch)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        mergeState = try container.decodeIfPresent(WorkspaceMergeState.self, forKey: .mergeState)
        managedWorktree = try container.decodeIfPresent(Bool.self, forKey: .managedWorktree) ?? false
        worktreeLocked = try container.decodeIfPresent(Bool.self, forKey: .worktreeLocked) ?? false
        order = try container.decodeIfPresent(Int.self, forKey: .order) ?? 0
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
        lastActivityAt = try container.decodeIfPresent(Date.self, forKey: .lastActivityAt)
    }
}

public struct TerminalSession: Identifiable, Codable, Hashable, Sendable {
    public let id: TerminalSessionID
    public let workspaceID: WorkspaceID
    public var epoch: UInt64
    public var sequence: UInt64

    public init(
        id: TerminalSessionID = TerminalSessionID(),
        workspaceID: WorkspaceID,
        epoch: UInt64 = 0,
        sequence: UInt64 = 0
    ) {
        self.id = id
        self.workspaceID = workspaceID
        self.epoch = epoch
        self.sequence = sequence
    }
}

/// The durable lifecycle of Warren's terminal resource. Client connectivity,
/// runtime probing, and agent activity are separate observations.
public enum TerminalSessionLifecycle: String, Codable, Hashable, Sendable {
    case running
    case ended
}

public struct TerminalAttachment: Identifiable, Codable, Hashable, Sendable {
    public let id: TerminalAttachmentID
    public let sessionID: TerminalSessionID
    public let clientID: ClientID

    public init(
        id: TerminalAttachmentID = TerminalAttachmentID(),
        sessionID: TerminalSessionID,
        clientID: ClientID
    ) {
        self.id = id
        self.sessionID = sessionID
        self.clientID = clientID
    }
}

public struct Client: Identifiable, Codable, Hashable, Sendable {
    public let id: ClientID
    public var name: String

    public init(id: ClientID = ClientID(), name: String) {
        self.id = id
        self.name = name
    }
}

/// A device-local layout. Its geometry is not shared across clients or owned by the host.
public struct ClientLayout: Codable, Hashable, Sendable {
    public let clientID: ClientID
    public var sidebarWidth: Double
    public var sidebarCollapsed: Bool
    public var windowSize: LayoutSize?

    public init(
        clientID: ClientID,
        sidebarWidth: Double = 240,
        sidebarCollapsed: Bool = false,
        windowSize: LayoutSize? = nil
    ) {
        self.clientID = clientID
        self.sidebarWidth = sidebarWidth
        self.sidebarCollapsed = sidebarCollapsed
        self.windowSize = windowSize
    }
}

public struct LayoutSize: Codable, Hashable, Sendable {
    public let width: Double
    public let height: Double

    /// Layout dimensions must be finite and strictly positive.
    public init?(width: Double, height: Double) {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else { return nil }
        self.width = width
        self.height = height
    }
}

public struct TerminalSize: Codable, Hashable, Sendable {
    public let columns: Int
    public let rows: Int

    /// A terminal cannot have a zero or negative viewport.
    public init?(columns: Int, rows: Int) {
        guard columns > 0, rows > 0 else { return nil }
        self.columns = columns
        self.rows = rows
    }
}

public struct ControlLease: Identifiable, Codable, Hashable, Sendable {
    public let id: ControlLeaseID
    public let sessionID: TerminalSessionID
    public let attachmentID: TerminalAttachmentID
    public var issuedAt: Date
    public var expiresAt: Date

    public init?(
        id: ControlLeaseID = ControlLeaseID(),
        sessionID: TerminalSessionID,
        attachmentID: TerminalAttachmentID,
        issuedAt: Date,
        expiresAt: Date
    ) {
        guard expiresAt > issuedAt else { return nil }
        self.id = id
        self.sessionID = sessionID
        self.attachmentID = attachmentID
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }

    /// A lease is active at its issue instant and ceases to be active at expiry.
    public func isActive(at date: Date) -> Bool {
        issuedAt <= date && date < expiresAt
    }
}

public struct RecoveryAnchor: Codable, Hashable, Sendable {
    public let epoch: UInt64
    public let sequence: UInt64

    public init(epoch: UInt64, sequence: UInt64) {
        self.epoch = epoch
        self.sequence = sequence
    }
}

/// The session template Warren used to launch a terminal. This is a UI-facing
/// hint on the durable Host record: the runtime itself only sees a shell and
/// an optional launch command, so an unknown future kind can never make a
/// session unrecoverable.
public enum TerminalSessionKind: String, Codable, CaseIterable, Hashable, Sendable {
    case shell
    case claude
    case codex
    case opencode
    case pi
    case qoder
    case antigravity
    case trae
    case custom
    /// A Warren-owned Chromium. It has no PTY and no provider, so it is neither
    /// a shell template nor an Agent: the runtime renders a viewer instead of a
    /// terminal surface.
    case browser

    public var displayName: String {
        switch self {
        case .shell: "Shell"
        case .claude: "Claude Code"
        case .codex: "Codex"
        case .opencode: "OpenCode"
        case .pi: "Pi"
        case .qoder: "Qoder"
        case .antigravity: "Antigravity"
        case .trae: "Trae Agent"
        case .custom: "Custom"
        case .browser: "Browser"
        }
    }

}

/// Lifecycle activity observed from an external Agent Conversation. Human
/// attention is carried separately by AgentStatus.Attention.
public enum AgentActivityState: String, Codable, CaseIterable, Hashable, Sendable {
    case working
    case blocked
    case failed
    case ready
    case exited
}

public enum AgentAttentionKind: String, Codable, CaseIterable, Hashable, Sendable {
    case input
    case approval
}

/// Bounded, provider-neutral metadata explaining why a person should inspect
/// an agent session. Transcript content and secrets never cross this boundary.
public struct AgentAttention: Codable, Hashable, Sendable {
    public let kind: AgentAttentionKind
    public let reason: String
    public let requestID: String?
    public let since: String?

    public init(
        kind: AgentAttentionKind,
        reason: String,
        requestID: String? = nil,
        since: String? = nil
    ) {
        self.kind = kind
        self.reason = reason
        self.requestID = requestID
        self.since = since
    }

    private enum CodingKeys: String, CodingKey {
        case kind
        case reason
        case requestID = "requestId"
        case since
    }
}

public struct AgentStatus: Codable, Hashable, Sendable {
    public let activity: AgentActivityState
    public let attention: AgentAttention?

    public init(
        activity: AgentActivityState,
        attention: AgentAttention? = nil
    ) {
        self.activity = activity
        self.attention = attention
    }
}

/// A value-only request for starting one terminal session.
///
/// The durable `kind` describes what was launched. The command and title stay
/// explicit because future user-defined presets may share a kind while using
/// different commands. No UI callback or runtime handle crosses this boundary.
public struct TerminalSessionLaunchRequest: Hashable, Sendable {
    public let requestID: UUID?
    public let kind: TerminalSessionKind
    public let command: String?
    /// An explicit user-chosen session name. Built-in presets leave this nil:
    /// their launch title is presentation copy owned by the caller's catalog
    /// and must not become the session's user-set custom title, which would
    /// suppress automatic AI title generation. Only a real user naming action
    /// (CLI `--title`, an input field, a future user-defined preset) sets it.
    public let title: String?
    /// `"acp"` drives the Agent over the Agent Client Protocol with no
    /// terminal (RFC 0023); nil runs the provider's TUI in a terminal. The Host
    /// picks the ACP server itself, so an ACP request carries no command.
    public let agentHandler: String?

    public init(
        requestID: UUID? = nil,
        kind: TerminalSessionKind,
        command: String? = nil,
        title: String? = nil,
        agentHandler: String? = nil
    ) {
        let normalizedCommand = command?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedTitle = title?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedHandler = agentHandler?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.requestID = requestID
        self.kind = kind
        self.command = normalizedCommand?.isEmpty == false ? normalizedCommand : nil
        self.title = normalizedTitle?.isEmpty == false ? normalizedTitle : nil
        self.agentHandler = normalizedHandler?.isEmpty == false ? normalizedHandler : nil
    }

    /// Whether this request creates an ACP Session, which has no terminal.
    public var isConversation: Bool { agentHandler == "acp" }

    public static let shell = Self(kind: .shell)
    public static let claude = Self(kind: .claude, command: "claude")
    /// Warren owns and verifies its managed lifecycle hook. This flag bypasses
    /// only Codex's hook trust prompt; it does not bypass command approvals or
    /// the sandbox.
    public static let codex = Self(
        kind: .codex,
        command: "codex --dangerously-bypass-hook-trust"
    )
    public static let opencode = Self(
        kind: .opencode,
        command: "opencode"
    )
    public static let pi = Self(
        kind: .pi,
        command: "pi"
    )
    public static let qoder = Self(
        kind: .qoder,
        command: "qoder"
    )
    public static let antigravity = Self(
        kind: .antigravity,
        command: "agy"
    )
    public static let trae = Self(
        kind: .trae,
        command: "trae-cli interactive"
    )

    public func identified(by requestID: UUID = UUID()) -> Self {
        Self(
            requestID: self.requestID ?? requestID,
            kind: kind,
            command: command,
            title: title
        )
    }
}
