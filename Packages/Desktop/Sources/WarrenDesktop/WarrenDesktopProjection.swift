import Foundation
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain

/// A project and its device-local workspace rows for the desktop shell.
///
/// This is a value projection. It carries no Host process, persistence, or
/// transport behavior, and can therefore be rebuilt from Host/Client state
/// whenever the composition root receives an update.
public struct WarrenDesktopProjectGroup: Identifiable, Hashable, Sendable {
    public let project: Project
    public let workspaces: [Workspace]

    public var id: Project.ID { project.id }

    public init(project: Project, workspaces: [Workspace] = []) {
        self.project = project
        self.workspaces = workspaces
    }
}

public struct WarrenDesktopTaskGroup: Identifiable, Hashable, Sendable {
    public let task: WarrenTask
    public let workspaces: [Workspace]

    public var id: TaskID { task.id }

    public init(task: WarrenTask, workspaces: [Workspace] = []) {
        self.task = task
        self.workspaces = workspaces
    }
}

/// The workspace-level activity presentation keeps the highest-priority
/// state while also counting visible tabs whose agents are currently working.
/// A workspace row can therefore show both actionable state and concurrency
/// without rescanning the session graph during every SwiftUI render.
public struct WarrenDesktopWorkspaceActivitySummary: Hashable, Sendable {
    /// The most actionable mark among the Workspace's Sessions.
    ///
    /// This is a mark rather than a bare lifecycle value because the rollup is
    /// the only thing a collapsed Workspace row has to go on. Reducing to the
    /// lifecycle first threw away what the Host was asking for, so a Workspace
    /// holding an Agent that wanted an approval looked exactly like one holding
    /// an Agent that had merely stopped.
    public let mark: WarrenActivityMark?
    public let activeTabCount: Int

    public var activity: AgentActivityState? { mark?.activityState }

    public init(
        mark: WarrenActivityMark? = nil,
        activeTabCount: Int = 0
    ) {
        self.mark = mark
        self.activeTabCount = max(activeTabCount, 0)
    }
}

/// An existing Git worktree shown by the project import picker. The candidate
/// remains visible after import so the UI can render it disabled and explain
/// that the operation is one-time.
public struct WarrenDesktopWorktreeCandidate: Identifiable, Hashable, Sendable {
    public let path: String
    public let name: String
    public let branch: String?
    public let locked: Bool
    public let imported: Bool
    public let workspaceID: WorkspaceID?

    public var id: String { path }

    public init(
        path: String,
        name: String,
        branch: String? = nil,
        locked: Bool = false,
        imported: Bool = false,
        workspaceID: WorkspaceID? = nil
    ) {
        self.path = path
        self.name = name
        self.branch = branch
        self.locked = locked
        self.imported = imported
        self.workspaceID = workspaceID
    }
}

/// Desktop read model for a Host-owned Warren Terminal Session. `tabID` is
/// present only when the current Window Layout contains an entry for it.
public struct WarrenDesktopSession: Identifiable, Hashable, Sendable {
    public let id: TerminalSessionID
    public let workspaceID: WorkspaceID?
    public let tabID: String?
    public let title: String
    public let customTitle: String?
    public let pinned: Bool
    public let kind: TerminalSessionKind
    /// The Agent provider family the Host has bound to this Session, when it
    /// differs from the durable `kind`.
    ///
    /// A shell can become Agent-backed after launch: the user starts `claude`
    /// inside it and the Host records the binding. The Session's Warren kind
    /// stays `.shell` — that is what was launched, and Warren does not rewrite
    /// history — so presentation must read the binding to name the provider.
    public let agentProvider: TerminalSessionKind?
    public let state: WarrenDesktopSessionState
    public let agentStatus: AgentStatus?
    /// Whether this Agent session has completed at least one turn (either
    /// observed via the Host's `agentTurn` cursor or via a live
    /// `working`/`blocked` -> `ready` transition on this client).
    ///
    /// A freshly launched Agent CLI reports `activity == .ready` while sitting
    /// at its initial empty prompt; keeping this flag separate prevents the UI
    /// from labeling an untouched Agent as `Done`.
    public let hasCompletedAgentTurn: Bool
    /// The last client-observed activity transition. This is intentionally
    /// separate from `AgentStatus`, whose wire representation has no
    /// activity timestamp.
    public let activityUpdatedAt: Date?
    /// When the Host created the Session, for the "nothing run yet" duration.
    public let createdAt: Date?
    public let runtimeProcess: String
    /// The foreground command line including arguments, e.g. `npm run dev`.
    /// Empty when the Host has no foreground probe data.
    public let runtimeCommandLine: String
    public let workingDirectory: String
    /// The shell's live OSC 133 prompt state. Nil when the shell reported no
    /// marker, which is not the same as sitting at an empty prompt.
    public let shellState: WarrenDesktopShellState?
    /// The lifecycle this person has already seen for this Session, on this
    /// device.
    ///
    /// Device-local presentation state, in the same tier as Tab order: it says
    /// what was read here, which another client cannot know and the Host has no
    /// business storing. It retires a completion notice and nothing else — see
    /// `WarrenActivityMark.isAcknowledgeable`.
    public let acknowledgedActivity: AgentActivityState?
    /// A working Agent's current step, and the last primary fact the row
    /// showed for it. The second line keeps `primaryLine` when a turn has
    /// neither a tool step nor a plan entry, so the row holds its previous
    /// text instead of falling to a foreground command or a past turn.
    public let currentStep: String?
    /// The last non-empty primary fact a working row showed. Carried forward
    /// while the Session works; see `currentStep`.
    public let primaryLine: String?
    /// What the Session last did, as one line in the past tense ("Ran swift
    /// test", "Worked 1m 12s"), folded on this client from the same event stream
    /// and frozen when the turn ends.
    ///
    /// `currentStep` answers "what is it doing" and is cleared at every turn
    /// boundary; this answers "what did it last do", which is what a resting
    /// row has left to say. Nil until the Session has done anything this client
    /// has seen.
    public let lastActivity: String?
    /// The Host's sentence for the last completed turn ("Fixed the resize
    /// race, added 3 tests"). A resting Agent row prefers it to its counts;
    /// nil whenever the Host could not ask a model, which is why the counts
    /// stay as the fallback rather than as a footnote.
    public let resultSentence: String?
    /// Whether the Host can name this Session from its conversation on
    /// request right now. The Host knows both halves — the Agent has
    /// recorded a user and an assistant text, and a title endpoint is
    /// configured — so the row asks it rather than guessing.
    public let titleRegeneratable: Bool
    /// The Session's plan and context, and this turn's action counts, folded
    /// on this client from the same event stream as `currentStep`. They are the
    /// sidebar's second line's numbers; see `secondLine`.
    public let plan: WarrenDesktopPlanProgress?
    public let context: WarrenDesktopContextUsage?
    /// This turn's action counts, heaviest first by the sidebar's own priority
    /// (Edited > Ran > Fetched > Searched > Read). Empty until the turn has
    /// settled a countable action.
    public let turnCounts: [String]
    /// When the current turn started, so a running row can show how long it has
    /// run. Nil when the client's history starts mid-turn, because a duration
    /// measured from a guessed start is worse than none.
    public let turnStartedAt: Date?
    /// The subagents this Session spawned, in first-seen order. They are the
    /// Session's children, not Sessions of their own; see `WarrenDesktopSubagent`.
    public let subagents: [WarrenDesktopSubagent]
    /// Why this Session's runtime ended, when it did. Nil while it runs, and nil
    /// for a stopped record whose end the Host could not classify.
    public let endReason: WarrenDesktopEndReason?
    /// The one action a stopped Tab offers, or nil when this Session has nothing
    /// left to continue.
    public let stoppedAction: WarrenDesktopStoppedAction?
    /// Whether this Conversation Session is a Lead (RFC 0024): one of its own
    /// assistant messages references a Crew member. This is presentation state
    /// read from the client's own conversation, not a Host fact.
    public let isLead: Bool
    /// Whether the Lead has an unanswered decision or checklist. A Lead's
    /// request is a message marker, so the Host's own `blocked` status does not
    /// know about it; the client raises the row's mark to the attention tier.
    public let leadNeedsAttention: Bool
    /// Chronological prior agent providers observed on this Session before the
    /// current provider, used to render T3-style stacked provider glyphs.
    public let providerHistory: [TerminalSessionKind]

