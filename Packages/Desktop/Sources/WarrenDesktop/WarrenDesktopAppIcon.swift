import AppKit
import SwiftUI
import WarrenDesignSystem
import WarrenDomain

/// What a Session's icon shows.
///
/// An Agent is named by the Session's presented kind, because the Host binds
/// the provider even when it was started inside a shell. A shell that runs an
/// Agent CLI the Host has not bound yet is named by that CLI, so an Agent that
/// has not started a thread still wears its own mark. Anything else is named by
/// the foreground process the Host probes, so `bun run dev` shows Bun, `godot`
/// shows Godot, and an uncataloged running binary wears the monochrome T3
/// running-app glyph (never falling back to macOS native icons).
///
/// Agent marks are T3 Code / LobeHub's (MIT); program marks are Simple Icons' (CC0).
enum WarrenDesktopAppIcon: Hashable, Sendable {
    case agent(TerminalSessionKind)
    case program(WarrenDesktopProgram)
    case browser
    case runningApp(String)

    init(kind: TerminalSessionKind) {
        switch kind {
        case .browser: self = .browser
        case .shell, .custom: self = .program(.zsh)
        case .claude, .codex, .opencode, .pi, .qoder, .antigravity, .trae: self = .agent(kind)
        }
    }

    /// The name a pane header leads with.
    var displayName: String {
        switch self {
        case .agent(let kind): kind.displayName
        case .program(let program): program.displayName
        case .browser: "Browser"
        case .runningApp(let name): name
        }
    }

    static func resolve(_ session: WarrenDesktopSession) -> Self {
        switch session.presentedKind {
        case .browser:
            return .browser
        case .claude, .codex, .opencode, .pi, .qoder, .antigravity, .trae:
            return .agent(session.presentedKind)
        case .shell, .custom:
            // An Agent CLI starts its own session late: Codex reports a thread
            // only once its first message is sent, and until then the Host has
            // no provider to bind and sees a shell running an interpreter. The
            // command line already names the CLI the person launched, so that
            // is what the glyph draws.
            if let kind = agentKind(
                process: session.runtimeProcess,
                commandLine: session.runtimeCommandLine
            ) {
                return .agent(kind)
            }
            if let program = WarrenDesktopProgram.resolve(
                process: session.runtimeProcess,
                commandLine: session.runtimeCommandLine
            ) {
                return .program(program)
            }
            // Distinguish an active uncataloged foreground process from an idle shell.
            if let runningName = WarrenDesktopProgram.runningAppDisplayName(
                process: session.runtimeProcess,
                commandLine: session.runtimeCommandLine
            ) {
                return .runningApp(runningName)
            }
            // Idle shell with no foreground command falls back to the shell it launched as.
            return .program(WarrenDesktopProgram.shell(launchedAs: session.title))
        }
    }

    /// Resolves the T3-style chronological provider icon stack (historical
    /// agent providers + current icon, deduplicated, current last, max 3).
    static func resolveStack(_ session: WarrenDesktopSession) -> [Self] {
        let current = resolve(session)
        var stack: [Self] = []
        for prior in session.providerHistory {
            let icon = Self(kind: prior)
            guard case .agent = icon, icon != current, !stack.contains(icon) else { continue }
            stack.append(icon)
        }
        // If the session launched as one agent kind and later bound a different
        // agent provider, keep the launched agent in the history stack too.
        let launched = Self(kind: session.kind)
        if case .agent = launched, launched != current, !stack.contains(launched) {
            stack.append(launched)
        }
        stack.append(current)
        if stack.count > 3 {
            return Array(stack.suffix(3))
        }
        return stack
    }

    /// The Agent a foreground command line names, for a Session the Host has not
    /// bound a provider to.
    ///
    /// Several Agents are installed behind wrappers (`env`, `ak`, `npx`) or an
    /// interpreter (`node --max-old-space-size=4096 /opt/homebrew/bin/codex`),
    /// so we peel wrappers and interpreter flags before checking candidates.
    static func agentKind(process: String, commandLine: String) -> TerminalSessionKind? {
        let tokens = WarrenDesktopProgram.stripWrappers(
            WarrenDesktopProgram.tokenizeCommandLine(commandLine)
        )
        var candidates: [String] = []

        if let first = tokens.first {
            let name = WarrenDesktopProgram.executableName(first)
            candidates.append(name)

            if WarrenDesktopProgram.packageRunnerNames.contains(name) {
                if let target = WarrenDesktopProgram.firstNonFlagArgument(
                    in: tokens,
                    from: 1,
                    valueFlags: WarrenDesktopProgram.packageRunnerValueFlags
                ) {
                    candidates.append(packageExecutableName(target))
                }
            } else if WarrenDesktopProgram.isInterpreter(name) {
                if let script = WarrenDesktopProgram.firstInterpreterTarget(
                    interpreter: name,
                    tokens: tokens
                ) {
                    candidates.append(cliName(script))
                }
            }
        }

        let procName = WarrenDesktopProgram.executableName(process)
        if !procName.isEmpty {
            candidates.append(procName)
        }

        for candidate in candidates where !candidate.isEmpty {
            if let kind = agentExecutables[candidate] { return kind }
        }
        return nil
    }

    /// The executable each Agent ships, including the names its CLI also answers
    /// to. Everything else keeps its program's mark.
    private static let agentExecutables: [String: TerminalSessionKind] = [
        "claude": .claude,
        "claude-code": .claude,
        "codex": .codex,
        "opencode": .opencode,
        "pi": .pi,
        "qoder": .qoder,
        "agy": .antigravity,
        "antigravity": .antigravity,
        "trae-cli": .trae,
        "trae": .trae,
    ]

    /// The name an interpreter launcher runs, without common script extensions.
    private static func cliName(_ raw: String) -> String {
        let name = WarrenDesktopProgram.executableName(raw)
        for suffix in [".js", ".mjs", ".cjs", ".ts", ".py", ".sh"] where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    /// Normalizes a package specifier passed to `npx`/`bunx`/`pnpx`, e.g.
    /// `@openai/codex@latest` -> `codex`, `@anthropic-ai/claude-code` -> `claude-code`.
    private static func packageExecutableName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = s.lastIndex(of: "/") {
            s = String(s[s.index(after: slash)...])
        }
        if let at = s.firstIndex(of: "@"), at > s.startIndex {
            s = String(s[..<at])
        }
        return cliName(s)
    }

    /// The T3 monochrome/accent artwork in the Desktop bundle's resources, or nil
    /// when rendered via Canvas/Kubai (`opencode`, `browser`, `runningApp`, shells,
    /// and Kubai-backed CLI programs).
    var t3ResourceName: String? {
        switch self {
        case .program(let program):
            program.kubaiIcon != nil ? nil : program.resourceName
        case .browser, .runningApp:
            nil
        case .agent(let kind):
            switch kind {
            case .claude: "preset-claude"
            case .codex: "provider-openai"
            case .pi: "preset-pi"
            case .trae: "provider-trae"
            case .antigravity: "provider-antigravity"
            case .qoder: "provider-qoder"
            case .opencode, .shell, .custom, .browser: nil
            }
        }
    }

    /// Legacy alias kept for tests and callers inspecting resource names.
    var resourceName: String? { t3ResourceName }

