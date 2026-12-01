import XCTest
import WebKit
@testable import Warren

final class WarrenEmbeddedEditorTests: XCTestCase {
    func testExecutableCandidatesPreferExplicitOverrideAndDeduplicatePaths() {
        let candidates = WarrenEmbeddedEditorExecutableResolver.candidates(environment: [
            "WARREN_CODE_SERVER_PATH": "/custom/code-server",
            "PATH": "/custom:/opt/tools",
            "HOME": "/Users/developer",
        ])

        XCTAssertEqual(candidates.first?.path, "/custom/code-server")
        XCTAssertEqual(candidates.filter { $0.path == "/custom/code-server" }.count, 1)
        XCTAssertTrue(candidates.contains { $0.path == "/opt/tools/code-server" })
        XCTAssertTrue(candidates.contains {
            $0.path == "/Users/developer/.local/bin/code-server"
        })
    }

    func testServerConfigurationStaysOnLoopbackAndUsesManagedProfile() {
        let configuration = WarrenEmbeddedEditorConfiguration(
            executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/code-server"),
            userDataDirectory: URL(fileURLWithPath: "/data/user"),
            extensionsDirectory: URL(fileURLWithPath: "/data/extensions"),
            port: 54_321
        )

        XCTAssertEqual(configuration.serverURL.absoluteString, "http://127.0.0.1:54321/")
        XCTAssertEqual(configuration.serverArguments.suffix(2), [
            "--idle-timeout-seconds",
            "900",
        ])
        XCTAssertTrue(configuration.serverArguments.contains("127.0.0.1:54321"))
        XCTAssertTrue(configuration.serverArguments.contains("none"))
        XCTAssertTrue(configuration.serverArguments.contains("--disable-workspace-trust"))
        XCTAssertFalse(configuration.serverArguments.contains("--install-extension"))
        XCTAssertFalse(configuration.serverArguments.contains("/work/warren feature"))
        XCTAssertEqual(
            URLComponents(
                url: configuration.workspaceURL(path: "/work/warren feature"),
                resolvingAgainstBaseURL: false
            )?.queryItems,
            [URLQueryItem(name: "folder", value: "/work/warren feature")]
        )
        XCTAssertEqual(WarrenEmbeddedEditorConfiguration.managedExtensionIDs, [
            "golang.go",
            "rust-lang.rust-analyzer",
        ])
    }

    func testServerConfigurationUsesAnIsolatedSessionSocket() {
        let sessionSocket = URL(fileURLWithPath: "/data/sessions/editor.sock")
        let configuration = WarrenEmbeddedEditorConfiguration(
            executableURL: URL(fileURLWithPath: "/opt/homebrew/bin/code-server"),
            userDataDirectory: URL(fileURLWithPath: "/data/user"),
            extensionsDirectory: URL(fileURLWithPath: "/data/extensions"),
            port: 54_321,
            sessionSocket: sessionSocket
        )

        let arguments = configuration.serverArguments
        guard let index = arguments.firstIndex(of: "--session-socket") else {
            return XCTFail("Expected an isolated session socket argument")
        }
        XCTAssertEqual(arguments[index + 1], sessionSocket.path)
        XCTAssertEqual(
            arguments[arguments.firstIndex(of: "--idle-timeout-seconds")! + 1],
            String(WarrenEmbeddedEditorConfiguration.idleTimeoutSeconds)
        )
    }

    func testManagedProfileMovesFileTreeRightAndPreservesUnownedSettings() {
        let settings = WarrenEmbeddedEditorProfile.mergingManagedSettings(
            into: [
                "editor.wordWrap": "off",
                "workbench.sideBar.location": "left",
                "workbench.editorAssociations": [
                    "*.svg": "custom.svgViewer",
                    "*.md": "default",
                ],
            ],
            appearance: .dark
        )

        XCTAssertEqual(settings["editor.wordWrap"] as? String, "off")
        XCTAssertEqual(
            settings["editor.fontFamily"] as? String,
            "SFMono-Regular, Menlo, Monaco, Consolas, monospace"
        )
        XCTAssertEqual(settings["editor.fontSize"] as? Int, 13)
        XCTAssertEqual(settings["editor.lineHeight"] as? Int, 20)
        XCTAssertEqual(settings["workbench.sideBar.location"] as? String, "right")
        XCTAssertEqual(settings["workbench.activityBar.location"] as? String, "top")
        XCTAssertEqual(settings["workbench.colorTheme"] as? String, "Default Dark Modern")
        XCTAssertEqual(settings["workbench.iconTheme"] as? String, "vs-seti")
        let associations = settings["workbench.editorAssociations"] as? [String: String]
        XCTAssertEqual(associations?["*.md"], "vscode.markdown.preview.editor")
        XCTAssertEqual(associations?["*.html"], WarrenEmbeddedEditorHTMLPreviewExtension.viewType)
        XCTAssertEqual(associations?["*.htm"], WarrenEmbeddedEditorHTMLPreviewExtension.viewType)
        XCTAssertEqual(associations?["*.svg"], "custom.svgViewer")
        XCTAssertEqual(settings["window.customTitleBarVisibility"] as? String, "never")
        XCTAssertEqual(settings["window.density.editorTabHeight"] as? String, "compact")
        XCTAssertEqual(settings["editor.minimap.enabled"] as? Bool, false)
        XCTAssertEqual(settings["chat.disableAIFeatures"] as? Bool, true)
        XCTAssertEqual(settings["extensions.autoCheckUpdates"] as? Bool, false)
        XCTAssertEqual(settings["extensions.autoUpdate"] as? Bool, false)
        XCTAssertEqual(settings["extensions.ignoreRecommendations"] as? Bool, true)
        XCTAssertEqual(
            settings["extensions.showRecommendationsOnlyOnDemand"] as? Bool,
            true
        )
        XCTAssertEqual(settings["git.autoRepositoryDetection"] as? String, "openEditors")
        XCTAssertEqual(settings["git.detectWorktrees"] as? Bool, false)
        XCTAssertEqual(settings["git.openDiffOnClick"] as? Bool, false)
        XCTAssertEqual(settings["git.showInlineOpenFileAction"] as? Bool, true)
        XCTAssertEqual(settings["git.showCommitInput"] as? Bool, true)
        XCTAssertEqual(settings["git.untrackedChanges"] as? String, "mixed")
        XCTAssertEqual(settings["scm.graph.pageOnScroll"] as? Bool, false)
        XCTAssertEqual(settings["scm.graph.pageSize"] as? Int, 20)
        XCTAssertEqual(settings["go.showWelcome"] as? Bool, false)
        XCTAssertEqual(settings["go.survey.prompt"] as? Bool, false)
        XCTAssertEqual(settings["go.toolsManagement.checkForUpdates"] as? String, "off")
        XCTAssertEqual(settings["update.showReleaseNotes"] as? Bool, false)
        let colors = settings["workbench.colorCustomizations"] as? [String: String]
        XCTAssertEqual(colors?["editor.background"], "#0b0b0b")
        XCTAssertEqual(colors?["sideBar.background"], "#121212")
        XCTAssertEqual(colors?["editorCursor.foreground"], "#e07850")
    }

    /// The customizations do not cover syntax token colors, so the base theme
    /// has to move with the appearance too — otherwise a light workbench renders
    /// dark-theme syntax colors on paper.
    func testLightAppearanceSwitchesTheBaseThemeAndTheWorkbenchColors() {
        let settings = WarrenEmbeddedEditorProfile.mergingManagedSettings(
            into: [:],
            appearance: .light
        )

        XCTAssertEqual(settings["workbench.colorTheme"] as? String, "Default Light Modern")
        let colors = settings["workbench.colorCustomizations"] as? [String: String]
        XCTAssertEqual(colors?["editor.background"], "#ffffff")
        XCTAssertEqual(colors?["sideBar.background"], "#f2efec")
        XCTAssertEqual(colors?["editorCursor.foreground"], "#b7522c")

        // Settings the appearance has no business touching stay put.
        XCTAssertEqual(settings["workbench.sideBar.location"] as? String, "right")
        XCTAssertEqual(settings["editor.fontSize"] as? Int, 13)
    }

    /// Both palettes have to fill the same key map. A missing key does not fail
    /// loudly in VS Code: it silently falls back to the base theme's value,
    /// which is how one stale entry becomes an Ember-dark strip in a light
    /// workbench.
    func testBothEditorPalettesCoverTheSameWorkbenchKeys() {
        let light = WarrenEmbeddedEditorPalette.light.colorCustomizations
        let dark = WarrenEmbeddedEditorPalette.dark.colorCustomizations

        XCTAssertEqual(Set(light.keys), Set(dark.keys))
        XCTAssertFalse(light.isEmpty)
        for (key, value) in light {
            XCTAssertNotEqual(
                value,
                dark[key],
                "\(key) is the same in both appearances, so one of them is wrong"
            )
        }
        for (key, value) in light.merging(dark, uniquingKeysWith: { first, _ in first }) {
            XCTAssertTrue(value.hasPrefix("#"), "\(key) must be a CSS hex color")
            XCTAssertTrue([7, 9].contains(value.count), "\(key) has \(value.count) characters")
        }
    }

    func testEditorPaletteResolvesTheRequestedAppearance() {
        XCTAssertEqual(WarrenEmbeddedEditorPalette.resolved(for: .light), .light)
        XCTAssertEqual(WarrenEmbeddedEditorPalette.resolved(for: .dark), .dark)
        XCTAssertEqual(WarrenEmbeddedEditorAppearance(.light), .light)
        XCTAssertEqual(WarrenEmbeddedEditorAppearance(.dark), .dark)
    }

