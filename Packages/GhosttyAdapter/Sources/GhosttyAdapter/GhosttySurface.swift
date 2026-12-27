import Foundation
import AppKit
import GhosttyKit
import GhosttyTerminal
import WarrenDomain
import WarrenTerminalRenderer

@_exported import GhosttyTerminal

/// One Ghostty terminal surface backed by Warren's Host output stream.
///
/// The terminal process itself remains owned by the Host; Ghostty only
/// renders the PTY byte stream and forwards input/resize back to Warren through
/// Ghostty's host-managed embedding contract.
@MainActor
public final class GhosttySurface: Identifiable {
    /// Matches the 1.12 line-height used by the Web terminal while keeping
    /// Ghostty's cell grid authoritative for resize calculations.
    private static let defaultCellHeightAdjustment = "12%"

    public let id: TerminalSessionID
    public let attachmentID: TerminalAttachmentID
    public let state: TerminalViewState
    public let inMemory: InMemoryTerminalSession
    /// Background output feed shared by the local and remote render paths.
    /// Immutable and thread-safe; scroll events stay on the main thread while
    /// Ghostty's ANSI parsing happens off it.
    public let outputWriter: WarrenGhosttyOutputWriter
    private let onViewportResize: @Sendable (Int, Int) -> Void
    /// Opt-in ANSI text/style recorder used only by `TerminalProbe` and tests.
    /// Production surfaces leave this nil so long-lived sessions do not retain
    /// an unbounded copy of lifetime PTY output or parse ANSI twice.
    private let ansiObserver: TerminalANSIObserver?
    /// Optional viewport fingerprint used by callers that can safely capture
    /// the grid before demotion. TerminalSurfaceManager deliberately leaves
    /// this unset because a synchronous grid read can contend with output
    /// draining on the main actor.
    private var reattachAnchorText: String?
    /// The AppKit terminal view currently backing this surface, kept weak so
    /// a recreated view is reflected on the next lookup. Used by diagnostics
    /// to distinguish "draw was called" from "draw could reach the screen".
    public weak var mountedTerminalView: TerminalView?
    public var onOpenURL: (@MainActor (String, TerminalOpenURLKind, String?) -> Bool)?
    /// The two inputs of the appearance-independent configuration. Kept so
    /// that changing one rebuilds the configuration without losing the other.
    private var font: TerminalFontPreference
    private var backgroundOpacity: Double

