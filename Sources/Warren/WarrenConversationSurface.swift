import AppKit
import GhosttyAdapter
import SwiftUI
import WarrenDesktop
import WarrenDesignSystem
import WarrenDomain
import WarrenTransport

// The Desktop Conversation surface (RFC 0023 §9, `chat-view.html`).
//
// Everything is quiet unless it needs the person: the answer owns the reading
// column at full contrast, the person's message is a bubble that marks it as
// theirs, and one collapsed line carries the whole work trail. The only moving
// thing is the highlight on the live "Working for …" line. Orange is spent in
// exactly three places — a decision's outline, the "needs you" status dot, and
// context over 85% — so it never reads as decoration.

/// The events and status one Conversation surface renders.
@MainActor
final class WarrenConversationFeed: ObservableObject {
    struct PendingPrompt: Identifiable, Equatable {
        let id: String
        let text: String
        var attachments: [String] = []
        var failure: String?
    }

    /// One file on its way to the Host: first the upload (its chip shows a 2pt
    /// progress bar), then a Host-issued reference the next turn carries.
    struct PendingAttachment: Identifiable, Equatable {
        let id: String
        let name: String
        var size: Int64
        var progress: Double
        var reference: WarrenRemoteAgentAttachmentRef?
        var failure: String?

        /// Still uploading: no reference yet and no failure to show.
        var isUploading: Bool { reference == nil && failure == nil }

        init(
            id: String,
            name: String,
            size: Int64 = 0,
            progress: Double = 0,
            reference: WarrenRemoteAgentAttachmentRef? = nil,
            failure: String? = nil
        ) {
            self.id = id
            self.name = name
            self.size = size
            self.progress = progress
            self.reference = reference
            self.failure = failure
        }
    }

    let sessionID: TerminalSessionID
    // `conversation` and `revision` mutate atomically inside `merge(_:streamID:)`
    // with a single manual `objectWillChange.send()` instead of firing three
    // separate `@Published` invalidations per streaming batch.
    private(set) var conversation = WarrenConversation()
    private(set) var revision = 0
    @Published private(set) var loaded = false
    @Published var status: AgentStatus?
    @Published var pendingPrompts: [PendingPrompt] = []
    @Published var pendingAttachments: [PendingAttachment] = []
    /// Prompts written while the Agent was busy, sent in order when it is next
    /// ready (`WarrenRemoteApplicationModel.drainConversationQueue`).
    @Published var queuedPrompts: [QueuedPrompt] = []

    struct QueuedPrompt: Identifiable, Equatable {
        let id: String
        let text: String
        var attachments: [WarrenRemoteAgentAttachmentRef] = []
    }

    /// The stream the local replica was last read for; owned by the model.
    var seededStreamID: String?

    private var events: [UInt64: WarrenRemoteAgentEvent] = [:]
    private var streamID: String?
    /// Folds live batches forward; a batch that reaches back (a page of
    /// history) re-projects from every event held.
    private var projector = WarrenConversation.Projector()
    /// Unfiltered Lead derivation cached per feed revision so repeated view
    /// body evaluations and cross-session mark refreshes do not re-parse every
    /// turn's narration and answer on every streaming token or keystroke.
    private var cachedRawLead: (revision: Int, value: WarrenLeadConversation)?

    init(sessionID: TerminalSessionID) {
        self.sessionID = sessionID
    }

    func markLoaded() {
        if !loaded {
            loaded = true
        }
    }

    func lead(isKnown: (String) -> Bool) -> WarrenLeadConversation {
        let raw: WarrenLeadConversation
        if let cached = cachedRawLead, cached.revision == revision {
            raw = cached.value
        } else {
            let derived = WarrenLeadConversation.derive(from: conversation)
            cachedRawLead = (revision: revision, value: derived)
            raw = derived
        }
        let filteredCrew = raw.crew.filter { isKnown($0.sessionID) }
        return WarrenLeadConversation(
            isLead: !filteredCrew.isEmpty,
            crew: filteredCrew,
            pendingDecision: raw.pendingDecision,
            pendingChecks: raw.pendingChecks
        )
    }

    /// Clears cached events for a stream that was reset by the Host so the
    /// replacement replay rebuilds the conversation from scratch.
    func reset(streamID: String) {
        guard self.streamID == streamID || self.streamID == nil else { return }
        self.streamID = streamID
        events.removeAll()
        projector = WarrenConversation.Projector()
        objectWillChange.send()
        conversation = projector.conversation()
        revision &+= 1
    }

    /// Adds a batch from the replica or the live stream. A sequence is an
    /// immutable position, so the first event seen for it wins.
    func merge(_ incoming: [WarrenRemoteAgentEvent], streamID: String) {
        if self.streamID != streamID {
            // A new execution is a new conversation (RFC 0016 §3).
            self.streamID = streamID
            events.removeAll()
            projector = WarrenConversation.Projector()
        }
        var added: [WarrenRemoteAgentEvent] = []
        for event in incoming where events[event.sequence] == nil {
            events[event.sequence] = event
            added.append(event)
        }
        guard !added.isEmpty else { return }
        if !projector.append(added) {
            projector = WarrenConversation.Projector()
            _ = projector.append(Array(events.values))
        }
        let nextConversation = projector.conversation()
        let shouldPrunePending: Bool
        let echoed: Set<String>
        if !pendingPrompts.isEmpty {
            echoed = Set(nextConversation.turns.compactMap(\.promptCausedBy))
            shouldPrunePending = pendingPrompts.contains { echoed.contains($0.id) }
        } else {
            echoed = []
            shouldPrunePending = false
        }
        objectWillChange.send()
        conversation = nextConversation
        revision &+= 1
        if shouldPrunePending {
            pendingPrompts.removeAll { echoed.contains($0.id) }
        }
    }
}

/// Everything the surface needs from its host. A value rather than the model,
/// so the view can be driven by a fixture in tests without a live connection.
struct WarrenConversationActions {
    var openSession: (String) -> Void = { _ in }
    var sessionExists: (String) -> Bool = { _ in false }
    /// Opens a changed file's diff in the right sidebar's Changes tab.
    var reviewFile: (WarrenConversation.FileChange) -> Void = { _ in }
    /// Resolves a Lead marker's Session id to its live row, including a stopped
    /// Session whose record the Host kept.
    var leadSession: (String) -> WarrenDesktopSession? = { _ in nil }
    var supportsConfig = false
    var canHandoff = false
    /// Whether this Session's Host advertises `agent-attachments-v1`.
    var supportsAttachments = false
    /// Sends a prompt, carrying the Host references of any files attached to it.
    var send: (String, [WarrenRemoteAgentAttachmentRef]) -> Void = { _, _ in }
    /// Uploads one local file and leaves its reference on the feed's chip.
    var attach: (URL) -> Void = { _ in }
    var stop: () -> Void = {}
    var setConfig: (String, String) async -> Void = { _, _ in }
    var handoff: () async -> Void = {}
    var resolveDecision: (WarrenConversation.Decision, String) async throws -> Void = { _, _ in }
    /// Resolves a question with the typed answer (the wire's `text`).
    var resolveDecisionText: (WarrenConversation.Decision, String) async throws -> Void = { _, _ in }
    /// Dismisses a permission or confirmation (`resolution["cancelled"]`).
    var cancelDecision: (WarrenConversation.Decision) async throws -> Void = { _ in }
}

struct WarrenConversationSurface: View {
    let sessionID: TerminalSessionID
    /// Observed so the activation token read in `body` is current. Without the
    /// subscription SwiftUI can skip this view's body — its stored properties do
    /// not change when the model publishes — and the request would never reach
    /// the composer.
    @ObservedObject var model: WarrenRemoteApplicationModel
    /// Whether this pane is the one the user is entering. The composer only
    /// consumes an activation token while it is true, so a Session in a
    /// passive split pane, or one covered by an overlay, does not take the
    /// keyboard from what the user is doing.
    var wantsInputFocus: Bool = false

    var body: some View {
        WarrenConversationView(
            sessionID: sessionID,
            feed: model.conversationFeed(for: sessionID),
            providerName: providerName,
            root: model.projection.session(id: sessionID)?.workingDirectory,
            branch: workspaceBranch,
            actions: actions,
            focusRequest: model.conversationFocusTokens[sessionID] ?? 0,
            wantsInputFocus: wantsInputFocus,
            draftSeed: model.conversationDraftSeeds[sessionID],
            consumeDraftSeed: { [weak model] in model?.conversationDraftSeeds[sessionID] = nil }
        )
    }

    private var workspaceBranch: String? {
        guard let session = model.projection.session(id: sessionID),
              let workspaceID = session.workspaceID else { return nil }
        return model.projection.workspace(id: workspaceID)?.branch
    }

    private var providerName: String {
        let session = model.projection.session(id: sessionID)
        return (session?.agentProvider ?? session?.kind)?.displayName ?? "Agent"
    }

    private var actions: WarrenConversationActions {
        var actions = WarrenConversationActions()
        actions.openSession = { model.openSession(named: $0) }
        actions.sessionExists = { model.sessionIsOpen(named: $0) }
        actions.leadSession = { [weak model] id in
            guard let model, let sessionID = TerminalSessionID(uuidString: id) else { return nil }
            return model.projection.session(id: sessionID)
        }
        actions.supportsConfig = model.supportsConversationConfig(sessionID)
        actions.canHandoff = model.conversationHasConversation(sessionID)
        actions.supportsAttachments = model.supportsConversationAttachments(sessionID)
        actions.send = { [weak model] text, attachments in
            guard let model else { return }
            let feed = model.conversationFeed(for: sessionID)
            let busy = feed.status?.activity == .working || feed.status?.activity == .blocked
            if busy || !feed.queuedPrompts.isEmpty || feed.pendingPrompts.contains(where: { $0.failure == nil }) {
                model.queueConversationPrompt(text, attachments: attachments, in: feed)
            } else {
                model.submitConversationPrompt(text, attachments: attachments, in: feed)
            }
        }
        actions.attach = { [weak model] url in
            guard let model else { return }
            model.addConversationAttachment(url, in: model.conversationFeed(for: sessionID))
        }
        actions.reviewFile = { [weak model] file in
            guard let model,
                  let workspaceID = model.projection.session(id: sessionID)?.workspaceID,
                  let workspace = model.projection.workspace(id: workspaceID) else { return }
            model.inspector(for: workspace).reveal(path: file.file)
            NotificationCenter.default.post(
                name: WarrenDesktopCommand.reviewFile,
                object: WarrenDesktopReviewFileRequest(workspaceID: workspaceID, path: file.file)
            )
        }
        actions.stop = { [weak model] in
            guard let model, let turn = model.conversationFeed(for: sessionID).conversation.turns.last else { return }
            Task { @MainActor in try? await model.cancelConversationTurn(sessionID, turnID: turn.id) }
        }
        actions.setConfig = { [weak model] id, value in
            guard let model else { return }
            try? await model.setConversationConfig(id, value: value, in: sessionID)
        }
        actions.handoff = { [weak model] in
            guard let model else { return }
            try? await model.handoffConversation(sessionID)
        }
        actions.resolveDecision = { [weak model] decision, optionID in
            guard let model else { return }
            try await model.resolveConversationDecision(decision, optionID: optionID, in: sessionID)
        }
        actions.resolveDecisionText = { [weak model] decision, text in
            guard let model else { return }
            try await model.resolveConversationDecision(decision, resolution: ["text": .string(text)], in: sessionID)
        }
        actions.cancelDecision = { [weak model] decision in
            guard let model else { return }
            try await model.resolveConversationDecision(decision, resolution: ["cancelled": .boolean(true)], in: sessionID)
        }
        return actions
    }
}

private struct ConversationRootKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

/// A render-harness seam: force the pane's disclosures open so a still image
/// can show the expanded work trail without a pointer event.
struct ConversationForcesExpandedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The Session's directory; step targets and changed files under it are
    /// shown relative to it.
    fileprivate var conversationRoot: String? {
        get { self[ConversationRootKey.self] }
        set { self[ConversationRootKey.self] = newValue }
    }

    /// Opens every collapsed disclosure on mount. Test-only; the pane's real
    /// resting state is collapsed.
    var conversationForcesExpanded: Bool {
        get { self[ConversationForcesExpandedKey.self] }
        set { self[ConversationForcesExpandedKey.self] = newValue }
    }
}

/// The Conversation pane's fixed measurements, tuned for calm editorial reading.
private enum ConversationLayout {
    /// The outer reading column, composer included.
    static let column: CGFloat = 740
    static let widePadding: CGFloat = 28
    static let narrowPadding: CGFloat = 16
    /// Generous chapter spacing between turns.
    static let turnGap: CGFloat = 32
    static let lastTurnGap: CGFloat = 16
    /// Rhythm inside a turn: 14 between work trail and answer, 18 after user bubble.
    static let innerGap: CGFloat = 14
    static let askGap: CGFloat = 18
    static let bubbleRadius: CGFloat = 16
    static let panelRadius: CGFloat = 14
    static let composerRadius: CGFloat = 16
    /// Fixed leading slot for disclosure chevrons and tool icons so the entire
    /// WorkLog shares one crisp vertical axis.
    static let disclosureSlotWidth: CGFloat = 16
    /// A pane narrower than this is a split pane: chips lose their labels and
    /// the message bubble takes more of the width.
    static let narrowBreakpoint: CGFloat = 560
    static let bubbleWidthRatio: CGFloat = 0.78
    static let bubbleWidthRatioNarrow: CGFloat = 0.88
    /// The folded message height and its fade.
    static let foldedMaxHeight: CGFloat = 196
}

/// Reading leading for each of the pane's text roles. SwiftUI's `lineSpacing`
/// adds extra leading on top of the font's natural line height; these values
/// target ~1.58x for assistant prose and ~1.5x for bubbles and code.
private enum ConversationLeading {
    static let reading: CGFloat = 6
    static let message: CGFloat = 5
    static let readingTitle: CGFloat = 3.5
    static let reasoning: CGFloat = 5.5
    static let mono: CGFloat = 5
    static let monoSmall: CGFloat = 3.5
}

struct WarrenConversationView: View {
    /// Named only so a focus claim can be attributed in the diagnostics log.
    var sessionID: TerminalSessionID? = nil
    @ObservedObject var feed: WarrenConversationFeed
    let providerName: String
    let root: String?
    var branch: String? = nil
    let actions: WarrenConversationActions
    /// Moves once per activation. The composer focuses when it sees a new
    /// value, which is what lets an activation issued before the pane existed
    /// still land once it mounts.
    var focusRequest: UInt = 0
    var wantsInputFocus: Bool = false
    /// Text another part of the app prepared for this composer, such as a
    /// handoff brief. It is placed in the draft for the person to send, never
    /// sent, and consumed so it lands once.
    var draftSeed: String? = nil
    var consumeDraftSeed: () -> Void = {}

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = ""
    @State private var textHeight: CGFloat = 22
    @State private var pinnedToBottom = true
    @State private var hasNewReply = false
    @State private var jumpRequest = 0
    @State private var followPending = false
    @State private var width: CGFloat = 700
    @State private var viewportHeight: CGFloat = 0
    @State private var stopping = false
    @State private var focused = false
    @State private var actionError: String?
    /// The answer in flight or last failed for the pending decision. One owner
    /// for the dock's buttons and the 1–9 / Return / Esc keys, so a key press
    /// shows the same progress as a click and cannot answer twice.
    @State private var decisionAttempt: WarrenConversationDecisionAttempt?
    /// Lead decisions and checklists are answered by the same composer keys.
    /// The answered ids hide a panel the moment its reply is sent; the
    /// conversation's own next user turn keeps it answered across a relaunch.
    @State private var answeredLeadRequests: Set<String> = []
    @State private var leadDecisionHighlight = 0
    @State private var leadCheckOutcomes: [WarrenLeadReply.CheckOutcome?] = []
    @State private var leadCheckRequestID: String?
    /// The row whose Problem note is being written in the composer.
    @State private var leadNoting: Int?
    /// A local focus claim for Problem; the model's token only moves when a
    /// Session is entered.
    @State private var localFocusRequest: UInt = 0

    private var palette: WarrenConversationPalette {
        WarrenConversationPalette.resolved(for: colorScheme)
    }