    /// Solid square tile fill used by display badges (top split bar, tabs,
    /// pane headers, command palette, presets, and settings).
    var tileColor: Color {
        switch self {
        case .program(let program):
            program.tileColor
        case .browser:
            Color(warrenHex: 0x2E6FD9)
        case .runningApp:
            Color(warrenHex: 0x3A3D45)
        case .agent(let kind):
            switch kind {
            case .claude: Color(warrenHex: 0xD97757)
            case .codex: Color(warrenHex: 0x5B6CF0)
            case .pi: Color(warrenHex: 0x2F2B28)
            case .opencode: Color(warrenHex: 0x232020)
            case .antigravity: Color(warrenHex: 0x3B6FB6)
            case .trae: Color(warrenHex: 0x1B9C85)
            case .qoder: Color(warrenHex: 0x2A2D36)
            case .shell, .custom: Color(warrenHex: 0x2C2F36)
            case .browser: Color(warrenHex: 0x2E6FD9)
            }
        }
    }
}

/// Unified T3 Code-style raw vector glyph used directly in the sidebar feed
/// stack, and rendered in crisp white inside `WarrenDesktopSessionKindBadge`'s
/// solid-color square tile (`onSolidTile: true`).
struct WarrenDesktopAppIconGlyph: View {
    let icon: WarrenDesktopAppIcon
    var size: CGFloat = 14
    var onSolidTile: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    /// Optical size factor inside the nominal `size × size` glyph box so dense
    /// rectangular/solid silhouettes and edge-to-edge Simple Icons (`0..24`)
    /// match the perceived weight of Kubai line icons (`2.75..21.25`) and
    /// circular/starburst agent marks (`preset-pi.svg` carries its optical
    /// margin directly in its `viewBox`).
    static func opticalScale(for icon: WarrenDesktopAppIcon) -> CGFloat {
        switch icon {
        case .agent(.opencode): 0.85
        case .agent(.qoder): 0.90
        case .program(let program): program.opticalScale
        default: 1.0
        }
    }

    var body: some View {
        let monochrome: Color = onSolidTile
            ? .white
            : (colorScheme == .dark ? Color(warrenHex: 0xF5F5_F5) : Color(warrenHex: 0x0F0F_0F))
        let glyphSize = size * Self.opticalScale(for: icon)
        let strokeWidth: CGFloat = onSolidTile ? max(1.35, glyphSize * 0.11) : 1.5

        switch icon {
        case .agent(.opencode):
            // T3 Code `openCodeClient` two-tone mark (viewBox 0 0 32 40).
            Canvas { context, canvasSize in
                let scale = min(canvasSize.width / 32.0, canvasSize.height / 40.0)
                let dx = (canvasSize.width - 32.0 * scale) / 2.0
                let dy = (canvasSize.height - 40.0 * scale) / 2.0
                let t = CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)

                let innerColor: Color = onSolidTile
                    ? Color.white.opacity(0.38)
                    : (colorScheme == .dark ? Color(warrenHex: 0x4B46_46) : Color(warrenHex: 0xCFCE_CD))
                let outerColor: Color = onSolidTile
                    ? .white
                    : (colorScheme == .dark ? Color(warrenHex: 0xF1EC_EC) : Color(warrenHex: 0x211E_1E))

                let inner = Path(CGRect(x: 8, y: 16, width: 16, height: 16))
                var outer = Path()
                outer.addRect(CGRect(x: 0, y: 0, width: 32, height: 40))
                outer.addRect(CGRect(x: 8, y: 8, width: 16, height: 24))
                context.fill(inner.applying(t), with: .color(innerColor))
                context.fill(outer.applying(t), with: .color(outerColor), style: FillStyle(eoFill: true))
            }
            .frame(width: glyphSize, height: glyphSize)
            .frame(width: size, height: size)
            .accessibilityHidden(true)

        case .agent(let kind):
            let tint = onSolidTile ? Color.white : agentTint(for: kind, monochrome: monochrome)
            if let resource = icon.t3ResourceName,
               let image = WarrenPresetIconCache.shared.image(named: resource, template: true)
            {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(tint)
                    .frame(width: glyphSize, height: glyphSize)
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                WarrenDesktopLucideGlyph(kind: .terminal, size: glyphSize, lineWidth: strokeWidth)
                    .foregroundStyle(monochrome)
                    .frame(width: size, height: size)
            }

        case .browser:
            WarrenDesktopLucideGlyph(kind: .globe, size: size, lineWidth: strokeWidth)
                .foregroundStyle(monochrome)

        case .runningApp:
            WarrenDesktopLucideGlyph(kind: .appWindow, size: size, lineWidth: strokeWidth)
                .foregroundStyle(monochrome)

        case .program(let program):
            if let kubai = program.kubaiIcon {
                WarrenKubaiIcon(kubai, size: size, lineWidth: strokeWidth)
                    .foregroundStyle(monochrome)
            } else if let image = WarrenPresetIconCache.shared.image(named: program.resourceName, template: true) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(monochrome)
                    .frame(width: glyphSize, height: glyphSize)
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                WarrenDesktopLucideGlyph(kind: .terminal, size: size, lineWidth: strokeWidth)
                    .foregroundStyle(monochrome)
            }
        }
    }

    private func agentTint(for kind: TerminalSessionKind, monochrome: Color) -> Color {
        switch kind {
        case .claude: Color(warrenHex: 0xD97757)
        case .antigravity: Color(warrenHex: 0x5B87BF)
        default: monochrome
        }
    }
}

/// Programs Warren has monochrome Simple Icons (CC0) vector artwork for.
enum WarrenDesktopProgram: String, CaseIterable, Hashable, Sendable {
    // JS / TS runtimes & package managers
    case node, bun, deno, npm, pnpm, yarn
    // Core languages & runtimes
    case go, rust, gradle, kotlin, swift, python, uv, ruby
    // Core tools, VCS, editors & shells
    case docker, make, git, neovim, vim, kip
    case zsh, bash, fish, pwsh
    // Core databases
    case postgres, redis

    // AI & LLM CLIs (beyond Warren's built-in agents)
    case gemini, ollama, huggingface, githubCopilot, warp

    // Game engines & creative / native desktop tools
    case godot, unity, unreal, bevy, raylib, blender, ffmpeg, obs, xcode, android, androidStudio

    // JS / TS frameworks, bundlers, cross-platform & testing
    case vite, vitest, jest, cypress, playwright, nextjs, nuxt, astro, svelte, remix
    case webpack, esbuild, turborepo, nx, storybook
    case electron, tauri, flutter, dart, expo, react, angular, vue
    case tailwind, typescript, biome, eslint, prettier

    // Additional languages, compilers, frameworks & build tools
    case java, maven, c, cplusplus, cmake, bazel, zig, elixir, erlang
    case php, composer, dotnet, scala, lua, haskell, ocaml, r, julia, perl
    case nix, poetry, ruff, jupyter, django, fastapi, flask, rails, homebrew, task, just

    // Additional databases & data tools
    case mysql, sqlite, mongodb, clickhouse, duckdb, prisma, drizzle, supabase
    case kafka, elasticsearch, graphql

    // Cloud, containers, infra & networking
    case podman, kubernetes, helm, terraform, opentofu, ansible
    case nginx, caddy, cloudflare, aws, gcp, vercel, flyio, tailscale, ngrok
    case curl, github, gitlab

    // Additional editors, multiplexers, terminals, TUI & shells
    case helix, emacs, vscode, zed, sublime, tmux, starship, nushell, wezterm, alacritty, htop