    /// The OSC 7501 mark for a program that reported its own state, when no
    /// Agent status already describes this Session. Nil for a plain shell whose
    /// programs never reported, and for a program that is merely idle.
    public let programStatusMark: WarrenActivityMark?
    /// The program's own one-line message, when it sent one. Used as the mark's
    /// hover tooltip instead of the generic state word.
    public let programStatusMessage: String?
    /// The root record's own label from the same report, which the protocol
    /// calls the window title. Nil when the program sent none.
    public let programStatusTitle: String?

    public var activity: AgentActivityState? { agentStatus?.activity }

    /// Whether this Session's runtime is gone and the pane shows what it left.
    /// A stopped Session never attaches, never takes input, and never reports
    /// activity.
    public var isStopped: Bool { state == .exited }

    /// The kind every presentation surface should name and draw an icon for.
    ///
    /// This resolves the Agent binding over the durable kind, so a `claude`
    /// running inside a shell Session reads as Claude Code instead of as a
    /// plain terminal. Behavior that depends on what Warren launched must keep
    /// using `kind`.
    public var presentedKind: TerminalSessionKind {
        SessionTitle.presentedKind(kind, agentProvider: agentProvider)
    }

    /// Warren's structured Agent view is available for integrated providers
    /// and for a shell that the Host has promoted through an Agent binding.
    public var isAgentSession: Bool {
        switch presentedKind {
        case .claude, .codex, .opencode, .pi, .qoder, .antigravity:
            true
        case .shell, .custom:
            agentStatus != nil
        case .trae, .browser:
            false
        }
    }

    /// Single display-name rule: a user-set custom title wins, otherwise the
    /// generated default title is shown.
    public var displayTitle: String {
        let custom = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return custom.isEmpty ? title : custom
    }

    public init(
        id: TerminalSessionID,
        workspaceID: WorkspaceID? = nil,
        tabID: String? = nil,
        title: String,
        customTitle: String? = nil,
        pinned: Bool = false,
        kind: TerminalSessionKind = .shell,
        agentProvider: TerminalSessionKind? = nil,
        state: WarrenDesktopSessionState = .attached,
        activity: AgentActivityState? = nil,
        agentStatus: AgentStatus? = nil,
        hasCompletedAgentTurn: Bool = false,
        activityUpdatedAt: Date? = nil,
        createdAt: Date? = nil,
        runtimeProcess: String = "",
        runtimeCommandLine: String = "",
        workingDirectory: String = "",
        shellState: WarrenDesktopShellState? = nil,
        acknowledgedActivity: AgentActivityState? = nil,
        programStatusMark: WarrenActivityMark? = nil,
        programStatusMessage: String? = nil,
        programStatusTitle: String? = nil,
        currentStep: String? = nil,
        resultSentence: String? = nil,
        titleRegeneratable: Bool = false,
        primaryLine: String? = nil,
        lastActivity: String? = nil,
        plan: WarrenDesktopPlanProgress? = nil,
        context: WarrenDesktopContextUsage? = nil,
        turnCounts: [String] = [],
        turnStartedAt: Date? = nil,
        subagents: [WarrenDesktopSubagent] = [],
        endReason: WarrenDesktopEndReason? = nil,
        stoppedAction: WarrenDesktopStoppedAction? = nil,
        isLead: Bool = false,
        leadNeedsAttention: Bool = false,
        providerHistory: [TerminalSessionKind] = []
    ) {
        self.id = id
        self.workspaceID = workspaceID
        self.tabID = tabID
        self.title = title
        self.customTitle = customTitle
        self.pinned = pinned
        self.kind = kind
        self.agentProvider = agentProvider
        self.state = state
        self.agentStatus = agentStatus ?? activity.map { AgentStatus(activity: $0) }
        self.hasCompletedAgentTurn = hasCompletedAgentTurn
        self.activityUpdatedAt = activityUpdatedAt
        self.createdAt = createdAt
        self.runtimeProcess = runtimeProcess
        self.runtimeCommandLine = runtimeCommandLine
        self.workingDirectory = workingDirectory
        self.shellState = shellState
        self.acknowledgedActivity = acknowledgedActivity
        self.programStatusMark = programStatusMark
        self.programStatusMessage = programStatusMessage
        self.programStatusTitle = programStatusTitle
        self.currentStep = currentStep
        self.primaryLine = primaryLine
        self.lastActivity = lastActivity
        self.resultSentence = resultSentence
        self.titleRegeneratable = titleRegeneratable
        self.plan = plan
        self.context = context
        self.turnCounts = turnCounts
        self.turnStartedAt = turnStartedAt
        self.subagents = subagents
        self.endReason = endReason
        self.stoppedAction = stoppedAction
        self.isLead = isLead
        self.leadNeedsAttention = leadNeedsAttention
        self.providerHistory = providerHistory
    }

