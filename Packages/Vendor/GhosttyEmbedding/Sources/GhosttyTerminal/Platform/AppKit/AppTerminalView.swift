//
//  AppTerminalView.swift
//  WarrenGhosttyEmbedding
//
//  Created by Lakr233 on 2026/3/16.
//

#if canImport(AppKit) && !canImport(UIKit)
    import AppKit
    import GhosttyKit

    @MainActor
    open class AppTerminalView: NSView {
        let core = TerminalSurfaceCoordinator()
        var metalLayer: CAMetalLayer?
        var inputHandler: TerminalKeyEventHandler?
        var lastPerformKeyEvent: TimeInterval?
        var pointerSelectionStartPoint: CGPoint?
        var lastPointerSelectionRect: CGRect?
        var pendingSelectionMenuPoint: CGPoint?
        /// The pointer shape this view publishes over its grid. Seeded with
        /// `.text` because that is what Ghostty asks for over ordinary cells: a
        /// surface that has not yet raised its first shape action still reads as
        /// text rather than as plain chrome.
        var terminalMouseShape: TerminalMouseShape = .text
        /// Whether the pointer is inside this view, so a shape a program asks for
        /// mid-hover can be applied without waiting for the next crossing.
        var pointerIsInside = false
        /// Identifies the `mouseDown` that belongs to a window-activating click,
        /// which moves focus without being forwarded to the program.
        var firstMouseEventNumber: Int?
        /// Set when a press was withheld, so its release is withheld too.
        var suppressesNextLeftMouseUp = false
        var onFocusChange: ((Bool) -> Void)?
        /// The current SwiftUI focus intent. AppKit focus synchronization reads this
        /// again when deferred work executes so stale render passes cannot move focus.
        var focusBinding: TerminalFocusBinding?
        /// Invalidates retry work created by an older focus request.
        var focusMoveGeneration = 0
        /// Invalidates a deferred resign report when focus returns before it settles.
        var focusResignGeneration = 0
        /// Coalesces the next-runloop deferred re-sync scheduled from `layout()`.
        /// See `scheduleSettleResync` in `AppTerminalView+Lifecycle`.
        var settleResyncScheduled = false
        /// Cancelable late catch-up re-sync for *animated* / programmatic settles
        /// (sidebar toggle, fullscreen, window zoom) whose final frame lands after
        /// the next runloop turn. Coalesced: only the last request in a burst
        /// survives. Mirrors Muxy's deferred double-tap resize hardening.
        var settleResyncLateWorkItem: DispatchWorkItem?
        /// Coalesces Ghostty metric synchronization requested by AppKit frame
        /// and layout callbacks. The callbacks can run while AppKit owns its
        /// view-tree lock, so the actual Ghostty call must happen later.
        var metricsSyncScheduled = false
        var metricsSyncGeneration: UInt64 = 0
        var lastObservedBoundsSize: CGSize = .zero

        open weak var delegate: (any TerminalSurfaceViewDelegate)? {
            get { core.delegate }
            set { core.delegate = newValue }
        }

        open var controller: TerminalController? {
            get { core.controller }
            set { core.controller = newValue }
        }

        open var configuration: TerminalSurfaceOptions {
            get { core.configuration }
            set { core.configuration = newValue }
        }

        open func setSurfaceVisible(_ visible: Bool) {
            core.setDisplayVisible(visible)
        }

        /// Suppresses PTY focus-loss reports while Warren parks this view during
        /// an internal tab transition. Real AppKit focus changes remain reported.
        public func setFocusLossReportingSuppressed(_ suppressed: Bool) {
            core.setFocusLossReportingSuppressed(suppressed)
        }

        var surface: TerminalSurface? {
            core.surface
        }

        override public init(frame: NSRect) {
            super.init(frame: frame)
            commonInit()
        }

        @available(*, unavailable)
        public required init?(coder _: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func commonInit() {
            wantsLayer = true

            let metal = CAMetalLayer()
            metal.device = MTLCreateSystemDefaultDevice()
            metal.pixelFormat = .bgra8Unorm
            metal.framebufferOnly = true
            metal.contentsScale = NSScreen.main?.backingScaleFactor ?? 2.0
            metal.isOpaque = false
            metal.backgroundColor = NSColor.clear.cgColor
            layer = metal
            metalLayer = metal
            layer?.backgroundColor = NSColor.clear.cgColor

            inputHandler = TerminalKeyEventHandler(view: self)
            setupTrackingArea()
            registerForDraggedTypes([.fileURL])

            core.isAttached = { [weak self] in self?.window != nil }
            core.scaleFactor = { [weak self] in
                Double(
                    self?.window?.backingScaleFactor
                        ?? NSScreen.main?.backingScaleFactor ?? 2.0
                )
            }
            core.viewSize = { [weak self] in
                guard let self else { return (0, 0) }
                return (bounds.width, bounds.height)
            }
            core.platformSetup = { [weak self] config in
                guard let self else { return }
                config.platform_tag = GHOSTTY_PLATFORM_MACOS
                config.platform = ghostty_platform_u(
                    macos: ghostty_platform_macos_s(
                        nsview: Unmanaged.passUnretained(self).toOpaque()
                    )
                )
            }
            core.onMetricsUpdate = { [weak self] in
                self?.updateMetalLayerMetrics()
            }
            core.onPostRender = { [weak self] in
                self?.enforceMetalLayerScale()
            }
            core.onSurfaceLayersOrphaned = { [weak self] in
                self?.detachOrphanedSurfaceLayers()
            }
            core.onMouseShapeChange = { [weak self] shape in
                self?.applyMouseShape(shape)
            }
            core.onMouseVisibilityChange = { [weak self] visible in
                self?.applyMouseVisibility(visible)
            }
        }

        open func selectionMenuPoint(at point: CGPoint) -> CGPoint? {
            guard surface?.hasSelection() == true else {
                TerminalDebugLog.log(
                    .input,
                    "selection menu miss point=\(selectionPointDescription(point))"
                )
                return nil
            }

            if let rect = lastPointerSelectionRect {
                guard rect.insetBy(dx: -4, dy: -4).contains(point) else {
                    TerminalDebugLog.log(
                        .input,
                        "selection menu miss point=\(selectionPointDescription(point)) outside pointer selection"
                    )
                    return nil
                }

                TerminalDebugLog.log(
                    .input,
                    "selection menu hit point=\(selectionPointDescription(point)) inside pointer selection"
                )
                return point
            }

            guard surface?.selectionContainsQuicklookWord() == true else {
                TerminalDebugLog.log(
                    .input,
                    "selection menu miss point=\(selectionPointDescription(point)) outside quicklook word"
                )
                return nil
            }

            TerminalDebugLog.log(
                .input,
                "selection menu hit point=\(selectionPointDescription(point))"
            )
            return point
        }

        open func selectionContextMenu() -> NSMenu {
            let menu = NSMenu()
            let copyItem = NSMenuItem(
                title: "Copy",
                action: #selector(copy(_:)),
                keyEquivalent: ""
            )
            copyItem.target = self
            menu.addItem(copyItem)
            return menu
        }

        @discardableResult
        open func copySelectedTextToPasteboard() -> Bool {
            guard surface?.hasSelection() == true else {
                return false
            }
            guard surface?.performBindingAction("copy_to_clipboard") == true else {
                return false
            }
            TerminalDebugLog.log(
                .input,
                "selection copied to clipboard"
            )
            return true
        }

        private func selectionPointDescription(_ point: CGPoint) -> String {
            "\(String(format: "%.2f", point.x))x\(String(format: "%.2f", point.y))"
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }
    }
#endif