    public init(
        id: TerminalSessionID,
        attachmentID: TerminalAttachmentID,
        workingDirectory: String,
        font: TerminalFontPreference = .init(),
        backgroundOpacity: Double = 1,
        outputRenderBudgetBytes: Int = 64 * 1024,
        outputRenderYield: Duration = .microseconds(200),
        observeANSISemantics: Bool = false,
        onInput: @escaping @Sendable (Data) -> Void,
        onResize: @escaping @Sendable (Int, Int) -> Void,
        onOpenURL: (@MainActor (String, TerminalOpenURLKind, String?) -> Bool)? = nil
    ) {
        self.id = id
        self.attachmentID = attachmentID
        self.onViewportResize = onResize
        self.ansiObserver = observeANSISemantics ? TerminalANSIObserver() : nil
        self.onOpenURL = onOpenURL
        self.font = font
        self.backgroundOpacity = backgroundOpacity

        let inMemory = InMemoryTerminalSession(
            write: onInput,
            resize: { viewport in
                onResize(Int(viewport.columns), Int(viewport.rows))
            }
        )
        let outputWriter = WarrenGhosttyOutputWriter(
            inMemory: inMemory,
            ansiObserver: ansiObserver,
            budgetBytes: outputRenderBudgetBytes,
            yield: outputRenderYield
        )
        self.inMemory = inMemory
        self.outputWriter = outputWriter

        // Both appearances are real themes, and that is load-bearing for more
        // than looks. A TUI does not guess the terminal's appearance: it asks,
        // over OSC 10/11 for the actual ground and foreground, and it is told
        // over Ghostty's color-scheme report when they change. Claude Code and
        // Codex both do this, so whatever these configurations say is what the
        // program paints itself to match.
        //
        // That is also why the theme and the reported scheme cannot be split.
        // Reporting Ember under a light appearance would have every TUI draw a
        // dark panel inside a paper-white app; reporting a light scheme over an
        // Ember ground would be worse, because the program would then pick dark
        // ink for a dark canvas and render itself illegible.
        let theme = TerminalTheme(
            light: Self.makeThemeConfiguration(appearance: .light),
            dark: Self.makeThemeConfiguration(appearance: .dark)
        )
        let controller = TerminalController(theme: theme) { _ in }
        controller.setTerminalConfiguration(Self.makeConfiguration(
            font: font,
            backgroundOpacity: backgroundOpacity
        ))
        // Seed the scheme from the application's appearance, which the
        // appearance preference drives. `AppTerminalView` keeps it current from
        // `viewDidChangeEffectiveAppearance` afterwards; this only covers the
        // window before that view is mounted, so a surface created while the app
        // is light never has to repaint from Ember on its first frame.
        controller.setColorScheme(Self.currentColorScheme())
        let state = TerminalViewState(controller: controller)
        state.configuration = TerminalSurfaceOptions(
            backend: .inMemory(inMemory),
            workingDirectory: workingDirectory
        )
        self.state = state
        // The writer reports every slice it feeds Ghostty. One queued hop
        // covers all of them: a refresh ticks the controller once for whatever
        // has arrived, so a burst no longer stacks a main-actor task per slice.
        // The gate reopens before the tick, so a slice landing during it still
        // queues the next refresh.
        let refreshGate = DisplayRefreshGate()
        outputWriter.onOutputReceived = { [weak self] in
            guard refreshGate.claim() else { return }
            Task { @MainActor in
                refreshGate.reopen()
                self?.requestDisplayRefresh()
            }
        }

        // Consume Ghostty's open-url action with Warren's own semantics.
        // Without a handler the embedded apprt falls back to spawning
        // `/usr/bin/open`, which floods os_log when a TUI renders a
        // clickable-but-missing path (see docs/lessons.md #002).
        state.openURLHandler = { [weak self] url, kind in
            Task { @MainActor in
                if let self, let onOpenURL = self.onOpenURL, onOpenURL(url, kind, self.state.workingDirectory) {
                    return
                }
                self?.handleOpenURL(url, kind: kind)
            }
        }
    }

    public func markRendered(epoch: UInt64, sequence: UInt64) {
        outputWriter.markRendered(epoch: epoch, sequence: sequence)
    }

    public var renderedEpoch: UInt64 {
        outputWriter.renderedEpoch
    }

    public var renderedSequence: UInt64 {
        outputWriter.renderedSequence
    }

    public func receive(_ payload: Data) {
        outputWriter.receive(payload)
    }

    @discardableResult
    public func restoreSnapshot(
        _ payload: Data,
        epoch: UInt64,
        sequence: UInt64
    ) -> Bool {
        restoreSnapshotResult(payload, epoch: epoch, sequence: sequence) == .restored
    }

    @discardableResult
    public func restoreSnapshotResult(
        _ payload: Data,
        epoch: UInt64,
        sequence: UInt64
    ) -> TerminalSnapshotRestoreResult {
        outputWriter.restoreSnapshotAndReapplyRuntimeConfig(
            payload,
            epoch: epoch,
            sequence: sequence,
            reapplyRuntimeConfig: { [controller = state.controller, inMemory] in
                controller.reapplyRuntimeConfig(to: inMemory)
            }
        )
    }

    /// Requests one app-mailbox progress turn. Ghostty's renderer owns frame
    /// pacing; this is not a replacement display loop.
    public func requestDisplayRefresh() {
        if TerminalDiagnostics.isVerbose {
            TerminalDiagnostics.logVerbose("display_refresh", [
                "session": id.description,
            ])
        }
        state.controller.tick()
    }