    public func withActivity(_ activity: AgentActivityState?) -> Self {
        withAgentStatus(activity.map { AgentStatus(activity: $0) })
    }

    public func withAgentStatus(
        _ agentStatus: AgentStatus?,
        activityUpdatedAt: Date? = nil,
        hasCompletedAgentTurn: Bool? = nil
    ) -> Self {
        let resolvedCompleted: Bool
        if let explicit = hasCompletedAgentTurn {
            resolvedCompleted = explicit
        } else if !isAgentSession {
            resolvedCompleted = false
        } else {
            switch agentStatus?.activity {
            case .ready:
                if self.activity == .working || self.activity == .blocked {
                    resolvedCompleted = true
                } else {
                    resolvedCompleted = self.hasCompletedAgentTurn
                }
            case .exited, nil:
                resolvedCompleted = false
            case .working, .blocked, .failed:
                resolvedCompleted = self.hasCompletedAgentTurn
            }
        }
        return Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: resolvedCompleted,
            activityUpdatedAt: activityUpdatedAt ?? self.activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: acknowledgedActivity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: currentStep,
            resultSentence: resultSentence,
            titleRegeneratable: titleRegeneratable,
            primaryLine: primaryLine,
            lastActivity: lastActivity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: leadNeedsAttention,
            providerHistory: providerHistory
        )
    }

    public func acknowledgingActivity(_ activity: AgentActivityState?) -> Self {
        Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: hasCompletedAgentTurn,
            activityUpdatedAt: activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: activity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: currentStep,
            resultSentence: resultSentence,
            titleRegeneratable: titleRegeneratable,
            primaryLine: primaryLine,
            lastActivity: lastActivity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: leadNeedsAttention,
            providerHistory: providerHistory
        )
    }

    public func withCurrentStep(_ step: String?) -> Self {
        Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: hasCompletedAgentTurn,
            activityUpdatedAt: activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: acknowledgedActivity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: step,
            resultSentence: resultSentence,
            titleRegeneratable: titleRegeneratable,
            primaryLine: primaryLine,
            lastActivity: lastActivity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: leadNeedsAttention,
            providerHistory: providerHistory
        )
    }

    public func withPrimaryLine(_ line: String?) -> Self {
        Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: hasCompletedAgentTurn,
            activityUpdatedAt: activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: acknowledgedActivity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: currentStep,
            resultSentence: resultSentence,
            titleRegeneratable: titleRegeneratable,
            primaryLine: line,
            lastActivity: lastActivity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: leadNeedsAttention,
            providerHistory: providerHistory
        )
    }

    public func withLastActivity(_ activity: String?) -> Self {
        Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: hasCompletedAgentTurn,
            activityUpdatedAt: activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: acknowledgedActivity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: currentStep,
            primaryLine: primaryLine,
            lastActivity: activity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: leadNeedsAttention,
            providerHistory: providerHistory
        )
    }

    /// The Lead flags read from this client's conversation. They are not Host
    /// state, so the projection is refreshed when a message changes them.
    public func withLead(isLead: Bool, needsAttention: Bool) -> Self {
        guard isLead != self.isLead || needsAttention != self.leadNeedsAttention else { return self }
        return Self(
            id: id,
            workspaceID: workspaceID,
            tabID: tabID,
            title: title,
            customTitle: customTitle,
            pinned: pinned,
            kind: kind,
            agentProvider: agentProvider,
            state: state,
            agentStatus: agentStatus,
            hasCompletedAgentTurn: hasCompletedAgentTurn,
            activityUpdatedAt: activityUpdatedAt,
            createdAt: createdAt,
            runtimeProcess: runtimeProcess,
            runtimeCommandLine: runtimeCommandLine,
            workingDirectory: workingDirectory,
            shellState: shellState,
            acknowledgedActivity: acknowledgedActivity,
            programStatusMark: programStatusMark,
            programStatusMessage: programStatusMessage,
            programStatusTitle: programStatusTitle,
            currentStep: currentStep,
            primaryLine: primaryLine,
            lastActivity: lastActivity,
            plan: plan,
            context: context,
            turnCounts: turnCounts,
            turnStartedAt: turnStartedAt,
            subagents: subagents,
            endReason: endReason,
            stoppedAction: stoppedAction,
            isLead: isLead,
            leadNeedsAttention: needsAttention,
            providerHistory: providerHistory
        )
    }

    /// The mark this Session's status dot draws. A Lead's unanswered request is
    /// a client-side fact, so it outranks whatever lifecycle the Host reports.
    public var effectiveActivityMark: WarrenActivityMark? {
        leadNeedsAttention ? .inputNeeded : activityMark
    }

}

public enum WarrenDesktopSessionState: String, Hashable, Sendable {
    case disconnected
    case connecting
    case attached
    case reconnecting
    case exited
    case failed

    public var isActive: Bool {
        switch self {
        case .attached, .connecting, .reconnecting:
            true
        case .disconnected, .exited, .failed:
            false
        }
    }
}

/// Connection state rendered by the desktop chrome.
public enum WarrenDesktopConnectionState: Hashable, Sendable {
    case disconnected
    case connecting
    case attached
    case reconnecting
    case failed

    public var isConnected: Bool {
        self == .attached
    }
}

/// Immutable data projection consumed by the production desktop shell.
///
/// The executable owns the mutable Host/Client models and creates this value
/// at its composition boundary. The views never mutate this projection and do
/// not know whether it came from the daemon, a test double, or a future
/// transport adapter.
public struct WarrenDesktopProjection: Sendable, Hashable {
    /// The small identity-only value used by SwiftUI when it only needs to
    /// validate selection.  Comparing the full projection here would walk
    /// every project, workspace, tab, and session mapping on every snapshot.
    public struct ReconciliationKey: Sendable, Hashable {
        public let projectIDs: [ProjectID]
        public let workspaceIDs: [WorkspaceID]
        public let tabIDs: [String]
        public let sessionIDs: [TerminalSessionID]
        fileprivate init(
            groups: [WarrenDesktopProjectGroup],
            standaloneWorkspaces: [Workspace] = [],
            sessions: [WarrenDesktopSession],
            tabs: [ClientTab]
        ) {
            self.projectIDs = groups.map(\.project.id)
            self.workspaceIDs = groups.flatMap { $0.workspaces.map(\.id) }
                + standaloneWorkspaces.map(\.id)
            self.tabIDs = tabs.map(\.id)
            self.sessionIDs = sessions.map(\.id)
        }
    }