    /// The injected scripts paint the page before the workbench theme loads. If
    /// they carried the wrong appearance the editor would flash the other
    /// appearance on every navigation.
    func testInjectedAppearanceScriptsCarryTheRequestedAppearance() {
        let light = WarrenEmbeddedEditorChrome.appearanceSource(appearance: .light)
        XCTAssertTrue(light.contains("#ffffff"))
        XCTAssertTrue(light.contains(#"const scheme = "light""#))
        XCTAssertFalse(light.contains("dark"))

        let dark = WarrenEmbeddedEditorChrome.appearanceSource(appearance: .dark)
        XCTAssertTrue(dark.contains("#0b0b0b"))
        XCTAssertTrue(dark.contains(#"const scheme = "dark""#))

        // Both install and replace the same node, so a mid-session change
        // cannot leave two style nodes fighting over the ground.
        for source in [light, dark] {
            XCTAssertTrue(source.contains(WarrenEmbeddedEditorChrome.backgroundStyleElementID))
            XCTAssertTrue(source.contains("existing.remove()"))
        }

        let preview = WarrenEmbeddedEditorPreviewTheme.source(appearance: .light)
        XCTAssertTrue(preview.contains("color-scheme: light"))
        XCTAssertTrue(preview.contains("#ffffff"))
        XCTAssertTrue(preview.contains(WarrenEmbeddedEditorPreviewTheme.styleElementID))
    }

    func testExtensionRegistryReadsInstalledIDsWithoutStartingCodeServer() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let goExtension = root.appendingPathComponent("golang.go-0.56.0", isDirectory: true)
        let incompleteExtension = root.appendingPathComponent("incomplete", isDirectory: true)
        try FileManager.default.createDirectory(
            at: goExtension,
            withIntermediateDirectories: true
        )
        try FileManager.default.createDirectory(
            at: incompleteExtension,
            withIntermediateDirectories: true
        )
        try Data(#"{"publisher":"GoLang","name":"Go"}"#.utf8).write(
            to: goExtension.appendingPathComponent("package.json")
        )
        try Data(#"{"name":"missing-publisher"}"#.utf8).write(
            to: incompleteExtension.appendingPathComponent("package.json")
        )

        XCTAssertEqual(
            WarrenEmbeddedEditorExtensionRegistry.installedExtensionIDs(in: root),
            ["golang.go"]
        )
    }

    func testWorkspaceURLEncodesFilePathsAndGotoLinePayload() throws {
        let serverURL = URL(string: "http://127.0.0.1:54321/")!
        let url = WarrenEmbeddedEditorConfiguration.workspaceURL(
            serverURL: serverURL,
            path: "/work/my repo",
            filePath: "/work/my repo/docs/a #1.md",
            line: 42,
            column: 7
        )
        let components = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false))
        let folder = components.queryItems?.first(where: { $0.name == "folder" })?.value
        let payload = components.queryItems?.first(where: { $0.name == "payload" })?.value
        XCTAssertEqual(folder, "/work/my repo")
        let payloadData = try XCTUnwrap(payload?.data(using: .utf8))
        let items = try XCTUnwrap(JSONSerialization.jsonObject(with: payloadData) as? [[String]])
        XCTAssertEqual(items, [
            ["gotoLineMode", "true"],
            ["openFile", "vscode-remote://127.0.0.1:54321/work/my%20repo/docs/a%20%231.md:42:7"],
        ])
    }

    func testHTMLPreviewExtensionInstallsAndRegistersInExistingManifest() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let manifestURL = root.appendingPathComponent("extensions.json")
        let existingManifest: [[String: Any]] = [
            [
                "identifier": ["id": "golang.go"],
                "version": "0.56.0",
                "relativeLocation": "golang.go-0.56.0",
            ],
        ]
        try JSONSerialization.data(withJSONObject: existingManifest).write(to: manifestURL)

        try WarrenEmbeddedEditorHTMLPreviewExtension.install(in: root)
        try WarrenEmbeddedEditorHTMLPreviewExtension.install(in: root)

        let installed = WarrenEmbeddedEditorExtensionRegistry.installedExtensionIDs(in: root)
        XCTAssertTrue(installed.contains(WarrenEmbeddedEditorHTMLPreviewExtension.identifier))

        let extDir = root.appendingPathComponent(
            WarrenEmbeddedEditorHTMLPreviewExtension.directoryName,
            isDirectory: true
        )
        XCTAssertTrue(
            FileManager.default.fileExists(
                atPath: extDir.appendingPathComponent("extension.js").path
            )
        )

        let updatedData = try Data(contentsOf: manifestURL)
        let entries = try XCTUnwrap(
            JSONSerialization.jsonObject(with: updatedData) as? [[String: Any]]
        )
        let ids = entries.compactMap { ($0["identifier"] as? [String: Any])?["id"] as? String }
        XCTAssertEqual(ids, ["golang.go", WarrenEmbeddedEditorHTMLPreviewExtension.identifier])
    }

    @MainActor
    func testMissingExecutableProducesRecoverableUnavailableState() async {
        let model = WarrenEmbeddedEditorModel(
            environment: [:],
            supportDirectory: FileManager.default.temporaryDirectory,
            executableResolver: { _ in nil }
        )

        model.activate(workspacePath: "/work/warren")
        await Task.yield()

        XCTAssertEqual(model.activeWorkspacePath, "/work/warren")
        XCTAssertEqual(model.phase, .unavailable)
        model.stop()
        XCTAssertEqual(model.phase, .idle)
    }

    @MainActor
    func testPrewarmStaysIdleWithoutExecutableAndDefersToActivation() async {
        let model = WarrenEmbeddedEditorModel(
            environment: [:],
            supportDirectory: FileManager.default.temporaryDirectory,
            executableResolver: { _ in nil }
        )

        // Prewarming is opportunistic: without a code-server binary it must
        // not flip the UI into an editor failure state before the pane is
        // even opened.
        model.prewarm()
        await Task.yield()
        XCTAssertEqual(model.phase, .idle)

        model.activate(workspacePath: "/work/warren")
        await Task.yield()
        XCTAssertEqual(model.phase, .unavailable)
        model.stop()
        XCTAssertEqual(model.phase, .idle)
    }

    @MainActor
    func testApplyAppearanceWritesSettingsForNewAppearance() async throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let model = WarrenEmbeddedEditorModel(
            environment: [:],
            supportDirectory: tempDir,
            executableResolver: { _ in nil }
        )

        let initialAppearance = model.currentAppearance
        let targetAppearance: WarrenEmbeddedEditorAppearance =
            initialAppearance == .light ? .dark : .light

        model.applyAppearance(targetAppearance)
        XCTAssertEqual(model.currentAppearance, targetAppearance)