    /// Presents the current grid inline. `ghostty_surface_refresh` alone can
    /// be a no-op when the pixel size is unchanged, which leaves a previously
    /// hidden surface on a stale/black framebuffer when it becomes active
    /// again without new output. A single inline draw forces the present.
    /// Presents the current grid inline and reports whether a draw actually
    /// happened. The draw is skipped while the AppKit view is not mounted
    /// (`state.surface` is nil), which happens right after a worktree switch
    /// recreates the terminal view. The render tick is only requested once the
    /// view is mounted, so polling while unmounted stays free of render work.
    /// `forceDraw` bypasses the synchronized-output deferral below. A caller
    /// that has already established the grid is current uses it to guarantee a
    /// draw instead of leaving a pane black while a block stays open.
    @discardableResult
    public func presentNow(forceDraw: Bool = false) -> Bool {
        func size() -> String {
            state.surfaceSize.map { "\($0.columns)x\($0.rows)" } ?? "nil"
        }
        let view = mountedTerminalView
        let viewAttached = view?.window != nil
        let viewHidden = view?.isHidden ?? true
        let viewVisible = view.map {
            $0.window != nil && !$0.isHidden && !$0.visibleRect.isEmpty
        } ?? false
        guard let raw = state.surface?.rawValue else {
            TerminalDiagnostics.log("present_now", [
                "session": id.description,
                "result": "false",
                "surfaceReady": "false",
                "size": size(),
                "viewAttached": viewAttached ? "true" : "false",
                "viewHidden": viewHidden ? "true" : "false",
                "viewVisible": viewVisible ? "true" : "false",
            ])
            return false
        }
        guard viewVisible else {
            // Only tick while hidden to keep Ghostty's clock advancing; skip
            // the Metal draw to avoid polluting the shared framebuffer.
            state.controller.tick()
            TerminalDiagnostics.log("present_now", [
                "session": id.description,
                "result": "false",
                "surfaceReady": "true",
                "size": size(),
                "viewAttached": viewAttached ? "true" : "false",
                "viewHidden": viewHidden ? "true" : "false",
                "viewVisible": "false",
            ])
            TerminalDiagnostics.log("present_stall_suspected", [
                "session": id.description,
                "reason": view == nil
                    ? "no-mounted-view"
                    : (!viewAttached ? "view-not-attached"
                        : (viewHidden ? "view-hidden" : "view-not-visible")),
                "view": terminalViewDescription,
            ])
            return false
        }
        // Foreground live stream: draw at synchronized-output frame boundary,
        // not at queue-empty. A small pending is not a reliable mid-frame
        // signal for animation — white flash frames are tiny and would be
        // collapsed if we waited for pending==0. Defer only while inside
        // ESC[?2026h ... ESC[?2026l; large warm-promotion backlogs have no
        // pending sync and present immediately. Escape after the silence window
        // or ceiling so an unclosed block never leaves a promotion black.
        // A view that is already presentable and a grid that is already
        // current are missing only a draw. Forcing one beats leaving the pane
        // black while a synchronized-output block stays open: the block's bytes
        // are already applied to the grid this would draw.
        if !forceDraw, outputWriter.isInSynchronizedOutput {
            if outputWriter.isSyncStalled {
                TerminalDiagnostics.log("present_now_sync_stalled", [
                    "session": id.description,
                    "enqueued": String(outputWriter.enqueuedSequence),
                    "rendered": String(outputWriter.renderedSequence),
                ])
            } else {
                state.controller.tick()
                if TerminalDiagnostics.isVerbose {
                    TerminalDiagnostics.logVerbose("present_now_deferred", [
                        "session": id.description,
                        "enqueued": String(outputWriter.enqueuedSequence),
                        "rendered": String(outputWriter.renderedSequence),
                        "reason": "sync-pending",
                    ])
                }
                return false
            }
        }
        if forceDraw, outputWriter.isInSynchronizedOutput, TerminalDiagnostics.isVerbose {
            TerminalDiagnostics.logVerbose("present_now_forced", [
                "session": id.description,
                "enqueued": String(outputWriter.enqueuedSequence),
                "rendered": String(outputWriter.renderedSequence),
            ])
        }
        state.controller.tick()
        ghostty_surface_draw(raw)
        // This is the per-frame path: build the record only when it is kept.
        if TerminalDiagnostics.isVerbose {
            TerminalDiagnostics.logVerbose("present_now", [
                "session": id.description,
                "result": "true",
                "surfaceReady": "true",
                "size": size(),
                "viewAttached": viewAttached ? "true" : "false",
                "viewHidden": viewHidden ? "true" : "false",
                "viewVisible": viewVisible ? "true" : "false",
            ])
        }
        return true
    }

