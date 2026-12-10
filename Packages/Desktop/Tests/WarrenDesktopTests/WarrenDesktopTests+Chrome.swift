import XCTest
import SwiftUI
import AppKit
import Combine
@testable import WarrenDesktop
import WarrenDesktopFixtures
import WarrenDesignSystem
import WarrenDomain
import WarrenClientCore
import WarrenObservation

extension WarrenDesktopTests {
    func testNoticePreservesDetailAndUnreadState() {
        let notice = WarrenDesktopNotice(
            kind: .error,
            title: "Unable to open IDE",
            message: "Launch denied",
            detail: "NSError(domain: WarrenDesktopTests, code: 1)"
        )

        XCTAssertEqual(notice.kind, .error)
        XCTAssertEqual(notice.detail, "NSError(domain: WarrenDesktopTests, code: 1)")
        XCTAssertTrue(notice.isUnread)

        var readNotice = notice
        readNotice.isUnread = false
        XCTAssertFalse(readNotice.isUnread)
    }
    func testNoticeDefaultsDetailToMessage() {
        let notice = WarrenDesktopNotice(title: "Connected", message: "Daemon is ready")

        XCTAssertEqual(notice.detail, notice.message)
        XCTAssertEqual(notice.kind, .info)
    }
    func testExternalIDEOptionsRequestApplicationIcon() {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Feature",
            path: "/Users/me/Workspace/warren-feature"
        )
        let applicationURL = URL(fileURLWithPath: "/Applications/GoLand.app")
        var requestedPaths: [String] = []
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { bundleIdentifier in
                bundleIdentifier == "com.jetbrains.goland" ? applicationURL : nil
            },
            directoryExists: { _ in true },
            applicationIcon: { url in
                requestedPaths.append(url.path)
                return nil
            },
            launch: { _, _ in }
        )

        _ = service.options(for: workspace, isLocalEndpoint: true)

        XCTAssertEqual(requestedPaths, ["/Applications/GoLand.app"])
    }
    func testExternalIDEOptionsCacheApplicationResolutionAndIcons() {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Feature",
            path: "/Users/me/Workspace/warren-feature"
        )
        let applicationURL = URL(fileURLWithPath: "/Applications/GoLand.app")
        var resolvedBundleIdentifiers: [String] = []
        var requestedIconPaths: [String] = []
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { bundleIdentifier in
                resolvedBundleIdentifiers.append(bundleIdentifier)
                return bundleIdentifier == "com.jetbrains.goland" ? applicationURL : nil
            },
            directoryExists: { _ in true },
            applicationIcon: { url in
                requestedIconPaths.append(url.path)
                return nil
            },
            launch: { _, _ in }
        )

        let firstOptions = service.options(for: workspace, isLocalEndpoint: true)
        let secondOptions = service.options(for: workspace, isLocalEndpoint: true)

        XCTAssertEqual(firstOptions.map(\.id), secondOptions.map(\.id))
        XCTAssertEqual(
            resolvedBundleIdentifiers.count,
            WarrenDesktopExternalIDE.supported.count
        )
        XCTAssertEqual(requestedIconPaths, [applicationURL.path])
    }
    func testExternalIDEIconNormalizesAppKitIntrinsicSize() {
        let source = NSImage(size: NSSize(width: 32, height: 32))
        let normalized = WarrenDesktopExternalIDEIcon.normalized(source)

        XCTAssertEqual(WarrenDesktopExternalIDEIcon.opticalScale(for: "cursor"), 1.2)
        XCTAssertEqual(WarrenDesktopExternalIDEIcon.opticalScale(for: "xcode"), 1)
        XCTAssertEqual(
            WarrenLayoutMetrics.externalIDEIconSize,
            WarrenLayoutMetrics.chromeIconSize * WarrenLayoutMetrics.externalIDEIconScale
        )
        XCTAssertEqual(normalized.size.width, WarrenLayoutMetrics.externalIDEIconSize)
        XCTAssertEqual(normalized.size.height, WarrenLayoutMetrics.externalIDEIconSize)
        XCTAssertFalse(normalized === source)
    }
    func testExternalIDEMenuPresentationShowsOnlyInstalledApplications() {
        let options = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { bundleIdentifier in
                bundleIdentifier == "com.microsoft.VSCode"
                    ? URL(fileURLWithPath: "/Applications/Visual Studio Code.app")
                    : nil
            },
            directoryExists: { _ in true },
            launch: { _, _ in }
        ).options(
            for: Workspace(
                projectID: ProjectID(),
                name: "Feature",
                path: "/Users/me/Workspace/warren-feature"
            ),
            isLocalEndpoint: true
        )

        let items = WarrenDesktopExternalIDEMenuPresentation.items(from: options)

        XCTAssertEqual(items.map(\.title), ["Visual Studio Code"])
        XCTAssertEqual(items.map(\.isEnabled), [true])
    }
    /// The right sidebar hosts the Inspector (`Changes`, `History`, `Files`)
    /// beside the Terminal, remembers the active tab across close/reopen, and
    /// exposes a resizable split divider.
    func testRightSidebarOpensInspectorTabsSwitchesAndClosesCleanly() throws {
        let defaults = UserDefaults.standard
        let previousInspectorOpen = defaults.object(forKey: "warren.desktop.inspectorOpen")
        defaults.set(false, forKey: "warren.desktop.inspectorOpen")
        defer {
            if let previousInspectorOpen {
                defaults.set(previousInspectorOpen, forKey: "warren.desktop.inspectorOpen")
            } else {
                defaults.removeObject(forKey: "warren.desktop.inspectorOpen")
            }
        }

        let recorder = WarrenSemanticRecorder()
        let root = WarrenDesktopRoot(
            projection: WarrenDesktopFixture.preview.projection,
            inspectorSurface: { workspace, tab, _ in
                AnyView(
                    Text("inspector:\(workspace.name):\(tab.rawValue)")
                        .warrenSemanticElement(
                            id: "inspector.surface.\(tab.rawValue)",
                            role: .group,
                            label: tab.title
                        )
                )
            },
            persistenceEnabled: false
        ) { context in
            TestTerminalSurface(context: context)
        }
        .environment(\.colorScheme, .dark)
        .environment(\.warrenSemanticRecorder, recorder)

        let hostingView = NSHostingView(rootView: root)
        hostingView.frame = NSRect(x: 0, y: 0, width: 1600, height: 800)
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        // Open the right sidebar: Inspector mounts immediately with Changes/History/Files
        // and the resizable split divider beside the Terminal.
        try recorder.perform(.press, on: "right-sidebar.toggle")
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let opened = recorder.snapshot()
        XCTAssertNotNil(opened.nodes.first { $0.id == "right-sidebar.tab.changes" })
        XCTAssertNotNil(opened.nodes.first { $0.id == "right-sidebar.tab.history" })
        XCTAssertNotNil(opened.nodes.first { $0.id == "right-sidebar.tab.files" })
        XCTAssertNotNil(opened.nodes.first { $0.id == "inspector.surface.changes" })
        XCTAssertNotNil(opened.nodes.first { $0.id == "central-split.resize" })
        XCTAssertNotNil(opened.nodes.first { $0.id == "test-terminal.tab-main" })

        // Switch to History, close from the sidebar close button, then reopen.
        try recorder.perform(.press, on: "right-sidebar.tab.history")
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNotNil(recorder.snapshot().nodes.first { $0.id == "inspector.surface.history" })

        try recorder.perform(.press, on: "right-sidebar.close")
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))

        let closed = recorder.snapshot()
        XCTAssertEqual(closed.nodes.first { $0.id == "right-sidebar.toggle" }?.value, "Hidden")
        XCTAssertNil(closed.nodes.first { $0.id == "right-sidebar.tab.changes" })
        XCTAssertNotNil(closed.nodes.first { $0.id == "test-terminal.tab-main" })

        try recorder.perform(.press, on: "right-sidebar.toggle")
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        XCTAssertNotNil(recorder.snapshot().nodes.first { $0.id == "inspector.surface.history" })
    }
    func testTitleBarDoubleClickFollowsTheSystemPreference() {
        XCTAssertEqual(WarrenDesktopTitleBarDoubleClick.action(for: "Minimize"), .minimize)
        XCTAssertEqual(WarrenDesktopTitleBarDoubleClick.action(for: "None"), .ignore)
        XCTAssertEqual(WarrenDesktopTitleBarDoubleClick.action(for: "Maximize"), .zoom)
        XCTAssertEqual(WarrenDesktopTitleBarDoubleClick.action(for: "Fill"), .zoom)
        XCTAssertEqual(WarrenDesktopTitleBarDoubleClick.action(for: nil), .zoom, "Unset is the system default")
    }
}
