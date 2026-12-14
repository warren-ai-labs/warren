import AppKit
import SwiftUI
import XCTest
import WarrenDomain
import WarrenTransport
@testable import Warren

final class WarrenConversationSurfaceTests: XCTestCase {
    /// Opt-in acceptance against a running Host: connects the production model,
    /// renders the production Conversation surface for one ACP Session, and
    /// optionally sends a prompt through it. Images are written for review.
    @MainActor
    func testLiveConversationSurfaceRendersAndSends() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let url = environment["WARREN_CONVERSATION_URL"],
              let token = environment["WARREN_CONVERSATION_TOKEN"],
              let rawSessionID = environment["WARREN_CONVERSATION_SESSION"],
              let sessionID = TerminalSessionID(uuidString: rawSessionID) else {
            throw XCTSkip("Set WARREN_CONVERSATION_URL, _TOKEN, and _SESSION to render a live ACP Session")
        }
        let imagePrefix = environment["WARREN_CONVERSATION_IMAGE"] ?? "/tmp/warren-conversation"
        let model = WarrenRemoteApplicationModel()
        model.connect(WarrenRemoteEndpointConfiguration(name: "conversation-render-test", url: url, token: token))

        try await waitUntil("the roster marks the Session as ACP") { model.isConversationSession(sessionID) }
        let feed = model.conversationFeed(for: sessionID)
        try await waitUntil("the feed loads") { feed.loaded }
        try await Task.sleep(for: .milliseconds(800))

        let window = NSWindow(
            contentRect: NSRect(
                x: 0, y: 0,
                width: Double(environment["WARREN_CONVERSATION_WIDTH"] ?? "") ?? 960,
                height: Double(environment["WARREN_CONVERSATION_HEIGHT"] ?? "") ?? 760
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: true
        )
        let light = environment["WARREN_CONVERSATION_APPEARANCE"] == "light"
        window.appearance = NSAppearance(named: light ? .aqua : .darkAqua)
        let hosting = NSHostingView(
            rootView: WarrenConversationSurface(sessionID: sessionID, model: model)
                .environment(\.colorScheme, light ? .light : .dark)
        )
        hosting.frame = window.contentLayoutRect
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        try await render(hosting, to: "\(imagePrefix)-open.png")

        if let setting = environment["WARREN_CONVERSATION_CONFIG"], let equals = setting.firstIndex(of: "=") {
            let id = String(setting[..<equals])
            let value = String(setting[setting.index(after: equals)...])
            try await model.setConversationConfig(id, value: value, in: sessionID)
            try await waitUntil("the selector changes") {
                feed.conversation.config.first { $0.id == id }?.currentValue == value
            }
            try await render(hosting, to: "\(imagePrefix)-config.png")
        }

        if let prompt = environment["WARREN_CONVERSATION_PROMPT"] {
            let before = feed.conversation.turns.count
            _ = try await model.sendConversationMessage(prompt, to: sessionID)
            try await waitUntil("the turn starts", timeout: .seconds(20)) { feed.conversation.turns.count > before }
            try await Task.sleep(for: .milliseconds(600))
            try await render(hosting, to: "\(imagePrefix)-running.png")
            try await Task.sleep(for: .milliseconds(2600))
            if feed.conversation.turns.last?.status == .running {
                try await render(hosting, to: "\(imagePrefix)-live.png")
            }
            if let followUp = environment["WARREN_CONVERSATION_QUEUE"] {
                // A follow-up written while the turn runs waits in the queue
                // and goes out on its own once the Agent is ready.
                model.queueConversationPrompt(followUp, in: feed)
                XCTAssertEqual(feed.queuedPrompts.map(\.text), [followUp])
                try await Task.sleep(for: .milliseconds(300))
                try await render(hosting, to: "\(imagePrefix)-queued.png")
                try await waitUntil("the queued follow-up is sent", timeout: .seconds(120)) {
                    feed.conversation.turns.contains { $0.prompt == followUp }
                }
                XCTAssertTrue(feed.queuedPrompts.isEmpty)
            }
            try await waitUntil("the turn ends or asks", timeout: .seconds(90)) {
                !feed.conversation.decisions.isEmpty
                    || (feed.conversation.turns.last.map { $0.status != .running } ?? false)
            }
            try await Task.sleep(for: .milliseconds(600))
            try await render(hosting, to: "\(imagePrefix)-after.png")
            if let decision = feed.conversation.decisions.first, let option = decision.options.first {
                try await model.resolveConversationDecision(decision, optionID: option.id, in: sessionID)
                try await waitUntil("the decision resolves", timeout: .seconds(30)) {
                    feed.conversation.decisions.isEmpty
                        && (feed.conversation.turns.last.map { $0.status != .running } ?? false)
                }
                try await Task.sleep(for: .milliseconds(600))
                try await render(hosting, to: "\(imagePrefix)-resolved.png")
            }
            // A fresh mount opens at the bottom, so the new turn is in view.
            let fresh = NSHostingView(
                rootView: WarrenConversationSurface(sessionID: sessionID, model: model)
                    .environment(\.colorScheme, light ? .light : .dark)
            )
            fresh.frame = window.contentLayoutRect
            window.contentView = fresh
            try await Task.sleep(for: .milliseconds(600))
            try await render(fresh, to: "\(imagePrefix)-latest.png")
        }
        window.orderOut(nil)
    }