    public var terminalViewIsPresentable: Bool {
        guard let view = mountedTerminalView else { return false }
        return view.window != nil && !view.isHidden && !view.visibleRect.isEmpty
    }

    public var terminalSurfaceIsReady: Bool {
        state.surface?.rawValue != nil && inMemory.isSurfaceReady
    }

    /// A recovery snapshot can only be installed once Ghostty owns a native
    /// surface and has reported a positive grid.  The native pointer appears
    /// a few instructions before the host-managed session finishes flushing
    /// pre-surface bytes, so callers must use this stronger predicate instead
    /// of checking `state.surface` alone.
    public var terminalViewportIsValid: Bool {
        guard let size = state.surface?.size() else { return false }
        return size.columns > 0 && size.rows > 0
    }

    /// Reads the native grid directly instead of the asynchronously published
    /// `TerminalViewState.surfaceSize`.  The latter deliberately hops through
    /// the main actor to stay SwiftUI-safe and can lag one turn behind a fresh
    /// surface; recovery needs the dimensions Ghostty is using right now.
    public var terminalSize: TerminalSize? {
        guard let size = state.surface?.size() else { return nil }
        return TerminalSize(columns: Int(size.columns), rows: Int(size.rows))
    }

    public var terminalViewDescription: String {
        guard let view = mountedTerminalView else { return "nil" }
        let size = GhosttyDiagnosticsFormat.finiteSize(view.visibleRect.size)
        return "attached=\(view.window != nil ? "true" : "false") "
            + "hidden=\(view.isHidden ? "true" : "false") visible=\(size)"
    }

    public func apply(font: TerminalFontPreference) {
        self.font = font
        applyConfiguration()
    }

    /// How much of the theme's ground the terminal paints for cells that use
    /// the default background. Below 1 the window behind shows through; the
    /// theme's background color, and so what OSC 11 reports, is unchanged.
    public func apply(backgroundOpacity: Double) {
        self.backgroundOpacity = backgroundOpacity
        applyConfiguration()
    }

    private func applyConfiguration() {
        _ = state.controller.setTerminalConfiguration(Self.makeConfiguration(
            font: font,
            backgroundOpacity: backgroundOpacity
        ))
    }

    /// Terminal chrome that Warren owns as app-level shortcuts. Ghostty's
    /// default bindings for these keys would consume them while the surface is
    /// the first responder, so each one is explicitly unbound.
    private static func makeConfiguration(
        font: TerminalFontPreference,
        backgroundOpacity: Double
    ) -> TerminalConfiguration {
        TerminalConfiguration { builder in
            builder.withBackgroundOpacity(backgroundOpacity)
            builder.withFontFamily(font.family)
            builder.withFontSize(Float(font.size))
            builder.withFontThicken(false)
            builder.withCustom("adjust-cell-height", Self.defaultCellHeightAdjustment)
            builder.withCustom("copy-on-select", "true")
            // Match standalone Ghostty's find highlighting: black text on a
            // golden yellow background for candidate matches. The previous
            // near-black candidate background was almost invisible on the
            // terminal grid. The focused match takes Warren's accent, which is
            // appearance-dependent, so it lives in `makeThemeConfiguration`.
            builder.withCustom("search-foreground", "#0b0b0b")
            builder.withCustom("search-background", "#ffe082")
            builder.withWindowPaddingX(0)
            builder.withWindowPaddingY(0)
            // Ghostty compresses cold scrollback pages while idle and restores
            // them lazily; a resize is what pulls compressed history back into
            // the active area. Warren reattaches the same warm surface on every
            // tab switch without a size change, so compressed pages can stay
            // unreachable until the user resizes the window. Disable idle
            // compression so history stays reachable on reattach; the
            // scrollback limit still bounds logical history, and only resident
            // memory grows (see docs/decisions.md).
            builder.withCustom("scrollback-compression", "false")
            // Ghostty's macOS app doubles precise trackpad deltas before they
            // reach the C API; Warren's embedding forwards raw pixels instead.
            // Compensate in the core so scroll pacing matches standalone
            // Ghostty instead of feeling half-speed and slightly choppy.
            builder.withCustom("mouse-scroll-multiplier", "precision:2")
            builder.withCustom("keybind", "super+t=unbind")
            builder.withCustom("keybind", "super+w=unbind")
            builder.withCustom("keybind", "super+x=unbind")
            builder.withCustom("keybind", "super+k=unbind")
            builder.withCustom("keybind", "super+b=unbind")
            builder.withCustom("keybind", "super+q=unbind")
            builder.withCustom("keybind", "super+f=unbind")
            builder.withCustom("keybind", "super+up=unbind")
            builder.withCustom("keybind", "super+down=unbind")
            // ⌘1…⌘9 are Warren's tab shortcuts, but Ghostty defaults them to
            // goto_tab/last_tab. Unbind both the character and physical-key
            // forms; recent Ghostty versions keep consuming the physical form
            // unless both are removed.
            for index in 1...9 {
                builder.withCustom("keybind", "super+\(index)=unbind")
                builder.withCustom("keybind", "super+digit_\(index)=unbind")
            }
            // Agent TUIs (Claude Code, Codex, etc.) use Enter to submit a
            // prompt. Ghostty otherwise sends Shift+Enter as a kitty-protocol
            // escape that these TUIs do not treat as a newline; map it to a
            // literal newline so multi-line prompts stay possible.
            builder.withCustom("keybind", "shift+enter=text:\\n")
        }
    }