    private var narrow: Bool { width < ConversationLayout.narrowBreakpoint }
    private var horizontalPadding: CGFloat {
        narrow ? ConversationLayout.narrowPadding : ConversationLayout.widePadding
    }
    private var contentWidth: CGFloat {
        max(0, min(width, ConversationLayout.column) - horizontalPadding * 2)
    }

    private var conversation: WarrenConversation { feed.conversation }

    /// What this conversation says about its Lead. The resolver filters a
    /// reference the roster does not know, which is the RFC's "shown as
    /// written" rule.
    private var lead: WarrenLeadConversation {
        feed.lead { actions.leadSession($0) != nil }
    }

    private var pendingLeadDecision: WarrenLeadConversation.PendingDecision? {
        guard let decision = lead.pendingDecision,
              !answeredLeadRequests.contains(decision.id) else { return nil }
        return decision
    }

    private var pendingLeadChecks: WarrenLeadConversation.PendingChecks? {
        guard let checks = lead.pendingChecks,
              !answeredLeadRequests.contains(checks.id) else { return nil }
        return checks
    }

    private var resolvedLeadChecks: [WarrenLeadReply.CheckOutcome?] {
        guard let checks = pendingLeadChecks else { return [] }
        return (0..<checks.checks.count).map { index in
            leadCheckOutcomes.indices.contains(index) ? leadCheckOutcomes[index] : nil
        }
    }

    private var leadChecksAllResolved: Bool {
        guard let checks = pendingLeadChecks, !checks.checks.isEmpty else { return false }
        return resolvedLeadChecks.allSatisfy { $0 != nil }
    }

    private var leadCrew: [WarrenLeadCrewMember] {
        lead.crew.compactMap { member in
            guard let session = actions.leadSession(member.sessionID) else { return nil }
            return WarrenLeadCrewMember(
                id: member.sessionID,
                session: session,
                markerTitle: member.markerTitle
            )
        }
    }

