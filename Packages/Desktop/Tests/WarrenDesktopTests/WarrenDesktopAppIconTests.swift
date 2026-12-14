import AppKit
import WarrenDesignSystem
import WarrenDomain
import XCTest
@testable import WarrenDesktop

/// The icon a pane shows is named by its Agent when there is one, by its
/// foreground process when cataloged, by a monochrome running-app glyph for
/// uncataloged active processes, and by its shell when idle.
@MainActor
final class WarrenDesktopAppIconTests: XCTestCase {
    func testToolsWithoutAMarkBorrowTheirEcosystems() {
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "npx", commandLine: "npx unknown-pkg"), .npm)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "npx", commandLine: "npx vite"), .vite)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "cargo", commandLine: "cargo test"), .rust)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "gradlew", commandLine: "./gradlew assembleDebug"), .gradle)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "pip3", commandLine: "pip3 install -e ."), .python)
    }

    func testProcessNamesAreReadFromPathsAndLoginShells() {
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "/opt/homebrew/bin/bun", commandLine: ""), .bun)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "-zsh", commandLine: ""), .zsh)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "python3.12", commandLine: ""), .python)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "clang++-18", commandLine: ""), .cplusplus)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "gcc-14", commandLine: ""), .c)
    }

    /// `npm run dev` reports `node` as its process; the command line names the
    /// tool the person actually typed.
    func testARuntimeDefersToTheLauncherOnItsCommandLine() {
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "node", commandLine: "npm run dev"), .npm)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "node", commandLine: "node server.js"), .node)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "python3", commandLine: "uv run pytest"), .uv)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "python3", commandLine: "uv run fastapi dev"), .fastapi)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "kip", commandLine: "kip"), .kip)
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "bun",
                commandLine: "/Applications/Kip.app/Contents/MacOS/bun /Applications/Kip.app/Contents/Resources/app/cli/kip-cli.js"
            ),
            .kip
        )
    }

    func testGameEnginesAndCreativeAppsAreRecognized() {
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "godot", commandLine: "godot --path ."), .godot)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "godot4", commandLine: "godot4 --headless"), .godot)
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "Godot_v4.3-stable_macos.universal",
                commandLine: "/Applications/Godot.app/Contents/MacOS/Godot --editor"
            ),
            .godot
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "UnrealEditor",
                commandLine: "\"/Applications/Unreal Engine.app/Contents/MacOS/UnrealEditor\" MyGame.uproject"
            ),
            .unreal
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "Unity",
                commandLine: "/Applications/Unity/Hub/Editor/6000.0/Unity.app/Contents/MacOS/Unity -batchmode"
            ),
            .unity
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "Blender",
                commandLine: "/Applications/Blender.app/Contents/MacOS/Blender --background"
            ),
            .blender
        )
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "ffmpeg", commandLine: "ffmpeg -i in.mp4 out.webm"), .ffmpeg)
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "OBS", commandLine: "/Applications/OBS.app/Contents/MacOS/OBS"),
            .obs
        )
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "xcodebuild", commandLine: "xcodebuild test"), .xcode)
    }

    func testXcodeDeveloperToolchainBinariesResolveByExecutableName() {
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "git",
                commandLine: "/Applications/Xcode.app/Contents/Developer/usr/bin/git log"
            ),
            .git
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "swift",
                commandLine: "/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swift test"
            ),
            .swift
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "make",
                commandLine: "/Applications/Xcode.app/Contents/Developer/usr/bin/make build"
            ),
            .make
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "xcodebuild",
                commandLine: "/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild test"
            ),
            .xcode
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(
                process: "Xcode",
                commandLine: "/Applications/Xcode.app/Contents/MacOS/Xcode"
            ),
            .xcode
        )
        XCTAssertEqual(
            WarrenDesktopProgram.runningAppDisplayName(
                process: "otool",
                commandLine: "/Applications/Xcode.app/Contents/Developer/usr/bin/otool -L /usr/bin/git"
            ),
            "otool"
        )
    }

    func testWrappersInterpreterFlagsAndSubcommandsAreUnwrapped() {
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "godot4", commandLine: "env GODOT_SILENCE=1 godot4 --path /work/game"),
            .godot
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "nginx", commandLine: "sudo -E nginx -g 'daemon off;'"),
            .nginx
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "node", commandLine: "node --max-old-space-size=4096 ./node_modules/.bin/vite --port 3000"),
            .vite
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "python3", commandLine: "python3 -u -m uvicorn main:app --reload"),
            .fastapi
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "python3", commandLine: "python3 -m jupyter lab"),
            .jupyter
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "ruby", commandLine: "bundle exec rails server"),
            .rails
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "cargo", commandLine: "cargo tauri dev"),
            .tauri
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "gh", commandLine: "gh copilot suggest"),
            .githubCopilot
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "node", commandLine: "mise exec -- bunx tsc --noEmit"),
            .typescript
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "ruff", commandLine: "uvx ruff check ."),
            .ruff
        )
    }

    func testAShellRunningKipDisplaysKipAsItsTitle() {
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "fish",
            kind: .shell,
            runtimeProcess: "kip",
            runtimeCommandLine: "kip /Applications/Kip.app/Contents/Resources/app/cli/kip-cli.js"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(session), .program(.kip))
        XCTAssertEqual(WarrenDesktopTabTitle.sessionTitle(for: session, worktreeRoot: "/work/kip").title, "Kip")

        let renamed = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "fish",
            customTitle: "My Kip",
            kind: .shell,
            runtimeProcess: "kip",
            runtimeCommandLine: "kip"
        )
        XCTAssertEqual(WarrenDesktopTabTitle.sessionTitle(for: renamed, worktreeRoot: "/work/kip").title, "My Kip")
    }

    func testUnknownProcessesHaveNoProgram() {
        XCTAssertNil(WarrenDesktopProgram.resolve(process: "my-custom-daemon", commandLine: "my-custom-daemon --serve"))
        XCTAssertNil(WarrenDesktopProgram.resolve(process: "", commandLine: ""))
    }

    func testAnAgentBindingWinsOverTheProcess() {
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "claude",
            kind: .shell,
            agentProvider: .claude,
            runtimeProcess: "node",
            runtimeCommandLine: "node /usr/local/bin/claude"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(session), .agent(.claude))
    }

    func testAShellRunningAProgramShowsTheProgram() {
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "zsh",
            runtimeProcess: "cargo",
            runtimeCommandLine: "cargo run"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(session), .program(.rust))
    }

    /// An Agent starts its own session late: until its first message, the Host
    /// has no provider to bind and reports the shell. The command line still
    /// names the CLI, so the glyph wears the Agent's mark instead of Node's.
    func testAnUnboundAgentIsNamedByItsCommandLine() {
        func session(process: String, commandLine: String) -> WarrenDesktopSession {
            WarrenDesktopSession(
                id: TerminalSessionID(),
                workspaceID: WorkspaceID(),
                title: "fish",
                runtimeProcess: process,
                runtimeCommandLine: commandLine
            )
        }
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "node",
                commandLine: "node /opt/homebrew/bin/codex --dangerously-bypass-approvals-and-sandbox"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "node",
                commandLine: "node --max-old-space-size=4096 /opt/homebrew/bin/codex"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "codex",
                commandLine: "ak --profile work codex"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "node",
                commandLine: "env ANTHROPIC_API_KEY=redacted npx @openai/codex@latest"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "codex",
                commandLine: "codex --dangerously-bypass-hook-trust"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(
                process: "node",
                commandLine: "node /usr/local/lib/node_modules/@openai/codex/bin/codex.js --version"
            )),
            .agent(.codex)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(process: "node", commandLine: "node /opt/homebrew/bin/claude")),
            .agent(.claude)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(process: "agy", commandLine: "agy")),
            .agent(.antigravity)
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolve(session(process: "trae-cli", commandLine: "trae-cli interactive")),
            .agent(.trae)
        )
    }

    /// The Agent rule stays on the Agent's own executables: an interpreter
    /// running something else keeps its program's mark.
    func testAnInterpreterRunningAnotherScriptIsStillThatProgram() {
        let session = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "zsh",
            runtimeProcess: "node",
            runtimeCommandLine: "node server.js"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(session), .program(.node))
    }

    func testEveryProgramShipsValidArtwork() throws {
        XCTAssertGreaterThanOrEqual(WarrenDesktopProgram.allCases.count, 130)
        for program in WarrenDesktopProgram.allCases where program.kubaiIcon == nil {
            let image = try XCTUnwrap(
                WarrenPresetIconCache.shared.image(named: program.resourceName, template: true),
                "Missing artwork for \(program)"
            )
            XCTAssertTrue(image.isValid, "Expected \(program.resourceName) to decode")
        }
    }

    func testKubaiBackedProgramsUseLineIconsWithoutBundledSVG() {
        let expected: [(WarrenDesktopProgram, WarrenKubaiIconName)] = [
            (.curl, .globe),
            (.htop, .activity),
            (.composer, .blocks),
            (.homebrew, .blocks),
            (.podman, .layers),
            (.raylib, .layers),
            (.flask, .code),
            (.mysql, .server),
            (.postgres, .server),
        ]
        for (program, expectedIcon) in expected {
            XCTAssertEqual(program.kubaiIcon, expectedIcon, "Expected \(program) to map to Kubai \(expectedIcon)")
            XCTAssertNil(
                WarrenDesktopAppIcon.program(program).t3ResourceName,
                "\(program) should render via Kubai line icon instead of bundled Simple Icons SVG"
            )
            XCTAssertEqual(WarrenDesktopAppIconGlyph.opticalScale(for: .program(program)), 1.0)
        }
    }

    func testShellsUseUnifiedTerminalGlyphWithoutBrandArtwork() {
        let shells: [(WarrenDesktopProgram, String)] = [
            (.zsh, "zsh"),
            (.bash, "bash"),
            (.fish, "fish"),
            (.nushell, "Nushell"),
            (.pwsh, "pwsh"),
        ]
        for (shell, expectedName) in shells {
            XCTAssertTrue(shell.isShell, "Expected \(shell) to be treated as a shell")
            XCTAssertEqual(shell.displayName, expectedName)
            XCTAssertNil(
                WarrenDesktopAppIcon.program(shell).t3ResourceName,
                "Shells should render via unified Lucide Terminal glyph, not brand SVG"
            )
        }
        XCTAssertEqual(WarrenDesktopProgram.shell(launchedAs: "pwsh"), .pwsh)
        XCTAssertEqual(WarrenDesktopProgram.resolve(process: "pwsh", commandLine: "pwsh"), .pwsh)
    }

    func testUnknownRunningAppIsDistinctFromIdleShell() {
        let runningBinary = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "fish",
            runtimeProcess: "my-custom-daemon",
            runtimeCommandLine: "my-custom-daemon --serve"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(runningBinary), .runningApp("my-custom-daemon"))

        let runningBundle = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "zsh",
            runtimeProcess: "MyGame",
            runtimeCommandLine: "/Applications/MyGame.app/Contents/MacOS/MyGame --windowed"
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(runningBundle), .runningApp("MyGame"))

        let idleShell = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "fish",
            runtimeProcess: "",
            runtimeCommandLine: ""
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolve(idleShell), .program(.fish))
    }

    func testEveryAgentWithArtworkShipsIt() throws {
        // OpenCode is drawn via Canvas (T3 two-tone geometry); all other agents use bundled SVGs.
        let kindsWithSVG: [TerminalSessionKind] = [.claude, .codex, .pi, .qoder, .antigravity, .trae]
        for kind in kindsWithSVG {
            let icon = WarrenDesktopAppIcon(kind: kind)
            let name = try XCTUnwrap(icon.t3ResourceName, "No artwork named for \(kind)")
            let image = try XCTUnwrap(
                WarrenPresetIconCache.shared.image(named: name, template: true),
                "Missing artwork for \(kind)"
            )
            XCTAssertTrue(image.isValid, "Expected \(name) to decode")
        }
        XCTAssertNil(WarrenDesktopAppIcon(kind: .opencode).t3ResourceName)
    }

    /// A brand mark drawn white/monochrome as a template and the same file drawn
    /// authored are two cache entries, so neither flips the other.
    func testTemplateAndAuthoredCopiesAreCachedApart() {
        let cache = WarrenPresetIconCache { _ in NSImage(size: NSSize(width: 12, height: 12)) }
        let tinted = cache.image(named: "preset-claude", template: true)
        let authored = cache.image(named: "preset-claude")
        XCTAssertEqual(tinted?.isTemplate, true)
        XCTAssertEqual(authored?.isTemplate, false)
        XCTAssertFalse(tinted === authored)
    }

    func testPlaywrightNxMixAndJustResolveAndShipArtwork() throws {
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "node", commandLine: "npx playwright test"),
            .playwright
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "node", commandLine: "npx nx run web:build"),
            .nx
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "beam.smp", commandLine: "mix phx.server"),
            .elixir
        )
        XCTAssertEqual(
            WarrenDesktopProgram.resolve(process: "just", commandLine: "just test"),
            .just
        )
        for program in [WarrenDesktopProgram.playwright, .nx, .elixir, .just] {
            let image = try XCTUnwrap(
                WarrenPresetIconCache.shared.image(named: program.resourceName, template: true),
                "Missing artwork for \(program)"
            )
            XCTAssertTrue(image.isValid)
        }
    }

    func testProviderStackPreservesHistoryDeduplicatesAndCapsAtThree() {
        let single = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "solo",
            kind: .claude
        )
        XCTAssertEqual(WarrenDesktopAppIcon.resolveStack(single), [.agent(.claude)])

        let switched = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "switched",
            kind: .shell,
            agentProvider: .codex,
            providerHistory: [.claude]
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolveStack(switched),
            [.agent(.claude), .agent(.codex)]
        )

        let capped = WarrenDesktopSession(
            id: TerminalSessionID(),
            workspaceID: WorkspaceID(),
            title: "capped",
            kind: .codex,
            providerHistory: [.claude, .pi, .opencode, .codex]
        )
        XCTAssertEqual(
            WarrenDesktopAppIcon.resolveStack(capped),
            [.agent(.pi), .agent(.opencode), .agent(.codex)]
        )
    }

    func testSidebarFeedItemRecedeMatchesT3Contract() {
        let workspace = Workspace(
            id: WorkspaceID(),
            projectID: ProjectID(),
            name: "main",
            path: "/tmp/warren",
            branch: "main"
        )
        func item(
            activity: AgentActivityState? = nil,
            acknowledged: AgentActivityState? = nil,
            isSelected: Bool = false
        ) -> WarrenDesktopSidebarFeedItem {
            WarrenDesktopSidebarFeedItem(
                id: UUID().uuidString,
                endpointID: "local",
                project: nil,
                workspace: workspace,
                session: WarrenDesktopSession(
                    id: TerminalSessionID(),
                    workspaceID: workspace.id,
                    title: "test",
                    kind: .codex,
                    activity: activity,
                    hasCompletedAgentTurn: activity == .ready,
                    acknowledgedActivity: acknowledged
                ),
                isSelected: isSelected,
                isMultiHost: false
            )
        }

        // Selected never recedes.
        XCTAssertFalse(item(activity: .working, isSelected: true).isReceded)
        XCTAssertFalse(item(activity: .working, isSelected: true).isWorkingReceded)

        // Working stays prominent in place in the unified live feed.
        XCTAssertFalse(item(activity: .working).isReceded)
        XCTAssertFalse(item(activity: .working).isWorkingReceded)

        // Unread completed ready stays prominent; acknowledged ready recedes.
        XCTAssertFalse(item(activity: .ready).isReceded)
        XCTAssertTrue(item(activity: .ready, acknowledged: .ready).isReceded)

        // Freshly opened agent (ready without any completed turn) stays idle and recedes.
        let freshAgent = WarrenDesktopSidebarFeedItem(
            id: "fresh",
            endpointID: "local",
            project: nil,
            workspace: workspace,
            session: WarrenDesktopSession(
                id: TerminalSessionID(),
                workspaceID: workspace.id,
                title: "Claude Code",
                kind: .claude,
                activity: .ready,
                hasCompletedAgentTurn: false
            ),
            isSelected: false,
            isMultiHost: false
        )
        XCTAssertEqual(freshAgent.statusKind, WarrenDesktopSidebarFeedItem.StatusKind.age(nil))
        XCTAssertTrue(freshAgent.isReceded)

        // Unread failed stays prominent; acknowledged failed recedes.
        XCTAssertFalse(item(activity: .failed).isReceded)
        XCTAssertTrue(item(activity: .failed, acknowledged: .failed).isReceded)

        // Idle recedes without working opacity dim.
        XCTAssertTrue(item(activity: nil).isReceded)
        XCTAssertFalse(item(activity: nil).isWorkingReceded)
    }
}