    public let host: WarrenDomain.Host
    public let taskGroups: [WarrenDesktopTaskGroup]
    public let groups: [WarrenDesktopProjectGroup]
    /// Workspaces not owned by any Git Project (for example arbitrary local or
    /// remote directory workspaces).
    public let standaloneWorkspaces: [Workspace]
    public let sessions: [WarrenDesktopSession]
    public let tabs: [ClientTab]
    public let sessionWorkspaceIDs: [TerminalSessionID: WorkspaceID]
    /// The Host's durable split arrangements. They belong to the Host, so every
    /// client reads the same shape and a WebSocket peer never has to report one.
    public let paneGroups: [PaneGroup]
    public let tabWorkspaceIDs: [String: WorkspaceID]
    public let reconciliationKey: ReconciliationKey
    /// Lookup tables are built once at the projection boundary. SwiftUI can
    /// ask for the same relationship many times while reconciling a frame;
    /// those reads must not rescan the whole sidebar/session tree.
    private let workspacesByID: [WorkspaceID: Workspace]
    private let sessionsByID: [TerminalSessionID: WarrenDesktopSession]
    private let tabsByWorkspaceID: [WorkspaceID: [ClientTab]]
    private let firstWorkspaceID: WorkspaceID?
    private let firstWorkspaceIDByProjectID: [ProjectID: WorkspaceID]
    private let markByWorkspaceID: [WorkspaceID: WarrenActivityMark]
    private let workspaceActivitySummariesByID: [WorkspaceID: WarrenDesktopWorkspaceActivitySummary]
    private let activeSessionsByWorkspaceIDStorage: [WorkspaceID: [WarrenDesktopSession]]
    /// Every Session the sidebar tree lists, which is the active ones plus the
    /// stopped ones the Host kept a Tab for. A stopped Session is not active, so
    /// it has no mark and no running count; it still needs a row, because that
    /// row is the only way to come back to it once its Tab is no longer the
    /// selected one.
    ///
    /// A stopped Session without a Tab is history only: a running Session
    /// continues it, or the user closed it. Listing it anyway would draw a row
    /// that `canOpenSession` refuses, so clicking it could only do nothing.
    private let listedSessionsByWorkspaceIDStorage: [WorkspaceID: [WarrenDesktopSession]]
    public let connectionState: WarrenDesktopConnectionState

    public var isConnected: Bool {
        connectionState.isConnected
    }

    /// Activity is already reduced by workspace during projection creation.
    /// Exposing the value map keeps the sidebar from rebuilding one on every
    /// body evaluation.
    public var workspaceActivities: [WorkspaceID: AgentActivityState] {
        markByWorkspaceID.mapValues(\.activityState)
    }

    /// The workspace activity summary includes the existing primary state and
    /// the number of visible tabs whose agent is actively working.
    public var workspaceActivitySummaries: [WorkspaceID: WarrenDesktopWorkspaceActivitySummary] {
        workspaceActivitySummariesByID
    }

    /// Live Sessions grouped by Workspace for the rich sidebar rows.
    ///
    /// Every live Session is included, Agent or plain shell, because the rich
    /// presentation makes the Session the leaf of the navigation tree: a tree
    /// that hides half of a Workspace's Sessions misreports what the Host is
    /// running. Ended Sessions are omitted; they own no runtime to navigate to.
    /// The arrangements of one Workspace, in draw order.
    public func paneGroups(in workspaceID: WorkspaceID) -> [PaneGroup] {
        paneGroups.filter { $0.workspaceID == workspaceID }
    }

    public func paneGroup(id: PaneGroupID) -> PaneGroup? {
        paneGroups.first { $0.id == id }
    }

    /// The arrangement that shows one Session. A Session is in at most one pane
    /// on one Host, so the answer is unambiguous.
    public func paneGroup(containingSession sessionID: TerminalSessionID) -> PaneGroup? {
        paneGroups.first { $0.tree.paneIndex(forSession: sessionID) != nil }
    }

    public func activeSessions(in workspaceID: WorkspaceID) -> [WarrenDesktopSession] {
        activeSessionsByWorkspaceIDStorage[workspaceID] ?? []
    }

    public var activeSessionsByWorkspaceID: [WorkspaceID: [WarrenDesktopSession]] {
        activeSessionsByWorkspaceIDStorage
    }

    /// The Sessions a sidebar tree shows under their Workspace: every active
    /// Session, and every stopped Session the Host kept a Tab for.
    public var listedSessionsByWorkspaceID: [WorkspaceID: [WarrenDesktopSession]] {
        listedSessionsByWorkspaceIDStorage
    }

    /// Whether a sidebar tree lists this Session under its Workspace.
    ///
    /// This is the same answer as `canOpenSession`, computed against the Tab set
    /// a projection is being built with: a row that cannot open anything is not
    /// a row. A stopped Session leaves the tree in the same breath it leaves the
    /// Tab list, which is what a resume does.
    nonisolated static func listsInSidebar(
        _ session: WarrenDesktopSession,
        tabSessionIDs: Set<TerminalSessionID>
    ) -> Bool {
        if session.state.isActive { return true }
        return session.isStopped && tabSessionIDs.contains(session.id)
    }

    /// Workspace IDs that have at least one active or attached terminal session.
    public var activeWorkspaceIDs: Set<WorkspaceID> {
        var result = Set<WorkspaceID>()
        for session in sessions where session.state.isActive {
            if let workspaceID = sessionWorkspaceIDs[session.id] ?? session.workspaceID {
                result.insert(workspaceID)
            }
        }
        return result
    }

    /// Count of unread notices from the notification center.
    public let unreadNoticeCount: Int

    public var firstWorkspace: Workspace? {
        firstWorkspaceID.flatMap { workspacesByID[$0] }
    }