    /// The strip's one line: the latest member's own result sentence under the
    /// name the Lead gave it, or the all-closed summary once nothing is live.
    private var leadCrewLatest: String {
        let live = leadCrew.filter(\.isLive)
        let pool = live.isEmpty ? leadCrew : live
        let latest = pool.max {
            ($0.session.activityUpdatedAt ?? .distantPast) < ($1.session.activityUpdatedAt ?? .distantPast)
        }
        guard let latest else { return "" }
        guard let result = latest.result, !result.isEmpty else {
            return live.isEmpty ? "All crews closed" : latest.title
        }
        return "\(latest.title) \u{00B7} \(result)"
    }
    private var lastTurn: WarrenConversation.Turn? { conversation.turns.last }
    private var busy: Bool {
        feed.status?.activity == .working || feed.status?.activity == .blocked
    }
    private var isEmptyConversation: Bool {
        feed.loaded && conversation.turns.isEmpty && feed.pendingPrompts.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            transcript
            bottomDock
        }
        .background(palette.card)
        .environment(\.conversationRoot, root)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .overlay(alignment: .topLeading) { keyboardShortcuts.opacity(0) }
        .onChange(of: feed.status?.activity) { activity in
            if activity != .working, activity != .blocked { stopping = false }
        }
        .onAppear(perform: applyDraftSeed)
        .onChange(of: draftSeed) { _ in applyDraftSeed() }
        .onChange(of: pendingLeadDecision?.id) { _ in
            leadDecisionHighlight = 0
        }
        .onChange(of: pendingLeadChecks?.id) { _ in
            let count = pendingLeadChecks?.checks.count ?? 0
            leadCheckOutcomes = Array(repeating: nil, count: count)
            leadCheckRequestID = pendingLeadChecks?.id
            leadNoting = nil
        }
    }

    // MARK: Transcript

    private var transcript: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if isEmptyConversation {
                        emptySession
                            .padding(.bottom, 28)
                            .frame(minHeight: max(0, viewportHeight - 16), alignment: .center)
                    } else {
                        ForEach(Array(conversation.turns.enumerated()), id: \.element.id) { index, turn in
                            WarrenConversationTurnView(
                                turn: turn,
                                live: turn.id == lastTurn?.id,
                                waiting: turn.id == lastTurn?.id && !conversation.decisions.isEmpty,
                                isLast: index == conversation.turns.count - 1,
                                contentWidth: contentWidth,
                                narrow: narrow,
                                providerName: providerName,
                                linkedSessionsOpen: turn.steps.compactMap(\.terminalSessionID).map(actions.sessionExists),
                                actions: actions,
                                onEditPrompt: bringIntoComposer,
                                onRetry: retry
                            )
                            .equatable()
                            .padding(.bottom, index == conversation.turns.count - 1
                                ? ConversationLayout.lastTurnGap
                                : ConversationLayout.turnGap)
                        }
                        ForEach(feed.pendingPrompts) { prompt in
                            WarrenConversationPromptView(
                                prompt: prompt.text,
                                attachments: prompt.attachments,
                                meta: prompt.failure ?? "Sending…",
                                contentWidth: contentWidth,
                                narrow: narrow,
                                onCopy: { copyMessage(prompt.text) },
                                onEdit: nil
                            )
                            .opacity(0.72)
                            .padding(.bottom, ConversationLayout.turnGap)
                        }
                    }
                    Color.clear
                        .frame(height: 1)
                        .id("bottom")
                        .onAppear { pinnedToBottom = true; hasNewReply = false }
                        .onDisappear { pinnedToBottom = false }
                }
                .frame(maxWidth: ConversationLayout.column, alignment: .leading)
                .padding(.horizontal, horizontalPadding)
                .padding(.top, ConversationSpacing.compact)
                .padding(.bottom, ConversationSpacing.compact)
                .frame(maxWidth: .infinity)
            }
            .modifier(ConversationBottomAnchor())
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewportHeight = $0 }
            .task {
                try? await Task.sleep(nanoseconds: 30_000_000)
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .onChange(of: viewportHeight) { _ in
                guard pinnedToBottom else { return }
                DispatchQueue.main.async { proxy.scrollTo("bottom", anchor: .bottom) }
            }
            .onChange(of: feed.revision) { _ in
                if pinnedToBottom { followLatest(proxy) }
                else { hasNewReply = true }
            }
            .onChange(of: feed.pendingPrompts.count) { _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: feed.queuedPrompts.count) { _ in proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: jumpRequest) { _ in
                hasNewReply = false
                pinnedToBottom = true
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
        }
    }

    /// Follows a streaming answer at most once a frame. Tokens can publish
    /// faster than the display refreshes, and each `scrollTo` lays the whole
    /// transcript out again; the trailing scroll still lands on the newest line.
    private func followLatest(_ proxy: ScrollViewProxy) {
        guard !followPending else { return }
        followPending = true
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 16_000_000)
            followPending = false
            if pinnedToBottom { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    // MARK: Bottom dock

    private var bottomDock: some View {
        VStack(spacing: 0) {
            if hasNewReply, !isEmptyConversation {
                newReplyButton
                    .padding(.bottom, ConversationSpacing.small)
            }
            composerStack
            composer
        }
        .frame(maxWidth: ConversationLayout.column)
        .padding(.horizontal, horizontalPadding)
        .padding(.bottom, narrow ? 12 : 14)
        .frame(maxWidth: .infinity)
    }

    private var newReplyButton: some View {
        Button {
            jumpRequest &+= 1
        } label: {
            HStack(spacing: 6) {
                Circle().fill(palette.green).frame(width: 6, height: 6)
                Text("New reply")
                WarrenKubaiIcon(systemName: "arrow.down").font(.system(size: 10, weight: .semibold))
            }
            .font(WarrenTypography.caption)
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(palette.raise, in: Capsule())
            .overlay(Capsule().strokeBorder(palette.focus, lineWidth: 1))
            .shadow(color: .black.opacity(colorScheme == .light ? 0.14 : 0.5), radius: 7, y: 4)
        }
        .buttonStyle(.plain)
    }

    /// Everything waiting on the person, stacked from the top: a problem
    /// banner, then the decision, then the plan and the queue, nearest the
    /// composer the things it is about to act on.
    @ViewBuilder
    private var composerStack: some View {
        let plan = feed.status?.activity == .working ? conversation.plan.flatMap { $0.total > 0 ? $0 : nil } : nil
        let decision = conversation.decisions.first
        let leadDecision = pendingLeadDecision
        let leadChecks = pendingLeadChecks
        let crew = leadCrew
        let hasPanels = actionError != nil
            || decision != nil
            || leadDecision != nil
            || leadChecks != nil
            || plan != nil
            || !feed.queuedPrompts.isEmpty
            || !crew.isEmpty
        let panelIdentity = "\(actionError ?? "-")|\(decision?.id ?? "-")|\(leadDecision?.id ?? "-")|\(leadChecks?.id ?? "-")|\(crew.count)|\(plan?.current ?? "-")|\(feed.queuedPrompts.count)"
        if hasPanels {
            VStack(spacing: 8) {
                if let actionError {
                    WarrenConversationStackPanel(outline: palette.red.opacity(0.55)) {
                        WarrenConversationBanner(message: actionError) { self.actionError = nil }
                    }
                }
                if let decision {
                    WarrenConversationStackPanel(outline: palette.line2) {
                        WarrenConversationDecisionDock(
                            decision: decision,
                            count: conversation.decisions.count,
                            providerName: providerName,
                            attempt: decisionAttempt?.decisionID == decision.id ? decisionAttempt : nil,
                            onChoose: { optionID in choose(decision, optionID: optionID) }
                        )
                    }
                    // A new decision is a new panel, so an answered one leaves
                    // and the next rises in, instead of the text swapping in place.
                    .id(decision.id)
                }
                if let leadDecision {
                    WarrenConversationStackPanel(outline: palette.line2) {
                        WarrenLeadDecisionPanel(
                            question: leadDecision.question,
                            reason: nil,
                            options: leadDecision.options,
                            highlight: leadDecisionHighlight,
                            onChoose: { index in answerLeadDecision(leadDecision, index: index) }
                        )
                    }
                    .id(leadDecision.id)
                }
                if let leadChecks {
                    WarrenConversationStackPanel(outline: palette.line2) {
                        WarrenLeadChecksPanel(
                            checks: leadChecks.checks,
                            outcomes: resolvedLeadChecks,
                            noting: leadNoting,
                            onToggle: { toggleLeadCheck($0) },
                            onProblem: { beginLeadProblem($0) },
                            onClear: { clearLeadCheck($0) },
                            onAllPassed: { allLeadChecksPassed() },
                            onSend: { sendLeadChecks(leadChecks) }
                        )
                    }
                    .id(leadChecks.id)
                }
                if plan != nil || !feed.queuedPrompts.isEmpty || !crew.isEmpty {
                    WarrenConversationStackPanel(outline: palette.line) {
                        VStack(alignment: .leading, spacing: 0) {
                            if let plan {
                                WarrenConversationPlanStrip(plan: plan)
                            }
                            if !crew.isEmpty {
                                WarrenLeadCrewStrip(
                                    members: crew,
                                    latest: leadCrewLatest,
                                    onOpen: { actions.openSession($0) }
                                )
                            }
                            if (plan != nil && !crew.isEmpty) || (plan != nil && !feed.queuedPrompts.isEmpty) || (!crew.isEmpty && !feed.queuedPrompts.isEmpty) {
                                Rectangle().fill(palette.line).frame(height: 1)
                            }
                            if !feed.queuedPrompts.isEmpty {
                                WarrenConversationQueuePanel(
                                    prompts: feed.queuedPrompts,
                                    onEdit: { prompt in
                                        feed.queuedPrompts.removeAll { $0.id == prompt.id }
                                        bringIntoComposer(prompt.text)
                                    },
                                    onRemove: { prompt in
                                        feed.queuedPrompts.removeAll { $0.id == prompt.id }
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 8)
            .animation(WarrenMotion.animation(.overlay, reduceMotion: reduceMotion), value: panelIdentity)
        }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !feed.pendingAttachments.isEmpty {
                WarrenConversationAttachmentChips(attachments: feed.pendingAttachments) { id in
                    feed.pendingAttachments.removeAll { $0.id == id }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
            }
            if let index = leadNoting,
               let checks = pendingLeadChecks?.checks,
               checks.indices.contains(index) {
                let check = checks[index]
                HStack(spacing: 6) {
                    Text("Problem")
                        .font(WarrenTypography.captionEmphasis)
                        .foregroundStyle(palette.red)
                    Text(check.what)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(palette.ink2)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(palette.bubble, in: RoundedRectangle(cornerRadius: WarrenRadius.row, style: .continuous))
                .padding(.horizontal, 12)
                .padding(.top, 10)
            }
            ZStack(alignment: .topLeading) {
                if draft.isEmpty {
                    Text(placeholder)
                        .font(WarrenTypography.reading)
                        .foregroundStyle(palette.ink4)
                        .padding(.leading, ConversationComposerMetrics.horizontalInset)
                        .padding(.top, ConversationComposerMetrics.verticalInset)
                        .allowsHitTesting(false)
                }
                WarrenConversationTextView(
                    sessionID: sessionID,
                    text: $draft,
                    height: $textHeight,
                    isEditable: true,
                    focusRequest: focusRequest &+ localFocusRequest,
                    wantsInputFocus: wantsInputFocus,
                    onSubmit: submitDraft,
                    onEscape: handleEscape,
                    onSelectOption: selectDecisionOption,
                    onMoveOption: moveLeadDecisionSelection,
                    onRestorePrevious: restorePrevious,
                    onJumpToLatest: { jumpRequest &+= 1 },
                    onCopyLastAnswer: copyLastAnswer,
                    onFocusChange: { focused = $0 }
                )
                .frame(height: min(max(textHeight, 26), 200))
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 3)
            composerFooter
        }
        .background(palette.raise, in: RoundedRectangle(cornerRadius: ConversationLayout.composerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: ConversationLayout.composerRadius, style: .continuous)
                .strokeBorder(focused ? palette.focus : palette.line2, lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .light ? 0.05 : 0.24), radius: 10, y: 2)
    }

    private func pickAttachments() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.begin { response in
            guard response == .OK else { return }
            for url in panel.urls { actions.attach(url) }
        }
    }

    private var placeholder: String {
        if leadNoting != nil { return "What’s wrong? Press Return to save" }
        if !conversation.decisions.isEmpty || pendingLeadDecision != nil {
            return "Or tell \(providerName) what to do instead"
        }
        if busy { return "Add a follow-up, sent after this turn" }
        return isEmptyConversation ? "Ask \(providerName) to do something on this branch" : "Reply to \(providerName)"
    }

    private var composerFooter: some View {
        HStack(spacing: 6) {
            if actions.supportsAttachments {
                Button(action: pickAttachments) {
                    WarrenKubaiIcon(systemName: "plus")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.ink3)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.line2, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .warrenTooltip("Add files")
                .accessibilityLabel("Add files")
            }

            if actions.supportsConfig, let mode = conversation.modeOption {
                WarrenConversationChip(
                    icon: WarrenConversationModeIcon.symbol(mode.currentValue),
                    label: mode.shortName,
                    narrow: narrow,
                    options: [mode],
                    onSetConfig: actions.setConfig
                )
            }
            if let note = statusNote {
                Text(note).font(WarrenTypography.caption).foregroundStyle(palette.accent)
            }
            Spacer(minLength: 6)
            if focused, !narrow {
                Text("↵ send")
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.ink4)
                    .padding(.trailing, 4)
            }
            if let context = conversation.context, context.size > 0 {
                WarrenConversationContextMeter(context: context)
            }
            if !conversation.modelOptions.isEmpty {
                WarrenConversationChip(
                    icon: narrow ? "cpu" : nil,
                    label: conversation.modelSummary.isEmpty ? "Model" : conversation.modelSummary,
                    narrow: narrow,
                    options: conversation.modelOptions,
                    onSetConfig: actions.setConfig
                )
            }
            sendButton
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var sendButton: some View {
        if busy {
            Button(action: stop) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(palette.card)
                    .frame(width: 9, height: 9)
                    .frame(width: 28, height: 28)
                    .background(palette.ink.opacity(stopping ? 0.4 : 1), in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(stopping)
            .warrenTooltip(stopping ? "Stopping…" : "Stop", shortcut: stopping ? nil : "Esc")
            .accessibilityLabel("Stop")
        } else {
            Button(action: submitDraft) {
                WarrenKubaiIcon(systemName: "arrow.up")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(canSend ? palette.card : palette.ink4)
                    .frame(width: 28, height: 28)
                    .background(canSend ? palette.ink : palette.press, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .warrenTooltip("Send", shortcut: "⏎")
            .accessibilityLabel("Send")
        }
    }

    private var canSend: Bool {
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !feed.pendingAttachments.contains(where: \.isUploading)
    }

    private var statusNote: String? {
        switch feed.status?.activity {
        case .failed: "Failed"
        case .exited: "Ended"
        case nil: feed.loaded ? nil : "Starting"
        default: nil
        }
    }

    private var keyboardShortcuts: some View {
        Group {
            Button("") { jumpRequest &+= 1 }
                .keyboardShortcut(.downArrow, modifiers: .command)
            Button("", action: copyLastAnswer)
                .keyboardShortcut("c", modifiers: [.command, .shift])
        }
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    // MARK: Empty session

    static func formattedWorkspacePath(_ path: String?, homeDirectory: String = NSHomeDirectory()) -> String {
        guard let raw = path?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "this workspace"
        }
        let home = homeDirectory.hasSuffix("/") ? String(homeDirectory.dropLast()) : homeDirectory
        if !home.isEmpty {
            if raw == home {
                return "~"
            }
            if raw.hasPrefix(home + "/") {
                return "~/" + raw.dropFirst(home.count + 1)
            }
        }
        return raw
    }

    private var emptySession: some View {
        let place = Self.formattedWorkspacePath(root)
        return VStack(alignment: .leading, spacing: 8) {
            Text("What should we work on?")
                .font(WarrenTypography.conversationEmptyTitle)
                .foregroundStyle(palette.ink)
            HStack(spacing: 6) {
                WarrenKubaiIcon(systemName: "arrow.triangle.branch")
                    .font(.system(size: 10.5, weight: .medium))
                Text(place)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let branch, !branch.isEmpty {
                    Text("·")
                    Text(branch)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .font(WarrenTypography.monoSmall)
            .foregroundStyle(palette.ink3)
            .padding(.bottom, 12)
            if !suggestions.isEmpty {
                WarrenDesktopFlowLayout(spacing: 8, lineSpacing: 8) {
                    ForEach(suggestions.prefix(3), id: \.self) { suggestion in
                        WarrenConversationSuggestionChip(title: suggestion) {
                            draft = suggestion
                            localFocusRequest &+= 1
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var suggestions: [String] {
        ["Summarize this branch", "Run the tests and fix failures", "Explain what changed here"]
    }

    // MARK: Actions

    private func submitDraft() {
        // While a Problem note is open, Return saves the note instead of
        // sending anything, even when the person typed text for it.
        if leadNoting != nil {
            saveLeadProblemNote()
            return
        }
        // Return on an empty composer takes the dock's default: a provider
        // permission's first option, a Lead decision's highlighted option, or
        // the one Send to Lead action once every check is resolved.
        if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if let decision = conversation.decisions.first,
               let first = decision.options.first {
                choose(decision, optionID: first.id)
                return
            }
            if let leadDecision = pendingLeadDecision {
                answerLeadDecision(leadDecision, index: leadDecisionHighlight)
                return
            }
            if let checks = pendingLeadChecks, leadChecksAllResolved {
                sendLeadChecks(checks)
                return
            }
        }
        guard canSend else { return }
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        textHeight = 22
        pinnedToBottom = true
        hasNewReply = false
        if let decision = conversation.decisions.first {
            reject(decision, explaining: value)
            return
        }
        let attachments = feed.pendingAttachments.compactMap(\.reference)
        // Uploaded files go out with the message; a chip that failed stays so
        // the failure is still visible after the send.
        feed.pendingAttachments.removeAll { $0.reference != nil }
        actions.send(value, attachments)
    }

    /// A message written at a pending decision is an answer, not a prompt.
    ///
    /// A question takes the text as its answer. A permission or confirmation
    /// cannot carry a note: the Host's resolution accepts only an option id,
    /// and the ACP permission response has no note field either. So the typed
    /// text dismisses the decision as `cancelled` and is then sent as the next
    /// prompt — the two steps that produce "reject and explain".
    private func reject(_ decision: WarrenConversation.Decision, explaining note: String) {
        switch WarrenConversationDecisionReply.reply(kind: decision.kind, typed: note) {
        case .answer(let text):
            Task { @MainActor in
                do {
                    try await actions.resolveDecisionText(decision, text)
                } catch {
                    actionError = error.localizedDescription
                    restoreDraft(text)
                }
            }
        case .rejectThenPrompt(let text):
            Task { @MainActor in
                do {
                    try await actions.cancelDecision(decision)
                    actions.send(text, [])
                } catch {
                    actionError = error.localizedDescription
                    restoreDraft(text)
                }
            }
        }
    }

    private func applyDraftSeed() {
        guard let seed = draftSeed, !seed.isEmpty else { return }
        restoreDraft(seed)
        consumeDraftSeed()
    }

    /// Puts failed text back ahead of any draft typed while it was in flight.
    private func restoreDraft(_ text: String) {
        let current = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = current.isEmpty ? text : text + "\n\n" + current
    }

    private func stop() {
        guard !stopping, let turn = lastTurn, turn.status == .running else { return }
        stopping = true
        actions.stop()
    }

    private func handleEscape() {
        if leadNoting != nil {
            leadNoting = nil
            return
        }
        if let decision = conversation.decisions.first {
            choose(decision, optionID: rejectionOptionID(for: decision))
        } else if busy {
            stop()
        } else {
            NSApp.keyWindow?.makeFirstResponder(nil)
        }
    }

    private func selectDecisionOption(_ digit: Int) -> Bool {
        guard draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        if let decision = conversation.decisions.first,
           digit >= 1, digit <= decision.options.count {
            choose(decision, optionID: decision.options[digit - 1].id)
            return true
        }
        if let leadDecision = pendingLeadDecision,
           digit >= 1, digit <= leadDecision.options.count {
            answerLeadDecision(leadDecision, index: digit - 1)
            return true
        }
        return false
    }

    /// Arrow keys move the Lead decision's highlight while the composer is
    /// empty. Returns false when there is no Lead decision, so Up still brings
    /// back the previous message.
    private func moveLeadDecisionSelection(_ delta: Int) -> Bool {
        guard draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              conversation.decisions.isEmpty,
              let decision = pendingLeadDecision,
              !decision.options.isEmpty,
              delta != 0 else { return false }
        let count = decision.options.count
        leadDecisionHighlight = ((leadDecisionHighlight + delta) % count + count) % count
        return true
    }

    private func answerLeadDecision(_ decision: WarrenLeadConversation.PendingDecision, index: Int) {
        guard decision.options.indices.contains(index),
              !answeredLeadRequests.contains(decision.id) else { return }
        answeredLeadRequests.insert(decision.id)
        leadDecisionHighlight = 0
        pinnedToBottom = true
        hasNewReply = false
        actions.send(WarrenLeadReply.decision(decision.options[index]), [])
    }

    private func toggleLeadCheck(_ index: Int) {
        guard let checks = pendingLeadChecks, checks.checks.indices.contains(index) else { return }
        normalizeLeadCheckOutcomes(checks)
        if leadCheckOutcomes[index] == .passed {
            leadCheckOutcomes[index] = nil
        } else {
            leadCheckOutcomes[index] = .passed
        }
        if leadNoting == index { leadNoting = nil }
    }

    private func beginLeadProblem(_ index: Int) {
        guard let checks = pendingLeadChecks, checks.checks.indices.contains(index) else { return }
        normalizeLeadCheckOutcomes(checks)
        leadNoting = index
        draft = ""
        textHeight = 22
        localFocusRequest &+= 1
    }

    private func saveLeadProblemNote() {
        guard let index = leadNoting, let checks = pendingLeadChecks,
              checks.checks.indices.contains(index) else {
            leadNoting = nil
            return
        }
        normalizeLeadCheckOutcomes(checks)
        let note = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        leadCheckOutcomes[index] = .problem(note: note)
        leadNoting = nil
        draft = ""
        textHeight = 22
    }

    private func clearLeadCheck(_ index: Int) {
        guard let checks = pendingLeadChecks, checks.checks.indices.contains(index) else { return }
        normalizeLeadCheckOutcomes(checks)
        leadCheckOutcomes[index] = nil
        if leadNoting == index { leadNoting = nil }
    }

    private func allLeadChecksPassed() {
        guard let checks = pendingLeadChecks else { return }
        normalizeLeadCheckOutcomes(checks)
        for index in leadCheckOutcomes.indices where leadCheckOutcomes[index] == nil {
            leadCheckOutcomes[index] = .passed
        }
        leadNoting = nil
    }

    private func normalizeLeadCheckOutcomes(_ checks: WarrenLeadConversation.PendingChecks) {
        if leadCheckRequestID != checks.id || leadCheckOutcomes.count != checks.checks.count {
            leadCheckRequestID = checks.id
            leadCheckOutcomes = Array(repeating: nil, count: checks.checks.count)
        }
    }

    private func sendLeadChecks(_ checks: WarrenLeadConversation.PendingChecks) {
        guard !answeredLeadRequests.contains(checks.id) else { return }
        normalizeLeadCheckOutcomes(checks)
        guard leadChecksAllResolved else { return }
        let results = checks.checks.enumerated().compactMap { index, check -> WarrenLeadReply.CheckResult? in
            guard let outcome = leadCheckOutcomes[index] else { return nil }
            return WarrenLeadReply.CheckResult(what: check.what, outcome: outcome)
        }
        guard results.count == checks.checks.count else { return }
        answeredLeadRequests.insert(checks.id)
        leadNoting = nil
        pinnedToBottom = true
        hasNewReply = false
        actions.send(WarrenLeadReply.checks(results), [])
    }

    private func rejectionOptionID(for decision: WarrenConversation.Decision) -> String {
        let reject = decision.options.last { $0.isReject } ?? decision.options.last
        return reject?.id ?? ""
    }

    private func choose(_ decision: WarrenConversation.Decision, optionID: String) {
        guard !optionID.isEmpty else { return }
        if let attempt = decisionAttempt, attempt.decisionID == decision.id, attempt.optionID != nil { return }
        decisionAttempt = WarrenConversationDecisionAttempt(decisionID: decision.id, optionID: optionID)
        Task { @MainActor in
            do {
                // On success the attempt stays, holding the buttons, until the
                // Host retires the decision and the dock moves on.
                try await actions.resolveDecision(decision, optionID)
            } catch {
                decisionAttempt = WarrenConversationDecisionAttempt(
                    decisionID: decision.id,
                    optionID: nil,
                    error: error.localizedDescription
                )
            }
        }
    }

    private func restorePrevious() -> Bool {
        if let queued = feed.queuedPrompts.last {
            feed.queuedPrompts.removeAll { $0.id == queued.id }
            draft = queued.text
            return true
        }
        if let prompt = conversation.turns.last(where: { $0.prompt != nil })?.prompt {
            draft = prompt
            return true
        }
        return false
    }

    /// Puts a message back in the composer after anything already typed, so
    /// bringing one back never discards a draft.
    private func bringIntoComposer(_ text: String) {
        let current = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = current.isEmpty ? text : current + "\n\n" + text
    }

    /// Re-sends the turn's own prompt. For a CLI agent a retry *is* the same
    /// prompt sent again, so the client replays the message it already has;
    /// it is offered only on the last turn (see the answer footer). A true
    /// `retry(turnID)` would need a Host command and is not needed here.
    private func retry(_ turn: WarrenConversation.Turn) {
        guard let prompt = turn.prompt, !prompt.isEmpty else { return }
        pinnedToBottom = true
        actions.send(prompt, [])
    }

    private func copyMessage(_ text: String) {
        WarrenCopyFeedback.shared.copy(text, announcing: "Copied message")
    }

    private func copyLastAnswer() {
        guard let answer = lastTurn?.answer else { return }
        WarrenCopyFeedback.shared.copy(answer, announcing: "Copied answer")
    }
}

/// Pins the transcript to the newest content on first layout. `defaultScrollAnchor`
/// is the platform's own answer on macOS 14; older systems fall back to the
/// deferred `scrollTo` in the reader above.
private struct ConversationBottomAnchor: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 14.0, *) {
            content.defaultScrollAnchor(.bottom)
        } else {
            content
        }
    }
}

private enum ConversationSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let small: CGFloat = 6
    static let compact: CGFloat = 8
    static let medium: CGFloat = 12
}

private enum ConversationComposerMetrics {
    /// The placeholder and the AppKit text container share this origin. The
    /// text view's line fragment padding is zeroed so its caret starts here too.
    static let horizontalInset: CGFloat = 0
    static let verticalInset: CGFloat = 2
}

private struct WarrenConversationSuggestionChip: View {
    let title: String
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        Button(action: action) {
            Text(title)
                .font(WarrenTypography.caption)
                .foregroundStyle(hovering ? palette.ink : palette.ink2)
                .lineLimit(1)
                .padding(.horizontal, 12)
                .frame(height: 30)
                .background(
                    hovering ? palette.bubble : palette.raise,
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(hovering ? palette.line2 : palette.line, lineWidth: 1)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// What typing into the composer at a pending decision means.
///
/// A question can take the text as its answer (`resolution["text"]`). A
/// permission or confirmation cannot: the Host's resolution has no note field,
/// so the text has to come back as the next prompt after the dismissal.
enum WarrenConversationDecisionReply: Equatable {
    case answer(String)
    case rejectThenPrompt(String)

    static func reply(kind: String, typed: String) -> WarrenConversationDecisionReply {
        kind == "question" ? .answer(typed) : .rejectThenPrompt(typed)
    }
}

// MARK: - Turn

private struct WarrenConversationTurnView: View, Equatable {
    let turn: WarrenConversation.Turn
    let live: Bool
    let waiting: Bool
    let isLast: Bool
    let contentWidth: CGFloat
    let narrow: Bool
    let providerName: String
    /// Whether each step's linked terminal Session is open, in step order.
    /// The step rows ask `actions.sessionExists`, which the equality below
    /// cannot see, so the answer travels with the compared inputs.
    let linkedSessionsOpen: [Bool]
    let actions: WarrenConversationActions
    let onEditPrompt: (String) -> Void
    let onRetry: (WarrenConversation.Turn) -> Void

    /// Lets a settled turn skip its body while the live one streams. The
    /// closures are left out: they capture the model, this Session and the
    /// pane's state storage, none of which change under one transcript.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.turn == rhs.turn
            && lhs.live == rhs.live
            && lhs.waiting == rhs.waiting
            && lhs.isLast == rhs.isLast
            && lhs.contentWidth == rhs.contentWidth
            && lhs.narrow == rhs.narrow
            && lhs.providerName == rhs.providerName
            && lhs.linkedSessionsOpen == rhs.linkedSessionsOpen
    }

    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        let running = live && turn.status == .running
        let showsWorkTrail = running || !turn.steps.isEmpty || !turn.narration.isEmpty
        let showsReasoning = !turn.reasoning.text.isEmpty
        VStack(alignment: .leading, spacing: ConversationLayout.innerGap) {
            if let prompt = turn.prompt {
                WarrenConversationPromptView(
                    prompt: prompt,
                    attachments: turn.promptAttachments,
                    meta: nil,
                    contentWidth: contentWidth,
                    narrow: narrow,
                    onCopy: { WarrenCopyFeedback.shared.copy(prompt, announcing: "Copied message") },
                    onEdit: { onEditPrompt(prompt) }
                )
                .padding(.bottom, ConversationLayout.askGap - ConversationLayout.innerGap)
            }
            if showsWorkTrail || showsReasoning {
                VStack(alignment: .leading, spacing: 4) {
                    if showsWorkTrail {
                        WarrenConversationWorkTrail(
                            turn: turn,
                            running: running,
                            waiting: waiting,
                            contentWidth: contentWidth,
                            actions: actions
                        )
                    }
                    if showsReasoning {
                        WarrenConversationDisclosure(label: reasoningLabel) {
                            Text(turn.reasoning.text)
                                .font(WarrenTypography.body)
                                .lineSpacing(ConversationLeading.reasoning)
                                .foregroundStyle(palette.ink3)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 2)
                        }
                    }
                }
            }
            let answer = running
                ? WarrenConversation.visibleStreamingText(turn.answer, complete: turn.answerComplete)
                : turn.answer
            if !answer.isEmpty {
                WarrenConversationMarkdown(
                    text: answer,
                    style: .answer,
                    streaming: running && !turn.answerComplete,
                    rendersLeadMarkers: true,
                    leadSession: actions.leadSession,
                    openSession: actions.openSession
                )
            }
            ForEach(Array(turn.notices.enumerated()), id: \.offset) { _, notice in
                switch notice.kind {
                case .command:
                    // A slash command the person ran, as one quiet mono line.
                    (Text(notice.command).font(WarrenTypography.monoSmall)
                        + Text(notice.args.isEmpty ? "" : " \(notice.args)").font(WarrenTypography.caption))
                        .foregroundStyle(palette.ink3)
                        .lineLimit(1)
                        .truncationMode(.tail)
                case .output:
                    Text(notice.text)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(palette.ink3)
                        .lineLimit(4)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                case .note:
                    Text(notice.text).font(WarrenTypography.caption).foregroundStyle(palette.ink3)
                case .warning:
                    WarrenConversationWarningNotice(notice: notice, palette: palette)
                }
            }
            ForEach(Array(turn.errors.enumerated()), id: \.offset) { _, error in
                HStack(alignment: .top, spacing: 8) {
                    Circle().fill(palette.red).frame(width: 6, height: 6).padding(.top, 8)
                    Text(error)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(palette.ink2)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !running, turn.status == .cancelled, turn.errors.isEmpty {
                Text("Stopped.").font(WarrenTypography.caption).foregroundStyle(palette.ink3)
            }
            if !turn.files.isEmpty {
                WarrenConversationFilesCard(
                    files: turn.files,
                    onReview: actions.reviewFile,
                    onReviewAll: { actions.reviewFile(turn.files[0]) }
                )
            }
            if !running, !turn.answer.isEmpty {
                WarrenConversationAnswerFooter(
                    answer: turn.answer,
                    endedAt: turn.endedAt,
                    visible: isLast || hovering,
                    // Retry replays the prompt, so it is offered only on the
                    // last turn: an earlier turn's prompt is old context.
                    onRetry: isLast ? { onRetry(turn) } : nil
                )
                .padding(.top, -4)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var reasoningLabel: String {
        let seconds = turn.reasoning.seconds
        return seconds > 0 ? "Thought for \(seconds)s" : "Thought"
    }

}

// MARK: - Person's message

/// The person's message: a bubble on the trailing side, so the answers own the
/// reading column. A long paste folds at eight lines with an inline "Show more",
/// and hovering reveals Copy and Edit and resend.
struct WarrenConversationPromptView: View {
    let prompt: String
    let attachments: [String]
    var meta: String?
    let contentWidth: CGFloat
    let narrow: Bool
    let onCopy: () -> Void
    var onEdit: (() -> Void)?

    @State private var expanded = false
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    private static let foldedLineLimit = 8

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        let folds = Self.isLong(prompt)
        let maxWidth = contentWidth * (narrow
            ? ConversationLayout.bubbleWidthRatioNarrow
            : ConversationLayout.bubbleWidthRatio)
        HStack(spacing: 0) {
            Spacer(minLength: contentWidth * 0.12)
            VStack(alignment: .trailing, spacing: 6) {
                if !attachments.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(attachments, id: \.self) { name in
                            WarrenConversationAttachmentChip(name: name)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    ZStack(alignment: .bottom) {
                        WarrenConversationMarkdown(text: prompt, style: .message, streaming: false)
                            .frame(maxHeight: folds && !expanded ? ConversationLayout.foldedMaxHeight : nil, alignment: .top)
                            .clipped()
                        if folds && !expanded {
                            LinearGradient(
                                colors: [palette.bubble.opacity(0), palette.bubble],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 48)
                            .allowsHitTesting(false)
                        }
                    }
                    if folds {
                        Button {
                            expanded.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Text(expanded ? "Show less" : "Show more")
                                WarrenKubaiIcon(systemName: "chevron.down")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .rotationEffect(.degrees(expanded ? 180 : 0))
                            }
                            .font(WarrenTypography.captionEmphasis)
                            .foregroundStyle(palette.ink3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .frame(maxWidth: maxWidth, alignment: .leading)
                .background(palette.bubble, in: RoundedRectangle(cornerRadius: ConversationLayout.bubbleRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: ConversationLayout.bubbleRadius, style: .continuous)
                        .strokeBorder(palette.line.opacity(colorScheme == .light ? 0.9 : 0.65), lineWidth: 1)
                )
                .overlay(alignment: .topLeading) {
                    HStack(spacing: 2) {
                        iconButton("square.on.square", label: "Copy", action: onCopy)
                        if let onEdit {
                            iconButton("pencil", label: "Edit and resend", action: onEdit)
                        }
                    }
                    .fixedSize()
                    .offset(x: onEdit == nil ? -28 : -52)
                    .opacity(hovering ? 1 : 0)
                    .allowsHitTesting(hovering)
                    .accessibilityHidden(!hovering)
                }
                .accessibilityActions {
                    Button("Copy", action: onCopy)
                    if let onEdit {
                        Button("Edit and resend", action: onEdit)
                    }
                }
                if let meta {
                    Text(meta)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(palette.ink4)
                        .padding(.trailing, 2)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .onHover { hovering = $0 }
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            WarrenKubaiIcon(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(palette.ink4)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .warrenTooltip(label)
        .accessibilityLabel(label)
    }

    private static let foldedCharacterLimit = 600

    static func isLong(_ text: String) -> Bool {
        text.count > foldedCharacterLimit
            || text.split(separator: "\n", omittingEmptySubsequences: false).count > foldedLineLimit
    }
}

private struct WarrenConversationAttachmentChip: View {
    let name: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 6) {
            WarrenKubaiIcon(systemName: "doc").font(.system(size: 11))
            Text(name).lineLimit(1)
        }
        .font(WarrenTypography.caption)
        .foregroundStyle(WarrenConversationPalette.resolved(for: colorScheme).ink2)
        .padding(.leading, 8)
        .padding(.trailing, 10)
        .frame(height: 26)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(WarrenConversationPalette.resolved(for: colorScheme).line2, lineWidth: 1)
        )
    }
}

/// Attachment chips above the composer's text area. One in flight shows a 2pt
/// progress bar along the chip's bottom edge and its percentage instead of a
/// spinner; one that failed shows the reason and stays until it is removed.
private struct WarrenConversationAttachmentChips: View {
    let attachments: [WarrenConversationFeed.PendingAttachment]
    let onRemove: (String) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(attachments) { attachment in
                    HStack(spacing: 6) {
                        WarrenKubaiIcon(systemName: attachment.failure == nil ? "doc" : "exclamationmark.triangle")
                            .font(.system(size: 11))
                        Text(attachment.name).lineLimit(1)
                        Text(detail(attachment))
                            .foregroundStyle(attachment.failure == nil ? palette.ink4 : palette.red)
                            .lineLimit(1)
                        Button {
                            onRemove(attachment.id)
                        } label: {
                            WarrenKubaiIcon(systemName: "xmark").font(.system(size: 9, weight: .semibold))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(attachment.name)")
                    }
                    .font(WarrenTypography.caption)
                    .foregroundStyle(attachment.failure == nil ? palette.ink2 : palette.red)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(palette.raise, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(
                                attachment.failure == nil ? palette.line2 : palette.red.opacity(0.6),
                                lineWidth: 1
                            )
                    )
                    .overlay(alignment: .bottomLeading) {
                        if attachment.isUploading {
                            GeometryReader { geometry in
                                Rectangle()
                                    .fill(palette.ink3)
                                    .frame(width: geometry.size.width * min(1, max(0, attachment.progress)), height: 2)
                                    .frame(maxHeight: .infinity, alignment: .bottom)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }
        }
    }

    /// The chip's second field: percent while uploading, the reason on
    /// failure, and the file's size once it is ready.
    private func detail(_ attachment: WarrenConversationFeed.PendingAttachment) -> String {
        if attachment.isUploading {
            return "\(Int((attachment.progress * 100).rounded()))%"
        }
        if let failure = attachment.failure { return failure }
        return attachment.size > 0
            ? ByteCountFormatter.string(fromByteCount: attachment.size, countStyle: .file)
            : ""
    }
}

// MARK: - Disclosures

private struct WarrenConversationDisclosure<Content: View>: View {
    let label: String
    @ViewBuilder var content: () -> Content
    @State private var open = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.conversationForcesExpanded) private var forcesExpanded

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        VStack(alignment: .leading, spacing: 4) {
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 6) {
                    WarrenKubaiIcon(systemName: "chevron.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(palette.ink4)
                        .frame(width: ConversationLayout.disclosureSlotWidth, alignment: .center)
                    Text(label)
                        .font(WarrenTypography.body)
                        .foregroundStyle(palette.ink3)
                        .lineLimit(1)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                content()
                    .padding(.leading, 14)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(palette.line2).frame(width: 1.5)
                    }
                    .padding(.leading, 7)
            }
        }
        .onAppear { if forcesExpanded { open = true } }
    }
}

/// A provider warning is diagnostic metadata, so it stays a small collapsed
/// flag instead of competing with the Agent's answer for attention.
private struct WarrenConversationWarningNotice: View {
    let notice: WarrenConversation.Notice
    let palette: WarrenConversationPalette
    @State private var open = false
    @Environment(\.conversationForcesExpanded) private var forcesExpanded

    var body: some View {
        VStack(alignment: .leading, spacing: ConversationSpacing.xxs) {
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 5) {
                    WarrenKubaiIcon(systemName: "exclamationmark.triangle")
                        .font(.system(size: 9))
                    Text("Warning")
                        .font(WarrenTypography.caption)
                    WarrenKubaiIcon(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                }
                .foregroundStyle(palette.ink4)
                .frame(height: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Provider warning")
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                Text(notice.text)
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.ink3)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 14)
            }
        }
        .onAppear { if forcesExpanded { open = true } }
    }
}

// MARK: - Work trail

private struct WarrenConversationWorkTrail: View {
    let turn: WarrenConversation.Turn
    let running: Bool
    let waiting: Bool
    let contentWidth: CGFloat
    let actions: WarrenConversationActions

    @State private var open = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.conversationForcesExpanded) private var forcesExpanded

    private static let windowSize = 3

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        let additions = turn.files.reduce(0) { $0 + $1.additions }
        let deletions = turn.files.reduce(0) { $0 + $1.deletions }
        let failures = turn.steps.filter { $0.kind == .tool && $0.status == .failed }.count
        let window = Array(turn.steps.sorted { $0.order < $1.order }.suffix(Self.windowSize))
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if !turn.steps.isEmpty { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Group {
                        if !turn.steps.isEmpty {
                            WarrenKubaiIcon(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .rotationEffect(.degrees(open ? 90 : 0))
                                .foregroundStyle(palette.ink4)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: ConversationLayout.disclosureSlotWidth, alignment: .center)
                    if running {
                        if waiting {
                            Text("Waiting").font(WarrenTypography.body).foregroundStyle(palette.ink3)
                        } else {
                            // The label ticks on its own clock: a settled
                            // turn view skips re-renders, and a long tool run
                            // publishes nothing for the count to ride on.
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                WarrenConversationShimmer(
                                    text: "Working for \(elapsed(at: context.date))",
                                    font: WarrenTypography.body,
                                    base: palette.ink3,
                                    highlight: palette.ink
                                )
                            }
                        }
                    } else {
                        Text(turn.settledLabel)
                            .font(WarrenTypography.body)
                            .foregroundStyle(palette.ink3)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        if additions > 0 || deletions > 0 {
                            HStack(spacing: 4) {
                                Text("+\(additions)").foregroundStyle(palette.green)
                                Text("−\(deletions)").foregroundStyle(palette.red)
                            }
                            .font(WarrenTypography.monoSmall.monospacedDigit())
                            .padding(.leading, 2)
                        }
                    }
                    if failures > 0 {
                        Text("\(failures) failed")
                            .font(WarrenTypography.caption)
                            .foregroundStyle(palette.red)
                    }
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if running, !open, !window.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(window.enumerated()), id: \.element.id) { index, step in
                        WarrenConversationStepLine(step: step, dim: index < window.count - 1, current: index == window.count - 1)
                            .transition(.offset(y: 3).combined(with: .opacity))
                    }
                }
                .padding(.leading, 22)
                .padding(.top, 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: window.map(\.id))
            }

            if open {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(turn.steps.sorted { $0.order < $1.order }) { step in
                        WarrenConversationStepRow(step: step, openSession: actions.openSession, sessionExists: actions.sessionExists)
                    }
                }
                .padding(.vertical, 3)
                .padding(.leading, 14)
                .overlay(alignment: .leading) {
                    Rectangle().fill(palette.line2).frame(width: 1.5)
                }
                .padding(.leading, 7)
            }
        }
        .onAppear { if forcesExpanded, !turn.steps.isEmpty { open = true } }
    }

    private func elapsed(at date: Date) -> String {
        guard let startedAt = turn.startedAt else { return "0s" }
        return WarrenConversation.formatElapsed(date.timeIntervalSince(startedAt))
    }
}

/// A stepped highlight sweep across secondary text: 2 s per pass in 20 steps,
/// off under Reduce Motion. The transcript's only moving thing; 10 Hz keeps the
/// sweep legible while asking half as many display cycles of the pane as 20 Hz.
struct WarrenConversationShimmer: View {
    let text: String
    var font: Font = WarrenTypography.caption
    let base: Color
    let highlight: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let stepInterval: TimeInterval = 0.1
    private static let stepsPerPass: Double = 20

    var body: some View {
        if reduceMotion {
            Text(text).font(font).foregroundStyle(base)
        } else {
            TimelineView(.periodic(from: .now, by: Self.stepInterval)) { context in
                let step = (context.date.timeIntervalSinceReferenceDate / Self.stepInterval).rounded(.down)
                let phase = step.truncatingRemainder(dividingBy: Self.stepsPerPass) / Self.stepsPerPass
                let center = -0.5 + 2 * phase
                Text(text)
                    .font(font)
                    .foregroundStyle(
                        LinearGradient(
                            stops: [
                                .init(color: base, location: 0.4),
                                .init(color: highlight, location: 0.5),
                                .init(color: base, location: 0.6),
                            ],
                            startPoint: UnitPoint(x: center - 1, y: 0.5),
                            endPoint: UnitPoint(x: center + 1, y: 0.5)
                        )
                    )
            }
        }
    }
}

private struct WarrenConversationStepLine: View {
    let step: WarrenConversation.Step
    let dim: Bool
    let current: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.conversationRoot) private var root

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let line = step.line(relativeTo: root)
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            WarrenKubaiIcon(systemName: WarrenConversationStepIcon.symbol(for: step.toolKind))
                .font(.system(size: 11.5))
                .foregroundStyle(palette.ink4)
                .frame(width: ConversationLayout.disclosureSlotWidth, alignment: .center)
            Text(line.verb)
                .font(WarrenTypography.bodyEmphasis)
                .foregroundStyle(current ? palette.ink : palette.ink2)
            if !line.target.isEmpty {
                Text(line.target)
                    .font(WarrenTypography.code)
                    .foregroundStyle(palette.ink3)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .frame(minHeight: 22)
        .opacity(dim ? 0.58 : 1)
    }
}

private struct WarrenConversationStepRow: View {
    let step: WarrenConversation.Step
    var openSession: (String) -> Void = { _ in }
    var sessionExists: (String) -> Bool = { _ in false }
    @State private var open = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.conversationRoot) private var root
    @Environment(\.conversationForcesExpanded) private var forcesExpanded

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let line = step.line(relativeTo: root)
        let detail = step.error.isEmpty ? step.output : step.error
        let hasOutput = !detail.isEmpty
        let hasDiff = step.diff?.text.isEmpty == false
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if hasOutput || hasDiff { open.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    WarrenKubaiIcon(systemName: WarrenConversationStepIcon.symbol(for: step.toolKind))
                        .font(.system(size: 11.5))
                        .foregroundStyle(step.status == .failed ? palette.red : palette.ink4)
                        .frame(width: ConversationLayout.disclosureSlotWidth, alignment: .center)
                    Text(line.verb)
                        .font(WarrenTypography.bodyEmphasis)
                        .foregroundStyle(step.status == .failed ? palette.red : palette.ink2)
                    if !line.target.isEmpty {
                        Text(line.target)
                            .font(WarrenTypography.code)
                            .foregroundStyle(palette.ink3)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    if let diff = step.diff {
                        WarrenConversationChangeCount(additions: diff.additions, deletions: diff.deletions)
                    }
                }
                .frame(minHeight: 22)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!hasOutput && !hasDiff)
            if let terminal = step.terminalSessionID, sessionExists(terminal) {
                Button("Open Terminal") { openSession(terminal) }
                    .buttonStyle(.plain)
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.blue)
                    .padding(.leading, 18)
            }
            if open {
                if let diff = step.diff, !diff.text.isEmpty {
                    WarrenConversationDiffView(text: diff.text)
                } else if hasOutput {
                    WarrenConversationOutputBox(text: detail)
                }
            }
        }
        .onAppear {
            let hasDiff = step.diff?.text.isEmpty == false
            let hasOutput = !(step.error.isEmpty && step.output.isEmpty)
            if forcesExpanded, hasOutput, !hasDiff { open = true }
        }
    }
}

private enum WarrenConversationStepIcon {
    static func symbol(for toolKind: String) -> String {
        switch toolKind {
        case "read": "doc.text"
        case "edit", "write": "pencil"
        case "delete": "trash"
        case "move": "arrow.right"
        case "ran": "terminal"
        case "grep", "glob", "search": "magnifyingglass"
        case "fetch": "globe"
        case "think": "brain"
        case "skill": "puzzlepiece"
        default: "gearshape"
        }
    }
}

private struct WarrenConversationChangeCount: View {
    let additions: Int
    let deletions: Int
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        if additions > 0 || deletions > 0 {
            HStack(spacing: 4) {
                Text("+\(additions)").foregroundStyle(palette.green)
                Text("−\(deletions)").foregroundStyle(palette.red)
            }
            .font(WarrenTypography.monoSmall)
        }
    }
}

// MARK: - Answer footer

private struct WarrenConversationAnswerFooter: View {
    let answer: String
    let endedAt: Date?
    let visible: Bool
    /// Nil on a turn that is not the last: only the newest turn can be retried.
    let onRetry: (() -> Void)?
    @ObservedObject private var copyFeedback = WarrenCopyFeedback.shared
    @State private var copySource = UUID().uuidString
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        HStack(spacing: 2) {
            iconButton(copyFeedback.confirms(copySource) ? "checkmark" : "square.on.square", label: "Copy") {
                copyFeedback.copy(answer, confirmingIn: copySource)
            }
            if let onRetry {
                iconButton("arrow.clockwise", label: "Retry", action: onRetry)
            }
            // Warren's own menu, as every other menu in the window: a system
            // menu here was the one list drawn in the system's type.
            WarrenKubaiIcon(systemName: "ellipsis")
                .font(.system(size: 12))
                .foregroundStyle(palette.ink4)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .warrenMenuButton(moreActions)
                .warrenTooltip("More")
                .accessibilityElement()
                .accessibilityLabel("More")
                .accessibilityAddTraits(.isButton)
            if let endedAt {
                Text(Self.format(endedAt))
                    .font(WarrenTypography.monoSmall)
                    .foregroundStyle(palette.ink4)
                    .padding(.leading, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, -5)
        .frame(height: 24, alignment: .leading)
        .opacity(visible ? 1 : 0)
        .allowsHitTesting(visible)
        .accessibilityHidden(!visible)
    }

    private var moreActions: [WarrenDesktopContextMenuAction] {
        var actions: [WarrenDesktopContextMenuAction] = [
            .button(title: "Copy Markdown", action: {
                copyFeedback.copy(answer, announcing: "Copied Markdown")
            }),
        ]
        if let onRetry {
            actions.append(.button(title: "Retry Turn", action: onRetry))
        }
        return actions
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            WarrenKubaiIcon(systemName: symbol)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.ink4)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(WarrenConversationQuietButtonStyle())
        .warrenTooltip(label)
        .accessibilityLabel(label)
    }

    static func format(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(.dateTime.weekday(.wide).hour().minute())
    }
}

// MARK: - Markdown

/// The Conversation's Markdown, shared by the answer (`.answer`, 14pt SF Pro
/// prose with generous leading) and the person's bubble (`.message`, 13.5pt
/// compact prose, headings as bold body, code in the raised bubble tone).
struct WarrenConversationMarkdown: View {
    enum Style { case answer, message }
    let text: String
    var style: Style
    var streaming: Bool
    /// Lead markers are honoured only in the Lead's own assistant answers. A
    /// person's message and a TUI transcript keep them as written.
    var rendersLeadMarkers = false
    var leadSession: (String) -> WarrenDesktopSession? = { _ in nil }
    var openSession: (String) -> Void = { _ in }

    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }
    private var bodyFontSize: CGFloat { style == .answer ? 14 : 13.5 }
    private var bodyFont: Font { style == .answer ? WarrenTypography.reading : WarrenTypography.readingMessage }
    private var bodyLeading: CGFloat { style == .answer ? ConversationLeading.reading : ConversationLeading.message }
    private var bodyLineHeight: CGFloat { style == .answer ? 22 : 20 }

    var body: some View {
        let blocks = streaming
            ? WarrenMarkdownCache.shared.streamingBlocks(for: text)
            : WarrenMarkdownCache.shared.blocks(for: text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
                blockView(block, tokens: palette, isLast: index == blocks.count - 1)
                    .padding(.top, index == 0 ? 0 : spacing(before: index, blocks: blocks))
            }
        }
        .foregroundStyle(palette.ink)
        .frame(maxWidth: style == .answer ? .infinity : nil, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: WarrenMarkdownBlock, tokens: WarrenConversationPalette, isLast: Bool) -> some View {
        switch block {
        case .paragraph(let value):
            inlineContent(
                value,
                tokens: tokens,
                caret: streaming && isLast,
                fontSize: bodyFontSize,
                fontWeight: .regular,
                swiftUIFont: bodyFont,
                lineSpacing: bodyLeading,
                lineHeight: bodyLineHeight
            )
        case .heading(let level, let value):
            let spec = headingSpec(for: level)
            inlineContent(
                value,
                tokens: tokens,
                caret: false,
                fontSize: spec.size,
                fontWeight: spec.weight,
                swiftUIFont: spec.font,
                lineSpacing: ConversationLeading.readingTitle,
                lineHeight: level == 1 ? 24 : 22,
                color: level >= 4 ? palette.ink2 : nil
            )
        case .unorderedList(let items), .orderedList(let items):
            VStack(alignment: .leading, spacing: style == .message ? 4 : 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 8) {
                        marker(item, tokens: tokens)
                            .frame(height: bodyLineHeight, alignment: .center)
                        inlineContent(
                            item.text,
                            tokens: tokens,
                            caret: false,
                            fontSize: bodyFontSize,
                            fontWeight: .regular,
                            swiftUIFont: bodyFont,
                            lineSpacing: bodyLeading,
                            lineHeight: bodyLineHeight
                        )
                    }
                    .padding(.leading, CGFloat(item.depth) * 16)
                }
            }
            .padding(.leading, 4)
        case .quote(let value):
            inlineContent(
                value,
                tokens: tokens,
                caret: false,
                fontSize: bodyFontSize,
                fontWeight: .regular,
                swiftUIFont: bodyFont,
                lineSpacing: bodyLeading,
                lineHeight: bodyLineHeight,
                color: palette.ink2
            )
            .padding(.vertical, 1)
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1)
                    .fill(style == .message ? palette.quote : palette.line2)
                    .frame(width: 2)
            }
        case .alert(let alert):
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    WarrenKubaiIcon(systemName: alert.kind.symbol)
                    Text(alert.title)
                }
                .font(WarrenTypography.readingEmphasis)
                .foregroundStyle(alertTint(alert.kind, tokens: tokens))
                inlineContent(
                    alert.content,
                    tokens: tokens,
                    caret: false,
                    fontSize: bodyFontSize,
                    fontWeight: .regular,
                    swiftUIFont: bodyFont,
                    lineSpacing: bodyLeading,
                    lineHeight: bodyLineHeight
                )
            }
            .padding(.vertical, 1)
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1).fill(alertTint(alert.kind, tokens: tokens)).frame(width: 2)
            }
        case .table(let table):
            WarrenConversationTable(
                table: table,
                style: style,
                inline: { tableInlineText($0, tokens: tokens) }
            )
        case .code(let language, let value):
            WarrenConversationCodeFence(language: language, code: value, style: style)
        case .divider:
            Rectangle().fill(palette.line).frame(height: 1)
        }
    }

    private func headingSpec(for level: Int) -> (size: CGFloat, weight: NSFont.Weight, font: Font) {
        guard style == .answer else {
            return (13.5, .semibold, WarrenTypography.readingMessageStrong)
        }
        switch level {
        case 1: return (18, .semibold, WarrenTypography.readingHeading1)
        case 2: return (16, .semibold, WarrenTypography.readingTitle)
        case 3: return (14.5, .semibold, WarrenTypography.readingSubheading)
        default: return (14, .medium, WarrenTypography.readingEmphasis)
        }
    }

    /// One inline run, with Lead references when this is an assistant answer.
    /// Everything else renders through `WarrenProseTextView` so inline code gets
    /// true rounded pill backgrounds alongside native macOS text selection.
    @ViewBuilder
    private func inlineContent(
        _ value: String,
        tokens: WarrenConversationPalette,
        caret: Bool,
        fontSize: CGFloat,
        fontWeight: NSFont.Weight,
        swiftUIFont: Font,
        lineSpacing: CGFloat,
        lineHeight: CGFloat,
        color: Color? = nil
    ) -> some View {
        if rendersLeadMarkers, value.contains("[#") {
            WarrenLeadInlineText(
                text: value,
                font: swiftUIFont,
                lineHeight: lineHeight,
                palette: tokens,
                session: leadSession,
                openSession: openSession,
                styled: { styledInline($0, cacheable: !caret) },
                color: color
            )
            .lineSpacing(lineSpacing)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        } else {
            WarrenProseTextView(
                attributed: buildNSAttributedString(
                    value,
                    fontSize: fontSize,
                    fontWeight: fontWeight,
                    lineSpacing: lineSpacing,
                    textColor: color ?? palette.ink,
                    alignment: .natural,
                    caret: caret,
                    cacheable: !caret
                ),
                dark: colorScheme == .dark,
                inBubble: style == .message,
                stretchesWidth: style == .answer
            )
            .padding(.horizontal, -WarrenProseTextView.edgePadding)
        }
    }

    @ViewBuilder
    private func marker(_ item: WarrenMarkdownListItem, tokens: WarrenConversationPalette) -> some View {
        if let checked = item.taskState {
            WarrenKubaiIcon(systemName: checked ? "checkmark.square.fill" : "square")
                .font(.system(size: 12))
                .foregroundStyle(checked ? palette.green : palette.ink3)
                .frame(width: 14, alignment: .center)
        } else if item.marker == "•" {
            Circle()
                .fill(item.depth == 0 ? palette.ink4 : Color.clear)
                .overlay {
                    if item.depth > 0 {
                        Circle().strokeBorder(palette.ink4, lineWidth: 1)
                    }
                }
                .frame(width: 4.5, height: 4.5)
                .frame(width: 14, alignment: .center)
        } else {
            Text(item.marker)
                .font(bodyFont.monospacedDigit())
                .foregroundStyle(palette.ink3)
                .frame(minWidth: 20, alignment: .trailing)
        }
    }

    /// Room above a block. Headings open clear sections, structural blocks
    /// (code, tables) get extra breath, and paragraphs stay at a calm 11pt.
    private func spacing(before index: Int, blocks: [WarrenMarkdownBlock]) -> CGFloat {
        guard style == .answer else { return 8 }
        if case .heading(let prevLevel, _) = blocks[index - 1] {
            return prevLevel <= 2 ? 8 : 6
        }
        switch blocks[index] {
        case .heading(let level, _): return level <= 2 ? 22 : 16
        case .code, .table: return 14
        default:
            switch blocks[index - 1] {
            case .code, .table: return 14
            default: return 11
            }
        }
    }

    private func alertTint(_ kind: WarrenMarkdownAlertKind, tokens: WarrenConversationPalette) -> Color {
        switch kind {
        case .note, .important: palette.blue
        case .tip: palette.green
        case .warning: palette.accent
        case .caution: palette.red
        }
    }

    private func buildNSAttributedString(
        _ value: String,
        fontSize: CGFloat,
        fontWeight: NSFont.Weight,
        lineSpacing: CGFloat,
        textColor: Color,
        alignment: NSTextAlignment,
        caret: Bool,
        cacheable: Bool
    ) -> NSAttributedString {
        let appearanceKey = colorScheme == .dark ? "d" : "l"
        let styleKey = style == .answer ? "a" : "m"
        let fontKey = WarrenTypography.interfaceFont.preset == .custom
            ? WarrenTypography.interfaceFont.customFamily
            : "sys"
        let cacheKey = "\(styleKey)\(appearanceKey)|\(fontKey)|\(fontSize)|\(fontWeight.rawValue)|\(lineSpacing)|\(alignment.rawValue)|\(textColor.description)|\(value)"
        if cacheable, let cached = WarrenConversationProseCache.shared.value(for: cacheKey) {
            return cached
        }

        let source = WarrenMarkdownCache.shared.preservedLineBreaks(for: value, cacheable: cacheable)
        let baseFont = WarrenTypography.proseNSFont(size: fontSize, weight: fontWeight)
        let strongWeight: NSFont.Weight = fontWeight.rawValue >= NSFont.Weight.semibold.rawValue ? .bold : .semibold
        let strongFont = WarrenTypography.proseNSFont(size: fontSize, weight: strongWeight)
        let codeSize = max(11, fontSize - 1.8)
        let codeFont = NSFont.monospacedSystemFont(ofSize: codeSize, weight: .regular)
        let baseNSColor = NSColor(textColor)
        let linkNSColor = NSColor(palette.blue)
        let caretNSColor = NSColor(palette.ink3)

        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.lineSpacing = lineSpacing
        paragraphStyle.alignment = alignment
        paragraphStyle.lineBreakMode = .byWordWrapping

        let result = NSMutableAttributedString()
        if let parsed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        ) {
            for run in parsed.runs {
                let fragment = String(parsed[run.range].characters)
                guard !fragment.isEmpty else { continue }
                var attrs: [NSAttributedString.Key: Any] = [
                    .font: baseFont,
                    .foregroundColor: baseNSColor,
                    .paragraphStyle: paragraphStyle,
                ]
                if let intent = run.inlinePresentationIntent {
                    if intent.contains(.code) {
                        attrs[.warrenInlineCodePill] = true
                        if intent.contains(.strikethrough) {
                            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                        }
                        if let link = run.link {
                            attrs[.link] = link
                            attrs[.foregroundColor] = linkNSColor
                        }
                        for segment in Self.splitInlineCodeByScript(fragment) {
                            var segAttrs = attrs
                            segAttrs[.font] = segment.isCJK ? baseFont : codeFont
                            result.append(NSAttributedString(string: segment.text, attributes: segAttrs))
                        }
                        continue
                    } else {
                        var runFont = intent.contains(.stronglyEmphasized) ? strongFont : baseFont
                        if intent.contains(.emphasized) {
                            runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .italicFontMask)
                        }
                        attrs[.font] = runFont
                    }
                    if intent.contains(.strikethrough) {
                        attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                    }
                }
                if let link = run.link {
                    attrs[.link] = link
                    attrs[.foregroundColor] = linkNSColor
                }
                result.append(NSAttributedString(string: fragment, attributes: attrs))
            }
        } else {
            result.append(NSAttributedString(string: source, attributes: [
                .font: baseFont,
                .foregroundColor: baseNSColor,
                .paragraphStyle: paragraphStyle,
            ]))
        }

        if caret {
            result.append(NSAttributedString(string: " ▌", attributes: [
                .font: baseFont,
                .foregroundColor: caretNSColor,
                .paragraphStyle: paragraphStyle,
            ]))
        }

        let immutable = NSAttributedString(attributedString: result)
        if cacheable {
            WarrenConversationProseCache.shared.store(immutable, for: cacheKey)
        }
        return immutable
    }

    /// SwiftUI `Text` inline rendering used for table cells inside `Grid`
    /// where native `Text` layout proposals keep column widths exact.
    private func tableInlineText(_ value: String, tokens: WarrenConversationPalette) -> Text {
        guard let attributed = styledInline(value, cacheable: true) else { return Text(value) }
        return Text(attributed)
    }

    /// SwiftUI `AttributedString` fallback used by `WarrenLeadInlineText` and table cells.
    private func styledInline(_ value: String, cacheable: Bool) -> AttributedString? {
        let key = "\(style == .answer ? "a" : "m")\(colorScheme == .light ? "l" : "d")|\(value)"
        if cacheable, let cached = WarrenConversationInlineCache.shared.value(for: key) { return cached }
        let source = WarrenMarkdownCache.shared.preservedLineBreaks(for: value, cacheable: cacheable)
        let codeFont = Font.system(size: style == .answer ? 12.2 : 11.8, design: .monospaced)
        let proseFont = style == .answer ? WarrenTypography.reading : WarrenTypography.readingMessage
        let codeBackground = palette.ink.opacity(colorScheme == .dark ? 0.08 : 0.06)
        guard var attributed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible)
        ) else {
            return nil
        }
        var codeSpans: [(Range<AttributedString.Index>, String)] = []
        for run in attributed.runs {
            if let intent = run.inlinePresentationIntent, intent.contains(.code) {
                attributed[run.range].backgroundColor = codeBackground
                attributed[run.range].foregroundColor = palette.ink
                codeSpans.append((run.range, String(attributed[run.range].characters)))
            } else if let intent = run.inlinePresentationIntent, intent.contains(.stronglyEmphasized) {
                attributed[run.range].font = style == .answer ? WarrenTypography.readingStrong : WarrenTypography.readingMessageStrong
            }
            if run.link != nil {
                attributed[run.range].foregroundColor = palette.blue
            }
        }
        for (spanRange, text) in codeSpans {
            var cursor = spanRange.lowerBound
            for segment in Self.splitInlineCodeByScript(text) {
                let next = attributed.characters.index(cursor, offsetBy: segment.text.count)
                attributed[cursor..<next].font = segment.isCJK ? proseFont : codeFont
                cursor = next
            }
        }
        if cacheable { WarrenConversationInlineCache.shared.store(attributed, for: key) }
        return attributed
    }

    struct InlineCodeSegment: Equatable, Sendable {
        let text: String
        let isCJK: Bool
    }

    private nonisolated static func isCJKCharacter(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x303F, // CJK Symbols and Punctuation
                 0x3040...0x30FF, // Hiragana & Katakana
                 0x3130...0x318F, // Hangul Compatibility Jamo
                 0x31F0...0x31FF, // Katakana Phonetic Extensions
                 0x3400...0x4DBF, // CJK Unified Ideographs Extension A
                 0x4E00...0x9FFF, // CJK Unified Ideographs
                 0xAC00...0xD7AF, // Hangul Syllables
                 0xF900...0xFAFF, // CJK Compatibility Ideographs
                 0xFF00...0xFFEF, // Halfwidth and Fullwidth Forms
                 0x20000...0x2FA1F: // CJK Extensions B-G & Compatibility
                true
            default:
                false
            }
        }
    }

    nonisolated static func splitInlineCodeByScript(_ text: String) -> [InlineCodeSegment] {
        guard !text.isEmpty else { return [] }
        var segments: [InlineCodeSegment] = []
        var current = ""
        var currentIsCJK = isCJKCharacter(text[text.startIndex])
        for ch in text {
            let isCJK = isCJKCharacter(ch)
            if isCJK == currentIsCJK {
                current.append(ch)
            } else {
                segments.append(InlineCodeSegment(text: current, isCJK: currentIsCJK))
                current = String(ch)
                currentIsCJK = isCJK
            }
        }
        if !current.isEmpty {
            segments.append(InlineCodeSegment(text: current, isCJK: currentIsCJK))
        }
        return segments
    }
}