    private static func hex(_ color: TerminalPaletteColor) -> String {
        String(
            format: "#%02x%02x%02x",
            color.red,
            color.green,
            color.blue
        )
    }

    /// The colors and palette for one appearance.
    ///
    /// Everything appearance-dependent lives here, and `makeConfiguration` keeps
    /// the appearance-independent half — font, cell metrics, candidate find highlighting —
    /// so the two cannot drift into disagreeing about which is which.
    private static func makeThemeConfiguration(
        appearance: TerminalColorScheme
    ) -> TerminalConfiguration {
        TerminalConfiguration { builder in
            switch appearance {
            case .dark:
                builder.withBackground("#000000")
                builder.withForeground("#f5f5f5")
                builder.withCursorColor("#e07850")
                builder.withCursorText("#000000")
                // The focused find match takes the cursor's accent and text.
                builder.withCustom("search-selected-foreground", "#000000")
                builder.withCustom("search-selected-background", "#e07850")
                // Ghostty colors carry no alpha; blend Superset's 25% orange
                // selection over #000000 instead of using its rgba() value.
                builder.withSelectionBackground("#40261c")
                // Match xterm.js drawBoldTextInBrightColors: bold takes the
                // bright palette, which on a dark ground is the louder half.
                builder.withBoldColor("bright")
                builder.withCustom("bold-is-bright", "true")
            case .light:
                builder.withBackground("#fcfcfc")
                builder.withForeground("#18181b")
                builder.withCursorColor("#b7522c")
                builder.withCursorText("#fcfcfc")
                builder.withCustom("search-selected-foreground", "#fcfcfc")
                builder.withCustom("search-selected-background", "#b7522c")
                // The same 25% accent selection, blended over #fcfcfc.
                builder.withSelectionBackground("#f0d5c9")
                builder.withBoldColor("bright")
                builder.withCustom("bold-is-bright", "true")
            }
            builder.withCursorStyle(.block)
            builder.withCursorStyleBlink(true)
            // A legibility floor, not a style. It promotes only the pairings
            // that fall below it — Codex's pure-black Working label on Ember,
            // the near-ground slots on paper — and 1.2 is low enough that
            // Codex's shimmer, whose darkest emitted grey stays above it, keeps
            // its gradient instead of being flattened. A higher value causes Ghostty's
            // binary shader to snap colored and dimmed text to pure black on paper.
            builder.withMinimumContrast(1.2)
            let palette = appearance == .light
                ? TerminalPalette.emberPaper
                : TerminalPalette.ember
            for (index, color) in palette.enumerated() {
                builder.withPalette(index, color: Self.hex(color))
            }
        }
    }