    /// Every Workspace in this projection, both Project-owned and standalone
    /// directory Workspaces.
    public var allWorkspaces: [Workspace] {
        groups.flatMap(\.workspaces) + standaloneWorkspaces
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.host == rhs.host
            && lhs.taskGroups == rhs.taskGroups
            && lhs.groups == rhs.groups
            && lhs.standaloneWorkspaces == rhs.standaloneWorkspaces
            && lhs.sessions == rhs.sessions
            && lhs.tabs == rhs.tabs
            && lhs.sessionWorkspaceIDs == rhs.sessionWorkspaceIDs
            && lhs.tabWorkspaceIDs == rhs.tabWorkspaceIDs
            && lhs.paneGroups == rhs.paneGroups
            && lhs.connectionState == rhs.connectionState
            && lhs.unreadNoticeCount == rhs.unreadNoticeCount
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(host)
        hasher.combine(taskGroups)
        hasher.combine(groups)
        hasher.combine(standaloneWorkspaces)
        hasher.combine(sessions)
        hasher.combine(tabs)
        hasher.combine(sessionWorkspaceIDs)
        hasher.combine(tabWorkspaceIDs)
        hasher.combine(paneGroups)
        hasher.combine(connectionState)
        hasher.combine(unreadNoticeCount)
    }

    public init(
        host: WarrenDomain.Host,
        groups: [WarrenDesktopProjectGroup],
        standaloneWorkspaces: [Workspace] = [],
        tasks: [WarrenTask] = [],
        sessions: [WarrenDesktopSession] = [],
        tabs: [ClientTab] = [],
        sessionWorkspaceIDs: [TerminalSessionID: WorkspaceID] = [:],
        tabWorkspaceIDs: [String: WorkspaceID] = [:],
        connectionState: WarrenDesktopConnectionState = .attached,
        paneGroups: [PaneGroup] = [],
        unreadNoticeCount: Int = 0
    ) {
        let pinnedBySessionID = Dictionary(
            uniqueKeysWithValues: sessions.map { ($0.id, $0.pinned) }
        )
        self.host = host
        self.groups = Self.pinnedFirst(groups) { $0.project.pinned }.map { group in
            WarrenDesktopProjectGroup(
                project: group.project,
                workspaces: Self.pinnedFirst(group.workspaces) { $0.pinned }
            )
        }
        self.standaloneWorkspaces = Self.pinnedFirst(standaloneWorkspaces) { $0.pinned }
        var workspacesByTaskID: [TaskID: [Workspace]] = [:]
        for workspace in self.groups.flatMap(\.workspaces) + self.standaloneWorkspaces {
            if let taskID = workspace.taskID {
                workspacesByTaskID[taskID, default: []].append(workspace)
            }
        }
        self.taskGroups = Self.pinnedFirst(tasks) { $0.pinned }.map { task in
            WarrenDesktopTaskGroup(
                task: task,
                workspaces: Self.pinnedFirst(workspacesByTaskID[task.id] ?? []) { $0.pinned }
            )
        }
        self.sessions = Self.pinnedFirst(sessions) { $0.pinned }
        self.tabs = Self.pinnedFirst(tabs) { tab in
            tab.sessionID.flatMap { pinnedBySessionID[$0] } ?? false
        }
        let resolvedSessionWorkspaceIDs = sessionWorkspaceIDs.merging(
            Dictionary(uniqueKeysWithValues: sessions.compactMap { session in
                session.workspaceID.map { (session.id, $0) }
            }),
            uniquingKeysWith: { explicit, _ in explicit }
        )
        self.sessionWorkspaceIDs = resolvedSessionWorkspaceIDs
        // Draw order is the Host's order, then creation, then ID, so two clients
        // that never reorder agree on which group sits where.
        self.paneGroups = paneGroups.sorted { first, second in
            if first.order != second.order { return first.order < second.order }
            if first.createdAt != second.createdAt { return first.createdAt < second.createdAt }
            return first.id.description < second.id.description
        }
        let resolvedTabWorkspaceIDs = tabWorkspaceIDs.merging(
            Dictionary(uniqueKeysWithValues: tabs.compactMap { tab in
                tab.sessionID.flatMap { resolvedSessionWorkspaceIDs[$0] }.map { (tab.id, $0) }
            }),
            uniquingKeysWith: { explicit, _ in explicit }
        )
        self.tabWorkspaceIDs = resolvedTabWorkspaceIDs

        // Assign the notice count from the projection boundary
        self.unreadNoticeCount = unreadNoticeCount

        var workspacesByID: [WorkspaceID: Workspace] = [:]
        var firstWorkspaceID: WorkspaceID?
        var firstWorkspaceIDByProjectID: [ProjectID: WorkspaceID] = [:]
        for group in self.groups {
            for workspace in group.workspaces {
                workspacesByID[workspace.id] = workspace
                if firstWorkspaceID == nil {
                    firstWorkspaceID = workspace.id
                }
                if firstWorkspaceIDByProjectID[group.project.id] == nil {
                    firstWorkspaceIDByProjectID[group.project.id] = workspace.id
                }
            }
        }
        for workspace in self.standaloneWorkspaces {
            workspacesByID[workspace.id] = workspace
            if firstWorkspaceID == nil {
                firstWorkspaceID = workspace.id
            }
        }
        self.workspacesByID = workspacesByID
        self.firstWorkspaceID = firstWorkspaceID
        self.firstWorkspaceIDByProjectID = firstWorkspaceIDByProjectID

        self.sessionsByID = Dictionary(uniqueKeysWithValues: sessions.map { ($0.id, $0) })

        var tabsByWorkspaceID: [WorkspaceID: [ClientTab]] = [:]
        for tab in tabs {
            guard let workspaceID = resolvedTabWorkspaceIDs[tab.id] else { continue }
            tabsByWorkspaceID[workspaceID, default: []].append(tab)
        }
        self.tabsByWorkspaceID = tabsByWorkspaceID

        // The rollup is `max()` over the shared mark, whose case order *is* the
        // priority order. It used to run over a Desktop-local copy of that
        // ladder that had no rung for attention, so a Workspace could only ever
        // report the lifecycle half of what the Host had said.
        var markByWorkspaceID: [WorkspaceID: WarrenActivityMark] = [:]
        var activeSessionsByWorkspaceID: [WorkspaceID: [WarrenDesktopSession]] = [:]
        var listedSessionsByWorkspaceID: [WorkspaceID: [WarrenDesktopSession]] = [:]
        let tabSessionIDs = Set(tabsByWorkspaceID.values.flatMap { $0.compactMap(\.sessionID) })
        for session in sessions {
            if session.state.isActive,
               let workspaceID = resolvedSessionWorkspaceIDs[session.id] ?? session.workspaceID {
                activeSessionsByWorkspaceID[workspaceID, default: []].append(session)
            }
            if Self.listsInSidebar(session, tabSessionIDs: tabSessionIDs),
               let workspaceID = resolvedSessionWorkspaceIDs[session.id] ?? session.workspaceID {
                listedSessionsByWorkspaceID[workspaceID, default: []].append(session)
            }
            guard let workspaceID = session.workspaceID,
                  let mark = session.activityMark else { continue }
            markByWorkspaceID[workspaceID] = max(markByWorkspaceID[workspaceID] ?? mark, mark)
        }
        self.markByWorkspaceID = markByWorkspaceID

        var activeTabCountByWorkspaceID: [WorkspaceID: Int] = [:]
        for (workspaceID, workspaceTabs) in tabsByWorkspaceID {
            for tab in workspaceTabs {
                guard let sessionID = tab.sessionID,
                      sessionsByID[sessionID]?.activity == .working else {
                    continue
                }
                activeTabCountByWorkspaceID[workspaceID, default: 0] += 1
            }
        }
        var workspaceActivitySummariesByID: [WorkspaceID: WarrenDesktopWorkspaceActivitySummary] = [:]
        let activityWorkspaceIDs = Set(markByWorkspaceID.keys)
            .union(activeTabCountByWorkspaceID.keys)
        for workspaceID in activityWorkspaceIDs {
            workspaceActivitySummariesByID[workspaceID] = WarrenDesktopWorkspaceActivitySummary(
                mark: markByWorkspaceID[workspaceID],
                activeTabCount: activeTabCountByWorkspaceID[workspaceID, default: 0]
            )
        }
        self.workspaceActivitySummariesByID = workspaceActivitySummariesByID
        self.activeSessionsByWorkspaceIDStorage = activeSessionsByWorkspaceID
        self.listedSessionsByWorkspaceIDStorage = listedSessionsByWorkspaceID

        self.connectionState = connectionState
        self.reconciliationKey = ReconciliationKey(
            groups: self.groups,
            standaloneWorkspaces: self.standaloneWorkspaces,
            sessions: sessions,
            tabs: tabs
        )
    }