private extension NSAttributedString.Key {
    static let warrenInlineCodePill = NSAttributedString.Key("warren.inlineCodePill")
}

/// Custom `NSLayoutManager` that paints continuous rounded pills behind inline
/// code spans, vertically centered on each run's true font metrics rather than
/// inheriting paragraph `lineSpacing`.
private final class WarrenInlineCodeLayoutManager: NSLayoutManager {
    var pillFill: NSColor = .white.withAlphaComponent(0.08)
    var pillStroke: NSColor = .white.withAlphaComponent(0.07)

    private static let trailingPunctuation: Set<unichar> = Set(".,;:)]}!?".utf16)

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
        guard let storage = textStorage, let container = textContainers.first else { return }
        let charRange = characterRange(forGlyphRange: glyphsToShow, actualGlyphRange: nil)
        let nsString = storage.string as NSString

        storage.enumerateAttribute(.warrenInlineCodePill, in: charRange, options: []) { value, range, _ in
            guard value != nil else { return }
            var maxAscender: CGFloat = 0
            var minDescender: CGFloat = 0
            storage.enumerateAttribute(.font, in: range, options: []) { fontValue, _, _ in
                if let f = fontValue as? NSFont {
                    maxAscender = max(maxAscender, f.ascender)
                    minDescender = min(minDescender, f.descender)
                }
            }
            if maxAscender == 0 {
                let fallback = NSFont.monospacedSystemFont(ofSize: 12.2, weight: .regular)
                maxAscender = fallback.ascender
                minDescender = fallback.descender
            }
            let nextIndex = NSMaxRange(range)
            let hugsTrailingPunctuation = nextIndex < nsString.length
                && Self.trailingPunctuation.contains(nsString.character(at: nextIndex))
            let glyphRange = self.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            self.enumerateLineFragments(forGlyphRange: glyphRange) { lineRect, _, _, lineGlyphRange, _ in
                let inter = NSIntersectionRange(glyphRange, lineGlyphRange)
                guard inter.length > 0 else { return }
                let runRect = self.boundingRect(forGlyphRange: inter, in: container)
                let baselineY = lineRect.minY + origin.y + self.location(forGlyphAt: inter.location).y
                let top = baselineY - maxAscender - 1.5
                let bottom = baselineY - minDescender + 1.5
                let leadingInset: CGFloat = 2.5
                let trailingInset: CGFloat = hugsTrailingPunctuation ? 1.2 : 2.5
                let pillRect = NSRect(
                    x: runRect.minX + origin.x - leadingInset,
                    y: top,
                    width: runRect.width + leadingInset + trailingInset,
                    height: max(12, bottom - top)
                )
                let path = NSBezierPath(roundedRect: pillRect, xRadius: 4.5, yRadius: 4.5)
                self.pillFill.setFill()
                path.fill()
                self.pillStroke.setStroke()
                path.lineWidth = 0.5
                path.stroke()
            }
        }
    }
}