        let settingsURL = tempDir
            .appendingPathComponent("user-data/User/settings.json")
        let expectedTheme = WarrenEmbeddedEditorPalette.resolved(for: targetAppearance).baseThemeName
        var found = false
        for _ in 0..<30 {
            if FileManager.default.fileExists(atPath: settingsURL.path) {
                if let data = try? Data(contentsOf: settingsURL),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   json["workbench.colorTheme"] as? String == expectedTheme {
                    found = true
                    break
                }
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(found, "settings.json should contain the target theme")

        // Switch back
        model.applyAppearance(initialAppearance)
        XCTAssertEqual(model.currentAppearance, initialAppearance)

        let originalTheme = WarrenEmbeddedEditorPalette.resolved(for: initialAppearance).baseThemeName
        var switchedBack = false
        for _ in 0..<30 {
            if let data = try? Data(contentsOf: settingsURL),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               json["workbench.colorTheme"] as? String == originalTheme {
                switchedBack = true
                break
            }
            try? await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertTrue(switchedBack, "settings.json should update when switching appearance back")
    }

    @MainActor
    func testStandardEditMenuRoutesPasteThroughTheResponderChain() {
        let menu = WarrenStandardEditMenu.make()
        let paste = menu.items.first { $0.title == "Paste" }

        XCTAssertEqual(paste?.action, #selector(NSText.paste(_:)))
        XCTAssertEqual(paste?.keyEquivalent, "v")
        XCTAssertEqual(paste?.keyEquivalentModifierMask, .command)
        XCTAssertNil(paste?.target)
    }

    @MainActor
    func testEditorFocusRecognizesWebViewDescendantsOnly() {
        let editor = WKWebView()
        let editorContent = NSView()
        editor.addSubview(editorContent)

        XCTAssertTrue(WarrenEmbeddedEditorFocus.contains(editor))
        XCTAssertTrue(WarrenEmbeddedEditorFocus.contains(editorContent))
        XCTAssertFalse(WarrenEmbeddedEditorFocus.contains(NSView()))
        XCTAssertFalse(WarrenEmbeddedEditorFocus.contains(nil))
    }

    @MainActor
    func testEditorPageVisibilityCanStayConcealedUntilFirstPaint() {
        let webView = WKWebView()

        WarrenEmbeddedEditorPageVisibility.conceal(webView)
        XCTAssertTrue(webView.isHidden)

        WarrenEmbeddedEditorPageVisibility.reveal(webView)
        XCTAssertFalse(webView.isHidden)
    }

    @MainActor
    func testEmbeddedEditorWebViewStorageIsolatedPerWorkspace() {
        let first = WarrenEmbeddedEditorWebViewStorage.makeIsolatedDataStore()
        let second = WarrenEmbeddedEditorWebViewStorage.makeIsolatedDataStore()

        XCTAssertFalse(first.isPersistent)
        XCTAssertFalse(second.isPersistent)
        XCTAssertFalse(first === second)
    }

    @MainActor
    func testEmbeddedEditorWebViewStorageReusesWorkspaceStateAfterViewEviction() {
        let storage = WarrenEmbeddedEditorWebViewStorage()
        let first = storage.dataStore(for: "/work/warren")
        let sameWorkspace = storage.dataStore(for: "/work/warren")
        let otherWorkspace = storage.dataStore(for: "/work/other")

        XCTAssertTrue(first === sameWorkspace)
        XCTAssertFalse(first === otherWorkspace)

        storage.removeAll()
        let afterReset = storage.dataStore(for: "/work/warren")
        XCTAssertFalse(first === afterReset)
    }

    func testEmbeddedNavigationPolicyNeverOpensCustomSchemes() {
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "http://127.0.0.1:3000/vscode-webview")!
            ),
            .allow
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "https://127.0.0.1:3000/vscode-webview")!
            ),
            .allow
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "https://example.com")!
            ),
            .openExternally
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "about:srcdoc")!
            ),
            .allow
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "about:blank")!
            ),
            .allow
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "vscode-webview://preview/index.html")!
            ),
            .cancel
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "vscode-resource://preview/file.md")!
            ),
            .cancel
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorNavigationPolicy.decision(
                for: URL(string: "mailto:someone@example.com")!
            ),
            .cancel
        )
    }

    @MainActor
    func testPointerBridgeInstallsBeforeTheEditorDocumentLoads() {
        let configuration = WKWebViewConfiguration()

        WarrenEmbeddedEditorPointerBridge.install(in: configuration)

        let scripts = configuration.userContentController.userScripts
        let script = scripts.first
        let injectionTime = script?.injectionTime
        let isForMainFrameOnly = script?.isForMainFrameOnly
        let source = script?.source ?? ""
        XCTAssertEqual(scripts.count, 1)
        XCTAssertEqual(injectionTime, .atDocumentStart)
        XCTAssertEqual(isForMainFrameOnly, true)
        XCTAssertTrue(source.contains("pointercancel"))
        XCTAssertTrue(source.contains("pointerup"))
        XCTAssertTrue(source.contains("mouseup"))
        XCTAssertTrue(source.contains("lostpointercapture"))
        XCTAssertTrue(source.contains("blur"))
        XCTAssertTrue(source.contains("event.buttons !== 0"))
        XCTAssertTrue(source.contains("stopImmediatePropagation"))
        XCTAssertTrue(source.contains("sourceEvent?.type !== \"pointerup\""))
        XCTAssertTrue(source.contains("collapseToOrigin"))
        XCTAssertTrue(source.contains("lastActiveAt"))
        XCTAssertTrue(source.contains("pointermove"))
        XCTAssertTrue(source.contains("mousemove"))
    }

    func testPointerBoundaryAlwaysReleasesAfterNativeMouseUp() {
        XCTAssertEqual(
            WarrenEmbeddedEditorPointerBoundary.action(for: .leftMouseDown),
            .cancelInactiveEditors
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorPointerBoundary.action(for: .leftMouseUp),
            .cancelAllAfterDispatch
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorPointerBoundary.action(for: .mouseMoved),
            .none
        )
    }

    /// The keyboard moves into the region on a press inside it, and out on a
    /// press anywhere else. Warren routes focus for the region (RFC 0021 §3.2),
    /// and this is the signal it routes on: the region is a WKWebView, whose
    /// internal content view takes the click, so the subclass is never asked to
    /// become first responder and cannot report it.
    func testPressIntoTheEditorRegionTakesTheKeyboard() {
        XCTAssertEqual(
            WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
                for: .leftMouseDown,
                hitEditor: true
            ),
            true
        )
        XCTAssertEqual(
            WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
                for: .leftMouseDown,
                hitEditor: false
            ),
            false
        )
    }

    /// Only the press decides. A release outside the region routinely ends a
    /// drag that began inside it — a selection pulled past the edge — and acting
    /// on it would read as the keyboard leaving while the user is still editing.
    func testReleaseAndMovementDoNotChangeEditorKeyboardFocus() {
        XCTAssertNil(
            WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
                for: .leftMouseUp,
                hitEditor: false
            )
        )
        XCTAssertNil(
            WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
                for: .leftMouseUp,
                hitEditor: true
            )
        )
        XCTAssertNil(
            WarrenEmbeddedEditorPointerBoundary.keyboardFocusChange(
                for: .mouseMoved,
                hitEditor: true
            )
        )
    }

    /// Switching Workspace has to switch the web view on screen.
    ///
    /// The editor region has one view identity for every Workspace: it sits at
    /// the same place in the same split, so SwiftUI reuses it across a Workspace
    /// change and only calls `updateNSView`. A host that returned the web view as
    /// its own view therefore kept showing whichever Workspace created it first,
    /// and a Workspace whose web view was already cached never re-rendered the
    /// branch that would have rebuilt the host — so with the editor open in two
    /// Workspaces of one Project, the region showed the wrong files and branch.
    @MainActor
    func testEditorHostSwapsTheWebViewWhenTheWorkspaceChanges() {
        let container = WarrenEmbeddedEditorWebViewHost.ContainerView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300)
        )
        let first = WKWebView(frame: .zero)
        let second = WKWebView(frame: .zero)

        container.mount(first)
        XCTAssertEqual(container.subviews, [first])

        container.mount(second)
        XCTAssertEqual(
            container.subviews,
            [second],
            "The region must show the Workspace it was last given, and only that one."
        )
    }

    /// Re-mounting the same web view is what every layout pass does. It must not
    /// detach and re-attach, which would reload the workbench.
    @MainActor
    func testEditorHostKeepsAnAlreadyMountedWebView() {
        let container = WarrenEmbeddedEditorWebViewHost.ContainerView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300)
        )
        let webView = WKWebView(frame: .zero)
        container.mount(webView)
        let originalSuperview = webView.superview

        container.mount(webView)

        XCTAssertIdentical(webView.superview, originalSuperview)
        XCTAssertEqual(container.subviews, [webView])
    }

    /// The web view fills the region, and keeps filling it as the split divider
    /// moves.
    @MainActor
    func testEditorHostResizesTheWebViewWithTheRegion() {
        let container = WarrenEmbeddedEditorWebViewHost.ContainerView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300)
        )
        let webView = WKWebView(frame: .zero)
        container.mount(webView)

        XCTAssertEqual(webView.frame, container.bounds)
        XCTAssertEqual(webView.autoresizingMask, [.width, .height])
    }

    /// Handing a web view to a second container must not leave it parented to the
    /// first. A Workspace revisited after eviction takes this path.
    @MainActor
    func testEditorHostMovesAWebViewBetweenContainers() {
        let first = WarrenEmbeddedEditorWebViewHost.ContainerView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300)
        )
        let second = WarrenEmbeddedEditorWebViewHost.ContainerView(
            frame: NSRect(x: 0, y: 0, width: 400, height: 300)
        )
        let webView = WKWebView(frame: .zero)

        first.mount(webView)
        second.mount(webView)

        XCTAssertEqual(first.subviews, [])
        XCTAssertEqual(second.subviews, [webView])
    }

    /// A region that is torn down while it holds the keyboard has to give it
    /// back, or the Terminal is left permanently treated as unfocused.
    @MainActor
    func testStoppingTheEditorReleasesTheKeyboard() async {
        let model = WarrenEmbeddedEditorModel(
            environment: [:],
            supportDirectory: FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true),
            executableResolver: { _ in nil }
        )
        model.setKeyboardFocusForTesting(true)
        XCTAssertTrue(model.hasKeyboardFocus)

        model.stop()

        XCTAssertFalse(model.hasKeyboardFocus)
    }

    @MainActor
    func testNativeSelectionBridgeOnlyBlocksTheMonacoTextSurface() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorNativeSelectionBridge.install(in: configuration)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <style>
            .view-line { user-select: text; -webkit-user-select: text; }
        </style>
        <div class="monaco-editor">
            <div class="lines-content">
                <div class="view-lines">
                    <div class="view-line"><span id="editor-text">Editor</span></div>
                </div>
            </div>
        </div>
        <div id="outside">Outside</div>
        """#, in: webView)

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const event = () => new Event("selectstart", {
                bubbles: true,
                cancelable: true,
                composed: true
            });
            return JSON.stringify({
                editorAllowed: document.getElementById("editor-text")
                    .dispatchEvent(event()),
                outsideAllowed: document.getElementById("outside")
                    .dispatchEvent(event()),
                caretHitTestingAvailable:
                    document.caretRangeFromPoint(12, 12) !== null
            });
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let behavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Bool]
        )

        XCTAssertEqual(behavior["editorAllowed"], false)
        XCTAssertEqual(behavior["outsideAllowed"], true)
        XCTAssertEqual(behavior["caretHitTestingAvailable"], true)
    }

    @MainActor
    func testPointerBridgeRecoversAStaleWebKitSelectionMove() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorPointerBridge.install(in: configuration)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <button id='target'>Target</button>
        <button id='fresh-target'>Fresh</button>
        """#, in: webView)

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const target = document.getElementById("target");
            const result = {
                pointerUps: 0,
                mouseUps: 0,
                staleMoves: 0,
                staleUpClientX: null,
                staleUpClientY: null,
                freshUpClientX: null,
                freshUpClientY: null,
                mouseOnlyPointerUps: 0,
                mouseOnlyMouseUps: 0,
                mouseDownOnlyMouseUps: 0,
                pointerOnlyMouseUps: 0,
                pointerOnlySelectionMoves: 0,
                normalMoves: 0
            };
            target.addEventListener("pointerup", () => result.pointerUps++);
            target.addEventListener("mouseup", (event) => {
                result.mouseUps++;
                result.staleUpClientX = event.clientX;
                result.staleUpClientY = event.clientY;
            });
            target.addEventListener("mousemove", () => result.staleMoves++);
            target.dispatchEvent(new PointerEvent("pointerdown", {
                bubbles: true,
                button: 0,
                buttons: 1,
                pointerId: 7,
                pointerType: "mouse",
                isPrimary: true
            }));
            // Simulate a tap whose press went idle long before the drift;
            // the collapsed mouseup must land on the original position.
            window.__warrenPointerState.lastActiveAt = performance.now() - 5000;
            target.dispatchEvent(new MouseEvent("mousemove", {
                bubbles: true,
                button: 0,
                buttons: 0,
                clientX: 20,
                clientY: 30
            }));

            const freshTarget = document.getElementById("fresh-target");
            freshTarget.addEventListener("mouseup", (event) => {
                result.freshUpClientX = event.clientX;
                result.freshUpClientY = event.clientY;
            });
            freshTarget.dispatchEvent(new PointerEvent("pointerdown", {
                bubbles: true,
                button: 0,
                buttons: 1,
                pointerId: 11,
                pointerType: "mouse",
                isPrimary: true
            }));
            // A press that kept moving until the buttonless move counts as a
            // dropped release; the synthetic mouseup keeps the drag endpoint.
            freshTarget.dispatchEvent(new MouseEvent("mousemove", {
                bubbles: true,
                button: 0,
                buttons: 1,
                clientX: 5,
                clientY: 6
            }));
            freshTarget.dispatchEvent(new MouseEvent("mousemove", {
                bubbles: true,
                button: 0,
                buttons: 0,
                clientX: 70,
                clientY: 80
            }));

            const mouseOnlyTarget = document.createElement("button");
            document.body.appendChild(mouseOnlyTarget);
            mouseOnlyTarget.addEventListener(
                "pointerup",
                () => result.mouseOnlyPointerUps++
            );
            mouseOnlyTarget.addEventListener(
                "mouseup",
                () => result.mouseOnlyMouseUps++
            );
            mouseOnlyTarget.dispatchEvent(new PointerEvent("pointerdown", {
                bubbles: true,
                button: 0,
                buttons: 1,
                pointerId: 8,
                pointerType: "mouse",
                isPrimary: true
            }));
            mouseOnlyTarget.dispatchEvent(new MouseEvent("mouseup", {
                bubbles: true,
                button: 0,
                buttons: 0
            }));

            const mouseDownOnlyTarget = document.createElement("button");
            document.body.appendChild(mouseDownOnlyTarget);
            mouseDownOnlyTarget.addEventListener(
                "mouseup",
                () => result.mouseDownOnlyMouseUps++
            );
            mouseDownOnlyTarget.dispatchEvent(new MouseEvent("mousedown", {
                bubbles: true,
                button: 0,
                buttons: 1
            }));
            window.__warrenCancelPointerInteraction();

            const pointerOnlyTarget = document.createElement("button");
            document.body.appendChild(pointerOnlyTarget);
            let pointerOnlyDragging = false;
            pointerOnlyTarget.addEventListener("mousedown", () => {
                pointerOnlyDragging = true;
            });
            pointerOnlyTarget.addEventListener("mouseup", () => {
                pointerOnlyDragging = false;
                result.pointerOnlyMouseUps++;
            });
            pointerOnlyTarget.addEventListener("mousemove", () => {
                if (pointerOnlyDragging) {
                    result.pointerOnlySelectionMoves++;
                }
            });
            pointerOnlyTarget.dispatchEvent(new PointerEvent("pointerdown", {
                bubbles: true,
                button: 0,
                buttons: 1,
                pointerId: 10,
                pointerType: "mouse",
                isPrimary: true
            }));
            pointerOnlyTarget.dispatchEvent(new MouseEvent("mousedown", {
                bubbles: true,
                button: 0,
                buttons: 1
            }));
            pointerOnlyTarget.dispatchEvent(new PointerEvent("pointerup", {
                bubbles: true,
                button: 0,
                buttons: 0,
                pointerId: 10,
                pointerType: "mouse",
                isPrimary: true
            }));
            pointerOnlyTarget.dispatchEvent(new MouseEvent("mousemove", {
                bubbles: true,
                button: 0,
                buttons: 0
            }));

            const normalTarget = document.createElement("button");
            document.body.appendChild(normalTarget);
            normalTarget.addEventListener("mousemove", () => result.normalMoves++);
            normalTarget.dispatchEvent(new PointerEvent("pointerdown", {
                bubbles: true,
                button: 0,
                buttons: 1,
                pointerId: 9,
                pointerType: "mouse",
                isPrimary: true
            }));
            normalTarget.dispatchEvent(new MouseEvent("mousemove", {
                bubbles: true,
                button: 0,
                buttons: 1
            }));
            normalTarget.dispatchEvent(new PointerEvent("pointerup", {
                bubbles: true,
                button: 0,
                buttons: 0,
                pointerId: 9,
                pointerType: "mouse",
                isPrimary: true
            }));
            return JSON.stringify(result);
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let counters = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Int]
        )

            XCTAssertEqual(counters["pointerUps"], 1)
            XCTAssertEqual(counters["mouseUps"], 1)
            XCTAssertEqual(counters["staleMoves"], 0)
            // Idle-press drift collapses back to the original click point.
            XCTAssertEqual(counters["staleUpClientX"], 0)
            XCTAssertEqual(counters["staleUpClientY"], 0)
            // A dropped release after continuous movement keeps the endpoint.
            XCTAssertEqual(counters["freshUpClientX"], 70)
            XCTAssertEqual(counters["freshUpClientY"], 80)
            XCTAssertEqual(counters["mouseOnlyPointerUps"], 1)
        XCTAssertEqual(counters["mouseOnlyMouseUps"], 1)
        XCTAssertEqual(counters["mouseDownOnlyMouseUps"], 1)
        XCTAssertEqual(counters["pointerOnlyMouseUps"], 1)
        XCTAssertEqual(counters["pointerOnlySelectionMoves"], 0)
        XCTAssertEqual(counters["normalMoves"], 1)
    }

    @MainActor
    func testEditorChromeKeepsOnlyCoreStatusBarItems() {
        let configuration = WKWebViewConfiguration()

        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)

        let scripts = configuration.userContentController.userScripts
        // The appearance script paints the ground and leads, so it is in place
        // before the chrome script starts rearranging the workbench.
        XCTAssertEqual(scripts.count, 4)
        // The file tree is narrowed last, once the workbench has laid out.
        let narrowing = scripts.last
        XCTAssertEqual(narrowing?.injectionTime, .atDocumentEnd)
        XCTAssertEqual(narrowing?.isForMainFrameOnly, true)
        XCTAssertTrue(narrowing?.source.contains(".part.sidebar") ?? false)
        XCTAssertTrue(
            narrowing?.source.contains("const minimum = \(WarrenEmbeddedEditorChrome.sidebarMinimumWidth);") ?? false
        )
        let ground = scripts.first?.source ?? ""
        XCTAssertTrue(ground.contains(WarrenEmbeddedEditorChrome.backgroundStyleElementID))
        XCTAssertTrue(ground.contains("#workbench-container"))

        let script = scripts.dropFirst().first
        let source = script?.source ?? ""
        XCTAssertEqual(script?.injectionTime, .atDocumentStart)
        XCTAssertEqual(script?.isForMainFrameOnly, true)
        XCTAssertTrue(source.contains("status.scm.0"))
        XCTAssertTrue(source.contains("status.problems"))
        XCTAssertTrue(source.contains("status.editor.selection"))
        XCTAssertTrue(source.contains("status.editor.mode"))
        XCTAssertTrue(source.contains("status.notifications"))
        XCTAssertTrue(source.contains("MutationObserver"))
        XCTAssertTrue(source.contains(".monaco-workbench .part.editor"))
        XCTAssertTrue(source.contains(".monaco-progress-container"))
        XCTAssertTrue(source.contains("document.fonts"))
        XCTAssertTrue(source.contains("postMessage(\"ready\")"))
        XCTAssertTrue(source.contains("warren-statusbar-hidden"))
        XCTAssertTrue(source.contains("warren-workbench-fill-style"))
        XCTAssertTrue(source.contains(".monaco-workbench > .monaco-grid-view"))
        XCTAssertTrue(source.contains(".part.titlebar"))
        XCTAssertTrue(source.contains("const controlClass = \"warren-sidebar-control\""))
        XCTAssertTrue(source.contains("id: \"files\""))
        XCTAssertTrue(source.contains("icon: \"folder-opened\""))
        XCTAssertTrue(source.contains("id: \"search\""))
        XCTAssertTrue(source.contains("id: \"git\""))
        XCTAssertTrue(source.contains("icon: \"git-commit\""))
        XCTAssertTrue(source.contains("label: \"Git Commit Changes\""))
        XCTAssertTrue(source.contains("id: \"markdown-preview\""))
        XCTAssertTrue(source.contains("icon: \"open-preview\""))
        XCTAssertTrue(source.contains("label: \"Toggle Preview\""))
        XCTAssertTrue(source.contains("id: \"reload\""))
        XCTAssertTrue(source.contains("KeyE"))
        XCTAssertTrue(source.contains("KeyF"))
        XCTAssertTrue(source.contains("KeyG"))
        XCTAssertTrue(source.contains("KeyV"))
        XCTAssertTrue(source.contains("usesMetaModifier"))
        XCTAssertTrue(source.contains("navigator.platform"))
        XCTAssertTrue(source.contains("codicon-source-control-view-icon"))
        XCTAssertTrue(source.contains("scm-viewlet"))
        XCTAssertTrue(source.contains("scm-provider"))
        XCTAssertTrue(source.contains("history-item-change"))
        XCTAssertTrue(source.contains("codicon-go-to-file"))
        XCTAssertTrue(source.contains("warrenEmbeddedEditor"))
        XCTAssertFalse(source.contains("warren-search-sidebar-close"))
        XCTAssertFalse(source.contains("KeyB"))
        XCTAssertTrue(source.contains("requestAnimationFrame"))
        XCTAssertFalse(source.contains("status.editor.encoding"))
        XCTAssertFalse(source.contains("status.editor.indentation"))
        XCTAssertFalse(source.contains("status.host"))

        let previewScript = scripts.first { !$0.isForMainFrameOnly }
        XCTAssertEqual(previewScript?.injectionTime, .atDocumentStart)
        XCTAssertTrue(previewScript?.source.contains("/vs/workbench/contrib/webview/browser/pre/") == true)
        XCTAssertTrue(
            previewScript?.source.contains(WarrenEmbeddedEditorPreviewTheme.styleElementID) == true
        )
        XCTAssertTrue(previewScript?.source.contains("color-scheme: dark") == true)
        XCTAssertTrue(previewScript?.source.contains("--vscode-editor-background") == true)
        XCTAssertTrue(previewScript?.source.contains(":not([data-warren-html-preview])") == true)
    }

    @MainActor
    func testEditorChromeReclaimsTheHiddenTitlebarRow() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <style>
            body { margin: 0; }
            .monaco-workbench {
                height: 200px;
                position: relative;
            }
            .split-view-container {
                height: 100%;
                position: relative;
            }
            .split-view-view {
                position: absolute;
                width: 100%;
            }
            .monaco-split-view2.horizontal .split-view-view {
                height: 100%;
                width: auto;
            }
        </style>
        <div class="monaco-workbench">
          <div class="monaco-grid-view">
            <div class="monaco-grid-branch-node">
              <div class="monaco-split-view2 vertical">
                <div class="monaco-scrollable-element">
                  <div class="split-view-container">
                    <div class="split-view-view title-row" style="top: 0px; height: 30px;">
                        <div class="part titlebar">workspace — code-server</div>
                    </div>
                    <div class="split-view-view main-row" style="top: 30px; height: 148px;">
                      <div class="monaco-grid-view">
                        <div class="monaco-grid-branch-node">
                          <div class="monaco-split-view2 horizontal">
                            <div class="monaco-scrollable-element">
                              <div class="split-view-container middle-columns" style="width: 320px;">
                                <div class="split-view-view center-column" style="left: 0px; width: 240px;">
                                  <div class="monaco-split-view2 vertical">
                                    <div class="monaco-scrollable-element">
                                      <div class="split-view-container center-stack">
                                        <div class="split-view-view editor-row" style="top: 0px; height: 126px;">
                                            <div class="part editor"></div>
                                        </div>
                                        <div class="split-view-view panel-row" style="top: 126px; height: 22px; display: none;">
                                            <div class="part panel"></div>
                                        </div>
                                      </div>
                                    </div>
                                  </div>
                                </div>
                                <div class="split-view-view side-column" style="left: 240px; width: 80px;">
                                    <div class="part sidebar"></div>
                                </div>
                              </div>
                            </div>
                          </div>
                        </div>
                      </div>
                    </div>
                    <div class="split-view-view status-row" style="top: 178px; height: 22px;">
                        <div class="part statusbar"></div>
                    </div>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
        """#, in: webView)

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const metrics = (selector) => {
                const element = document.querySelector(selector);
                const rect = element.getBoundingClientRect();
                return {
                    top: Math.round(rect.top),
                    bottom: Math.round(rect.bottom),
                    height: Math.round(rect.height),
                    display: getComputedStyle(element).display
                };
            };
            return JSON.stringify({
                title: metrics(".title-row"),
                main: metrics(".main-row"),
                editorRow: metrics(".editor-row"),
                sidebar: metrics(".side-column"),
                status: metrics(".status-row")
            });
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let layout = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        let title = try XCTUnwrap(layout["title"] as? [String: Any])
        let main = try XCTUnwrap(layout["main"] as? [String: Any])
        let editorRow = try XCTUnwrap(layout["editorRow"] as? [String: Any])
        let sidebar = try XCTUnwrap(layout["sidebar"] as? [String: Any])
        let status = try XCTUnwrap(layout["status"] as? [String: Any])

        XCTAssertEqual(title["display"] as? String, "none")
        XCTAssertEqual(main["top"] as? Int, 0)
        XCTAssertEqual(main["height"] as? Int, 178)
        // The nested editor stack absorbs the reclaimed title bar height too,
        // otherwise the freed space leaks out as a gap above the status bar.
        XCTAssertEqual(editorRow["top"] as? Int, 0)
        XCTAssertEqual(editorRow["height"] as? Int, 178)
        XCTAssertEqual(sidebar["bottom"] as? Int, 178)
        XCTAssertEqual(status["top"] as? Int, 178)
    }

    @MainActor
    func testEditorChromeSwitchesSidebarViewsAndRequestsNativeReload() async throws {
        let configuration = WKWebViewConfiguration()
        let reloadReceived = expectation(description: "Native reload requested")
        let messageHandler = WarrenEmbeddedEditorTestMessageHandler(
            expectation: reloadReceived
        )
        configuration.userContentController.add(
            messageHandler,
            name: WarrenEmbeddedEditorChrome.reloadMessageHandlerName
        )
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <style>
            .part.sidebar {
                display: block;
                height: 175px;
                position: relative;
                width: 240px;
            }
            .part.sidebar > .header-or-footer.header {
                box-sizing: border-box;
                display: flex;
                height: 35px;
            }
            .part.sidebar > .title {
                box-sizing: border-box;
                display: flex;
                height: 35px;
                padding: 0 8px;
            }
            .part.sidebar > .content {
                height: 105px;
                position: absolute;
                top: 35px;
            }
        </style>
        <div class="monaco-workbench">
            <div class="part titlebar">
                <div>workspace — code-server</div>
                <div>User Settings</div>
            </div>
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="composite-bar-container">
                        <div class="composite-bar">
                            <div class="monaco-action-bar">
                                <ul class="actions-container">
                                    <li class="action-item native-panel"></li>
                                </ul>
                            </div>
                        </div>
                    </div>
                    <div class="global-actions-left">Panel</div>
                    <div class="global-actions">User Settings</div>
                </div>
                <div class="title">
                    <div class="global-actions-left title-panel">Panel</div>
                    <div class="title-label">Explorer</div>
                    <div class="title-actions">
                        <div class="monaco-action-bar">
                            <ul class="actions-container"></ul>
                        </div>
                    </div>
                    <div class="global-actions title-global-actions">User Settings</div>
                </div>
                <div class="content"></div>
            </div>
        </div>
        """#, in: webView)

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const shortcuts = [];
            const keyCodes = [];
            const modifiers = [];
            window.addEventListener("keydown", (event) => {
                if ((event.ctrlKey || event.metaKey) && event.shiftKey) {
                    shortcuts.push(event.code);
                    keyCodes.push(event.keyCode);
                    modifiers.push(
                        `${event.code}:${event.ctrlKey ? "ctrl" : "meta"}`
                    );
                }
            }, true);
            const files = document.querySelector(
                ".warren-sidebar-control-files .action-label"
            );
            const search = document.querySelector(
                ".warren-sidebar-control-search .action-label"
            );
            const git = document.querySelector(
                ".warren-sidebar-control-git .action-label"
            );
            const markdownPreview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            const reload = document.querySelector(
                ".warren-sidebar-control-reload .action-label"
            );
            const header = document.querySelector(".header-or-footer.header");
            const titlebar = document.querySelector(".part.titlebar");
            const titleLabel = document.querySelector(".title-label");
            const content = document.querySelector(".part.sidebar > .content");
            const titlePanel = document.querySelector(".title-panel");
            const titleGlobalActions = document.querySelector(".title-global-actions");
            const iconMetrics = [files, search, git, reload].map((control) => {
                const rect = control.getBoundingClientRect();
                const icon = getComputedStyle(control, "::before");
                return `${rect.width}x${rect.height}@${icon.fontSize}`;
            });
            files?.click();
            search?.click();
            git?.click();
            markdownPreview?.click();
            reload?.click();
            return JSON.stringify({
                filesPresent: files !== null,
                searchPresent: search !== null,
                gitPresent: git !== null,
                markdownPreviewPresent: markdownPreview !== null,
                markdownPreviewVisible:
                    getComputedStyle(markdownPreview.parentElement).display !== "none",
                reloadPresent: reload !== null,
                controlsInHeader: [files, search, git, markdownPreview, reload].every(
                    (control) => control?.closest(".header-or-footer.header") === header
                ),
                separateToolbarRow:
                    header.getBoundingClientRect().bottom
                        <= titleLabel.getBoundingClientRect().top,
                titlebarHidden:
                    getComputedStyle(titlebar).display === "none",
                titlePanelHidden:
                    getComputedStyle(titlePanel).display === "none",
                titleGlobalActionsHidden:
                    getComputedStyle(titleGlobalActions).display === "none",
                contentHeight: content.getBoundingClientRect().height,
                iconMetrics,
                shortcuts,
                keyCodes,
                modifiers
            });
        })();
        """#)
        await fulfillment(of: [reloadReceived], timeout: 1)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let behavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(behavior["filesPresent"] as? Bool, true)
        XCTAssertEqual(behavior["searchPresent"] as? Bool, true)
        XCTAssertEqual(behavior["gitPresent"] as? Bool, true)
        XCTAssertEqual(behavior["markdownPreviewPresent"] as? Bool, true)
        XCTAssertEqual(behavior["markdownPreviewVisible"] as? Bool, false)
        XCTAssertEqual(behavior["reloadPresent"] as? Bool, true)
        XCTAssertEqual(behavior["controlsInHeader"] as? Bool, true)
        XCTAssertEqual(behavior["separateToolbarRow"] as? Bool, true)
        XCTAssertEqual(behavior["titlebarHidden"] as? Bool, true)
        XCTAssertEqual(behavior["titlePanelHidden"] as? Bool, true)
        XCTAssertEqual(behavior["titleGlobalActionsHidden"] as? Bool, true)
        XCTAssertEqual(behavior["contentHeight"] as? Double, 105)
        XCTAssertEqual(
            Set(behavior["iconMetrics"] as? [String] ?? []).count,
            1
        )
        // WKWebView tests run on macOS. Git uses Control because code-server's
        // web binding explicitly maps Source Control to Ctrl+Shift+G.
        XCTAssertEqual(
            behavior["shortcuts"] as? [String],
            ["KeyE", "KeyF", "KeyG", "KeyV"]
        )
        XCTAssertEqual(behavior["keyCodes"] as? [Int], [69, 70, 71, 86])
        XCTAssertEqual(
            behavior["modifiers"] as? [String],
            ["KeyE:meta", "KeyF:meta", "KeyG:ctrl", "KeyV:meta"]
        )
        XCTAssertEqual(messageHandler.messages, ["reload"])
    }

    @MainActor
    func testEditorChromeReinjectsSidebarControlsWhenActionBarRerenders() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="monaco-action-bar">
                        <ul class="actions-container">
                            <li class="action-item native-panel"></li>
                        </ul>
                    </div>
                </div>
            </div>
            <div class="part statusbar">
                <div class="statusbar-item" id="status.editor.mode"
                     aria-label="Markdown">Markdown</div>
            </div>
        </div>
        """#, in: webView)
        try await Task.sleep(for: .milliseconds(300))

        // Simulate VS Code's CompositeBar clearing and rebuilding .actions-container
        // (e.g. during startup hydration or when the sash narrows the sidebar).
        _ = try await webView.evaluateJavaScript(#"""
        (() => {
            const container = document.querySelector(".actions-container");
            container.innerHTML = '<li class="action-item native-rebuilt"></li>';
        })();
        """#)
        try await Task.sleep(for: .milliseconds(100))

        let afterClear = try await webView.evaluateJavaScript(#"""
        JSON.stringify({
            files: document.querySelector(".warren-sidebar-control-files") !== null,
            search: document.querySelector(".warren-sidebar-control-search") !== null,
            git: document.querySelector(".warren-sidebar-control-git") !== null,
            previewVisible: (() => {
                const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
                return preview !== null && getComputedStyle(preview).display !== "none";
            })(),
            reload: document.querySelector(".warren-sidebar-control-reload") !== null
        });
        """#)
        let afterClearData = try XCTUnwrap((afterClear as? String)?.data(using: .utf8))
        let afterClearState = try XCTUnwrap(
            JSONSerialization.jsonObject(with: afterClearData) as? [String: Bool]
        )
        XCTAssertEqual(afterClearState["files"], true)
        XCTAssertEqual(afterClearState["search"], true)
        XCTAssertEqual(afterClearState["git"], true)
        XCTAssertEqual(afterClearState["previewVisible"], true)
        XCTAssertEqual(afterClearState["reload"], true)

        // Simulate replacing the entire sidebar header element.
        _ = try await webView.evaluateJavaScript(#"""
        (() => {
            const sidebar = document.querySelector(".part.sidebar");
            const oldHeader = sidebar.querySelector(".header-or-footer.header");
            const newHeader = document.createElement("div");
            newHeader.className = "header-or-footer header";
            newHeader.innerHTML = '<div class="monaco-action-bar"><ul class="actions-container"></ul></div>';
            oldHeader.replaceWith(newHeader);
        })();
        """#)
        try await Task.sleep(for: .milliseconds(100))

        let afterReplace = try await webView.evaluateJavaScript(#"""
        JSON.stringify({
            files: document.querySelector(".warren-sidebar-control-files") !== null,
            search: document.querySelector(".warren-sidebar-control-search") !== null,
            git: document.querySelector(".warren-sidebar-control-git") !== null,
            preview: document.querySelector(".warren-sidebar-control-markdown-preview") !== null,
            reload: document.querySelector(".warren-sidebar-control-reload") !== null
        });
        """#)
        let afterReplaceData = try XCTUnwrap((afterReplace as? String)?.data(using: .utf8))
        let afterReplaceState = try XCTUnwrap(
            JSONSerialization.jsonObject(with: afterReplaceData) as? [String: Bool]
        )
        XCTAssertEqual(afterReplaceState["files"], true)
        XCTAssertEqual(afterReplaceState["search"], true)
        XCTAssertEqual(afterReplaceState["git"], true)
        XCTAssertEqual(afterReplaceState["preview"], true)
        XCTAssertEqual(afterReplaceState["reload"], true)
    }

    /// Opt-in acceptance against the real local `code-server` binary: boots the
    /// embedded editor model against this repository and verifies the injected
    /// sidebar controls survive startup hydration and sash narrowing.
    @MainActor
    func testLiveCodeServerRendersSidebarControls() async throws {
        guard ProcessInfo.processInfo.environment["WARREN_LIVE_EDITOR_TEST"] == "1" else {
            throw XCTSkip("Set WARREN_LIVE_EDITOR_TEST=1 to verify against a live code-server")
        }
        let tempSupport = FileManager.default.temporaryDirectory
            .appendingPathComponent("warren-live-editor-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempSupport, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempSupport) }

        let repoPath = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .path
        let readmePath = URL(fileURLWithPath: repoPath).appendingPathComponent("README.md").path

        let model = WarrenEmbeddedEditorModel(supportDirectory: tempSupport)
        defer { model.stop() }
        model.openFile(workspacePath: repoPath, filePath: readmePath)

        let readyDeadline = ContinuousClock.now + .seconds(25)
        while ContinuousClock.now < readyDeadline {
            if case .ready = model.phase, model.webView(workspacePath: repoPath) != nil {
                break
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        guard case .ready = model.phase, let webView = model.webView(workspacePath: repoPath) else {
            return XCTFail("Embedded editor did not reach ready phase: \(model.phase)")
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = webView
        webView.frame = window.contentLayoutRect
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        // Wait for workbench to reveal and sash narrowing + hydration to settle.
        let revealDeadline = ContinuousClock.now + .seconds(20)
        while webView.isHidden, ContinuousClock.now < revealDeadline {
            try await Task.sleep(for: .milliseconds(200))
        }

        let controlIDs = ["files", "search", "git", "markdown-preview", "reload"]
        var raw = "{}"
        var controls: [String: [String: Any]] = [:]
        let controlsDeadline = ContinuousClock.now + .seconds(15)
        while ContinuousClock.now < controlsDeadline {
            let inspection = try await webView.evaluateJavaScript(#"""
            (() => {
                const ids = ["files", "search", "git", "markdown-preview", "reload"];
                const sidebar = document.querySelector(".part.sidebar");
                const editorEl = document.querySelector(".monaco-editor");
                const editorAttrs = editorEl
                    ? Object.fromEntries([...editorEl.attributes].map((a) => [a.name, a.value]))
                    : null;
                const statusItems = [...document.querySelectorAll(".part.statusbar .statusbar-item")].map((el) => ({
                    id: el.id,
                    aria: el.getAttribute("aria-label"),
                    text: el.textContent?.trim()
                }));
                const controls = Object.fromEntries(ids.map((id) => {
                    const el = document.querySelector(`.warren-sidebar-control-${id}`);
                    const rect = el?.getBoundingClientRect();
                    const style = el ? getComputedStyle(el) : null;
                    return [id, {
                        present: el !== null,
                        display: style?.display ?? null,
                        width: rect ? Math.round(rect.width) : 0,
                        height: rect ? Math.round(rect.height) : 0
                    }];
                }));
                return JSON.stringify({
                    sidebarWidth: sidebar ? Math.round(sidebar.getBoundingClientRect().width) : 0,
                    editorAttrs,
                    statusItems,
                    activeTab: document.querySelector(".part.editor .tab.active")?.getAttribute("aria-label")
                        ?? document.querySelector(".part.editor .tab.active")?.textContent?.trim()
                        ?? document.querySelector(".part.editor .tab")?.getAttribute("aria-label")
                        ?? null,
                    controls
                });
            })();
            """#)
            if let snapshot = inspection as? String,
               let data = snapshot.data(using: .utf8),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let parsedControls = json["controls"] as? [String: [String: Any]] {
                raw = snapshot
                controls = parsedControls
                let allVisible = controlIDs.allSatisfy { id in
                    guard let entry = parsedControls[id] else { return false }
                    return entry["present"] as? Bool == true
                        && entry["display"] as? String != "none"
                        && (entry["width"] as? Int ?? 0) > 0
                        && (entry["height"] as? Int ?? 0) > 0
                }
                if allVisible {
                    break
                }
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        for id in controlIDs {
            let entry = try XCTUnwrap(controls[id], "Missing control \(id): \(raw)")
            XCTAssertEqual(entry["present"] as? Bool, true, "\(id) should be present: \(raw)")
            XCTAssertNotEqual(entry["display"] as? String, "none", "\(id) should be visible: \(raw)")
            XCTAssertGreaterThan(entry["width"] as? Int ?? 0, 0, "\(id) should have positive width: \(raw)")
            XCTAssertGreaterThan(entry["height"] as? Int ?? 0, 0, "\(id) should have positive height: \(raw)")
        }
    }

    /// Opt-in live acceptance against the real `code-server` binary:
    /// 1. Prewarm a workspace (empty editor), then `openFile` opens a file on the
    ///    already-running web view.
    /// 2. Subsequent `openFile` calls replace the active editor with the new file.
    /// 3. `.md` files auto-open in Markdown Preview.
    /// 4. `.html` files auto-open in `warren.htmlPreview` and load relative assets.
    @MainActor
    func testLiveCodeServerOpensFilesAfterPrewarmAndAutoPreviewsMarkdownAndHTML() async throws {
        guard ProcessInfo.processInfo.environment["WARREN_LIVE_EDITOR_TEST"] == "1" else {
            throw XCTSkip("Set WARREN_LIVE_EDITOR_TEST=1 to verify against a live code-server")
        }
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("warren-live-open-\(UUID().uuidString)", isDirectory: true)
        let tempSupport = tempRoot.appendingPathComponent("EmbeddedEditor", isDirectory: true)
        let workspaceDir = tempRoot.appendingPathComponent("workspace", isDirectory: true)
        try FileManager.default.createDirectory(at: tempSupport, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: workspaceDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let firstFile = workspaceDir.appendingPathComponent("alpha.txt")
        let markdownFile = workspaceDir.appendingPathComponent("guide.md")
        let cssFile = workspaceDir.appendingPathComponent("theme.css")
        let htmlFile = workspaceDir.appendingPathComponent("demo.html")

        try "line 1\nline 2\nline 3\n".write(to: firstFile, atomically: true, encoding: .utf8)
        try "# Warren Guide\n\nHello **preview**.\n".write(to: markdownFile, atomically: true, encoding: .utf8)
        try "body { background-color: rgb(12, 34, 56); color: rgb(250, 240, 230); }\n".write(
            to: cssFile,
            atomically: true,
            encoding: .utf8
        )
        try """
        <!DOCTYPE html>
        <html>
        <head>
          <meta charset="utf-8">
          <link rel="stylesheet" href="theme.css">
        </head>
        <body><h1 id="title">Warren HTML Preview</h1></body>
        </html>
        """.write(to: htmlFile, atomically: true, encoding: .utf8)

        let model = WarrenEmbeddedEditorModel(supportDirectory: tempSupport)
        defer { model.stop() }

        // 1. Prewarm the workspace just like selecting a workspace in Desktop.
        model.prewarm(workspacePath: workspaceDir.path)

        let readyDeadline = ContinuousClock.now + .seconds(25)
        while ContinuousClock.now < readyDeadline {
            if case .ready = model.phase, model.webView(workspacePath: workspaceDir.path) != nil {
                break
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        guard case .ready = model.phase,
              let webView = model.webView(workspacePath: workspaceDir.path) else {
            return XCTFail("Embedded editor did not reach ready phase: \(model.phase)")
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = webView
        webView.frame = window.contentLayoutRect
        window.orderBack(nil)
        defer { window.orderOut(nil) }

        func waitForRevealAndSettle() async throws {
            let revealDeadline = ContinuousClock.now + .seconds(20)
            while webView.isHidden, ContinuousClock.now < revealDeadline {
                try await Task.sleep(for: .milliseconds(200))
            }
            XCTAssertFalse(webView.isHidden, "WebView should reveal after navigation")
            try await Task.sleep(for: .seconds(3))
        }

        func activeTabLabel() async throws -> String? {
            let result = try await webView.evaluateJavaScript(#"""
            document.querySelector(".part.editor .tab.active")?.getAttribute("aria-label")
                ?? document.querySelector(".part.editor .tab.active")?.textContent?.trim()
                ?? null
            """#)
            return result as? String
        }

        try await waitForRevealAndSettle()

        // 2. Open a plain text file after prewarm (reusing existing webView).
        model.openFile(workspacePath: workspaceDir.path, filePath: firstFile.path, line: 2, column: 1)
        try await waitForRevealAndSettle()
        let firstTab = try await activeTabLabel() ?? ""
        XCTAssertTrue(firstTab.contains("alpha.txt"), "Expected alpha.txt tab, got: \(firstTab)")

        // 3. Open a Markdown file and verify it auto-opens as Markdown Preview.
        model.openFile(workspacePath: workspaceDir.path, filePath: markdownFile.path)
        try await waitForRevealAndSettle()
        var mdInfo: [String: Any] = [:]
        var mdInfoRaw = "{}"
        let mdDeadline = ContinuousClock.now + .seconds(12)
        while ContinuousClock.now < mdDeadline {
            mdInfoRaw = try await webView.evaluateJavaScript(#"""
            JSON.stringify({
                activeTab: document.querySelector(".part.editor .tab.active")?.getAttribute("aria-label") ?? "",
                hasMonacoEditor: document.querySelector(".part.editor .monaco-editor") !== null,
                hasWebviewFrame: document.querySelector(".part.editor iframe.webview, iframe.webview") !== null
            })
            """#) as? String ?? "{}"
            if let parsed = try? JSONSerialization.jsonObject(with: Data(mdInfoRaw.utf8)) as? [String: Any] {
                mdInfo = parsed
                if parsed["hasWebviewFrame"] as? Bool == true {
                    break
                }
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        XCTAssertTrue(
            (mdInfo["activeTab"] as? String ?? "").contains("guide.md"),
            "Expected guide.md active tab: \(mdInfoRaw)"
        )
        XCTAssertEqual(mdInfo["hasMonacoEditor"] as? Bool, false, "Markdown should open in preview, not text editor: \(mdInfoRaw)")
        XCTAssertEqual(mdInfo["hasWebviewFrame"] as? Bool, true, "Markdown preview should mount a webview frame: \(mdInfoRaw)")

        // 4. Open an HTML file and verify warren.htmlPreview mounts its loopback preview iframe
        // and serves both the HTML document and linked relative CSS.
        model.openFile(workspacePath: workspaceDir.path, filePath: htmlFile.path)
        try await waitForRevealAndSettle()
        var htmlResult: [String: Any] = [:]
        var previewURLString: String?
        let htmlDeadline = ContinuousClock.now + .seconds(12)
        while ContinuousClock.now < htmlDeadline {
            let raw = try await webView.evaluateJavaScript(#"""
            (() => {
                const activeTab = document.querySelector(".part.editor .tab.active")?.getAttribute("aria-label") ?? "";
                const hasMonacoEditor = document.querySelector(".part.editor .monaco-editor") !== null;
                const outerFrames = [...document.querySelectorAll("iframe.webview")];
                let previewSrc = null;
                for (const outer of outerFrames) {
                    try {
                        const activeFrame = outer.contentDocument?.getElementById("active-frame");
                        const previewFrame = activeFrame?.contentDocument?.getElementById("preview");
                        if (previewFrame && previewFrame.src) {
                            previewSrc = previewFrame.src;
                            break;
                        }
                    } catch (_) {}
                }
                return JSON.stringify({
                    activeTab,
                    hasMonacoEditor,
                    outerFrameCount: outerFrames.length,
                    previewSrc
                });
            })()
            """#) as? String ?? "{}"
            if let parsed = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] {
                htmlResult = parsed
                if let src = parsed["previewSrc"] as? String, !src.isEmpty {
                    previewURLString = src
                    break
                }
            }
            try await Task.sleep(for: .milliseconds(300))
        }
        XCTAssertTrue(
            (htmlResult["activeTab"] as? String ?? "").contains("demo.html"),
            "Expected demo.html active tab: \(htmlResult)"
        )
        XCTAssertEqual(
            htmlResult["hasMonacoEditor"] as? Bool,
            false,
            "HTML should open in preview, not text editor: \(htmlResult)"
        )
        let resolvedPreviewURL = try XCTUnwrap(
            previewURLString.flatMap(URL.init(string:)),
            "HTML preview should mount a loopback preview iframe: \(htmlResult)"
        )
        XCTAssertEqual(resolvedPreviewURL.host, "127.0.0.1")
        let (htmlData, htmlResponse) = try await URLSession.shared.data(from: resolvedPreviewURL)
        XCTAssertEqual((htmlResponse as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(
            String(decoding: htmlData, as: UTF8.self).contains("Warren HTML Preview")
        )
        let cssURL = resolvedPreviewURL.deletingLastPathComponent().appendingPathComponent("theme.css")
        let (cssData, cssResponse) = try await URLSession.shared.data(from: cssURL)
        XCTAssertEqual((cssResponse as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertTrue(
            String(decoding: cssData, as: UTF8.self).contains("rgb(12, 34, 56)")
        )
    }

    @MainActor
    func testEditorChromeGitButtonUsesNativeSourceControlAction() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="composite-bar-container">
                        <div class="composite-bar">
                            <div class="monaco-action-bar">
                                <ul class="actions-container">
                                    <li class="action-item">
                                        <a class="action-label codicon codicon-source-control-view-icon"
                                           aria-label="Source Control"></a>
                                    </li>
                                </ul>
                            </div>
                        </div>
                    </div>
                </div>
                <div class="title">
                    <div class="title-actions">
                        <div class="action-item">View Actions</div>
                    </div>
                </div>
                <div class="content">
                    <div class="composite viewlet scm-viewlet">
                        <div class="pane-header">
                            <div class="actions">Changes Actions</div>
                        </div>
                        <div class="scm-provider">
                            <div class="actions">Repository Actions</div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
        <script>
            window.sourceControlClicks = 0;
            document.querySelector(
                ".codicon-source-control-view-icon"
            ).addEventListener("click", () => {
                window.sourceControlClicks += 1;
            });
        </script>
        """#, in: webView)
        // Give the injected observers a moment to mount the sidebar controls.
        try await Task.sleep(for: .milliseconds(400))

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const git = document.querySelector(
                ".warren-sidebar-control-git .action-label"
            );
            git?.click();
            const display = (selector) => getComputedStyle(
                document.querySelector(selector)
            ).display;
            return JSON.stringify({
                sourceControlClicks: window.sourceControlClicks,
                shortcutEvents: window.__warrenShortcutEvents ?? 0,
                titleActions: display(".part.sidebar > .title > .title-actions"),
                changesActions: display(
                    ".scm-viewlet .pane-header > .actions"
                ),
                providerActions: display(
                    ".scm-viewlet .scm-provider > .actions"
                )
            });
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let behavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(behavior["sourceControlClicks"] as? Int, 1)
        XCTAssertEqual(behavior["shortcutEvents"] as? Int, 0)
        XCTAssertEqual(behavior["titleActions"] as? String, "none")
        XCTAssertEqual(behavior["changesActions"] as? String, "none")
        XCTAssertEqual(behavior["providerActions"] as? String, "none")
    }

    @MainActor
    func testEditorChromeShowsMarkdownPreviewOnlyForMarkdownAndUsesEditorContext() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="monaco-action-bar">
                        <ul class="actions-container"></ul>
                    </div>
                </div>
            </div>
            <div class="monaco-editor focused" data-mode-id="markdown">
                <textarea class="inputarea"></textarea>
            </div>
        </div>
        <script>
            window.previewTargets = [];
            document.addEventListener("keydown", (event) => {
                if (event.code === "KeyV") {
                    window.previewTargets.push(event.target.className);
                }
            }, true);
        </script>
        """#, in: webView)
        try await Task.sleep(for: .milliseconds(400))

        let initial = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            preview?.click();
            return JSON.stringify({
                visible: getComputedStyle(preview.parentElement).display !== "none",
                target: window.previewTargets[0]
            });
        })();
        """#)
        let initialData = try XCTUnwrap((initial as? String)?.data(using: .utf8))
        let initialBehavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: initialData) as? [String: Any]
        )

        XCTAssertEqual(initialBehavior["visible"] as? Bool, true)
        XCTAssertEqual(initialBehavior["target"] as? String, "inputarea")

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector(".monaco-editor").setAttribute("data-mode-id", "typescript");
        """#)
        try await Task.sleep(for: .milliseconds(100))
        let nonMarkdown = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            return getComputedStyle(preview.parentElement).display !== "none";
        })();
        """#)
        XCTAssertEqual(nonMarkdown as? Bool, false)

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector(".monaco-editor").setAttribute("data-mode-id", "markdown");
        """#)
        try await Task.sleep(for: .milliseconds(100))
        let markdown = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            return getComputedStyle(preview.parentElement).display !== "none";
        })();
        """#)
        XCTAssertEqual(markdown as? Bool, true)
    }

    @MainActor
    func testEditorChromeSupportsCurrentVSCodeMarkdownEditorDOM() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="monaco-action-bar">
                        <ul class="actions-container"></ul>
                    </div>
                </div>
            </div>
            <div class="part statusbar">
                <div class="statusbar-item" id="status.editor.mode"
                     aria-label="Markdown">Markdown</div>
            </div>
            <div class="monaco-editor">
                <div class="native-edit-context" role="textbox" tabindex="0"></div>
            </div>
        </div>
        <script>
            window.previewTargets = [];
            document.addEventListener("keydown", (event) => {
                if (event.code === "KeyV") {
                    window.previewTargets.push(event.target.className);
                }
            }, true);
        </script>
        """#, in: webView)
        try await Task.sleep(for: .milliseconds(400))

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            preview?.click();
            return JSON.stringify({
                visible: getComputedStyle(preview.parentElement).display !== "none",
                target: window.previewTargets[0]
            });
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let behavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(behavior["visible"] as? Bool, true)
        XCTAssertEqual(behavior["target"] as? String, "native-edit-context")

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector("#status\\.editor\\.mode")
            .setAttribute("aria-label", "TypeScript");
        """#)
        try await Task.sleep(for: .milliseconds(100))
        let nonMarkdown = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(
                ".warren-sidebar-control-markdown-preview .action-label"
            );
            return getComputedStyle(preview.parentElement).display !== "none";
        })();
        """#)
        XCTAssertEqual(nonMarkdown as? Bool, false)
    }

    @MainActor
    func testEditorChromeDetectsMarkdownFromEditorDataURIWhenStatusModeIsAbsent() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="monaco-action-bar">
                        <ul class="actions-container"></ul>
                    </div>
                </div>
            </div>
            <div class="monaco-editor focused"
                 data-uri="vscode-remote://127.0.0.1:4000/work/README.md">
                <div class="native-edit-context" role="textbox" tabindex="0"></div>
            </div>
        </div>
        """#, in: webView)
        try await Task.sleep(for: .milliseconds(300))

        let markdownVisible = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
            return preview !== null && getComputedStyle(preview).display !== "none";
        })();
        """#)
        XCTAssertEqual(markdownVisible as? Bool, true)

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector(".monaco-editor")
            .setAttribute("data-uri", "vscode-remote://127.0.0.1:4000/work/main.swift");
        """#)
        try await Task.sleep(for: .milliseconds(100))

        let swiftVisible = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
            return preview !== null && getComputedStyle(preview).display !== "none";
        })();
        """#)
        XCTAssertEqual(swiftVisible as? Bool, false)
    }

    @MainActor
    func testEditorChromeShowsPreviewControlForHTMLAndActivePreviewTabs() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="monaco-workbench">
            <div class="part sidebar">
                <div class="header-or-footer header">
                    <div class="monaco-action-bar">
                        <ul class="actions-container"></ul>
                    </div>
                </div>
            </div>
            <div class="part editor">
                <div class="tab active" aria-label="index.html, HTML Preview">index.html</div>
            </div>
        </div>
        """#, in: webView)
        try await Task.sleep(for: .milliseconds(300))

        let htmlTabVisible = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
            return preview !== null && getComputedStyle(preview).display !== "none";
        })();
        """#)
        XCTAssertEqual(htmlTabVisible as? Bool, true)

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector(".tab.active").setAttribute("aria-label", "Preview README.md");
        """#)
        try await Task.sleep(for: .milliseconds(100))

        let mdTabVisible = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
            return preview !== null && getComputedStyle(preview).display !== "none";
        })();
        """#)
        XCTAssertEqual(mdTabVisible as? Bool, true)

        _ = try await webView.evaluateJavaScript(#"""
        document.querySelector(".tab.active").setAttribute("aria-label", "App.swift");
        """#)
        try await Task.sleep(for: .milliseconds(100))

        let swiftTabVisible = try await webView.evaluateJavaScript(#"""
        (() => {
            const preview = document.querySelector(".warren-sidebar-control-markdown-preview");
            return preview !== null && getComputedStyle(preview).display !== "none";
        })();
        """#)
        XCTAssertEqual(swiftTabVisible as? Bool, false)
    }

    @MainActor
    func testEditorChromeOpensHistoryChangesAsFilesInsteadOfDiffs() async throws {
        let configuration = WKWebViewConfiguration()
        WarrenEmbeddedEditorChrome.install(in: configuration, appearance: .dark)
        let webView = WKWebView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 200),
            configuration: configuration
        )
        let navigation = WarrenEmbeddedEditorTestNavigation()
        await navigation.load(#"""
        <div class="scm-history-view">
            <div class="history-item-change">
                <div class="monaco-list-row" id="changed-file">
                    <span class="file-label">Sources/Warren.swift</span>
                    <a class="action-label codicon codicon-go-to-file"
                       aria-label="Open File"></a>
                </div>
            </div>
        </div>
        <script>
            const row = document.getElementById("changed-file");
            const openFile = row.querySelector(".codicon-go-to-file");
            window.historyClickCount = 0;
            window.openFileClickCount = 0;
            row.addEventListener("click", (event) => {
                if (event.target === row) {
                    window.historyClickCount += 1;
                }
            });
            openFile.addEventListener("click", () => window.openFileClickCount += 1);
        </script>
        """#, in: webView)

        let result = try await webView.evaluateJavaScript(#"""
        (() => {
            const row = document.getElementById("changed-file");
            const event = new MouseEvent("click", {
                bubbles: true,
                cancelable: true,
                button: 0
            });
            const dispatched = row.dispatchEvent(event);
            return JSON.stringify({
                dispatched,
                defaultPrevented: event.defaultPrevented,
                historyClickCount: window.historyClickCount,
                openFileClickCount: window.openFileClickCount
            });
        })();
        """#)
        let data = try XCTUnwrap((result as? String)?.data(using: .utf8))
        let behavior = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )

        XCTAssertEqual(behavior["dispatched"] as? Bool, false)
        XCTAssertEqual(behavior["defaultPrevented"] as? Bool, true)
        XCTAssertEqual(behavior["historyClickCount"] as? Int, 0)
        XCTAssertEqual(behavior["openFileClickCount"] as? Int, 1)
    }

    // MARK: - Abandoned editor servers

    private static let abandonedSweepSessions = URL(
        fileURLWithPath: "/data/EmbeddedEditor/sessions"
    )

    func testAbandonedSweepEndsOnlyServersWhoseOwnerIsGone() {
        let liveServer = Self.sessionSocket("AAAA")
        let abandonedServer = Self.sessionSocket("BBBB")
        let plan = WarrenEmbeddedEditorServerReaper.plan(
            sessionsDirectory: Self.abandonedSweepSessions,
            socketNames: ["AAAA.sock", "BBBB.sock"],
            processes: [
                // A server a running Warren still owns: not ours to end.
                .init(processID: 410, parentProcessID: 400, command: "node code-server \(liveServer)"),
                // Reparented to launchd, so the Warren that started it is gone.
                .init(processID: 420, parentProcessID: 1, command: "node code-server \(abandonedServer)"),
                // An extension host of the abandoned server.
                .init(processID: 421, parentProcessID: 420, command: "node bootstrap-fork"),
                .init(processID: 1, parentProcessID: 0, command: "/sbin/launchd"),
            ]
        )

        XCTAssertEqual(plan.orphanedProcessIDs, [420])
        XCTAssertEqual(
            plan.removableSessionSockets,
            ["BBBB.sock"],
            "The socket a live server answers on must survive the sweep"
        )
    }

    func testAbandonedSweepLeavesASocketAnotherLiveServerNames() {
        // The session name is unique per launch, so a socket no surviving
        // command mentions is the only kind the sweep can drop.
        let plan = WarrenEmbeddedEditorServerReaper.plan(
            sessionsDirectory: Self.abandonedSweepSessions,
            socketNames: ["CCCC.sock", "DDDD.sock"],
            processes: [
                .init(
                    processID: 430,
                    parentProcessID: 1,
                    command: "node code-server \(Self.sessionSocket("CCCC"))"
                ),
                .init(processID: 440, parentProcessID: 400, command: "node unrelated"),
            ]
        )

        XCTAssertEqual(plan.orphanedProcessIDs, [430])
        XCTAssertEqual(plan.removableSessionSockets, ["CCCC.sock", "DDDD.sock"])
    }

    func testAbandonedSweepIgnoresProcessesOutsideTheEditorSupportDirectory() {
        let plan = WarrenEmbeddedEditorServerReaper.plan(
            sessionsDirectory: Self.abandonedSweepSessions,
            socketNames: ["EEEE.sock"],
            processes: [
                // Another user's server, reparented to launchd too.
                .init(processID: 450, parentProcessID: 1, command: "node /opt/code-server"),
                .init(
                    processID: 451,
                    parentProcessID: 1,
                    command: "node /tmp/EmbeddedEditor/other/sessions/EEEE.sock"
                ),
            ]
        )

        XCTAssertEqual(plan.orphanedProcessIDs, [])
    }

    func testAbandonedSweepRefusesADirectoryThatIsNotTheEditorsOwn() {
        let plan = WarrenEmbeddedEditorServerReaper.plan(
            sessionsDirectory: URL(fileURLWithPath: "/tmp/sessions"),
            socketNames: ["FFFF.sock"],
            processes: [
                .init(processID: 460, parentProcessID: 1, command: "node /tmp/sessions/FFFF.sock"),
            ]
        )

        XCTAssertTrue(plan.isEmpty)
    }

    func testAbandonedSweepReportsNothingWhenNoServerRespondsToTerm() {
        XCTAssertEqual(
            WarrenEmbeddedEditorServerReaper.terminateProcessGroups([], graceSeconds: 0),
            []
        )
        // pid 1 is launchd: never signalled, never reported as ended.
        XCTAssertEqual(
            WarrenEmbeddedEditorServerReaper.terminateProcessGroups([1], graceSeconds: 0),
            []
        )
    }

    func testSessionSocketNamesUseTheFileTypeNotTheExtension() throws {
        // The kernel truncates a socket path past the 104 byte `sun_path`
        // limit, so the file name of an abandoned socket usually ends mid-UUID.
        let directory = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("reap-\(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: directory) }

        let socket = directory.appendingPathComponent("00F531EF-5226-44B3-A6B8-877")
        try Self.bindUnixSocket(at: socket)
        try Data().write(to: directory.appendingPathComponent("not-a-socket.sock"))

        XCTAssertEqual(
            WarrenEmbeddedEditorServerReaper.sessionSocketNames(in: directory),
            [socket.lastPathComponent]
        )
    }

    func testEndingOwnedServersTerminatesOneThisProcessLaunched() throws {
        // A real child, so the sweep is exercised against the process table
        // rather than a hand-written listing.
        let root = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let support = root.appendingPathComponent("EmbeddedEditor", isDirectory: true)
        let sessions = support.appendingPathComponent("sessions", isDirectory: true)
        try FileManager.default.createDirectory(
            at: sessions,
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: root) }

        let socketPath = sessions.appendingPathComponent("1111.sock").path
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sh")
        // The trailing path becomes `$0` and stays in the command line the
        // sweep matches on. The no-op keeps the shell from exec'ing `sleep`,
        // which would replace its arguments with just the sleep duration.
        child.arguments = ["-c", "sleep 5; :", socketPath]
        child.standardOutput = FileHandle.nullDevice
        child.standardError = FileHandle.nullDevice
        try child.run()
        defer { if child.isRunning { child.terminate() } }
        Thread.sleep(forTimeInterval: 0.2)

        let ended = WarrenEmbeddedEditorServerReaper.endServersOwnedByCurrentProcess(
            supportDirectory: support,
            graceSeconds: 2
        )

        XCTAssertEqual(ended, [child.processIdentifier])
        child.waitUntilExit()
        XCTAssertFalse(child.isRunning)
    }

    func testEndingOwnedServersIsANoOpWithoutASupportDirectory() {
        // Nothing to read, so nothing is signalled and no process listing is
        // paid for on the way out of the app.
        XCTAssertEqual(
            WarrenEmbeddedEditorServerReaper.endServersOwnedByCurrentProcess(
                supportDirectory: URL(fileURLWithPath: "/nonexistent/EmbeddedEditor")
            ),
            []
        )
    }

    func testSessionDirectorySitsBesideTheEditorSupportDirectory() {
        let support = URL(fileURLWithPath: "/data/Warren/EmbeddedEditor")
        XCTAssertEqual(
            WarrenEmbeddedEditorLocations.sessionsDirectory(in: support).path,
            "/data/Warren/EmbeddedEditor/sessions"
        )
    }

    func testProcessListParsingKeepsTheCommandLineIntact() {
        let entries = WarrenEmbeddedEditorServerReaper.parseProcessList("""
          400     1 /opt/homebrew/bin/node --session-socket /data/EmbeddedEditor/sessions/A.sock
          401   400 /opt/homebrew/bin/node --flag value with spaces

        """)

        XCTAssertEqual(entries, [
            .init(
                processID: 400,
                parentProcessID: 1,
                command: "/opt/homebrew/bin/node --session-socket /data/EmbeddedEditor/sessions/A.sock"
            ),
            .init(
                processID: 401,
                parentProcessID: 400,
                command: "/opt/homebrew/bin/node --flag value with spaces"
            ),
        ])
    }

    private static func bindUnixSocket(at url: URL) throws {
        let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        XCTAssertGreaterThanOrEqual(descriptor, 0)
        defer { Darwin.close(descriptor) }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let path = Array(url.path.utf8)
        XCTAssertLessThan(path.count, MemoryLayout.size(ofValue: address.sun_path))
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: path)
        }
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        XCTAssertEqual(bound, 0)
    }

    private static func sessionSocket(_ name: String) -> String {
        abandonedSweepSessions.appendingPathComponent("\(name).sock").path
    }
}

@MainActor
private final class WarrenEmbeddedEditorTestMessageHandler:
    NSObject,
    WKScriptMessageHandler
{
    let expectation: XCTestExpectation
    private(set) var messages: [String] = []

    init(expectation: XCTestExpectation) {
        self.expectation = expectation
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let body = message.body as? String else { return }
        messages.append(body)
        expectation.fulfill()
    }
}

@MainActor
private final class WarrenEmbeddedEditorTestNavigation: NSObject, WKNavigationDelegate {
    private var continuation: CheckedContinuation<Void, Never>?

    func load(_ html: String, in webView: WKWebView) async {
        webView.navigationDelegate = self
        await withCheckedContinuation { continuation in
            self.continuation = continuation
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation?) {
        continuation?.resume()
        continuation = nil
    }
}