    /// Shells render as a unified Kubai `terminal` monochrome glyph (matching
    /// T3 Code's `TerminalIcon`) instead of distinct shell brand marks, while
    /// keeping the shell's name in text labels.
    var isShell: Bool {
        switch self {
        case .zsh, .bash, .fish, .nushell, .pwsh: true
        default: false
        }
    }

    /// Crisp Kubai line icon for shells and for CLI/infra tools whose Simple
    /// Icons artwork is broken in CoreSVG (`composer`) or turns noisy/illegible
    /// at 14–16pt (`curl`, `htop`, `podman`, `homebrew`, `flask`, `raylib`,
    /// `mysql`, `postgres`).
    var kubaiIcon: WarrenKubaiIconName? {
        if isShell {
            return .terminal
        }
        switch self {
        case .curl: return .globe
        case .htop: return .activity
        case .composer, .homebrew: return .blocks
        case .podman, .raylib: return .layers
        case .flask: return .code
        case .mysql, .postgres: return .server
        default: return nil
        }
    }

    /// Optical scale inside the nominal `size × size` glyph slot.
    ///
    /// - Kubai-backed programs already carry ~2.75/24 optical margin (`1.0`).
    /// - Ultra-wide/narrow marks (`height <= 50%` or `width <= 50%`) stay at
    ///   `1.0` so wordmarks like `Go` / `.NET` / `ngrok` stay readable.
    /// - `kip` carries partial viewBox padding (`0.94`).
    /// - Dense full-bleed solid squares/circles (`ink >= 0.60`) shrink to `0.80`.
    /// - Standard edge-to-edge Simple Icons (`0..24`) shrink to `0.86` so they
    ///   sit level with Kubai `terminal` and agent marks.
    var opticalScale: CGFloat {
        if kubaiIcon != nil {
            return 1.0
        }
        switch self {
        case .go, .dotnet, .ngrok, .cloudflare, .mongodb:
            return 1.0
        case .kip:
            return 0.94
        case .uv, .tmux, .ruff, .typescript, .swift, .yarn, .kotlin, .npm,
             .ansible, .nextjs, .ffmpeg, .pnpm, .fastapi, .python, .starship,
             .ocaml, .ruby, .godot, .duckdb, .esbuild, .bazel, .huggingface,
             .sqlite, .xcode, .bun, .webpack:
            return 0.80
        default:
            return 0.86
        }
    }

    /// Solid square tile fill for display icons. Shells use a unified deep
    /// graphite tile so they read cleanly beside colorful agent & tool badges.
    var tileColor: Color {
        if isShell {
            return Color(warrenHex: 0x2C2F36)
        }
        switch self {
        case .node: return Color(warrenHex: 0x4E8E3E)
        case .bun, .deno, .rust, .kip, .nextjs, .vercel: return Color(warrenHex: 0x242220)
        case .npm: return Color(warrenHex: 0xC53534)
        case .pnpm: return Color(warrenHex: 0xE58518)
        case .yarn: return Color(warrenHex: 0x2A85B0)
        case .go: return Color(warrenHex: 0x009EC7)
        case .gradle: return Color(warrenHex: 0x1B4D5C)
        case .kotlin: return Color(warrenHex: 0x7F52FF)
        case .swift: return Color(warrenHex: 0xE84D35)
        case .python, .jupyter: return Color(warrenHex: 0x346E9E)
        case .uv: return Color(warrenHex: 0xB84CE0)
        case .ruby, .rails: return Color(warrenHex: 0xC4302B)
        case .docker, .kubernetes, .helm: return Color(warrenHex: 0x1D8AE0)
        case .make, .cmake, .bazel: return Color(warrenHex: 0x6D28D9)
        case .git: return Color(warrenHex: 0xE6392B)
        case .neovim: return Color(warrenHex: 0x4E943B)
        case .vim: return Color(warrenHex: 0x018A2E)
        case .postgres: return Color(warrenHex: 0x3B60CE)
        case .redis: return Color(warrenHex: 0xDC382C)
        case .typescript: return Color(warrenHex: 0x3178C6)
        case .react, .flutter, .tailwind: return Color(warrenHex: 0x0EA5E9)
        case .vue, .nuxt, .supabase, .mongodb: return Color(warrenHex: 0x2F9E66)
        case .svelte, .astro, .cloudflare: return Color(warrenHex: 0xE85D2A)
        case .vite, .vitest, .elixir, .terraform, .graphql: return Color(warrenHex: 0x7C4DFF)
        case .vscode, .xcode: return Color(warrenHex: 0x2574D9)
        case .godot: return Color(warrenHex: 0x478CBF)
        case .gemini: return Color(warrenHex: 0x4285F4)
        default: return Color(warrenHex: 0x2E323B)
        }
    }

    // MARK: - Resolution Pipeline

    /// Maps a foreground process + command line to its cataloged program.
    ///
    /// Pipeline order:
    /// 1. Tokenize command line (shell quote-aware) and peel wrappers (`env`,
    ///    `sudo`, `nohup`, `ak`, `mise exec --`, etc.).
    /// 2. Inspect launcher / subcommands (`npx vite`, `uv run fastapi`,
    ///    `bundle exec rails`, `cargo tauri`, `gh copilot`, etc.).
    /// 3. For interpreters (`node`, `bun`, `deno`, `python*`, `ruby*`, `php*`),
    ///    skip interpreter flags (and handle `python -m <module>`) to refine to
    ///    the actual framework / CLI script being executed.
    /// 4. Match exact executables, macOS `.app` bundle names, and normalized
    ///    version/variant stems (`godot4`, `Godot_v4.3-stable`, `python3.12`,
    ///    `clang++-18`, etc.).
    static func resolve(process: String, commandLine: String) -> Self? {
        let rawTokens = tokenizeCommandLine(commandLine)
        let tokens = stripWrappers(rawTokens)
        let processProgram = matchToken(process)

        if let first = tokens.first {
            let launcherName = executableName(first)

            // 1. Package runners: `npx vite`, `bunx tsc`, `pnpx turbo`, `uvx ruff`
            if packageRunnerNames.contains(launcherName) {
                if let target = firstNonFlagArgument(
                    in: tokens,
                    from: 1,
                    valueFlags: packageRunnerValueFlags
                ),
                   let targetProgram = matchPackageSpec(target)
                {
                    return targetProgram
                }
                if let runnerProgram = matchToken(first) {
                    return runnerProgram
                }
            }

            // 2. Ecosystem subcommand launchers (`uv run`, `poetry run`, `bundle exec`,
            //    `npm exec`, `pnpm exec`, `yarn dlx`, `cargo tauri`, `gh copilot`)
            if let refined = resolveSubcommandLauncher(tokens: tokens, launcherName: launcherName) {
                return refined
            }

            // 3. Interpreter invocation with flags or script/module target
            if isInterpreter(launcherName) {
                if let target = firstInterpreterTarget(interpreter: launcherName, tokens: tokens),
                   let targetProgram = matchToken(target)
                {
                    return targetProgram
                }
            }

            // 4. Launcher itself (beats generic runtime process like `node` for `npm run dev`
            //    or `python3` for `uv run pytest`, and handles wrapped commands like `env godot`)
            if let launcherProgram = matchToken(first) {
                if let proc = processProgram,
                   !isInterpreter(executableName(process)),
                   launcherProgram == .npm || launcherProgram == .pnpm || launcherProgram == .yarn || launcherProgram == .make,
                   proc != launcherProgram
                {
                    return proc
                }
                return launcherProgram
            }
        }

        // 5. Fallback to process name itself (and if process is an interpreter whose
        //    command line started with something uncataloged, inspect script target)
        if let proc = processProgram {
            if isInterpreter(executableName(process)), !tokens.isEmpty {
                if let target = firstInterpreterTarget(interpreter: executableName(process), tokens: tokens),
                   let refined = matchToken(target)
                {
                    return refined
                }
            }
            return proc
        }

        return nil
    }