    /// A projection with the same Host resources and a new Session list. The
    /// Lead flags are folded on the client after projection creation, so this
    /// republishes the rows a Tab and the sidebar read without rebuilding the
    /// Host-owned tree.
    public func replacingSessions(_ sessions: [WarrenDesktopSession]) -> Self {
        Self(
            host: host,
            groups: groups,
            standaloneWorkspaces: standaloneWorkspaces,
            tasks: taskGroups.map(\.task),
            sessions: sessions,
            tabs: tabs,
            sessionWorkspaceIDs: sessionWorkspaceIDs,
            tabWorkspaceIDs: tabWorkspaceIDs,
            connectionState: connectionState,
            paneGroups: paneGroups,
            unreadNoticeCount: unreadNoticeCount
        )
    }

    /// Convenience initializer for callers that already have domain arrays.
    /// Grouping happens once at projection construction, not while rendering rows.
    public init(
        host: WarrenDomain.Host,
        tasks: [WarrenTask] = [],
        projects: [Project],
        workspaces: [Workspace],
        sessions: [WarrenDesktopSession] = [],
        tabs: [ClientTab] = [],
        sessionWorkspaceIDs: [TerminalSessionID: WorkspaceID] = [:],
        tabWorkspaceIDs: [String: WorkspaceID] = [:],
        connectionState: WarrenDesktopConnectionState = .attached,
        paneGroups: [PaneGroup] = [],
        unreadNoticeCount: Int = 0
    ) {
        var workspacesByProjectID: [ProjectID: [Workspace]] = [:]
        var standaloneWorkspaces: [Workspace] = []
        let projectIDs = Set(projects.map(\.id))
        for workspace in Self.pinnedFirst(workspaces, isPinned: \.pinned) {
            if let projectID = workspace.projectID, projectIDs.contains(projectID) {
                workspacesByProjectID[projectID, default: []].append(workspace)
            } else {
                standaloneWorkspaces.append(workspace)
            }
        }
        let groups = Self.pinnedFirst(projects, isPinned: \.pinned).map { project in
            WarrenDesktopProjectGroup(
                project: project,
                workspaces: workspacesByProjectID[project.id] ?? []
            )
        }
        self.init(
            host: host,
            groups: groups,
            standaloneWorkspaces: standaloneWorkspaces,
            tasks: tasks,
            sessions: sessions,
            tabs: tabs,
            sessionWorkspaceIDs: sessionWorkspaceIDs,
            tabWorkspaceIDs: tabWorkspaceIDs,
            connectionState: connectionState,
            paneGroups: paneGroups,
            unreadNoticeCount: unreadNoticeCount
        )
    }

    private static func pinnedFirst<Value>(
        _ values: [Value],
        isPinned: (Value) -> Bool
    ) -> [Value] {
        values.filter { isPinned($0) } + values.filter { !isPinned($0) }
    }

    public static func empty(host: WarrenDomain.Host) -> Self {
        Self(host: host, groups: [])
    }

    public func projectGroup(id: ProjectID) -> WarrenDesktopProjectGroup? {
        groups.first { $0.project.id == id }
    }

    public func workspace(id: WorkspaceID) -> Workspace? {
        workspacesByID[id]
    }

    public func firstWorkspace(in projectID: ProjectID) -> Workspace? {
        firstWorkspaceIDByProjectID[projectID].flatMap { workspacesByID[$0] }
    }

    public func workspace(for sessionID: TerminalSessionID) -> Workspace? {
        guard let workspaceID = sessionWorkspaceIDs[sessionID] else { return nil }
        return workspacesByID[workspaceID]
    }

    public func session(id: TerminalSessionID) -> WarrenDesktopSession? {
        sessionsByID[id]
    }

    public func workspaceID(forTabID tabID: String) -> WorkspaceID? {
        tabWorkspaceIDs[tabID]
    }

    /// Whether opening this Session has a Tab to land on: a live Session, or a
    /// stopped one the Host kept a Tab for, whose pane shows its last output
    /// and offers Resume or Restart. An ended Session with no Tab is history
    /// only, so opening it would select nothing.
    public func canOpenSession(_ id: TerminalSessionID) -> Bool {
        guard let session = session(id: id) else { return false }
        if session.state.isActive { return true }
        return session.isStopped
            && session.tabID.map { workspaceID(forTabID: $0) != nil } == true
    }

