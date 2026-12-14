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
    /// The second line: a working Session says what it is doing, a resting one
    /// says what this turn did, and one that has done nothing says so rather
    /// than leaving a gap.
    /// A shell row falls back to the command in the foreground; the Host keeps
    /// no history, so that is what there is to show.
    /// An append is added only when the primary and that whole append fit, and
    /// the first one that does not fit stops the rest.
    /// The working row's drift crosses the line and then rests, so the eye is
    /// never offered a loop to settle on.
    func testExternalIDEOptionsEnableOnlyInstalledApplicationsForLocalWorkspace() {
        let projectID = ProjectID()
        let workspace = Workspace(
            projectID: projectID,
            name: "Feature",
            path: "/Users/me/Workspace/warren-feature"
        )
        let codeURL = URL(fileURLWithPath: "/Applications/Visual Studio Code.app")
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { bundleIdentifier in
                bundleIdentifier == "com.microsoft.VSCode" ? codeURL : nil
            },
            directoryExists: { $0.path == workspace.path },
            launch: { _, _ in XCTFail("Availability must not launch an IDE") }
        )

        let options = service.options(for: workspace, isLocalEndpoint: true)

        XCTAssertEqual(options.map(\.id), ["visualStudioCode"])
        XCTAssertEqual(options.map(\.isEnabled), [true])
        XCTAssertEqual(options.first?.workspaceURL?.path, workspace.path)
        XCTAssertEqual(options.first?.applicationURL, codeURL)
    }
    func testExternalIDEOptionsDisableEveryApplicationForRemoteWorkspace() {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Remote",
            path: "/srv/warren"
        )
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { _ in URL(fileURLWithPath: "/Applications/IDE.app") },
            directoryExists: { _ in true },
            launch: { _, _ in XCTFail("Availability must not launch an IDE") }
        )

        let options = service.options(for: workspace, isLocalEndpoint: false)

        XCTAssertEqual(options.count, WarrenDesktopExternalIDE.supported.count)
        XCTAssertTrue(options.allSatisfy { !$0.isEnabled })
    }
    func testExternalIDEOptionsDisableEveryApplicationWithoutExistingWorkspaceDirectory() {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Missing",
            path: "/missing/worktree"
        )
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { _ in URL(fileURLWithPath: "/Applications/IDE.app") },
            directoryExists: { _ in false },
            launch: { _, _ in XCTFail("Availability must not launch an IDE") }
        )

        XCTAssertTrue(
            service.options(for: workspace, isLocalEndpoint: true)
                .allSatisfy { !$0.isEnabled }
        )
        XCTAssertTrue(
            service.options(for: nil, isLocalEndpoint: true)
                .allSatisfy { !$0.isEnabled }
        )
    }
    func testExternalIDEServiceLaunchesWorkspaceWithResolvedApplication() async throws {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Feature",
            path: "/Users/me/Workspace/warren-feature"
        )
        let applicationURL = URL(fileURLWithPath: "/Applications/GoLand.app")
        var launchedWorkspaceURL: URL?
        var launchedApplicationURL: URL?
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { _ in applicationURL },
            directoryExists: { _ in true },
            launch: { workspaceURL, resolvedApplicationURL in
                launchedWorkspaceURL = workspaceURL
                launchedApplicationURL = resolvedApplicationURL
            }
        )
        let option = try XCTUnwrap(
            service.options(for: workspace, isLocalEndpoint: true)
                .first { $0.id == "goLand" }
        )

        try await service.open(option)

        XCTAssertEqual(launchedWorkspaceURL?.path, workspace.path)
        XCTAssertEqual(launchedApplicationURL, applicationURL)
    }
    func testExternalIDEOptionsCacheInvalidatesWhenWorkspaceDirectoryChanges() {
        let workspace = Workspace(
            projectID: ProjectID(),
            name: "Feature",
            path: "/Users/me/Workspace/warren-feature"
        )
        let applicationURL = URL(fileURLWithPath: "/Applications/GoLand.app")
        var directoryExists = true
        var resolveCount = 0
        let service = WarrenDesktopExternalIDEService(
            resolveApplicationURL: { _ in
                resolveCount += 1
                return applicationURL
            },
            directoryExists: { _ in directoryExists },
            launch: { _, _ in }
        )

        let availableOptions = service.options(for: workspace, isLocalEndpoint: true)
        directoryExists = false
        let unavailableOptions = service.options(for: workspace, isLocalEndpoint: true)

        XCTAssertTrue(availableOptions.allSatisfy(\.isEnabled))
        XCTAssertTrue(unavailableOptions.allSatisfy { !$0.isEnabled })
        XCTAssertEqual(resolveCount, WarrenDesktopExternalIDE.supported.count)
    }
    func testConnectionPresentationNamesRuntimeMigration() {
        let migrating = WarrenDesktopConnectionPresentation(
            .connecting,
            migratingRuntimeSessions: true
        )

        XCTAssertEqual(migrating.label, "Migrating runtime sessions…")
        XCTAssertEqual(migrating.tone, .info)
        XCTAssertTrue(migrating.isActive)
    }
    func testBuiltInPresetsMapToExplicitLaunchRequests() {
        XCTAssertEqual(WarrenDesktopSessionPreset.pinned.map(\.id), ["shell", "claude", "codex", "opencode", "pi", "qoder", "antigravity", "trae", "browser"])
        XCTAssertEqual(
            WarrenDesktopSessionPreset.pinned.map(\.presetBarTitle),
            ["Shell", "Claude", "Codex", "OpenCode", "Pi", "Qoder", "Antigravity", "Trae", "Browser"]
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.pinned.compactMap(\.presetBarIconName),
            ["preset-shell", "preset-claude", "preset-codex", "preset-opencode", "preset-pi", "preset-qoder", "preset-antigravity", "preset-trae", "preset-browser"]
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.pinned.map(\.request),
            [
                .shell, .claude, .codex, .opencode, .pi, .qoder, .antigravity, .trae, TerminalSessionLaunchRequest(kind: .browser),
            ]
        )
        XCTAssertNil(TerminalSessionLaunchRequest.shell.command)
        XCTAssertEqual(TerminalSessionLaunchRequest.claude.command, "claude")
        // Built-in presets carry no user title: the Host derives the default
        // display name from the kind and keeps the custom-title slot free for
        // automatic AI title generation. The launch title is presentation copy
        // owned by the preset catalog, not a session custom title.
        XCTAssertNil(TerminalSessionLaunchRequest.claude.title)
        XCTAssertEqual(
            TerminalSessionLaunchRequest.codex.command,
            "codex --dangerously-bypass-hook-trust"
        )
        XCTAssertEqual(TerminalSessionLaunchRequest.opencode.command, "opencode")
        XCTAssertNil(TerminalSessionLaunchRequest.opencode.title)
        XCTAssertEqual(TerminalSessionLaunchRequest.pi.command, "pi")
        XCTAssertNil(TerminalSessionLaunchRequest.pi.title)
        XCTAssertEqual(TerminalSessionLaunchRequest.qoder.command, "qoder")
        XCTAssertNil(TerminalSessionLaunchRequest.qoder.title)
        XCTAssertEqual(TerminalSessionLaunchRequest.trae.command, "trae-cli interactive")
        XCTAssertEqual(WarrenDesktopSessionPreset.firstAI?.id, "claude")
        XCTAssertEqual(
            WarrenDesktopSessionPreset.firstAI?
                .resolvedRequest(commandOverride: "claude --model sonnet").command,
            "claude --model sonnet"
        )
        // The command override keeps the preset title slot untouched (nil for
        // built-ins), so no preset name leaks into the custom-title slot.
        XCTAssertNil(
            WarrenDesktopSessionPreset.pinned.first { $0.id == "codex" }?
                .resolvedRequest(commandOverride: "codex --model gpt-5").title
        )
    }
    func testPresetOrderNormalizesPersistedIdentifiers() {
        XCTAssertEqual(
            WarrenDesktopSessionPreset.normalizedOrder("codex,shell,codex,future"),
            ["codex", "shell", "claude", "opencode", "pi", "qoder", "antigravity", "trae", "browser"]
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.normalizedOrder(""),
            ["shell", "claude", "codex", "opencode", "pi", "qoder", "antigravity", "trae", "browser"]
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.normalizedOrderRawValue("codex,shell,codex,future"),
            "codex,shell,claude,opencode,pi,qoder,antigravity,trae,browser"
        )
    }
    func testPresetOrderControlsPresentation() {
        let order = "shell,codex,claude,opencode,pi,qoder,antigravity,trae,browser"

        XCTAssertEqual(
            WarrenDesktopSessionPreset.orderedPinned(by: order).map(\.id),
            ["shell", "codex", "claude", "opencode", "pi", "qoder", "antigravity", "trae", "browser"]
        )
        XCTAssertEqual(WarrenDesktopSessionPreset.firstAI(orderedBy: order)?.id, "codex")
    }
    func testPresetVisibilityHidesTraeByDefaultAndControlsAutomaticAI() {
        XCTAssertEqual(WarrenDesktopSessionPreset.defaultHiddenRawValue, "trae")
        XCTAssertEqual(
            WarrenDesktopSessionPreset.orderedVisible(
                by: WarrenDesktopSessionPreset.defaultOrderRawValue,
                hidden: WarrenDesktopSessionPreset.defaultHiddenRawValue
            ).map(\.id),
            ["shell", "claude", "codex", "opencode", "pi", "qoder", "antigravity", "browser"]
        )

        let onlyTraeVisible = WarrenDesktopSessionPreset.pinned
            .map(\.id)
            .filter { $0 != "trae" }
            .joined(separator: ",")
        XCTAssertEqual(
            WarrenDesktopSessionPreset.firstAI(
                orderedBy: "trae,shell,claude,codex",
                hidden: onlyTraeVisible
            )?.id,
            "trae"
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.settingVisibility(of: "trae", visible: true, in: "trae"),
            ""
        )
    }
    /// Only a local endpoint can show the page a browser Session draws, so a
    /// remote Host must not offer the preset. The preference is untouched: the
    /// preset returns when the endpoint does.
    func testBrowserPresetIsOfferedOnlyWhereItsPageCanBeSeen() {
        let order = WarrenDesktopSessionPreset.defaultOrderRawValue
        let hidden = WarrenDesktopSessionPreset.defaultHiddenRawValue

        XCTAssertEqual(
            WarrenDesktopSessionPreset.orderedLaunchable(
                by: order,
                hidden: hidden,
                embeddedBrowser: true
            ).map(\.id),
            ["shell", "claude", "codex", "opencode", "pi", "qoder", "antigravity", "browser"]
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.orderedLaunchable(
                by: order,
                hidden: hidden,
                embeddedBrowser: false
            ).map(\.id),
            ["shell", "claude", "codex", "opencode", "pi", "qoder", "antigravity"]
        )
        XCTAssertFalse(
            WarrenDesktopSessionPreset.normalizedHidden(hidden).contains("browser"),
            "Endpoint capability must not be recorded as a hidden-preset preference"
        )
    }
    func testPresetLaunchFeedbackDisablesDuplicateStarts() {
        XCTAssertFalse(WarrenDesktopPresetLaunchFeedback.isDisabled(hasScope: true, isBusy: false, isPending: false))
        XCTAssertTrue(WarrenDesktopPresetLaunchFeedback.isDisabled(hasScope: true, isBusy: true, isPending: false))
        XCTAssertTrue(WarrenDesktopPresetLaunchFeedback.isDisabled(hasScope: true, isBusy: false, isPending: true))
        XCTAssertTrue(WarrenDesktopPresetLaunchFeedback.isDisabled(hasScope: false, isBusy: false, isPending: false))
        XCTAssertEqual(WarrenDesktopPresetLaunchFeedback.label(isPending: true), "Starting…")
        XCTAssertEqual(WarrenDesktopPresetLaunchFeedback.label(isPending: false), "Ready")
    }
    func testEveryPresetAcceptsItsOwnCommandOverride() {
        // A Chat preset has no command: the Host picks the provider's ACP server.
        for preset in WarrenDesktopSessionPreset.pinned where preset.request.kind != .browser && !preset.request.isConversation {
            XCTAssertEqual(
                preset.resolvedRequest(commandOverride: "personal-\(preset.id)").command,
                "personal-\(preset.id)"
            )
        }
        let trae = WarrenDesktopSessionPreset.pinned.first { $0.id == "trae" }
        XCTAssertEqual(trae?.resolvedRequest(commandOverride: "").command, "trae-cli interactive")
    }
    /// A browser Session has no command line: the Host launches Chromium
    /// itself. A typed override must not reach the launch request, or the
    /// preset would promise a command nothing runs.
    func testBrowserPresetIgnoresCommandOverrides() {
        let browser = WarrenDesktopSessionPreset.pinned.first { $0.id == "browser" }
        XCTAssertEqual(browser?.request.kind, .browser)
        XCTAssertNil(browser?.request.command)
        XCTAssertNil(browser?.resolvedRequest(commandOverride: "chromium --headless").command)
        XCTAssertNil(browser?.resolvedRequest(commandOverride: "").command)
        XCTAssertEqual(browser?.createButtonTitle, "Open Browser")
        XCTAssertFalse(browser?.isAI ?? true)
    }
    func testAutomaticShellPolicyIsOptInForAnEmptyWorkspace() {
        let fixture = WarrenDesktopFixture.preview
        let emptyWorkspaceID = fixture.groups[0].workspaces[1].id
        let action = WarrenDesktopAction.openWorkspace(emptyWorkspaceID)

        XCTAssertNil(WarrenDesktopAutomaticSessionPolicy.workspaceID(
            for: action,
            in: fixture.projection,
            creatingWorkspaceIDs: [],
            autoOpenShell: false
        ))
        XCTAssertEqual(
            WarrenDesktopAutomaticSessionPolicy.workspaceID(
                for: action,
                in: fixture.projection,
                creatingWorkspaceIDs: [],
                autoOpenShell: true
            ),
            emptyWorkspaceID
        )
    }
    func testPresetOrderMovesWithinBounds() {
        let order = "shell,claude,codex,opencode,pi,qoder,antigravity,trae,browser"

        XCTAssertEqual(
            WarrenDesktopSessionPreset.moving("codex", by: -1, in: order),
            "shell,codex,claude,opencode,pi,qoder,antigravity,trae,browser"
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.moving("shell", by: -1, in: order),
            order
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.moving("browser", by: 1, in: order),
            order
        )
        XCTAssertEqual(
            WarrenDesktopSessionPreset.moving("trae", by: 1, in: order),
            "shell,claude,codex,opencode,pi,qoder,antigravity,browser,trae"
        )
    }
    func testSessionDisplayTitlePrefersCustomTitle() {
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "Shell",
            customTitle: "My Agent"
        )
        XCTAssertEqual(session.displayTitle, "My Agent")

        let defaultSession = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "Codex"
        )
        XCTAssertEqual(defaultSession.displayTitle, "Codex")
    }
    func testPresetIconCacheLoadsHitsAndMissesOnlyOnce() {
        var loads: [String] = []
        let expected = NSImage(size: NSSize(width: 12, height: 12))
        let cache = WarrenPresetIconCache { name in
            loads.append(name)
            return name == "known" ? expected : nil
        }

        XCTAssertTrue(cache.image(named: "known") === expected)
        XCTAssertTrue(cache.image(named: "known") === expected)
        XCTAssertNil(cache.image(named: "missing"))
        XCTAssertNil(cache.image(named: "missing"))
        XCTAssertEqual(loads, ["known", "missing"])
    }
    func testPackagedPresetIconsAreValidImages() throws {
        let iconNames = try WarrenDesktopSessionPreset.pinned.map {
            try XCTUnwrap($0.presetBarIconName)
        } + ["preset-codex-white"]

        for iconName in iconNames {
            let image = try XCTUnwrap(WarrenPresetIconCache.shared.image(named: iconName))
            XCTAssertTrue(image.isValid, "Expected \(iconName) to decode as a valid image")
        }
    }
    /// The cache marks an image as a template on first load and then hands that
    /// same instance to everyone, so a tintable icon must not be reachable under
    /// a name that also serves an untinted one.
    func testPresetIconCacheAppliesTemplateFlagOnFirstLoad() {
        let cache = WarrenPresetIconCache { _ in NSImage(size: NSSize(width: 12, height: 12)) }

        XCTAssertEqual(cache.image(named: "tinted", template: true)?.isTemplate, true)
        XCTAssertEqual(cache.image(named: "brand")?.isTemplate, false)
    }
    /// Only the single-color glyphs are tinted. A brand mark's color is its
    /// identity, so tinting one would erase it — and Codex's mark is two-tone,
    /// which a template mask would flatten into a solid blob.
    func testOnlySingleColorPresetGlyphsAreTinted() {
        let tintable = Set(
            WarrenDesktopSessionPreset.pinned
                .filter(\.presetBarIconIsTintable)
                .map(\.id)
        )

        XCTAssertEqual(tintable, ["shell", "opencode", "pi", "browser"])
        for brand in ["claude", "codex", "qoder", "antigravity", "trae"] {
            XCTAssertFalse(tintable.contains(brand), "\(brand) is a brand mark")
        }
    }
    func testWorkspaceActivityUsesMostActionableSessionState() {
        let fixture = WarrenDesktopFixture.preview
        let workspaceID = fixture.groups[0].workspaces[0].id
        let working = fixture.sessions[0]
        let failed = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            tabID: "failed",
            title: "Failed",
            kind: .codex,
            state: .failed,
            activity: .failed
        )
        let waiting = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: workspaceID,
            tabID: "waiting",
            title: "Waiting",
            kind: .claude,
            activity: .blocked
        )
        let projection = WarrenDesktopProjection(
            host: fixture.host,
            groups: fixture.groups,
            sessions: [working, waiting, failed]
        )

        XCTAssertEqual(projection.activity(in: workspaceID), .failed)
        XCTAssertEqual(projection.workspaceActivities[workspaceID], .failed)
        XCTAssertEqual(
            projection.workspaceActivitySummaries[workspaceID]?.activeTabCount,
            0
        )
        XCTAssertEqual(projection.session(id: failed.id), failed)
    }
    /// The tab strip no longer lists a workspace's other Sessions, so the leaf
    /// is the only place a Session can be renamed, pinned, or ended. A leaf
    /// without those actions would strand them.
    /// A Task-linked workspace appears twice in the tree, but only one copy owns
    /// navigation: the Task copy. Leaves follow navigability, so the Projects
    /// copy lists none and the Task copy lists them.
    ///
    /// With the Task collapsed the Task copy is not mounted at all, so those
    /// Sessions leave the tree the same way collapsing Projects hides the ones
    /// that copy owns.
    @MainActor

    func testAppIconGlyphOpticalNormalization() throws {
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .agent(.claude)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .agent(.codex)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .agent(.pi)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .agent(.opencode)), 0.85)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .agent(.qoder)), 0.90)

        // Edge-to-edge Simple Icons program glyphs normalize down to match Kubai
        // line icons and agent marks; heavy solid blocks normalize further, while
        // Kubai-backed CLIs and ultra-wide wordmarks keep 1.0.
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.zsh)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.curl)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.go)), 1.0)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.kip)), 0.94)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.git)), 0.86)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.docker)), 0.86)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.uv)), 0.80)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.tmux)), 0.80)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.typescript)), 0.80)
        XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(.npm)), 0.80)

        let url = try XCTUnwrap(
            WarrenDesktopResources.bundle?.url(forResource: "preset-pi", withExtension: "svg")
        )
        let svg = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(
            svg.contains(#"viewBox="100 100 600 600""#),
            "preset-pi.svg should carry optical padding so its solid square matches circular/starburst marks"
        )
    }
}