    /// The application's current appearance.
    ///
    /// Read from AppKit rather than from the preference: the preference has a
    /// System case, and AppKit is where that resolves to something concrete.
    /// This is also the source `AppTerminalView` reads, so a surface created
    /// before its view is mounted starts on the scheme that view will report.
    private static func currentColorScheme() -> TerminalColorScheme {
        let appearance = NSApp?.effectiveAppearance ?? .currentDrawing()
        return appearance.bestMatch(from: [.aqua, .darkAqua]) == .aqua ? .light : .dark
    }

    public func semanticSnapshot() -> TerminalSemanticSnapshot {
        ansiObserver?.snapshot() ?? TerminalSemanticSnapshot(
            plainText: "",
            runs: [],
            containsStyledText: false
        )
    }

    /// Re-sync a reattached warm surface with Ghostty's viewport state.
    ///
    /// A warm surface keeps its native Ghostty state while demoted, but the
    /// viewport/page-list state can go stale (compressed history that is only
    /// restored lazily, a pinned offset that no longer matches the current
    /// page list, or a framebuffer that stopped repainting while occluded).
    /// The user-visible workaround for all of these is a resize, which forces
    /// Ghostty to reflow and repaint. This reproduces the essential part
    /// without changing the pixel size: pin the viewport to the live bottom
    /// (resetting any stale pin/offset cache) and leave the final draw to the
    /// manager's single presentation path.
    public func resyncForActivation() {
        scrollToBottom()
    }

    /// Capture the current viewport content as an optional anchor for the next
    /// reattach. Callers must only use this when a synchronous grid read is
    /// known not to contend with the output writer.
    public func captureReattachAnchor() {
        guard let text = viewportText() else {
            reattachAnchorText = nil
            return
        }
        reattachAnchorText = text
    }

    public func clearReattachAnchor() {
        reattachAnchorText = nil
    }

    /// Resync the reattached viewport only when an optional anchor does not
    /// match. Jump to bottom without animation; scrollback remains intact so
    /// the user can still scroll up after the jump. The Desktop surface
    /// manager leaves the anchor unset and preserves the live viewport.
    public func resyncIfNeeded() {
        // Cheap path used after the demote change: no synchronous grid read.
        // Keep the hook for warm promotion if a future lightweight anchor
        // (e.g. renderedEpoch/Sequence) is desired, but avoid the blocking
        // `viewportText()` call on MainActor during close.
        guard reattachAnchorText != nil else { return }
        let anchor = reattachAnchorText
        reattachAnchorText = nil
        guard let anchor, let text = viewportText(), text != anchor else {
            return
        }
        TerminalDiagnostics.log("activation_resync", [
            "session": id.description,
            "reason": "viewport-anchor-mismatch",
        ])
        resyncForActivation()
    }

    /// Re-submit Ghostty's current grid even when the renderer's pixel size
    /// has not changed. libghostty intentionally suppresses duplicate metric
    /// callbacks, while Warren must calibrate a newly adopted or re-selected
    /// runtime that may not match the persisted last-requested size.
    public func synchronizeViewport() {
        guard let size = state.surfaceSize else { return }
        TerminalDiagnostics.log("viewport_sync", [
            "session": id.description,
            "size": "\(size.columns)x\(size.rows)",
        ])
        onViewportResize(Int(size.columns), Int(size.rows))
    }