/// Non-scrolling selectable `NSTextView` backing for Markdown prose blocks.
/// Preserves native macOS text selection, copy/paste (zero synthetic spaces),
/// link clicks, and crisp CoreText rendering with rounded inline-code pills.
private struct WarrenProseTextView: NSViewRepresentable {
    static let edgePadding: CGFloat = 3
    private static let verticalInset: CGFloat = 2

    let attributed: NSAttributedString
    let dark: Bool
    let inBubble: Bool
    let stretchesWidth: Bool

    final class ProseTextView: NSTextView {
        override var acceptsFirstResponder: Bool { false }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            guard let container = textContainer, newSize.width > 0 else { return }
            if abs(container.containerSize.width - newSize.width) > 0.5 {
                container.containerSize = NSSize(width: newSize.width, height: .greatestFiniteMagnitude)
                layoutManager?.ensureLayout(for: container)
                needsDisplay = true
            }
        }
    }

    func makeNSView(context: Context) -> ProseTextView {
        let storage = NSTextStorage()
        let layoutManager = WarrenInlineCodeLayoutManager()
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.lineFragmentPadding = Self.edgePadding
        container.widthTracksTextView = false
        layoutManager.addTextContainer(container)
        storage.addLayoutManager(layoutManager)

        let textView = ProseTextView(frame: .zero, textContainer: container)
        textView.drawsBackground = false
        textView.isEditable = false
        textView.isSelectable = true
        textView.isRichText = true
        textView.importsGraphics = false
        textView.isVerticallyResizable = false
        textView.isHorizontallyResizable = false
        textView.textContainerInset = NSSize(width: 0, height: Self.verticalInset)
        textView.focusRingType = .none
        apply(to: textView)
        return textView
    }

    func updateNSView(_ textView: ProseTextView, context: Context) {
        apply(to: textView)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView textView: ProseTextView, context: Context) -> CGSize? {
        guard let container = textView.textContainer,
              let layoutManager = textView.layoutManager else { return nil }
        let previousWidth = container.containerSize.width
        let proposedWidth: CGFloat? = proposal.width.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let measureWidth = proposedWidth ?? 10_000
        container.containerSize = NSSize(width: measureWidth, height: CGFloat.greatestFiniteMagnitude)
        layoutManager.ensureLayout(for: container)
        let used = layoutManager.usedRect(for: container)
        let height = ceil(used.height) + Self.verticalInset * 2
        let resultWidth: CGFloat
        if stretchesWidth, let proposedWidth {
            resultWidth = proposedWidth
        } else {
            let intrinsicWidth = ceil(used.width) + Self.edgePadding * 2
            resultWidth = proposedWidth.map { min($0, intrinsicWidth) } ?? intrinsicWidth
        }
        // Keep the live textContainer synced to the final rendered width rather
        // than leaving a 10,000pt probe width behind.
        let finalWidth = textView.bounds.width > 0 ? textView.bounds.width : resultWidth
        if abs(container.containerSize.width - finalWidth) > 0.5 {
            container.containerSize = NSSize(width: max(1, finalWidth), height: .greatestFiniteMagnitude)
            layoutManager.ensureLayout(for: container)
        } else if previousWidth != container.containerSize.width {
            layoutManager.ensureLayout(for: container)
        }
        return CGSize(width: max(1, resultWidth), height: max(1, height))
    }

    private func apply(to textView: ProseTextView) {
        if let layoutManager = textView.layoutManager as? WarrenInlineCodeLayoutManager {
            layoutManager.pillFill = dark
                ? NSColor.white.withAlphaComponent(inBubble ? 0.095 : 0.075)
                : NSColor.black.withAlphaComponent(inBubble ? 0.065 : 0.05)
            layoutManager.pillStroke = dark
                ? NSColor.white.withAlphaComponent(0.07)
                : NSColor.black.withAlphaComponent(0.06)
        }
        let linkColor = NSColor(WarrenConversationPalette.resolved(for: dark ? .dark : .light).blue)
        textView.linkTextAttributes = [
            .foregroundColor: linkColor,
            .cursor: NSCursor.pointingHand,
        ]
        if let storage = textView.textStorage, !storage.isEqual(to: attributed) {
            storage.setAttributedString(attributed)
            textView.needsDisplay = true
        }
    }
}