    /// Clean display name for an uncataloged non-shell foreground process, or nil
    /// when the session is idle (no foreground process or only a shell).
    static func runningAppDisplayName(process: String, commandLine: String) -> String? {
        let tokens = stripWrappers(tokenizeCommandLine(commandLine))
        if let first = tokens.first {
            if let bundle = rawAppBundleName(from: first), !bundle.isEmpty {
                return bundle
            }
            let exec = rawExecutableBaseName(first)
            if !exec.isEmpty, !shellNames.contains(exec.lowercased()) {
                return exec
            }
        }
        if let bundle = rawAppBundleName(from: process), !bundle.isEmpty {
            return bundle
        }
        let proc = rawExecutableBaseName(process)
        if !proc.isEmpty, !shellNames.contains(proc.lowercased()) {
            return proc
        }
        return nil
    }

    private static let shellNames: Set<String> = [
        "zsh", "bash", "sh", "dash", "ash", "ksh", "csh", "tcsh", "fish", "nu", "nushell", "pwsh", "powershell",
    ]

    // MARK: - Subcommand & Interpreter Helpers

    private static func resolveSubcommandLauncher(tokens: [String], launcherName: String) -> Self? {
        guard tokens.count >= 2 else { return nil }
        let sub = tokens[1].lowercased()

        switch launcherName {
        case "uv":
            if sub == "run" || sub == "tool" {
                let start = (sub == "tool" && tokens.count > 2 && tokens[2].lowercased() == "run") ? 3 : 2
                if let target = firstNonFlagArgument(in: tokens, from: start, valueFlags: ["-p", "--python", "--with", "--from", "--directory", "--project"]),
                   let targetProgram = matchToken(target),
                   targetProgram != .python, targetProgram != .uv
                {
                    return targetProgram
                }
            }
            return .uv

        case "poetry":
            if sub == "run",
               let target = firstNonFlagArgument(in: tokens, from: 2, valueFlags: []),
               let targetProgram = matchToken(target),
               targetProgram != .python, targetProgram != .poetry
            {
                return targetProgram
            }
            return .poetry

        case "bundle", "bundler":
            if sub == "exec",
               let target = firstNonFlagArgument(in: tokens, from: 2, valueFlags: []),
               let targetProgram = matchToken(target)
            {
                return targetProgram
            }
            return .ruby

        case "npm", "pnpm", "yarn":
            if sub == "exec" || sub == "dlx" || sub == "x" {
                if let target = firstNonFlagArgument(in: tokens, from: 2, valueFlags: ["-p", "--package", "-c"]),
                   let targetProgram = matchPackageSpec(target)
                {
                    return targetProgram
                }
            }
            return nil

        case "cargo":
            if sub == "tauri" { return .tauri }
            if sub == "leptos" || sub == "nextest" { return .rust }
            return nil

        case "gh":
            if sub == "copilot" { return .githubCopilot }
            return nil

        case "php":
            if sub == "artisan" || sub.hasSuffix("/artisan") { return .php }
            return nil

        default:
            return nil
        }
    }

    static func firstInterpreterTarget(interpreter: String, tokens: [String]) -> String? {
        guard tokens.count > 1 else { return nil }
        let isPython = interpreter.hasPrefix("python")
        let isJava = interpreter == "java"

        var i = 1
        while i < tokens.count {
            let tok = tokens[i]
            if tok == "--" {
                return i + 1 < tokens.count ? tokens[i + 1] : nil
            }
            if isPython && tok == "-m" {
                guard i + 1 < tokens.count else { return nil }
                let mod = tokens[i + 1]
                return mod.split(separator: ".").first.map(String.init) ?? mod
            }
            if isJava && tok == "-jar" {
                return i + 1 < tokens.count ? tokens[i + 1] : nil
            }
            if tok.hasPrefix("-") {
                if interpreterValueFlags.contains(tok) {
                    i += 2
                } else {
                    i += 1
                }
                continue
            }
            return tok
        }
        return nil
    }

    private static let interpreterValueFlags: Set<String> = [
        "-r", "--require", "--import", "--loader", "--conditions", "-C",
        "-e", "--eval", "-p", "--print", "-c", "--config",
        "-X", "-W", "-Q",
        "-cp", "-classpath", "--class-path", "-p", "--module-path",
        "-I", "-d",
    ]

    static let packageRunnerNames: Set<String> = ["npx", "pnpx", "bunx", "uvx"]

    static let packageRunnerValueFlags: Set<String> = [
        "-p", "--package", "--from", "--with", "--python", "-c", "--call",
    ]

    static func firstNonFlagArgument(
        in tokens: [String],
        from startIndex: Int,
        valueFlags: Set<String>
    ) -> String? {
        var i = startIndex
        while i < tokens.count {
            let tok = tokens[i]
            if tok == "--" {
                return i + 1 < tokens.count ? tokens[i + 1] : nil
            }
            if tok.hasPrefix("-") {
                if valueFlags.contains(tok) {
                    i += 2
                } else {
                    i += 1
                }
                continue
            }
            return tok
        }
        return nil
    }

    // MARK: - Wrapper Stripping & Shell-Aware Tokenization