    /// Tabs are workspace-local UI. The Host may keep tabs from several
    /// workspaces open, but a workspace chrome must never render siblings
    /// owned by another project/branch.
    public func tabs(in workspaceID: WorkspaceID) -> [ClientTab] {
        tabsByWorkspaceID[workspaceID] ?? []
    }

    public func tabs(in workspaceID: WorkspaceID?) -> [ClientTab] {
        guard let workspaceID else { return [] }
        return tabs(in: workspaceID)
    }

    /// Returns the most actionable state for a Workspace. A failure or input
    /// request must remain visible even when another Session is still working.
    public func activity(in workspaceID: WorkspaceID) -> AgentActivityState? {
        mark(in: workspaceID)?.activityState
    }

    public func activity(in workspaceID: WorkspaceID?) -> AgentActivityState? {
        workspaceID.flatMap(activity(in:))
    }

    /// The mark itself, for a caller that draws the rollup rather than compares
    /// it. The lifecycle accessors above drop what is being asked; a row does
    /// not get to.
    public func mark(in workspaceID: WorkspaceID) -> WarrenActivityMark? {
        markByWorkspaceID[workspaceID]
    }

    /// Returns a projection with one session's client-local activity
    /// presentation changed. The source projection remains immutable and all
    /// relationship lookups are rebuilt at this boundary.
    public func withSessionActivity(
        _ activity: AgentActivityState?,
        for sessionID: TerminalSessionID
    ) -> Self {
        withSessionAgentStatus(activity.map { AgentStatus(activity: $0) }, for: sessionID)
    }

    /// Replaces one Session's two activity lines: what it is doing now, and what
    /// it last did. They move together because one event batch usually decides
    /// both, and a projection carries the whole tree to rebuild. `primaryLine`
    /// is the sticky copy the second line holds when both are absent.
    public func withSessionActivityLines(
        currentStep: String?,
        primaryLine: String?,
        lastActivity: String?,
        for id: TerminalSessionID
    ) -> Self {
        guard let index = sessions.firstIndex(where: { $0.id == id }),
              sessions[index].currentStep != currentStep
                || sessions[index].primaryLine != primaryLine
                || sessions[index].lastActivity != lastActivity else {
            return self
        }
        return copyingSessions { sessions in
            sessions[index] = sessions[index]
                .withCurrentStep(currentStep)
                .withPrimaryLine(primaryLine)
                .withLastActivity(lastActivity)
        }
    }

    /// Replaces one Session's plan, context, turn counts, and subagents. They
    /// move together because the same Agent event batch usually decides all of
    /// them, and a projection carries the whole tree to rebuild.
    public func withSessionSummary(
        plan: WarrenDesktopPlanProgress?,
        context: WarrenDesktopContextUsage?,
        turnCounts: [String],
        turnStartedAt: Date?,
        subagents: [WarrenDesktopSubagent],
        for id: TerminalSessionID
    ) -> Self {
        guard let index = sessions.firstIndex(where: { $0.id == id }),
              sessions[index].plan != plan
                || sessions[index].context != context
                || sessions[index].turnCounts != turnCounts
                || sessions[index].turnStartedAt != turnStartedAt
                || sessions[index].subagents != subagents else {
            return self
        }
        return copyingSessions { sessions in
            let existing = sessions[index]
            sessions[index] = WarrenDesktopSession(
                id: existing.id,
                workspaceID: existing.workspaceID,
                tabID: existing.tabID,
                title: existing.title,
                customTitle: existing.customTitle,
                pinned: existing.pinned,
                kind: existing.kind,
                agentProvider: existing.agentProvider,
                state: existing.state,
                agentStatus: existing.agentStatus,
                hasCompletedAgentTurn: existing.hasCompletedAgentTurn,
                activityUpdatedAt: existing.activityUpdatedAt,
                createdAt: existing.createdAt,
                runtimeProcess: existing.runtimeProcess,
                runtimeCommandLine: existing.runtimeCommandLine,
                workingDirectory: existing.workingDirectory,
                shellState: existing.shellState,
                acknowledgedActivity: existing.acknowledgedActivity,
                programStatusMark: existing.programStatusMark,
                programStatusMessage: existing.programStatusMessage,
                programStatusTitle: existing.programStatusTitle,
                currentStep: existing.currentStep,
                resultSentence: existing.resultSentence,
                titleRegeneratable: existing.titleRegeneratable,
                primaryLine: existing.primaryLine,
                lastActivity: existing.lastActivity,
                plan: plan,
                context: context,
                turnCounts: turnCounts,
                turnStartedAt: turnStartedAt,
                subagents: subagents,
                endReason: existing.endReason,
                stoppedAction: existing.stoppedAction,
                isLead: existing.isLead,
                leadNeedsAttention: existing.leadNeedsAttention,
                providerHistory: existing.providerHistory
            )
        }
    }

    /// A projection whose only change is its Session list.
    ///
    /// Every field a Session mutator does not touch has to be carried over
    /// explicitly, and one that is forgotten is silently reset: a passed-through
    /// copy that dropped `paneGroups` would erase the Host's arrangements from
    /// the client on every Agent step. Building the copy in one place keeps that
    /// from depending on which mutator was called.
    private func copyingSessions(
        _ transform: (inout [WarrenDesktopSession]) -> Void
    ) -> Self {
        var nextSessions = sessions
        transform(&nextSessions)
        return Self(
            host: host,
            groups: groups,
            standaloneWorkspaces: standaloneWorkspaces,
            tasks: taskGroups.map(\.task),
            sessions: nextSessions,
            tabs: tabs,
            sessionWorkspaceIDs: sessionWorkspaceIDs,
            tabWorkspaceIDs: tabWorkspaceIDs,
            connectionState: connectionState,
            paneGroups: paneGroups,
            unreadNoticeCount: unreadNoticeCount
        )
    }

    /// Replaces one Session's acknowledgment without touching anything else.
    public func withSessionAcknowledgedActivity(
        _ activity: AgentActivityState?,
        for id: TerminalSessionID
    ) -> Self {
        guard let index = sessions.firstIndex(where: { $0.id == id }),
              sessions[index].acknowledgedActivity != activity else {
            return self
        }
        return copyingSessions { sessions in
            sessions[index] = sessions[index].acknowledgingActivity(activity)
        }
    }

