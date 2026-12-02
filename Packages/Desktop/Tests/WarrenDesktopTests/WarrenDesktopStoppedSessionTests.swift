import SwiftUI
import XCTest
import WarrenClientCore
import WarrenDesignSystem
import WarrenDomain
@testable import WarrenDesktop

/// The rule that decides which ended Sessions keep a Tab, and what that Tab
/// offers. It is one rule for every Desktop roster, so it is tested as one.
final class WarrenDesktopStoppedSessionTests: XCTestCase {
    private func input(
        _ id: String,
        lifecycle: String = "running",
        kind: String = "shell",
        runtimeKind: String? = nil,
        endReason: String? = nil,
        resumedFrom: String? = nil,
        agentSessionID: String? = nil
    ) -> WarrenDesktopStoppedSessionInput {
        WarrenDesktopStoppedSessionInput(
            sessionID: id,
            lifecycle: lifecycle,
            kind: kind,
            runtimeKind: runtimeKind,
            endReason: endReason,
            resumedFrom: resumedFrom,
            agentSessionID: agentSessionID
        )
    }

    func testOnlyUnrequestedEndsKeepAStoppedTab() {
        let sessions = [
            input("missing", lifecycle: "ended", endReason: "runtimeMissing"),
            input("exited", lifecycle: "ended", kind: "codex", endReason: "processExited"),
            input("closed", lifecycle: "ended", endReason: "userClosed"),
            input("legacy", lifecycle: "ended"),
            input("future", lifecycle: "ended", endReason: "somethingNew"),
            input("live"),
        ]
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(sessions),
            ["missing", "exited"]
        )
    }

    func testASessionWithNoTerminalToShowKeepsNoTab() {
        let sessions = [
            input("browser", lifecycle: "ended", kind: "browser", endReason: "runtimeMissing"),
            input("chat", lifecycle: "ended", kind: "codex", runtimeKind: "acp", endReason: "runtimeMissing"),
        ]
        XCTAssertTrue(WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(sessions).isEmpty)
    }

    /// Resuming moves the conversation to a new Session. The stopped one stops
    /// being a Tab instead of sitting beside the conversation it handed over,
    /// and a multi-hop chain only keeps the newest stopped generation.
    func testAResumedStoppedSessionLeavesTheTabList() {
        let sessions = [
            input("STOPPED", lifecycle: "ended", kind: "codex", endReason: "runtimeMissing"),
            input("stopped-again", lifecycle: "ended", kind: "pi", endReason: "runtimeMissing"),
            input("resumed", kind: "codex", resumedFrom: "stopped"),
        ]
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(sessions),
            ["stopped-again"]
        )
        // When a resumed Session also stops, only the newest stopped generation
        // stays visible; the older superseded record does not reappear beside it.
        let failedResume = [
            input("stopped", lifecycle: "ended", kind: "codex", endReason: "runtimeMissing", agentSessionID: "conv-1"),
            input("attempt", lifecycle: "ended", kind: "codex", endReason: "processExited", resumedFrom: "stopped", agentSessionID: "conv-1"),
        ]
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(failedResume),
            ["attempt"]
        )
        // A multi-hop chain ending in a running Session hides every earlier generation.
        let multiHop = [
            input("gen-1", lifecycle: "ended", kind: "codex", endReason: "runtimeMissing", agentSessionID: "conv-1"),
            input("gen-2", lifecycle: "ended", kind: "codex", endReason: "runtimeMissing", resumedFrom: "gen-1", agentSessionID: "conv-1"),
            input("gen-3", lifecycle: "running", kind: "codex", resumedFrom: "gen-2", agentSessionID: "conv-1"),
        ]
        XCTAssertTrue(WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(multiHop).isEmpty)
        // Even without a resumedFrom link, an ended Session whose conversation is
        // already owned by a running Session stays hidden.
        let sameConversationRunning = [
            input("old", lifecycle: "ended", kind: "claude", endReason: "runtimeMissing", agentSessionID: "conv-2"),
            input("live", lifecycle: "running", kind: "claude", agentSessionID: "CONV-2"),
        ]
        XCTAssertTrue(WarrenDesktopStoppedSessionRoster.stoppedSessionIDs(sameConversationRunning).isEmpty)
    }

    func testForgettingTabRemovesRetiredStoppedTabFromNavigationMemory() {
        let workspaceID = WorkspaceID(rawValue: UUID())
        let state = WarrenDesktopNavigationState(
            selection: .workspace(workspaceID),
            selectedTabID: "remote-old",
            memory: WarrenDesktopNavigationMemory(
                tabByWorkspaceID: [workspaceID.description: "remote-old"],
                tabHistoryByWorkspaceID: [workspaceID.description: ["remote-other", "remote-old"]]
            )
        )
        let cleaned = WarrenDesktopNavigationReducer.forgettingTab("remote-old", in: state)
        XCTAssertNil(cleaned.memory.tabByWorkspaceID[workspaceID.description])
        XCTAssertEqual(cleaned.memory.tabHistoryByWorkspaceID[workspaceID.description], ["remote-other"])
    }

    func testAnAgentWithAConversationOffersResume() {
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.action(
                kind: "codex",
                agentProvider: nil,
                agentSessionID: "thread-1"
            ),
            .resume
        )
        // A shell promoted by a provider binding resumes through the binding.
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.action(
                kind: "shell",
                agentProvider: "claude",
                agentSessionID: "thread-2"
            ),
            .resume
        )
    }

    func testAShellOffersRestart() {
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.action(kind: "shell", agentProvider: nil, agentSessionID: nil),
            .restart
        )
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.action(kind: "custom", agentProvider: "", agentSessionID: ""),
            .restart
        )
    }

    /// An Agent Session with no recorded conversation has nothing to continue,
    /// and re-running the provider would silently start a different one.
    func testAnAgentWithoutAConversationOffersNothing() {
        XCTAssertNil(
            WarrenDesktopStoppedSessionRoster.action(kind: "codex", agentProvider: nil, agentSessionID: nil)
        )
        // A provider the Host cannot resume is not offered either.
        XCTAssertNil(
            WarrenDesktopStoppedSessionRoster.action(
                kind: "qoder",
                agentProvider: nil,
                agentSessionID: "conversation-1"
            )
        )
    }

    func testEndReasonCopyIsWiredToTheReason() {
        XCTAssertEqual(WarrenDesktopEndReason(wire: nil), .unknown)
        XCTAssertEqual(WarrenDesktopEndReason(wire: "  "), .unknown)
        XCTAssertEqual(WarrenDesktopEndReason(wire: "runtimeMissing"), .runtimeMissing)
        XCTAssertEqual(WarrenDesktopEndReason(wire: "exitedBySomethingNew"), .unknown)
        XCTAssertTrue(WarrenDesktopEndReason.runtimeMissing.detail.contains("runtime"))
        XCTAssertTrue(WarrenDesktopEndReason.processExited.detail.contains("program"))
    }

    /// A sidebar row opens whatever has a Tab to land on. A stopped Session's
    /// Tab is where its Resume lives, so requiring a live runtime left every
    /// stopped row inert after a Host restart.
    func testAStoppedSessionWithATabIsOpenable() {
        let hostID = HostID(rawValue: UUID())
        let projectID = ProjectID(rawValue: UUID())
        let workspaceID = WorkspaceID(rawValue: UUID())
        let live = TerminalSessionID(rawValue: UUID())
        let stopped = TerminalSessionID(rawValue: UUID())
        let history = TerminalSessionID(rawValue: UUID())
        func session(_ id: TerminalSessionID, state: WarrenDesktopSessionState) -> WarrenDesktopSession {
            WarrenDesktopSession(
                id: id,
                workspaceID: workspaceID,
                tabID: "tab-\(id)",
                title: "Session",
                kind: .claude,
                state: state
            )
        }
        let projection = WarrenDesktopProjection(
            host: WarrenDomain.Host(id: hostID, name: "Local"),
            projects: [Project(id: projectID, hostID: hostID, name: "P", rootPath: "/p")],
            workspaces: [Workspace(id: workspaceID, projectID: projectID, name: "main", path: "/p", branch: "main")],
            sessions: [
                session(live, state: .attached),
                session(stopped, state: .exited),
                session(history, state: .exited),
            ],
            // The Host keeps a Tab for the stopped Session; the other ended one
            // is history only.
            tabs: [
                ClientTab(id: "tab-\(live)", title: "Live", sessionID: live, kind: .claude),
                ClientTab(id: "tab-\(stopped)", title: "Stopped", sessionID: stopped, kind: .claude),
            ],
            sessionWorkspaceIDs: [live: workspaceID, stopped: workspaceID, history: workspaceID]
        )

        XCTAssertTrue(projection.canOpenSession(live))
        XCTAssertTrue(projection.canOpenSession(stopped))
        XCTAssertFalse(projection.canOpenSession(history), "An ended Session with no Tab has nothing to open")
        XCTAssertFalse(projection.canOpenSession(TerminalSessionID(rawValue: UUID())))
    }

    /// The sidebar lists exactly the Sessions it can open: a stopped Session
    /// leaves the tree in the same breath a resume takes its Tab away, so the
    /// row cannot linger beside the Session that continued it.
    func testTheSidebarListsOnlyStoppedSessionsThatKeepATab() {
        let hostID = HostID(rawValue: UUID())
        let projectID = ProjectID(rawValue: UUID())
        let workspaceID = WorkspaceID(rawValue: UUID())
        let live = TerminalSessionID(rawValue: UUID())
        let stopped = TerminalSessionID(rawValue: UUID())
        let resumedAway = TerminalSessionID(rawValue: UUID())
        let closed = TerminalSessionID(rawValue: UUID())
        let resumed = TerminalSessionID(rawValue: UUID())
        func session(
            _ id: TerminalSessionID,
            state: WarrenDesktopSessionState,
            endReason: WarrenDesktopEndReason? = nil
        ) -> WarrenDesktopSession {
            WarrenDesktopSession(
                id: id,
                workspaceID: workspaceID,
                tabID: "tab-\(id)",
                title: "Session",
                kind: .claude,
                state: state,
                endReason: endReason
            )
        }
        let projection = WarrenDesktopProjection(
            host: WarrenDomain.Host(id: hostID, name: "Local"),
            projects: [Project(id: projectID, hostID: hostID, name: "P", rootPath: "/p")],
            workspaces: [Workspace(id: workspaceID, projectID: projectID, name: "main", path: "/p", branch: "main")],
            sessions: [
                session(live, state: .attached),
                session(stopped, state: .exited, endReason: .runtimeMissing),
                session(resumedAway, state: .exited, endReason: .runtimeMissing),
                session(closed, state: .exited, endReason: .userClosed),
                session(resumed, state: .attached),
            ],
            // `resumed` continues `resumedAway`, so that record keeps no Tab;
            // the Host kept one for `stopped` and lost the closed Session's.
            tabs: [
                ClientTab(id: "tab-\(live)", title: "Live", sessionID: live, kind: .claude),
                ClientTab(id: "tab-\(stopped)", title: "Stopped", sessionID: stopped, kind: .claude),
                ClientTab(id: "tab-\(resumed)", title: "Resumed", sessionID: resumed, kind: .claude),
            ],
            sessionWorkspaceIDs: [
                live: workspaceID,
                stopped: workspaceID,
                resumedAway: workspaceID,
                closed: workspaceID,
                resumed: workspaceID,
            ]
        )

        XCTAssertEqual(
            projection.listedSessionsByWorkspaceID[workspaceID]?.map(\.id),
            [live, stopped, resumed]
        )
        for listed in projection.listedSessionsByWorkspaceID[workspaceID] ?? [] {
            XCTAssertTrue(projection.canOpenSession(listed.id))
        }
        XCTAssertFalse(projection.canOpenSession(resumedAway))
        XCTAssertFalse(projection.canOpenSession(closed))
    }

    /// Resume All continues one stopped record per conversation, the newest,
    /// and leaves out the conversation the current banner's Resume covers.
    func testResumeAllTakesTheNewestRecordOfEachOtherConversation() {
        let old = Date(timeIntervalSince1970: 100)
        let new = Date(timeIntervalSince1970: 200)
        let candidates = [
            WarrenDesktopResumeCandidate(sessionID: "current", conversationID: "conv-a", createdAt: new),
            WarrenDesktopResumeCandidate(sessionID: "same-as-current", conversationID: "conv-a", createdAt: old),
            WarrenDesktopResumeCandidate(sessionID: "b-old", conversationID: "conv-b", createdAt: old),
            WarrenDesktopResumeCandidate(sessionID: "c", conversationID: "conv-c"),
            WarrenDesktopResumeCandidate(sessionID: "b-new", conversationID: "conv-b", createdAt: new),
        ]

        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.resumeAllTargets(candidates, besides: "current"),
            ["c", "b-new"]
        )
        // From a banner that offers no Resume of its own, every conversation is
        // someone else's.
        XCTAssertEqual(
            WarrenDesktopStoppedSessionRoster.resumeAllTargets(candidates, besides: "a-shell"),
            ["current", "c", "b-new"]
        )
        XCTAssertTrue(
            WarrenDesktopStoppedSessionRoster.resumeAllTargets(
                [candidates[0], candidates[1]],
                besides: "current"
            ).isEmpty,
            "Only the current conversation is stopped, so there is nothing else to resume"
        )
    }

    /// A stopped Session's title is quiet whether or not it is selected, so a
    /// Session that can only be resumed reads apart from a running one.
    @MainActor
    func testAStoppedSessionTitleIsQuiet() {
        let tokens = WarrenColorTokens.resolved(for: .dark, material: .opaque)
        func session(_ state: WarrenDesktopSessionState) -> WarrenDesktopSession {
            WarrenDesktopSession(
                id: TerminalSessionID(rawValue: UUID()),
                workspaceID: WorkspaceID(rawValue: UUID()),
                title: "Claude Code",
                kind: .claude,
                state: state
            )
        }
        for isSelected in [false, true] {
            XCTAssertEqual(
                WarrenDesktopWorkspaceSessionRow.titleInk(
                    session: session(.exited), isSelected: isSelected, tokens: tokens
                ),
                tokens.treeQuietText
            )
        }
        // A running Session at rest takes the resting ink; its dot, when
        // lit, lifts it to the live one.
        XCTAssertEqual(
            WarrenDesktopWorkspaceSessionRow.titleInk(
                session: session(.attached), isSelected: false, tokens: tokens
            ),
            tokens.treeSessionRestingText
        )
    }
}