    /// Splits a command line into tokens while honoring single quotes, double
    /// quotes, and backslash escapes (so paths like `"/Applications/Unreal Engine.app/..."`
    /// stay intact).
    static func tokenizeCommandLine(_ commandLine: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var quote: Character? = nil
        var escaping = false

        for ch in commandLine {
            if escaping {
                current.append(ch)
                escaping = false
                continue
            }
            if ch == "\\" && quote != "'" {
                escaping = true
                continue
            }
            if let q = quote {
                if ch == q {
                    quote = nil
                } else {
                    current.append(ch)
                }
                continue
            }
            if ch == "'" || ch == "\"" {
                quote = ch
                continue
            }
            if ch.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current.removeAll(keepingCapacity: true)
                }
            } else {
                current.append(ch)
            }
        }
        if !current.isEmpty {
            tokens.append(current)
        }
        return tokens
    }

    /// Peels leading shell wrappers (`env`, `sudo`, `nohup`, `time`, `caffeinate`,
    /// `ak`, `mise exec --`, `asdf exec`, `direnv exec`, etc.) so the real app
    /// token surfaces at index 0.
    static func stripWrappers(_ tokens: [String]) -> [String] {
        var idx = 0
        var guardIterations = 0

        while idx < tokens.count && guardIterations < 8 {
            guardIterations += 1
            let raw = tokens[idx]

            // Leading inline env assignment: `FOO=bar godot`
            if isEnvAssignment(raw) {
                idx += 1
                continue
            }

            let name = executableName(raw)
            switch name {
            case "env":
                idx += 1
                while idx < tokens.count {
                    let tok = tokens[idx]
                    if tok == "--" { idx += 1; break }
                    if tok == "-u" || tok == "-C" || tok == "-S" { idx += 2; continue }
                    if tok.hasPrefix("-") || isEnvAssignment(tok) { idx += 1; continue }
                    break
                }

            case "sudo":
                idx += 1
                while idx < tokens.count {
                    let tok = tokens[idx]
                    if tok == "--" { idx += 1; break }
                    if tok == "-u" || tok == "-g" || tok == "-C" || tok == "-p" { idx += 2; continue }
                    if tok.hasPrefix("-") || isEnvAssignment(tok) { idx += 1; continue }
                    break
                }

            case "nohup", "time", "exec", "command", "builtin":
                idx += 1
                while idx < tokens.count && tokens[idx].hasPrefix("-") {
                    if tokens[idx] == "--" { idx += 1; break }
                    idx += 1
                }

            case "caffeinate":
                idx += 1
                while idx < tokens.count && tokens[idx].hasPrefix("-") {
                    let tok = tokens[idx]
                    if tok == "-t" || tok == "-w" { idx += 2; continue }
                    idx += 1
                }

            case "nice", "ionice", "stdbuf":
                idx += 1
                while idx < tokens.count && tokens[idx].hasPrefix("-") {
                    let tok = tokens[idx]
                    if tok == "-n" || tok == "-c" || tok == "-i" || tok == "-o" || tok == "-e" {
                        idx += 2
                    } else {
                        idx += 1
                    }
                }

            case "timeout", "gtimeout":
                idx += 1
                while idx < tokens.count && tokens[idx].hasPrefix("-") {
                    let tok = tokens[idx]
                    if tok == "-k" || tok == "-s" { idx += 2 } else { idx += 1 }
                }
                // Skip duration argument
                if idx < tokens.count { idx += 1 }

            case "watch", "watchexec", "entr":
                idx += 1
                while idx < tokens.count {
                    let tok = tokens[idx]
                    if tok == "--" { idx += 1; break }
                    if tok.hasPrefix("-") {
                        if ["-n", "-e", "-w", "-f", "-i", "--exts", "--watch", "--ignore"].contains(tok) {
                            idx += 2
                        } else {
                            idx += 1
                        }
                        continue
                    }
                    break
                }

            case "ak":
                // `ak codex`, `ak --profile work claude`, `ak run claude`
                idx += 1
                while idx < tokens.count {
                    let tok = tokens[idx]
                    if tok == "--" { idx += 1; break }
                    if tok.hasPrefix("-") {
                        if ["-p", "--profile", "-m", "--model", "-c", "--config"].contains(tok) {
                            idx += 2
                        } else {
                            idx += 1
                        }
                        continue
                    }
                    if tok == "run" || tok == "exec" {
                        idx += 1
                    }
                    break
                }

            case "mise":
                // `mise exec -- <cmd>` / `mise x -- <cmd>`
                if idx + 1 < tokens.count && (tokens[idx + 1] == "exec" || tokens[idx + 1] == "x") {
                    idx += 2
                    while idx < tokens.count {
                        if tokens[idx] == "--" { idx += 1; break }
                        idx += 1
                    }
                } else {
                    return Array(tokens[idx...])
                }

            case "asdf":
                if idx + 1 < tokens.count && tokens[idx + 1] == "exec" {
                    idx += 2
                } else {
                    return Array(tokens[idx...])
                }

            case "direnv":
                if idx + 2 < tokens.count && tokens[idx + 1] == "exec" {
                    idx += 3
                } else {
                    return Array(tokens[idx...])
                }

            default:
                return Array(tokens[idx...])
            }
        }

        return idx < tokens.count ? Array(tokens[idx...]) : []
    }

    private static func isEnvAssignment(_ token: String) -> Bool {
        guard let eq = token.firstIndex(of: "="), eq > token.startIndex else { return false }
        let key = token[..<eq]
        guard let first = key.first, first.isLetter || first == "_" else { return false }
        return key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    // MARK: - Matching & Normalization

    private static func matchPackageSpec(_ raw: String) -> Self? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let slash = s.lastIndex(of: "/") {
            s = String(s[s.index(after: slash)...])
        }
        if let at = s.firstIndex(of: "@"), at > s.startIndex {
            s = String(s[..<at])
        }
        return matchToken(s)
    }

    private static func matchToken(_ raw: String) -> Self? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // 1. Check macOS `.app` bundle name if present (e.g. `/Applications/Godot.app/Contents/MacOS/Godot`)
        if let bundle = rawAppBundleName(from: trimmed)?.lowercased() {
            if let hit = lookupNormalized(bundle) { return hit }
        }

        // 2. Check executable basename (with script-extension stripping and version/variant normalization)
        let exec = executableName(trimmed)
        if let hit = lookupNormalized(exec) { return hit }

        return nil
    }

    private static func lookupNormalized(_ rawName: String) -> Self? {
        let name = stripScriptExtension(rawName)
        if let exact = byExecutable[name] { return exact }

        // Normalize spaces / underscores to hyphens as an alternate lookup
        let compact = name.replacingOccurrences(of: " ", with: "")
        if compact != name, let hit = byExecutable[compact] { return hit }

        // Versioned / suffixed binary stems (e.g. `godot4`, `godot_v4.3-stable_macos.universal`,
        // `godot-mono`, `python3.12`, `ruby3.3`, `php8.3`, `clang++-18`, `gcc-14`, `lua5.4`)
        if name.hasPrefix("godot") { return .godot }
        if name.hasPrefix("python") { return .python }
        if name.hasPrefix("unrealeditor") || name.hasPrefix("ue4editor") || name.hasPrefix("ue5editor") || name.hasPrefix("unrealengine") {
            return .unreal
        }
        if name.hasPrefix("unity") { return .unity }
        if name.hasPrefix("blender") { return .blender }
        if name.hasPrefix("clang++") || name.hasPrefix("g++") { return .cplusplus }
        if name.hasPrefix("clang") || name.hasPrefix("gcc") { return .c }
        if name.hasPrefix("ruby") { return .ruby }
        if name.hasPrefix("php") && (name.count == 3 || name.dropFirst(3).first?.isNumber == true || name.hasPrefix("php-")) {
            return .php
        }
        if name.hasPrefix("lua") && (name.count == 3 || name.dropFirst(3).first?.isNumber == true || name.hasPrefix("luajit")) {
            return .lua
        }
        if name.hasPrefix("psql") || name.hasPrefix("postgres") { return .postgres }
        if name.hasPrefix("node") && name.dropFirst(4).allSatisfy(\.isNumber) && name.count > 4 {
            return .node
        }
        if name.hasPrefix("perl") && name.dropFirst(4).allSatisfy({ $0.isNumber || $0 == "." }) {
            return .perl
        }

        // Strip trailing `-<digits/version>` (e.g. `cmake-3.28`, `zig-0.13`, `ffmpeg-7`)
        if let dash = name.lastIndex(of: "-"), dash > name.startIndex {
            let suffix = name[name.index(after: dash)...]
            if suffix.first?.isNumber == true {
                let stem = String(name[..<dash])
                if let hit = byExecutable[stem] { return hit }
            }
        }

        return nil
    }

    private static func stripScriptExtension(_ name: String) -> String {
        for suffix in [".js", ".mjs", ".cjs", ".ts", ".py", ".rb", ".sh", ".exe"] where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    private static func rawAppBundleName(from path: String) -> String? {
        guard path.contains(".app") else { return nil }
        let components = path.split(separator: "/")
        for (index, component) in components.enumerated() {
            if component.lowercased().hasSuffix(".app") {
                // Standalone developer CLIs shipped inside Xcode.app/Contents/Developer/
                // (e.g. `git`, `swift`, `clang`, `make`, `python3`) should resolve by
                // their own executable name rather than being attributed to Xcode.
                if index + 2 < components.count,
                   components[index + 1].lowercased() == "contents",
                   components[index + 2].lowercased() == "developer"
                {
                    continue
                }
                return String(component.dropLast(4))
            }
        }
        return nil
    }

    private static func rawExecutableBaseName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let last = trimmed.split(separator: "/").last.map(String.init) ?? trimmed
        return last.hasPrefix("-") ? String(last.dropFirst()) : last
    }

    /// The shell a Session runs, read from its launch title; zsh, the macOS
    /// default, when the title names no shell.
    static func shell(launchedAs title: String) -> Self {
        switch executableName(title.split(separator: " ").first.map(String.init) ?? "") {
        case "bash", "sh", "dash": .bash
        case "fish": .fish
        case "nu", "nushell": .nushell
        case "pwsh", "powershell": .pwsh
        default: .zsh
        }
    }

    static func executableName(_ raw: String) -> String {
        rawExecutableBaseName(raw).lowercased()
    }

    /// The interpreters an Agent CLI or framework script may be launched through.
    static let interpreterNames: Set<String> = [
        "node", "bun", "deno", "python", "python3", "ruby", "php", "java",
    ]

    static func isInterpreter(_ name: String) -> Bool {
        if interpreterNames.contains(name) { return true }
        if name.hasPrefix("python") { return true }
        if name.hasPrefix("ruby") && name.dropFirst(4).allSatisfy({ $0.isNumber || $0 == "." }) { return true }
        if name.hasPrefix("node") && name.dropFirst(4).allSatisfy(\.isNumber) { return true }
        return false
    }

    // MARK: - Executable Lookup Table

    private static let byExecutable: [String: Self] = [
        // JS / TS runtimes & package managers
        "node": .node, "nodejs": .node, "tsx": .node, "ts-node": .node, "nodemon": .node,
        "bun": .bun, "bunx": .bun,
        "deno": .deno,
        "npm": .npm, "npx": .npm, "npm-cli": .npm,
        "pnpm": .pnpm, "pnpx": .pnpm,
        "yarn": .yarn, "yarnpkg": .yarn,

        // Core languages & runtimes
        "go": .go, "gopls": .go, "air": .go, "dlv": .go, "golangci-lint": .go,
        "cargo": .rust, "rustc": .rust, "rustup": .rust, "rust-analyzer": .rust, "clippy": .rust,
        "gradle": .gradle, "gradlew": .gradle,
        "kotlin": .kotlin, "kotlinc": .kotlin,
        "swift": .swift, "swift-build": .swift, "swift-test": .swift, "swiftc": .swift, "sourcekit-lsp": .swift,
        "python": .python, "python3": .python, "pip": .python, "pip3": .python,
        "pytest": .python, "ipython": .python, "mypy": .python, "black": .python, "flake8": .python,
        "uv": .uv, "uvx": .uv,
        "ruby": .ruby, "irb": .ruby, "bundle": .ruby, "bundler": .ruby, "rake": .ruby, "gem": .ruby,

        // Core tools, VCS, editors & shells
        "docker": .docker, "docker-compose": .docker, "docker-buildx": .docker, "colima": .docker,
        "make": .make, "gmake": .make,
        "git": .git, "lazygit": .git, "tig": .git, "gitui": .git, "delta": .git,
        "nvim": .neovim, "neovim": .neovim,
        "vim": .vim, "vi": .vim, "gvim": .vim, "mvim": .vim,
        "kip": .kip, "kip-cli": .kip,
        "zsh": .zsh,
        "bash": .bash, "sh": .bash, "dash": .bash,
        "fish": .fish,
        "pwsh": .pwsh, "powershell": .pwsh,
        "psql": .postgres, "postgres": .postgres, "postgresql": .postgres, "pg_dump": .postgres, "pg_restore": .postgres,
        "redis-cli": .redis, "redis-server": .redis, "redis-benchmark": .redis,

        // AI & LLM CLIs
        "gemini": .gemini, "gemini-cli": .gemini,
        "ollama": .ollama,
        "huggingface-cli": .huggingface, "hf": .huggingface,
        "github-copilot-cli": .githubCopilot, "copilot": .githubCopilot,
        "warp": .warp,

        // Game engines & creative / native desktop tools
        "godot": .godot, "godot4": .godot, "godot3": .godot, "godot-mono": .godot, "godot_server": .godot, "godotengine": .godot,
        "unity": .unity, "unity-editor": .unity, "unityhub": .unity,
        "unreal": .unreal, "unrealeditor": .unreal, "ue4editor": .unreal, "ue5editor": .unreal, "unrealengine": .unreal,
        "bevy": .bevy,
        "raylib": .raylib,
        "blender": .blender,
        "ffmpeg": .ffmpeg, "ffprobe": .ffmpeg, "ffplay": .ffmpeg,
        "obs": .obs, "obs-studio": .obs, "obsstudio": .obs,
        "xcode": .xcode, "xcodebuild": .xcode, "xcrun": .xcode, "simctl": .xcode, "xcode-select": .xcode,
        "adb": .android, "fastboot": .android, "emulator": .android, "sdkmanager": .android, "avdmanager": .android,
        "studio": .androidStudio, "androidstudio": .androidStudio, "android-studio": .androidStudio,

        // JS / TS frameworks, bundlers, cross-platform & testing
        "vite": .vite,
        "vitest": .vitest,
        "jest": .jest,
        "cypress": .cypress,
        "playwright": .playwright,
        "next": .nextjs, "nextjs": .nextjs,
        "nuxt": .nuxt, "nuxi": .nuxt,
        "astro": .astro,
        "svelte-kit": .svelte, "svelte-check": .svelte, "svelte": .svelte,
        "remix": .remix,
        "webpack": .webpack, "webpack-dev-server": .webpack,
        "esbuild": .esbuild,
        "turbo": .turborepo, "turborepo": .turborepo,
        "nx": .nx,
        "storybook": .storybook, "start-storybook": .storybook, "build-storybook": .storybook,
        "electron": .electron, "electron-forge": .electron, "electron-builder": .electron,
        "tauri": .tauri, "cargo-tauri": .tauri,
        "flutter": .flutter,
        "dart": .dart, "pub": .dart,
        "expo": .expo, "eas": .expo,
        "react-native": .react, "metro": .react,
        "ng": .angular, "angular": .angular,
        "vue": .vue, "vue-cli-service": .vue,
        "tailwindcss": .tailwind, "tailwind": .tailwind,
        "tsc": .typescript, "tsserver": .typescript, "typescript": .typescript,
        "biome": .biome,
        "eslint": .eslint,
        "prettier": .prettier,

        // Additional languages, compilers, frameworks & build tools
        "java": .java, "javac": .java, "jshell": .java, "jar": .java, "jdb": .java,
        "mvn": .maven, "mvnw": .maven, "maven": .maven,
        "cc": .c, "gcc": .c, "clang": .c, "lldb": .c, "gdb": .c, "clangd": .c,
        "c++": .cplusplus, "g++": .cplusplus, "clang++": .cplusplus,
        "cmake": .cmake, "ctest": .cmake, "cpack": .cmake,
        "bazel": .bazel, "bazelisk": .bazel,
        "zig": .zig, "zls": .zig,
        "elixir": .elixir, "iex": .elixir, "mix": .elixir, "elixirc": .elixir,
        "erl": .erlang, "erlc": .erlang, "rebar3": .erlang,
        "php": .php, "php-fpm": .php, "artisan": .php,
        "composer": .composer,
        "dotnet": .dotnet, "msbuild": .dotnet,
        "scala": .scala, "scalac": .scala, "sbt": .scala, "scala-cli": .scala,
        "lua": .lua, "luajit": .lua, "luarocks": .lua,
        "ghc": .haskell, "ghci": .haskell, "cabal": .haskell, "stack": .haskell, "runhaskell": .haskell,
        "ocaml": .ocaml, "dune": .ocaml, "opam": .ocaml, "utop": .ocaml,
        "r": .r, "rscript": .r,
        "julia": .julia,
        "perl": .perl, "cpan": .perl, "cpanm": .perl,
        "nix": .nix, "nix-shell": .nix, "nix-build": .nix, "nix-develop": .nix, "nixos-rebuild": .nix,
        "poetry": .poetry,
        "ruff": .ruff,
        "jupyter": .jupyter, "jupyter-lab": .jupyter, "jupyter-notebook": .jupyter, "jupyter-console": .jupyter,
        "django-admin": .django, "django": .django,
        "fastapi": .fastapi, "uvicorn": .fastapi,
        "flask": .flask,
        "rails": .rails,
        "brew": .homebrew, "homebrew": .homebrew,
        "task": .task, "go-task": .task,
        "just": .just,

        // Additional databases & data tools
        "mysql": .mysql, "mysqld": .mysql, "mariadb": .mysql, "mycli": .mysql,
        "sqlite": .sqlite, "sqlite3": .sqlite, "libsql": .sqlite, "turso": .sqlite,
        "mongod": .mongodb, "mongosh": .mongodb, "mongo": .mongodb,
        "clickhouse": .clickhouse, "clickhouse-client": .clickhouse, "clickhouse-server": .clickhouse, "clickhouse-local": .clickhouse,
        "duckdb": .duckdb,
        "prisma": .prisma,
        "drizzle-kit": .drizzle, "drizzle": .drizzle,
        "supabase": .supabase,
        "kafka": .kafka, "kcat": .kafka, "kafkacat": .kafka, "kafka-console-consumer": .kafka, "kafka-console-producer": .kafka,
        "elasticsearch": .elasticsearch,
        "graphql": .graphql, "gql": .graphql,

        // Cloud, containers, infra & networking
        "podman": .podman, "podman-compose": .podman,
        "kubectl": .kubernetes, "k9s": .kubernetes, "kubectx": .kubernetes, "kubens": .kubernetes, "minikube": .kubernetes, "kind": .kubernetes, "k3s": .kubernetes,
        "helm": .helm,
        "terraform": .terraform,
        "tofu": .opentofu, "opentofu": .opentofu,
        "ansible": .ansible, "ansible-playbook": .ansible, "ansible-galaxy": .ansible,
        "nginx": .nginx,
        "caddy": .caddy,
        "wrangler": .cloudflare, "cloudflared": .cloudflare,
        "aws": .aws, "sam": .aws, "cdk": .aws,
        "gcloud": .gcp, "gsutil": .gcp, "bq": .gcp,
        "vercel": .vercel, "vc": .vercel,
        "fly": .flyio, "flyctl": .flyio,
        "tailscale": .tailscale, "tailscaled": .tailscale,
        "ngrok": .ngrok,
        "curl": .curl,
        "gh": .github,
        "glab": .gitlab,

        // Additional editors, multiplexers, terminals, TUI & shells
        "hx": .helix, "helix": .helix,
        "emacs": .emacs, "emacsclient": .emacs,
        "code": .vscode, "code-insiders": .vscode, "codium": .vscode, "vscodium": .vscode, "visualstudiocode": .vscode,
        "zed": .zed,
        "subl": .sublime, "sublime_text": .sublime, "sublimetext": .sublime,
        "tmux": .tmux,
        "starship": .starship,
        "nu": .nushell, "nushell": .nushell,
        "wezterm": .wezterm,
        "alacritty": .alacritty,
        "htop": .htop, "btop": .htop, "top": .htop,
    ]

    // MARK: - Artwork & Display Names

    var resourceName: String {
        switch self {
        case .node: "program-nodedotjs"
        case .bun: "program-bun"
        case .deno: "program-deno"
        case .npm: "program-npm"
        case .pnpm: "program-pnpm"
        case .yarn: "program-yarn"
        case .go: "program-go"
        case .rust: "program-rust"
        case .gradle: "program-gradle"
        case .kotlin: "program-kotlin"
        case .swift: "program-swift"
        case .python: "program-python"
        case .uv: "program-uv"
        case .ruby: "program-ruby"
        case .docker: "program-docker"
        case .make: "program-make"
        case .git: "program-git"
        case .neovim: "program-neovim"
        case .vim: "program-vim"
        case .kip: "program-kip"
        case .zsh: "program-zsh"
        case .bash: "program-gnubash"
        case .fish: "program-fishshell"
        case .pwsh: "program-pwsh"
        case .postgres: "program-postgresql"
        case .redis: "program-redis"
        case .gemini: "program-googlegemini"
        case .ollama: "program-ollama"
        case .huggingface: "program-huggingface"
        case .githubCopilot: "program-githubcopilot"
        case .warp: "program-warp"
        case .godot: "program-godotengine"
        case .unity: "program-unity"
        case .unreal: "program-unrealengine"
        case .bevy: "program-bevy"
        case .raylib: "program-raylib"
        case .blender: "program-blender"
        case .ffmpeg: "program-ffmpeg"
        case .obs: "program-obsstudio"
        case .xcode: "program-xcode"
        case .android: "program-android"
        case .androidStudio: "program-androidstudio"
        case .vite: "program-vite"
        case .vitest: "program-vitest"
        case .jest: "program-jest"
        case .cypress: "program-cypress"
        case .playwright: "program-playwright"
        case .nextjs: "program-nextdotjs"
        case .nuxt: "program-nuxt"
        case .astro: "program-astro"
        case .svelte: "program-svelte"
        case .remix: "program-remix"
        case .webpack: "program-webpack"
        case .esbuild: "program-esbuild"
        case .turborepo: "program-turborepo"
        case .nx: "program-nx"
        case .storybook: "program-storybook"
        case .electron: "program-electron"
        case .tauri: "program-tauri"
        case .flutter: "program-flutter"
        case .dart: "program-dart"
        case .expo: "program-expo"
        case .react: "program-react"
        case .angular: "program-angular"
        case .vue: "program-vuedotjs"
        case .tailwind: "program-tailwindcss"
        case .typescript: "program-typescript"
        case .biome: "program-biome"
        case .eslint: "program-eslint"
        case .prettier: "program-prettier"
        case .java: "program-openjdk"
        case .maven: "program-apachemaven"
        case .c: "program-c"
        case .cplusplus: "program-cplusplus"
        case .cmake: "program-cmake"
        case .bazel: "program-bazel"
        case .zig: "program-zig"
        case .elixir: "program-elixir"
        case .erlang: "program-erlang"
        case .php: "program-php"
        case .composer: "program-composer"
        case .dotnet: "program-dotnet"
        case .scala: "program-scala"
        case .lua: "program-lua"
        case .haskell: "program-haskell"
        case .ocaml: "program-ocaml"
        case .r: "program-r"
        case .julia: "program-julia"
        case .perl: "program-perl"
        case .nix: "program-nixos"
        case .poetry: "program-poetry"
        case .ruff: "program-ruff"
        case .jupyter: "program-jupyter"
        case .django: "program-django"
        case .fastapi: "program-fastapi"
        case .flask: "program-flask"
        case .rails: "program-rubyonrails"
        case .homebrew: "program-homebrew"
        case .task: "program-task"
        case .just: "program-just"
        case .mysql: "program-mysql"
        case .sqlite: "program-sqlite"
        case .mongodb: "program-mongodb"
        case .clickhouse: "program-clickhouse"
        case .duckdb: "program-duckdb"
        case .prisma: "program-prisma"
        case .drizzle: "program-drizzle"
        case .supabase: "program-supabase"
        case .kafka: "program-apachekafka"
        case .elasticsearch: "program-elasticsearch"
        case .graphql: "program-graphql"
        case .podman: "program-podman"
        case .kubernetes: "program-kubernetes"
        case .helm: "program-helm"
        case .terraform: "program-terraform"
        case .opentofu: "program-opentofu"
        case .ansible: "program-ansible"
        case .nginx: "program-nginx"
        case .caddy: "program-caddy"
        case .cloudflare: "program-cloudflare"
        case .aws: "program-amazonwebservices"
        case .gcp: "program-googlecloud"
        case .vercel: "program-vercel"
        case .flyio: "program-flydotio"
        case .tailscale: "program-tailscale"
        case .ngrok: "program-ngrok"
        case .curl: "program-curl"
        case .github: "program-github"
        case .gitlab: "program-gitlab"
        case .helix: "program-helix"
        case .emacs: "program-gnuemacs"
        case .vscode: "program-vscodium"
        case .zed: "program-zedindustries"
        case .sublime: "program-sublimetext"
        case .tmux: "program-tmux"
        case .starship: "program-starship"
        case .nushell: "program-nushell"
        case .wezterm: "program-wezterm"
        case .alacritty: "program-alacritty"
        case .htop: "program-htop"
        }
    }

    var displayName: String {
        switch self {
        case .node: "Node.js"
        case .bun: "Bun"
        case .deno: "Deno"
        case .npm: "npm"
        case .pnpm: "pnpm"
        case .yarn: "Yarn"
        case .go: "Go"
        case .rust: "Rust"
        case .gradle: "Gradle"
        case .kotlin: "Kotlin"
        case .swift: "Swift"
        case .python: "Python"
        case .uv: "uv"
        case .ruby: "Ruby"
        case .docker: "Docker"
        case .make: "Make"
        case .git: "Git"
        case .neovim: "Neovim"
        case .vim: "Vim"
        case .kip: "Kip"
        case .zsh: "zsh"
        case .bash: "bash"
        case .fish: "fish"
        case .pwsh: "pwsh"
        case .postgres: "PostgreSQL"
        case .redis: "Redis"
        case .gemini: "Gemini"
        case .ollama: "Ollama"
        case .huggingface: "Hugging Face"
        case .githubCopilot: "GitHub Copilot"
        case .warp: "Warp"
        case .godot: "Godot"
        case .unity: "Unity"
        case .unreal: "Unreal Engine"
        case .bevy: "Bevy"
        case .raylib: "raylib"
        case .blender: "Blender"
        case .ffmpeg: "FFmpeg"
        case .obs: "OBS Studio"
        case .xcode: "Xcode"
        case .android: "Android"
        case .androidStudio: "Android Studio"
        case .vite: "Vite"
        case .vitest: "Vitest"
        case .jest: "Jest"
        case .cypress: "Cypress"
        case .playwright: "Playwright"
        case .nextjs: "Next.js"
        case .nuxt: "Nuxt"
        case .astro: "Astro"
        case .svelte: "Svelte"
        case .remix: "Remix"
        case .webpack: "Webpack"
        case .esbuild: "esbuild"
        case .turborepo: "Turborepo"
        case .nx: "Nx"
        case .storybook: "Storybook"
        case .electron: "Electron"
        case .tauri: "Tauri"
        case .flutter: "Flutter"
        case .dart: "Dart"
        case .expo: "Expo"
        case .react: "React"
        case .angular: "Angular"
        case .vue: "Vue"
        case .tailwind: "Tailwind CSS"
        case .typescript: "TypeScript"
        case .biome: "Biome"
        case .eslint: "ESLint"
        case .prettier: "Prettier"
        case .java: "Java"
        case .maven: "Maven"
        case .c: "C"
        case .cplusplus: "C++"
        case .cmake: "CMake"
        case .bazel: "Bazel"
        case .zig: "Zig"
        case .elixir: "Elixir"
        case .erlang: "Erlang"
        case .php: "PHP"
        case .composer: "Composer"
        case .dotnet: ".NET"
        case .scala: "Scala"
        case .lua: "Lua"
        case .haskell: "Haskell"
        case .ocaml: "OCaml"
        case .r: "R"
        case .julia: "Julia"
        case .perl: "Perl"
        case .nix: "Nix"
        case .poetry: "Poetry"
        case .ruff: "Ruff"
        case .jupyter: "Jupyter"
        case .django: "Django"
        case .fastapi: "FastAPI"
        case .flask: "Flask"
        case .rails: "Rails"
        case .homebrew: "Homebrew"
        case .task: "Task"
        case .just: "Just"
        case .mysql: "MySQL"
        case .sqlite: "SQLite"
        case .mongodb: "MongoDB"
        case .clickhouse: "ClickHouse"
        case .duckdb: "DuckDB"
        case .prisma: "Prisma"
        case .drizzle: "Drizzle"
        case .supabase: "Supabase"
        case .kafka: "Kafka"
        case .elasticsearch: "Elasticsearch"
        case .graphql: "GraphQL"
        case .podman: "Podman"
        case .kubernetes: "Kubernetes"
        case .helm: "Helm"
        case .terraform: "Terraform"
        case .opentofu: "OpenTofu"
        case .ansible: "Ansible"
        case .nginx: "NGINX"
        case .caddy: "Caddy"
        case .cloudflare: "Cloudflare"
        case .aws: "AWS"
        case .gcp: "Google Cloud"
        case .vercel: "Vercel"
        case .flyio: "Fly.io"
        case .tailscale: "Tailscale"
        case .ngrok: "ngrok"
        case .curl: "curl"
        case .github: "GitHub"
        case .gitlab: "GitLab"
        case .helix: "Helix"
        case .emacs: "Emacs"
        case .vscode: "VS Code"
        case .zed: "Zed"
        case .sublime: "Sublime Text"
        case .tmux: "tmux"
        case .starship: "Starship"
        case .nushell: "Nushell"
        case .wezterm: "WezTerm"
        case .alacritty: "Alacritty"
        case .htop: "htop"
        }
    }
}

extension Color {
    init(warrenHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }
}
