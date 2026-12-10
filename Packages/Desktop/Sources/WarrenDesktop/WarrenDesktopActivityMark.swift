import SwiftUI
import WarrenDesignSystem
import WarrenDomain

/// Bridges the Desktop's domain status onto the shared activity mark.
///
/// The Design System is a leaf package, so it cannot see `AgentStatus`; iOS
/// reaches the same table through its own wire model. Keeping the mapping here
/// leaves one ladder for all three clients while each keeps its own model.
extension WarrenActivityMark {
    static func resolve(
        _ status: AgentStatus?,
        acknowledged: AgentActivityState? = nil
    ) -> WarrenActivityMark? {
        guard let status else { return nil }
        return resolve(
            lifecycle: WarrenAgentLifecycle(status.activity),
            attention: status.attention.map { WarrenAgentAttentionKind($0.kind) },
            acknowledged: acknowledged.map(WarrenAgentLifecycle.init)
        )
    }

    /// The domain lifecycle this mark reduces to, for a caller that has to name
    /// a Session's state in the Host's own vocabulary. See `lifecycle` for why
    /// the reduction is lossy.
    var activityState: AgentActivityState {
        switch lifecycle {
        case .failed: .failed
        case .blocked: .blocked
        case .working: .working
        case .ready: .ready
        case .exited: .exited
        }
    }

    /// The palette entry for this mark.
    ///
    /// Delegates to `WarrenDesktopStatusDot.color(for:tokens:)`, the one
    /// Desktop dot palette, so the tray, the command palette, the peek, the
    /// Host header and the tree's own dots cannot drift onto different hues
    /// for the same state.
    func color(_ tokens: WarrenColorTokens) -> Color {
        WarrenDesktopStatusDot.color(for: self, tokens: tokens)
    }
}

extension WarrenAgentLifecycle {
    init(_ state: AgentActivityState) {
        switch state {
        case .working: self = .working
        case .blocked: self = .blocked
        case .failed: self = .failed
        case .ready: self = .ready
        case .exited: self = .exited
        }
    }
}

extension WarrenAgentAttentionKind {
    init(_ kind: AgentAttentionKind) {
        switch kind {
        case .input: self = .input
        case .approval: self = .approval
        }
    }
}

extension WarrenDesktopSession {
    /// What this Session's row should draw.
    ///
    /// `nil` for a plain shell — the Host observes no Agent state for it, so the
    /// trailing slot stays empty — `nil` for a freshly opened Agent that has not
    /// completed a turn yet, and `nil` for a completion this person has already
    /// seen here.
    var activityMark: WarrenActivityMark? {
        if isAgentSession,
           agentStatus?.activity == .ready,
           agentStatus?.attention == nil,
           !hasCompletedAgentTurn {
            return nil
        }
        return WarrenActivityMark.resolve(
            agentStatus,
            acknowledged: acknowledgedActivity
        )
    }

    /// The mark before acknowledgment, for a caller deciding whether there is
    /// anything to acknowledge. Reading `activityMark` cannot answer that: it is
    /// already `nil` once the notice has been retired.
    var unacknowledgedActivityMark: WarrenActivityMark? {
        if isAgentSession,
           agentStatus?.activity == .ready,
           agentStatus?.attention == nil,
           !hasCompletedAgentTurn {
            return nil
        }
        return WarrenActivityMark.resolve(agentStatus)
    }

    /// The mark the row's icon dot draws. An Agent Session keeps its own mark;
    /// a plain shell reports its OSC 133 state instead: green while a command is
    /// running, red after a command failed. A shell that never emitted a marker
    /// reports nothing, so no state is invented for it.
    ///
    /// A program that reported over OSC 7501 joins the shell's inference, and
    /// the louder of the two wins: both describe the same foreground command,
    /// so a blocked program inside a running command reads as blocked. An Agent
    /// status outranks both, because it is the richer, provider-specific report.
    public var rowStatusMark: WarrenActivityMark? {
        if isAgentSession { return activityMark }
        return [programStatusMark, shellInferredMark].compactMap { $0 }.max()
    }

    /// What the shell's own OSC 133 marker says: a command is running, or the
    /// last one failed.
    private var shellInferredMark: WarrenActivityMark? {
        guard let shell = shellState else { return activityMark }
        if shell.isRunningCommand { return .working }
        if shell.didFail { return .failed }
        return nil
    }

    /// The dot a plain shell's Tab draws: the same OSC 133 state as its row,
    /// so the bar and the sidebar agree on whether a command is running. Nil
    /// for an Agent, whose status the Tab leaves to the sidebar, and for a
    /// shell that reported no marker.
    public var shellStatusMark: WarrenActivityMark? {
        guard !isAgentSession, shellState != nil else { return nil }
        return rowStatusMark
    }
}