private final class WarrenConversationProseCache: @unchecked Sendable {
    static let shared = WarrenConversationProseCache()

    private let cache = NSCache<NSString, NSAttributedString>()

    private init() {
        cache.countLimit = 1024
        cache.totalCostLimit = 8 * 1024 * 1024
    }

    func value(for key: String) -> NSAttributedString? {
        cache.object(forKey: key as NSString)
    }

    func store(_ value: NSAttributedString, for key: String) {
        cache.setObject(value, forKey: key as NSString, cost: key.utf8.count)
    }
}

/// Styled inline Markdown for the Conversation. Every settled answer re-renders
/// whenever its pane does, and `AttributedString(markdown:)` per paragraph was
/// the transcript's heaviest body cost. Bounded like `WarrenMarkdownCache`.
private final class WarrenConversationInlineCache: @unchecked Sendable {
    static let shared = WarrenConversationInlineCache()

    private final class Box {
        let value: AttributedString
        init(_ value: AttributedString) { self.value = value }
    }

    private let cache = NSCache<NSString, Box>()

    private init() {
        cache.countLimit = 1024
        cache.totalCostLimit = 8 * 1024 * 1024
    }

    func value(for key: String) -> AttributedString? {
        cache.object(forKey: key as NSString)?.value
    }

    func store(_ value: AttributedString, for key: String) {
        cache.setObject(Box(value), forKey: key as NSString, cost: key.utf8.count)
    }
}

/// A fenced code block. Soft surface without heavy chrome dividers, coloured
/// through `WarrenCodeHighlighter` so code reads with the same craft as the editor.
private struct WarrenConversationCodeFence: View {
    let language: String?
    let code: String
    var style: WarrenConversationMarkdown.Style = .answer
    @ObservedObject private var copyFeedback = WarrenCopyFeedback.shared
    @State private var copySource = UUID().uuidString
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }
    private var highlighted: AttributedString {
        WarrenCodeHighlighter.attributedString(
            for: code,
            languageTag: language,
            dark: colorScheme == .dark
        )
    }

    var body: some View {
        if style == .answer {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Text((language?.isEmpty == false ? language! : "text").lowercased())
                        .font(WarrenTypography.monoSmall)
                        .foregroundStyle(palette.ink4)
                    Spacer(minLength: 0)
                    Button {
                        copyFeedback.copy(code, confirmingIn: copySource)
                    } label: {
                        WarrenKubaiIcon(systemName: copyFeedback.confirms(copySource) ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11))
                            .foregroundStyle(copyFeedback.confirms(copySource) ? palette.green : palette.ink4)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(WarrenConversationQuietButtonStyle())
                    .warrenTooltip("Copy code")
                }
                .padding(.top, 6)
                .padding(.leading, 14)
                .padding(.trailing, 8)
                WarrenConversationLeadingScroll(.horizontal) {
                    Text(highlighted)
                        .font(WarrenTypography.mono)
                        .lineSpacing(ConversationLeading.mono)
                        .textSelection(.enabled)
                        .fixedSize()
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                }
            }
            .background(palette.code, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark ? palette.line.opacity(0.6) : palette.line,
                        lineWidth: 1
                    )
            )
        } else {
            WarrenConversationLeadingScroll(.horizontal) {
                Text(highlighted)
                    .font(WarrenTypography.mono)
                    .lineSpacing(ConversationLeading.mono)
                    .textSelection(.enabled)
                    .fixedSize()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            }
            .background(palette.raise, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
        }
    }
}