    /// Warren's open semantics for terminal links. Only non-empty URLs with a
    /// known scheme or existing absolute paths are opened, through
    /// NSWorkspace; missing paths and empty targets are ignored. Ghostty's
    /// `/usr/bin/open` fallback is never used.
    private func handleOpenURL(_ url: String, kind: TerminalOpenURLKind) {
        _ = kind
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let components = URLComponents(string: trimmed),
           let scheme = components.scheme?.lowercased(),
           let target = components.url,
           ["http", "https", "mailto", "tel"].contains(scheme) {
            NSWorkspace.shared.open(target)
            return
        }
        let cleanURLString: String
        if trimmed.lowercased().hasPrefix("file://"),
           let fileURL = URL(string: trimmed) {
            cleanURLString = fileURL.path
        } else {
            cleanURLString = trimmed
        }
        let pathWithoutLine: String
        if let colonIndex = cleanURLString.firstIndex(of: ":") {
            let candidate = String(cleanURLString[..<colonIndex])
            pathWithoutLine = FileManager.default.fileExists(atPath: (candidate as NSString).expandingTildeInPath)
                ? candidate
                : cleanURLString
        } else {
            pathWithoutLine = cleanURLString
        }
        let path = (pathWithoutLine as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }
}

public enum TerminalSearchDirection: Sendable {
    case next
    case previous
}

public extension GhosttySurface {
    /// Starts (or replaces) a scrollback search inside Ghostty. An empty
    /// query stops the current search, matching Ghostty's `search:` action.
    func search(for query: String) {
        guard !query.isEmpty else {
            endSearch()
            return
        }
        _ = performBindingAction("search:\(query)")
    }

    func navigateSearch(_ direction: TerminalSearchDirection) {
        switch direction {
        case .next: _ = performBindingAction("navigate_search:next")
        case .previous: _ = performBindingAction("navigate_search:previous")
        }
    }

    func endSearch() {
        _ = performBindingAction("end_search")
    }

    /// Jump the viewport back to the live prompt at the bottom.
    func scrollToBottom() {
        _ = performBindingAction("scroll_to_bottom")
    }

    /// Jump to the previous OSC 133 semantic prompt in scrollback.
    func jumpToPreviousPrompt() {
        _ = performBindingAction("jump_to_prompt:-1")
    }

    /// Jump to the next OSC 133 semantic prompt in scrollback.
    func jumpToNextPrompt() {
        _ = performBindingAction("jump_to_prompt:1")
    }

    /// Current selection text, used to prefill the find box (⌘F with a
    /// selection behaves like Ghostty's "search selection").
    func readSelection() -> String? {
        guard let raw = state.surface?.rawValue else { return nil }
        var out = ghostty_text_s()
        guard ghostty_surface_read_selection(raw, &out) else { return nil }
        defer { ghostty_surface_free_text(raw, &out) }
        guard let text = out.text, out.text_len > 0 else { return nil }
        let bytes = UnsafeBufferPointer(start: text, count: Int(out.text_len))
            .map { UInt8(bitPattern: $0) }
        let value = String(decoding: bytes, as: UTF8.self)
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    @discardableResult
    private func performBindingAction(_ action: String) -> Bool {
        guard let raw = state.surface?.rawValue else { return false }
        return action.withCString { pointer in
            ghostty_surface_binding_action(raw, pointer, UInt(action.utf8.count))
        }
    }

    /// The current viewport text, used as a position fingerprint. Reads the
    /// terminal grid directly, so it reflects the true viewport even when the
    /// rendered frame is stale.
    private func viewportText() -> String? {
        guard let raw = state.surface?.rawValue else { return nil }
        let topLeft = ghostty_point_s(
            tag: GHOSTTY_POINT_VIEWPORT,
            coord: GHOSTTY_POINT_COORD_TOP_LEFT,
            x: 0,
            y: 0
        )
        let bottomRight = ghostty_point_s(
            tag: GHOSTTY_POINT_VIEWPORT,
            coord: GHOSTTY_POINT_COORD_BOTTOM_RIGHT,
            x: 0,
            y: 0
        )
        let selection = ghostty_selection_s(
            top_left: topLeft,
            bottom_right: bottomRight,
            rectangle: false
        )
        var out = ghostty_text_s()
        guard ghostty_surface_read_text(raw, selection, &out) else { return nil }
        defer { ghostty_surface_free_text(raw, &out) }
        guard let text = out.text, out.text_len > 0 else { return "" }
        let bytes = UnsafeBufferPointer(start: text, count: Int(out.text_len))
            .map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

/// At most one display refresh in flight between the output writer's thread
/// and the main actor.
private final class DisplayRefreshGate: @unchecked Sendable {
    private let lock = NSLock()
    private var pending = false

    /// True when the caller should queue a refresh; false while one is queued.
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !pending else { return false }
        pending = true
        return true
    }

    func reopen() {
        lock.lock()
        pending = false
        lock.unlock()
    }
}