    func testTypedSendAnswersAQuestionButRejectsAPermission() {
        XCTAssertEqual(
            WarrenConversationDecisionReply.reply(kind: "question", typed: "Use the small fixture"),
            .answer("Use the small fixture")
        )
        XCTAssertEqual(
            WarrenConversationDecisionReply.reply(kind: "permission", typed: "No, target one test"),
            .rejectThenPrompt("No, target one test")
        )
        XCTAssertEqual(
            WarrenConversationDecisionReply.reply(kind: "confirmation", typed: "Not yet"),
            .rejectThenPrompt("Not yet")
        )
    }

    func testFormattedWorkspacePathUsesTildeOnlyForHomePaths() {
        XCTAssertEqual(
            WarrenConversationView.formattedWorkspacePath("/Users/alice/repo/app", homeDirectory: "/Users/alice"),
            "~/repo/app"
        )
        XCTAssertEqual(
            WarrenConversationView.formattedWorkspacePath("/Users/alice", homeDirectory: "/Users/alice"),
            "~"
        )
        XCTAssertEqual(
            WarrenConversationView.formattedWorkspacePath("/opt/worktrees/app", homeDirectory: "/Users/alice"),
            "/opt/worktrees/app"
        )
        XCTAssertEqual(
            WarrenConversationView.formattedWorkspacePath(nil, homeDirectory: "/Users/alice"),
            "this workspace"
        )
    }

    func testLongSingleParagraphPromptFoldsByCharacterCount() {
        XCTAssertFalse(WarrenConversationPromptView.isLong("Short prompt"))
        XCTAssertTrue(WarrenConversationPromptView.isLong(String(repeating: "a", count: 601)))
        XCTAssertTrue(WarrenConversationPromptView.isLong("1\n2\n3\n4\n5\n6\n7\n8\n9"))
    }

    func testInlineCodeSplitsCJKAndLatinSegments() {
        XCTAssertEqual(
            WarrenConversationMarkdown.splitInlineCodeByScript("config.toml"),
            [.init(text: "config.toml", isCJK: false)]
        )
        XCTAssertEqual(
            WarrenConversationMarkdown.splitInlineCodeByScript("中文配置"),
            [.init(text: "中文配置", isCJK: true)]
        )
        XCTAssertEqual(
            WarrenConversationMarkdown.splitInlineCodeByScript("配置 config.toml 文件"),
            [
                .init(text: "配置", isCJK: true),
                .init(text: " config.toml ", isCJK: false),
                .init(text: "文件", isCJK: true),
            ]
        )
    }

    @MainActor
    private func render(_ view: NSView, to path: String) async throws {
        view.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(200))
        view.layoutSubtreeIfNeeded()
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: path))
    }

    @MainActor
    private func waitUntil(
        _ description: String,
        timeout: Duration = .seconds(15),
        _ condition: @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            guard ContinuousClock.now < deadline else {
                XCTFail("Timed out waiting until \(description)")
                throw CancellationError()
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