/// Borderless horizontal-rule table inspired by T3 Code's diagnostics table:
/// outer columns sit flush with surrounding prose, separated only by quiet
/// horizontal hairlines so tables never stack boxes on top of code blocks.
private struct WarrenConversationTable: View {
    let table: WarrenMarkdownTable
    var style: WarrenConversationMarkdown.Style = .answer
    let inline: (String) -> Text
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        let compact = compactColumns
        let columnCount = max(table.headers.count, table.rows.map(\.count).max() ?? 0)
        Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                ForEach(Array(table.headers.enumerated()), id: \.offset) { column, header in
                    cell(
                        header,
                        column: column,
                        columnCount: columnCount,
                        compact: compact.contains(column),
                        isHeader: true
                    )
                    .font(WarrenTypography.readingTableHeader)
                    .foregroundStyle(palette.ink3)
                }
            }
            Rectangle().fill(palette.line2).frame(height: 1)
                .gridCellUnsizedAxes(.horizontal)
            ForEach(Array(table.rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { column, value in
                        cell(
                            value,
                            column: column,
                            columnCount: columnCount,
                            compact: compact.contains(column),
                            isHeader: false
                        )
                        .font(WarrenTypography.readingTableBody)
                        .foregroundStyle(palette.ink)
                    }
                }
                Rectangle().fill(palette.line).frame(height: 1)
                    .gridCellUnsizedAxes(.horizontal)
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactColumns: Set<Int> {
        let rows = [table.headers] + table.rows
        let count = rows.map(\.count).max() ?? 0
        var compact = Set((0..<count).filter { column in
            count > 1 && rows.allSatisfy { column >= $0.count || $0[column].count <= 28 }
        })
        if count > 0, compact.count == count {
            compact.remove(count - 1)
        }
        return compact
    }

    private func cell(
        _ value: String,
        column: Int,
        columnCount: Int,
        compact: Bool,
        isHeader: Bool
    ) -> some View {
        let alignment = column < table.alignments.count ? table.alignments[column] : .leading
        let frameAlignment: Alignment = alignment == .trailing ? .topTrailing : alignment == .center ? .top : .topLeading
        let leadingPad: CGFloat = column == 0 ? 0 : 12
        let trailingPad: CGFloat = column == columnCount - 1 ? 0 : 12
        return inline(value)
            .lineSpacing(ConversationLeading.monoSmall)
            .multilineTextAlignment(alignment == .trailing ? .trailing : alignment == .center ? .center : .leading)
            .fixedSize(horizontal: compact, vertical: true)
            .padding(.leading, leadingPad)
            .padding(.trailing, trailingPad)
            .padding(.vertical, isHeader ? 8 : 8.5)
            .frame(maxWidth: compact ? nil : .infinity, alignment: frameAlignment)
    }
}

/// Tool output inside the work trail: a code-toned box that stops at 120 and
/// scrolls on its own.
private struct WarrenConversationOutputBox: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        WarrenConversationLeadingScroll([.horizontal, .vertical]) {
            Text(text)
                .font(WarrenTypography.monoSmall)
                .lineSpacing(ConversationLeading.monoSmall)
                .foregroundStyle(palette.ink3)
                .textSelection(.enabled)
                .fixedSize()
                .padding(8)
        }
        .frame(maxHeight: 120)
        .background(palette.code, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(palette.line, lineWidth: 1))
    }
}

private struct WarrenConversationDiffView: View {
    let text: String
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).prefix(400)
        WarrenConversationLeadingScroll([.horizontal, .vertical]) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(String(line).isEmpty ? " " : String(line))
                        .font(WarrenTypography.monoSmall)
                        .foregroundStyle(color(for: line, tokens: palette))
                }
            }
            .textSelection(.enabled)
            .fixedSize()
            .padding(8)
        }
        .frame(maxHeight: 280)
        .background(palette.code, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func color(for line: Substring, tokens: WarrenConversationPalette) -> Color {
        if line.hasPrefix("+++") || line.hasPrefix("---") || line.hasPrefix("@@") { return tokens.ink4 }
        if line.hasPrefix("+") { return tokens.green }
        if line.hasPrefix("-") { return tokens.red }
        return tokens.ink3
    }
}

// MARK: - Changed files card

/// What the turn changed: a header and one row per file. A row opens the file's
/// diff in the right sidebar's Changes tab rather than unfolding here.
private struct WarrenConversationFilesCard: View {
    let files: [WarrenConversation.FileChange]
    let onReview: (WarrenConversation.FileChange) -> Void
    let onReviewAll: () -> Void
    @State private var hoveredID: String?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.conversationRoot) private var root

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        let additions = files.reduce(0) { $0 + $1.additions }
        let deletions = files.reduce(0) { $0 + $1.deletions }
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("\(files.count) file\(files.count == 1 ? "" : "s") changed")
                    .font(WarrenTypography.captionEmphasis)
                    .foregroundStyle(palette.ink2)
                HStack(spacing: 4) {
                    Text("+\(additions)").foregroundStyle(palette.green)
                    Text("−\(deletions)").foregroundStyle(palette.red)
                }
                .font(WarrenTypography.monoSmall.monospacedDigit())
                Spacer(minLength: 0)
                Button("Review All", action: onReviewAll)
                    .buttonStyle(.plain)
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.ink3)
                    .warrenTooltip("Open every change in the Changes tab")
            }
            .frame(height: 32)
            .padding(.horizontal, 14)
            Rectangle().fill(palette.line.opacity(0.8)).frame(height: 1)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(files) { file in
                    let displayPath = WarrenConversation.displayPath(file.file, root: root)
                    let directory = Self.directoryPath(of: displayPath)
                    Button {
                        onReview(file)
                    } label: {
                        HStack(spacing: 8) {
                            WarrenKubaiIcon(systemName: "doc")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.ink4)
                            Text(URL(fileURLWithPath: file.file).lastPathComponent)
                                .font(WarrenTypography.body)
                                .foregroundStyle(palette.ink)
                                .lineLimit(1)
                                .layoutPriority(1)
                            if let directory {
                                Text(directory)
                                    .font(WarrenTypography.caption)
                                    .foregroundStyle(palette.ink4)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: 8)
                            WarrenConversationChangeCount(additions: file.additions, deletions: file.deletions)
                        }
                        .frame(height: 30)
                        .padding(.horizontal, 14)
                        .background(hoveredID == file.id ? palette.hover : Color.clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside {
                            hoveredID = file.id
                        } else if hoveredID == file.id {
                            hoveredID = nil
                        }
                    }
                    .warrenTooltip("Open \(file.file) in Changes")
                }
            }
            .padding(.vertical, 3)
        }
        .background(palette.code, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? palette.line.opacity(0.65) : palette.line,
                    lineWidth: 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static func directoryPath(of path: String) -> String? {
        guard let slash = path.lastIndex(of: "/") else { return nil }
        let dir = String(path[..<slash])
        return dir.isEmpty ? nil : dir
    }
}

// MARK: - Composer pieces

private struct WarrenConversationChip: View {
    let icon: String?
    let label: String
    let narrow: Bool
    let options: [WarrenConversation.ConfigOption]
    let onSetConfig: (String, String) async -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        Button {} label: {
            HStack(spacing: 5) {
                if let icon {
                    WarrenKubaiIcon(systemName: icon).font(.system(size: 11))
                }
                if !narrow {
                    Text(label).lineLimit(1)
                    WarrenKubaiIcon(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .opacity(0.6)
                }
            }
            .font(WarrenTypography.caption)
            .foregroundStyle(palette.ink3)
            .padding(.horizontal, narrow ? 0 : 9)
            .frame(width: narrow ? 28 : nil, height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(WarrenConversationQuietButtonStyle())
        .warrenMenuPanel(width: 280) {
            WarrenConversationSelectorList(options: options, onSelect: { id, value in
                Task { await onSetConfig(id, value) }
            })
        }
        .warrenTooltip(label)
    }
}

private struct WarrenConversationQuietButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        configuration.label
            .background(
                (configuration.isPressed || hovering) && isEnabled ? palette.bubble : Color.clear,
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .opacity(isEnabled ? 1 : 0.45)
            .onHover { hovering = $0 }
    }
}

private struct WarrenConversationSelectorList: View {
    let options: [WarrenConversation.ConfigOption]
    let onSelect: (String, String) -> Void
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    if index > 0 { Divider().overlay(palette.line) }
                    if option.isToggle {
                        Toggle(isOn: Binding(
                            get: { option.currentValue.lowercased() == "on" },
                            set: { on in
                                let value = option.choices.first { $0.value.lowercased() == (on ? "on" : "off") }?.value
                                if let value { onSelect(option.id, value) }
                            }
                        )) {
                            Text(option.name).font(WarrenTypography.body).foregroundStyle(palette.ink)
                        }
                        .toggleStyle(.switch)
                        .controlSize(.mini)
                        .padding(.horizontal, 8)
                    } else {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(option.name)
                                .font(WarrenTypography.caption)
                                .foregroundStyle(palette.ink3)
                                .padding(.horizontal, 8)
                                .padding(.bottom, 2)
                            ForEach(option.choices) { choice in
                                Button {
                                    guard choice.value != option.currentValue else { return }
                                    onSelect(option.id, choice.value)
                                } label: {
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(choice.name).font(WarrenTypography.body).foregroundStyle(palette.ink)
                                            if !choice.description.isEmpty, choice.description != choice.name {
                                                Text(choice.description)
                                                    .font(WarrenTypography.caption)
                                                    .foregroundStyle(palette.ink3)
                                                    .fixedSize(horizontal: false, vertical: true)
                                            }
                                        }
                                        Spacer(minLength: 8)
                                        if choice.value == option.currentValue {
                                            WarrenKubaiIcon(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(palette.ink)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 6)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(WarrenConversationQuietButtonStyle())
                            }
                        }
                    }
                }
            }
            .padding(6)
        }
        .frame(maxHeight: 460)
    }
}

/// The composer's context reading: a percentage, not a ring, so it never reads
/// as a spinner. It turns to the attention hue past 85%.
private struct WarrenConversationContextMeter: View {
    let context: WarrenConversation.Context
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let fraction = min(1, max(0, Double(context.used) / Double(context.size)))
        let high = fraction > 0.85
        Text("\(Int((fraction * 100).rounded()))%")
            .font(WarrenTypography.caption.monospacedDigit())
            .warrenNumericTransition(value: Int((fraction * 100).rounded()))
            .foregroundStyle(high ? palette.accent : palette.ink4)
            .padding(.horizontal, 4)
            .frame(height: 28)
            .warrenTooltip("Context \(Int((fraction * 100).rounded()))% · \(Self.tokens(context.used)) of \(Self.tokens(context.size)) tokens")
            .accessibilityLabel("Context \(Int((fraction * 100).rounded())) percent used")
    }

    static func tokens(_ value: Int) -> String {
        if value >= 1_000_000 { return String(format: "%.1fM", Double(value) / 1_000_000).replacingOccurrences(of: ".0M", with: "M") }
        if value >= 1_000 { return "\(Int((Double(value) / 1_000).rounded()))k" }
        return "\(value)"
    }
}

// MARK: - Stacked panels

/// One panel stacked above the composer: a full-width rounded card sharing the
/// composer's raised surface and separated from its neighbours by a quiet gap.
struct WarrenConversationStackPanel<Content: View>: View {
    var outline: Color
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let shape = RoundedRectangle(cornerRadius: ConversationLayout.panelRadius, style: .continuous)
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.raise, in: shape)
            .overlay(shape.strokeBorder(outline, lineWidth: 1))
            .shadow(color: .black.opacity(colorScheme == .light ? 0.06 : 0.22), radius: 6, y: 2)
            .transition(.offset(y: 6).combined(with: .opacity))
    }
}

enum WarrenConversationModeIcon {
    static func symbol(_ value: String) -> String {
        switch value.lowercased() {
        case "plan": "list.bullet.clipboard"
        case "default", "manual", "ask": "hand.raised"
        case "acceptedits": "pencil"
        case "bypasspermissions", "full-access", "yolo": "exclamationmark.shield"
        default: "checkmark.shield"
        }
    }
}

/// The plan above the composer: one dot per step, so where the Agent is and
/// what is left reads at a glance. Done steps are filled, the current step is
/// a wider pill, and the rest are rings. Pointing at a dot names its step in
/// the title slot; clicking opens the whole list.
private struct WarrenConversationPlanStrip: View {
    let plan: WarrenConversation.Plan
    @State private var open = false
    @State private var hoveredStep: Int?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    /// The step the Agent is on, or past the end when every step is done.
    private var currentIndex: Int {
        plan.entries.firstIndex { $0.state == "in_progress" }
            ?? plan.entries.firstIndex { $0.state == "pending" }
            ?? plan.entries.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                open.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text("PLAN \(plan.done)/\(plan.total)")
                        .font(WarrenTypography.monoSmall)
                        .foregroundStyle(palette.ink4)
                        .warrenNumericTransition(value: plan.done)
                    stepDots
                    Text(titleLine)
                        .font(WarrenTypography.caption)
                        .foregroundStyle(hoveredStep == nil ? palette.ink2 : palette.ink3)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    Spacer(minLength: 0)
                    WarrenKubaiIcon(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                        .foregroundStyle(palette.ink4)
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Plan, \(plan.done) of \(plan.total) done")
            .accessibilityValue(plan.current)
            if open {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(plan.entries.enumerated()), id: \.offset) { _, entry in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            WarrenKubaiIcon(systemName: entry.state == "completed" ? "checkmark.circle.fill" : entry.state == "in_progress" ? "circle.dotted" : "circle")
                                .font(.system(size: 11))
                                .foregroundStyle(entry.state == "completed" ? palette.green : palette.ink3)
                            Text(entry.title)
                                .font(WarrenTypography.caption)
                                .strikethrough(entry.state == "completed")
                                .foregroundStyle(entry.state == "in_progress" ? palette.ink : palette.ink3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.bottom, 4)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
    }

    private var stepDots: some View {
        HStack(spacing: 4) {
            ForEach(Array(plan.entries.enumerated()), id: \.offset) { index, _ in
                stepDot(index)
                    // A taller hit area than the 6pt dot, so pointing is easy.
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside {
                            hoveredStep = index
                        } else if hoveredStep == index {
                            hoveredStep = nil
                        }
                    }
            }
        }
        .animation(WarrenMotion.selection(reduceMotion: reduceMotion), value: currentIndex)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func stepDot(_ index: Int) -> some View {
        let isCurrent = index == currentIndex
        let isDone = index < plan.entries.count && plan.entries[index].state == "completed"
        Capsule()
            .fill(isCurrent ? palette.ink2 : (isDone ? palette.ink3 : Color.clear))
            .overlay {
                if !isCurrent && !isDone {
                    Capsule().strokeBorder(palette.focus, lineWidth: 1)
                }
            }
            .frame(width: isCurrent ? 22 : 6, height: 6)
            .overlay {
                if hoveredStep == index {
                    Capsule()
                        .strokeBorder(palette.ink4, lineWidth: 1)
                        .padding(-3)
                }
            }
    }

    /// The current step's title, or the pointed-at step's with where it
    /// stands.
    private var titleLine: String {
        if let hoveredStep, plan.entries.indices.contains(hoveredStep) {
            let stage = hoveredStep < currentIndex ? "Done" : (hoveredStep == currentIndex ? "Now" : "Next")
            return "\(stage) · \(plan.entries[hoveredStep].title)"
        }
        return plan.current.isEmpty ? "All steps done" : plan.current
    }
}

private struct WarrenConversationQueuePanel: View {
    let prompts: [WarrenConversationFeed.QueuedPrompt]
    let onEdit: (WarrenConversationFeed.QueuedPrompt) -> Void
    let onRemove: (WarrenConversationFeed.QueuedPrompt) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(prompts) { prompt in
                WarrenConversationQueueRow(
                    text: prompt.text,
                    onEdit: { onEdit(prompt) },
                    onRemove: { onRemove(prompt) }
                )
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
    }
}

private struct WarrenConversationQueueRow: View {
    let text: String
    let onEdit: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .strokeBorder(palette.ink4, lineWidth: 1.25)
                .frame(width: 6, height: 6)
            Text(text)
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.ink2)
                .lineLimit(1)
                .truncationMode(.tail)
                .warrenTooltip(text)
            Spacer(minLength: 8)
            if hovering {
                iconButton("pencil", label: "Edit queued message", action: onEdit)
                iconButton("xmark", label: "Remove queued message", action: onRemove)
            }
        }
        .frame(minHeight: 30)
        .padding(.horizontal, 6)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            WarrenKubaiIcon(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(palette.ink3)
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .warrenTooltip(label)
        .accessibilityLabel(label)
    }
}