    public func withSessionAgentStatus(
        _ agentStatus: AgentStatus?,
        activityUpdatedAt: Date? = nil,
        acknowledgedActivity: AgentActivityState? = nil,
        for sessionID: TerminalSessionID
    ) -> Self {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else {
            return self
        }
        let nextActivityUpdatedAt = activityUpdatedAt ?? sessions[index].activityUpdatedAt
        guard sessions[index].agentStatus != agentStatus
            || sessions[index].activityUpdatedAt != nextActivityUpdatedAt
            || sessions[index].acknowledgedActivity != acknowledgedActivity else {
            return self
        }
        return copyingSessions { sessions in
            sessions[index] = sessions[index]
                .withAgentStatus(agentStatus, activityUpdatedAt: nextActivityUpdatedAt)
                .acknowledgingActivity(acknowledgedActivity)
        }
    }
}

/// A deterministic preview/test-only fixture. Production composition should
/// construct `WarrenDesktopProjection` from live Host and Client state instead.

public enum WarrenDesktopSidebarSelection: Hashable, Sendable {
    case project(ProjectID)
    case workspace(WorkspaceID)

    public var serializedKey: String {
        switch self {
        case .workspace(let id):
            return "workspace:\(id.description)"
        case .project(let id):
            return "project:\(id.description)"
        }
    }

    public init?(serializedKey: String) {
        let parts = serializedKey.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        switch parts[0] {
        case "workspace":
            guard let id = WorkspaceID(uuidString: parts[1]) else { return nil }
            self = .workspace(id)
        case "project":
            guard let id = ProjectID(uuidString: parts[1]) else { return nil }
            self = .project(id)
        default:
            return nil
        }
    }
}

/// The Host context a Session can be moved into: always a Workspace,
/// matching the daemon protocol.
public enum WarrenDesktopSessionMoveDestination: Hashable, Sendable {
    case workspace(WorkspaceID)
}

/// A selectable destination shown in the tab context menu. `id` is stable for
/// SwiftUI identity and is derived from the destination ID, never from the
/// display title.
public struct WarrenDesktopSessionMoveTarget: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let destination: WarrenDesktopSessionMoveDestination

    public init(
        id: String,
        title: String,
        destination: WarrenDesktopSessionMoveDestination
    ) {
        self.id = id
        self.title = title
        self.destination = destination
    }
}

/// User intent emitted by the desktop shell. The composition root translates
/// these intents into Host, ClientLayoutStore, or renderer operations.
public enum WarrenDesktopAction: Hashable, Sendable {
    case addProject
    case openFolder
    case importSuperset
    case requestNewWorkspace(ProjectID, taskID: TaskID? = nil)
    case requestProjectWorktreeImport(ProjectID)
    case requestProjectSetupScript(ProjectID)
    case setProjectAutoImportGitWorktrees(ProjectID, Bool)
    case renameTask(TaskID, String)
    case renameProject(ProjectID, String)
    case renameWorkspace(WorkspaceID, String)
    case attachWorkspaceToTask(TaskID, WorkspaceID)
    case detachWorkspaceFromTask(TaskID, WorkspaceID)
    case deleteTask(TaskID)
    case deleteProject(ProjectID)
    case deleteWorkspace(WorkspaceID, removeLocalWorktree: Bool)
    case renameSession(TerminalSessionID, String)
    /// Names a Session again from its recent conversation, on the Host.
    case regenerateSessionTitle(TerminalSessionID)
    case setTaskPinned(TaskID, Bool)
    case setProjectPinned(ProjectID, Bool)
    case setWorkspacePinned(WorkspaceID, Bool)
    case setSessionPinned(TerminalSessionID, Bool)
    case dismissActivity(TerminalSessionID, AgentActivityState)
    case selectProject(ProjectID)
    case selectWorkspace(WorkspaceID)
    /// Opens a workspace from a double-click/explicit open gesture. Any
    /// default Shell creation is decided by the host setting at the root.
    case openWorkspace(WorkspaceID)
    case moveProject(ProjectID, before: ProjectID?)
    case moveWorkspace(WorkspaceID, before: WorkspaceID?)
    case openSession(TerminalSessionID)
    case deleteSession(TerminalSessionID)
    case selectTab(String)
    /// Leaves the current scope with nothing on screen. The Sessions it owns
    /// keep running; only the view is emptied.
    case clearSelectedTab
    case moveTab(String, before: String?)
    case moveSession(TerminalSessionID, to: WarrenDesktopSessionMoveDestination)
    /// Creates a Shell Session. The token names this request so a caller can
    /// tell the Session it produced from any other Session that appears in
    /// the meantime; the model reports the created Session under it.
    case requestNewSession(WorkspaceID, token: UUID)
    case launchSession(WorkspaceID, TerminalSessionLaunchRequest)
    /// Starts a new Agent Session from a long one, with a brief of the old
    /// one waiting in its input.
    case handoff(WarrenDesktopHandoffRequest)
    /// Copies the brief a handoff would write, so the person can start the
    /// Session themselves instead of having one created.
    case copyHandoffBrief(TerminalSessionID, WarrenDesktopHandoffMode)
    case restoreNavigation(WarrenDesktopNavigationState)
    case toggleSidebar
    case openNotifications
}

/// UI-only event surface. The package itself performs no side effects.
///
/// Keeping one typed event channel avoids hiding important composition work in
/// row views. It also makes the full action contract easy to test without
/// constructing a Host or starting a process.
public struct WarrenDesktopActions {
    public let send: @MainActor (WarrenDesktopAction) -> Void

    public init(
        send: @escaping @MainActor (WarrenDesktopAction) -> Void = { _ in }
    ) {
        self.send = send
    }

    @MainActor
    public func callAsFunction(_ action: WarrenDesktopAction) {
        send(action)
    }
}

/// Context passed to the injected terminal surface slot. A surface renders
/// bytes and forwards input through its own injected adapter; this value never
/// contains a process, transport, or persistence dependency.
public struct WarrenDesktopTerminalContext: Hashable, Sendable {
    public let workspace: Workspace?
    public let tab: ClientTab
    public let font: TerminalFontPreference
    /// Whether the injected terminal surface should own AppKit keyboard focus.
    /// Overlays such as search and the command palette temporarily suppress
    /// this intent while keeping the surface mounted.
    public let wantsTerminalFocus: Bool

    public var scopeID: String {
        workspace?.id.description ?? "none"
    }

    public init(
        workspace: Workspace?,
        tab: ClientTab,
        font: TerminalFontPreference = .init(),
        wantsTerminalFocus: Bool = true
    ) {
        self.workspace = workspace
        self.tab = tab
        self.font = font
        self.wantsTerminalFocus = wantsTerminalFocus
    }
}