private struct WarrenConversationBanner: View {
    let message: String
    let onDismiss: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            WarrenKubaiIcon(systemName: "exclamationmark.triangle").font(.system(size: 11)).foregroundStyle(palette.red)
            Text(message)
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button(action: onDismiss) {
                WarrenKubaiIcon(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.ink4)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .warrenTooltip("Dismiss")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

// MARK: - Decision dock

/// One answer to a pending decision: in flight while `optionID` is set, failed
/// when `error` is.
struct WarrenConversationDecisionAttempt: Equatable {
    let decisionID: String
    var optionID: String?
    var error: String?
}

/// The provider's pending request, resting on the composer in the same shape
/// as a Lead decision and checklist: the attention hue is only the eyebrow's
/// dot, the command is a code block, and the row has one filled default action.
///
/// The dock still owns every behaviour it had: the provider's option order is
/// preserved for choosing, the chosen key turns into a spinner, a long command
/// folds with copy, a diff is shown, the reason is repeated only when it says
/// something new, and a narrow pane falls back to a list.
private struct WarrenConversationDecisionDock: View {
    let decision: WarrenConversation.Decision
    let count: Int
    let providerName: String
    let attempt: WarrenConversationDecisionAttempt?
    let onChoose: (String) -> Void

    /// Lines of a command shown before it folds behind "Show all".
    static let commandLineLimit = 4
    static let commandLineHeight: CGFloat = 17

    @State private var showsWholeCommand = false
    @State private var commandHovered = false
    @State private var copySource = UUID().uuidString
    @ObservedObject private var copyFeedback = WarrenCopyFeedback.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var palette: WarrenConversationPalette { WarrenConversationPalette.resolved(for: colorScheme) }
    private var inFlight: String? { attempt?.optionID }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !decision.detail.isEmpty {
                command.padding(.top, 10)
            }
            if let diff = decision.diff, !diff.text.isEmpty {
                WarrenConversationDiffView(text: diff.text)
                    .frame(maxHeight: 180)
                    .padding(.top, 10)
            }
            if let reason = reasonLine {
                Text(reason)
                    .font(WarrenTypography.body)
                    .foregroundStyle(palette.ink3)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
            }
            answers.padding(.top, 12)
            if let error = attempt?.error {
                Text(error)
                    .font(WarrenTypography.caption)
                    .foregroundStyle(palette.red)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .animation(WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion), value: attempt)
    }

    private var header: some View {
        WarrenLeadEyebrow(
            text: title,
            trailing: "1 of \(max(1, count))"
        )
        .accessibilityLabel("\(title), 1 of \(max(1, count)) requests")
    }

    /// The command or file the decision is about. A long one folds after a
    /// few lines instead of being cut off for good, and it copies in place,
    /// since the usual next step for a command one is unsure of is to run or
    /// read it elsewhere.
    private var command: some View {
        let lineCount = decision.detail.split(separator: "\n", omittingEmptySubsequences: false).count
        let folds = lineCount > Self.commandLineLimit
        let folded = folds && !showsWholeCommand
        let copied = copyFeedback.confirms(copySource)
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return VStack(alignment: .leading, spacing: 6) {
            (decision.toolKind == "ran" ? Text("$ ").foregroundColor(palette.ink4) + Text(decision.detail) : Text(decision.detail))
                .font(WarrenTypography.code)
                .foregroundStyle(palette.ink2)
                .lineSpacing(2)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(maxHeight: folded ? CGFloat(Self.commandLineLimit) * Self.commandLineHeight : nil, alignment: .top)
                .clipped()
                .padding(.leading, 10)
                .padding(.trailing, 32)
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) {
                    if folded {
                        LinearGradient(colors: [palette.code.opacity(0), palette.code], startPoint: .top, endPoint: .bottom)
                            .frame(height: 30)
                            .allowsHitTesting(false)
                    }
                }
                .background(palette.code, in: shape)
                .overlay(alignment: .topTrailing) {
                    Button {
                        copyFeedback.copy(decision.detail, confirmingIn: copySource)
                    } label: {
                        WarrenKubaiIcon(systemName: copied ? "checkmark" : "square.on.square")
                            .font(.system(size: 11, weight: copied ? .semibold : .regular))
                            .foregroundStyle(copied ? palette.green : palette.ink4)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(4)
                    .opacity(commandHovered || copied ? 1 : 0)
                    .warrenTooltip("Copy")
                    .accessibilityLabel("Copy command")
                }
                .onHover { commandHovered = $0 }
            if folds {
                Button(showsWholeCommand ? "Show less" : "Show all \(lineCount) lines") {
                    withAnimation(WarrenMotion.animation(.overlay, reduceMotion: reduceMotion)) {
                        showsWholeCommand.toggle()
                    }
                }
                .buttonStyle(.plain)
                .font(WarrenTypography.caption)
                .foregroundStyle(palette.ink3)
            }
        }
    }

    /// One row when it fits, otherwise the same buttons as a list. The refusal
    /// sits at the leading edge and the filled default at the trailing edge,
    /// as the design's approval panel does.
    private var answers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                ForEach(displayedOptions, id: \.option.id) { entry in
                    answerButton(entry, stretches: false)
                    if entry.option.id == escapeOptionID {
                        Spacer(minLength: 12)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                ForEach(displayedOptions, id: \.option.id) { entry in
                    answerButton(entry, stretches: true)
                }
            }
        }
    }

    private struct DisplayOption {
        let option: WarrenConversation.Decision.Option
        let key: String
        let role: WarrenDecisionButtonStyle.Role
        let label: String
    }

    /// The design reads Deny, then the narrower allow, then the filled default
    /// at the far right. The provider's option ids are untouched.
    private var displayedOptions: [DisplayOption] {
        let defaultID = defaultOptionID
        let rejects = decision.options.enumerated().filter { $0.element.isReject }
        let allows = decision.options.enumerated().filter { !$0.element.isReject }.reversed()
        return (rejects + allows).map { index, option in
            let role: WarrenDecisionButtonStyle.Role
            if option.isReject {
                role = .reject
            } else if option.id == defaultID {
                role = .recommended
            } else {
                role = .secondary
            }
            return DisplayOption(
                option: option,
                key: option.isReject
                    ? (option.id == escapeOptionID ? "Esc" : "\(index + 1)")
                    : (option.id == defaultID ? "\u{21B5}" : "\(index + 1)"),
                role: role,
                label: label(option)
            )
        }
    }

    /// The option Esc answers: the last rejection, as the composer's escape
    /// chain picks it. A provider that sends two rejections keeps both, but
    /// only this one is the design's plain `Deny`.
    private var escapeOptionID: String? {
        (decision.options.last { $0.isReject } ?? decision.options.last)?.id
    }

    /// The provider's first allow is the client's default, as before.
    private var defaultOptionID: String? {
        decision.options.first(where: { !$0.isReject })?.id
    }

    private func label(_ option: WarrenConversation.Decision.Option) -> String {
        if option.isReject { return option.id == escapeOptionID ? "Deny" : option.label }
        if option.kind == "allow_once" { return "Allow once" }
        if option.kind == "allow_always", let prefix = commandPrefix {
            return "Always allow \(prefix)"
        }
        return option.label
    }

    /// A short command prefix for "Always allow …", taken from the command the
    /// request is about. Nil when the request is not a command or has no words.
    private var commandPrefix: String? {
        guard decision.toolKind == "ran" else { return nil }
        var command = WarrenConversation.displayTarget(decision.detail, root: nil)
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .map(String.init)
        // ACP wraps a command as `/bin/zsh -lc <command>`; the prefix the
        // person would allow is the command inside the wrapper.
        if let index = command.firstIndex(of: "-lc"), index + 1 < command.count {
            command = Array(command[(index + 1)...])
        }
        guard !command.isEmpty else { return nil }
        let count = command.first == "git" ? min(3, command.count) : min(2, command.count)
        return command.prefix(count).joined(separator: " ")
    }

    private var title: String {
        decision.ask(providerName: providerName)
    }

    /// The provider's reason, or nil when it would repeat the title or the
    /// command the pane already shows.
    private var reasonLine: String? {
        let reason = decision.reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !reason.isEmpty else { return nil }
        if reason == decision.detail.trimmingCharacters(in: .whitespacesAndNewlines) { return nil }
        // ACP's reason is often the command itself, wrapped in a shell launch;
        // showing it again under the block says nothing.
        if decision.detail.contains(reason) { return nil }
        if reason == title { return nil }
        return reason
    }

    private func answerButton(_ entry: DisplayOption, stretches: Bool) -> some View {
        let chosen = inFlight == entry.option.id
        return Button {
            onChoose(entry.option.id)
        } label: {
            HStack(spacing: 8) {
                Text(entry.label)
                    .font(entry.role == .recommended ? WarrenTypography.dialogCriticalAction : WarrenTypography.dialogAction)
                    .lineLimit(1)
                // The chosen option's key turns into the spinner, so the
                // answer shows where it was given, whether by click or key.
                ZStack {
                    if chosen {
                        WarrenLoadingIndicator(size: 10, accessibilityLabel: "Answering")
                    } else {
                        Text(entry.key)
                            .font(.system(size: entry.key.count > 1 ? 10.5 : 11, weight: .medium))
                            .opacity(entry.role == .recommended ? 0.5 : 1)
                    }
                }
                .frame(minWidth: 14)
                if stretches { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 10)
            .frame(height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(WarrenDecisionButtonStyle(role: entry.role))
        // The other options step back while one is on its way.
        .opacity(inFlight == nil || chosen ? 1 : 0.4)
        .disabled(inFlight != nil)
        .accessibilityLabel(entry.label)
        .accessibilityHint("Press \(entry.key)")
    }
}

/// The decision dock's answers: the default filled in ink, the other choices
/// plain rows that light up under the pointer.
private struct WarrenDecisionButtonStyle: ButtonStyle {
    enum Role { case recommended, secondary, reject }
    let role: Role

    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let palette = WarrenConversationPalette.resolved(for: colorScheme)
        let active = hovering || configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        configuration.label
            .foregroundStyle(foreground(palette, active: active))
            .background(fill(palette, active: active, pressed: configuration.isPressed), in: shape)
            .onHover { hovering = $0 }
    }

    private func foreground(_ palette: WarrenConversationPalette, active: Bool) -> Color {
        switch role {
        case .recommended: palette.card
        case .secondary: active ? palette.ink : palette.ink2
        case .reject: active ? palette.ink : palette.ink3
        }
    }

    private func fill(_ palette: WarrenConversationPalette, active: Bool, pressed: Bool) -> Color {
        switch role {
        case .recommended: pressed ? palette.ink2 : palette.ink
        case .secondary, .reject: pressed ? palette.press : active ? palette.bubble : Color.clear
        }
    }
}

// MARK: - Composer text view

/// A plain multi-line text view: Return sends, Shift-Return inserts a line,
/// Escape runs the composer's own escape chain, and the number keys choose a
/// decision while the field is empty.
private struct WarrenConversationTextView: NSViewRepresentable {
    let sessionID: TerminalSessionID?
    @Binding var text: String
    @Binding var height: CGFloat
    let isEditable: Bool
    let focusRequest: UInt
    let wantsInputFocus: Bool
    let onSubmit: () -> Void
    let onEscape: () -> Void
    let onSelectOption: (Int) -> Bool
    let onMoveOption: (Int) -> Bool
    let onRestorePrevious: () -> Bool
    let onJumpToLatest: () -> Void
    let onCopyLastAnswer: () -> Void
    let onFocusChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = ComposerTextView()
        textView.delegate = context.coordinator
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 14)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(
            width: ConversationComposerMetrics.horizontalInset,
            height: ConversationComposerMetrics.verticalInset
        )
        textView.textContainer?.lineFragmentPadding = 0
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.apply(self)
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? ComposerTextView else { return }
        if textView.string != text {
            textView.string = text
            context.coordinator.measure(textView)
        }
        textView.isEditable = isEditable
        textView.apply(self)
        // The composer is the Session's input, so entering the Session is what
        // focuses it. Mounting is not enough: the pane can be re-created by a
        // layout turn, and that must not pull the keyboard out of the editor or
        // the palette. The token is issued by the activation path instead.
        if context.coordinator.lastFocusRequest != focusRequest {
            TerminalDiagnostics.log("conversation_focus_seen", [
                "session": sessionID?.description ?? "nil",
                "token": String(focusRequest),
                "wantsInputFocus": wantsInputFocus ? "true" : "false",
            ])
        }
        if wantsInputFocus,
           context.coordinator.lastFocusRequest != focusRequest {
            let token = focusRequest
            DispatchQueue.main.async { [weak textView, weak coordinator = context.coordinator] in
                guard let textView, let coordinator,
                      coordinator.lastFocusRequest != token,
                      let window = textView.window,
                      window.isKeyWindow else { return }
                // Consume the token only once the window can own the keyboard;
                // a request made while the app is inactive is retried by the
                // next update instead of being silently dropped.
                coordinator.lastFocusRequest = token
                guard window.firstResponder !== textView else { return }
                guard window.makeFirstResponder(textView) else { return }
                TerminalDiagnostics.log("conversation_focus_claim", [
                    "session": sessionID?.description ?? "nil",
                    "token": String(token),
                ])
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: WarrenConversationTextView
        /// The activation token the composer has already answered. Starts at
        /// zero so a request issued before this view existed is consumed on
        /// its first update.
        fileprivate var lastFocusRequest: UInt = 0
        init(_ parent: WarrenConversationTextView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            measure(textView)
        }

        func textDidBeginEditing(_ notification: Notification) { parent.onFocusChange(true) }
        func textDidEndEditing(_ notification: Notification) { parent.onFocusChange(false) }

        func measure(_ textView: NSTextView) {
            guard let container = textView.textContainer, let layout = textView.layoutManager else { return }
            layout.ensureLayout(for: container)
            let used = layout.usedRect(for: container).height + textView.textContainerInset.height * 2
            let next = max(21, ceil(used))
            if abs(next - parent.height) > 0.5 {
                DispatchQueue.main.async { self.parent.height = next }
            }
        }
    }

    final class ComposerTextView: NSTextView {
        var onSubmit: (() -> Void)?
        var onEscape: (() -> Void)?
        var onSelectOption: ((Int) -> Bool)?
        var onMoveOption: ((Int) -> Bool)?
        var onRestorePrevious: (() -> Bool)?
        var onJumpToLatest: (() -> Void)?
        var onCopyLastAnswer: (() -> Void)?

        func apply(_ parent: WarrenConversationTextView) {
            onSubmit = { parent.onSubmit() }
            onEscape = { parent.onEscape() }
            onSelectOption = { parent.onSelectOption($0) }
            onMoveOption = { parent.onMoveOption($0) }
            onRestorePrevious = { parent.onRestorePrevious() }
            onJumpToLatest = { parent.onJumpToLatest() }
            onCopyLastAnswer = { parent.onCopyLastAnswer() }
        }

        override func keyDown(with event: NSEvent) {
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let characters = event.charactersIgnoringModifiers ?? ""
            if flags.contains(.command) {
                if characters.lowercased() == "c", flags.contains(.shift) {
                    onCopyLastAnswer?()
                    return
                }
                if event.keyCode == 125 {
                    onJumpToLatest?()
                    return
                }
            }
            if event.keyCode == 53 {
                onEscape?()
                return
            }
            let returnKey = event.keyCode == 36 || event.keyCode == 76
            if returnKey, !flags.contains(.shift), !hasMarkedText() {
                onSubmit?()
                return
            }
            if string.isEmpty,
               (event.keyCode == 125 || event.keyCode == 126),
               onMoveOption?(event.keyCode == 125 ? 1 : -1) == true {
                return
            }
            if event.keyCode == 126, string.isEmpty, onRestorePrevious?() == true {
                return
            }
            if string.isEmpty, let digit = Int(characters), (1...9).contains(digit), onSelectOption?(digit) == true {
                return
            }
            super.keyDown(with: event)
        }
    }
}

/// A scroll view whose content starts at its top-leading corner. SwiftUI
/// centers content narrower than the view, so a short diff or code line sat
/// in the middle of its block; the content is stretched to the view's width
/// and pinned leading instead.
private struct WarrenConversationLeadingScroll<Content: View>: View {
    let axes: Axis.Set
    var showsIndicators = true
    @ViewBuilder var content: () -> Content
    @State private var viewport: CGSize = .zero

    init(_ axes: Axis.Set, showsIndicators: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.axes = axes
        self.showsIndicators = showsIndicators
        self.content = content
    }

    var body: some View {
        ScrollView(axes, showsIndicators: showsIndicators) {
            content()
                .frame(
                    minWidth: axes.contains(.horizontal) ? viewport.width : nil,
                    minHeight: axes.contains(.vertical) ? viewport.height : nil,
                    alignment: .topLeading
                )
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { viewport = $0 }
    }
}
