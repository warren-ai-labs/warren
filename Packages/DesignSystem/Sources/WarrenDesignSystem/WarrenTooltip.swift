import SwiftUI
#if os(macOS)
import AppKit

/// One tooltip for the whole window.
///
/// AppKit's tooltip (`.help`) makes every control wait about a second on its
/// own, so sweeping along a row of icon buttons means waiting again at each
/// one. Here the first tooltip waits the same dwell as the hover detail card;
/// while it is up, or for a moment after it goes, the next control answers at
/// once and the single bubble glides across to it.
@MainActor
public final class WarrenTooltipCenter: ObservableObject {
    public struct Tip: Equatable {
        public let id: String
        public let text: String
        public let shortcut: String?
        /// The control's frame in `WarrenTooltipCenter.coordinateSpace`.
        public let anchor: CGRect
        /// Optional live pointer location in `WarrenTooltipCenter.coordinateSpace`,
        /// used to keep tooltips on wide rows inline at the hover position.
        public var pointer: CGPoint? = nil
        /// A list row's tip, which only repeats the row's own name. Rows sit
        /// edge to edge, so a gliding bubble would trail the pointer down the
        /// list and cover the next row; a row's tip waits its full dwell
        /// every time and leaves at once.
        public var isRow = false

        public init(
            id: String,
            text: String,
            shortcut: String?,
            anchor: CGRect,
            pointer: CGPoint? = nil,
            isRow: Bool = false
        ) {
            self.id = id
            self.text = text
            self.shortcut = shortcut
            self.anchor = anchor
            self.pointer = pointer
            self.isRow = isRow
        }
    }

    public static let coordinateSpace = "warren.tooltip"
    /// Weak reference to the host overlay's NSView so hovered controls can
    /// convert their live AppKit frame directly into the tooltip layer's
    /// coordinate space (immune to ScrollView GeometryProxy staleness).
    weak var hostView: NSView?
    /// The first tooltip's dwell, shared with the hover detail card.
    public static let showDelay: TimeInterval = 0.45
    /// A list row's dwell: about the system tooltip's, since a row names
    /// itself and its tip is only for a name the row cut short.
    public static let rowShowDelay: TimeInterval = 1.0
    /// How long after a tooltip goes the next control still answers at once.
    public static let warmWindow: TimeInterval = 0.3
    /// Grace between leaving one control and entering its neighbour, so the
    /// bubble glides instead of blinking out and back.
    static let leaveGrace: TimeInterval = 0.06

    @Published public private(set) var tip: Tip?
    /// Whether the current tip arrived by moving from another control.
    @Published public private(set) var glides = false

    private var showTask: Task<Void, Never>?
    /// The control whose dwell `showTask` is timing.
    private var pendingID: String?
    private var hideTask: Task<Void, Never>?
    private var warmUntil = Date.distantPast
    private var eventMonitor: Any?

    public init() {}

    func enter(_ next: Tip) {
        showTask?.cancel()
        hideTask?.cancel()
        pendingID = nil
        // A control's tip answers at once while another control's is up, or
        // just after one went, and glides there. A row's tip never does: it
        // waits its own dwell, and a row's tip never hands over to anything.
        let showsAtOnce = !next.isRow && (tip.map { !$0.isRow } ?? (Date() < warmUntil))
        if showsAtOnce {
            glides = tip != nil
            tip = next
            return
        }
        if tip != nil { tip = nil }
        pendingID = next.id
        showTask = after(next.isRow ? Self.rowShowDelay : Self.showDelay) { center in
            center.pendingID = nil
            center.glides = false
            center.tip = next
        }
    }

    func leave(_ id: String) {
        // Leaving one control must not cancel a neighbour's dwell, which can
        // start before this exit arrives.
        if pendingID == id {
            showTask?.cancel()
            pendingID = nil
        }
        guard let current = tip, current.id == id else { return }
        hideTask?.cancel()
        if current.isRow {
            // A row's tip goes with the pointer and warms nothing.
            tip = nil
            return
        }
        hideTask = after(Self.leaveGrace) { center in
            center.tip = nil
            center.warmUntil = Date().addingTimeInterval(Self.warmWindow)
        }
    }

    private func after(
        _ delay: TimeInterval,
        _ body: @escaping @MainActor (WarrenTooltipCenter) -> Void
    ) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            body(self)
        }
    }

    /// A click or a keystroke ends the tooltip outright, without the warm
    /// window: the person has moved on from reading.
    func dismiss() {
        showTask?.cancel()
        pendingID = nil
        hideTask?.cancel()
        warmUntil = .distantPast
        if tip != nil { tip = nil }
    }

    func startMonitoring() {
        guard eventMonitor == nil else { return }
        eventMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]
        ) { [weak self] event in
            self?.dismiss()
            return event
        }
    }

    func stopMonitoring() {
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
        }
        eventMonitor = nil
        dismiss()
    }
}

private struct WarrenTooltipCenterKey: EnvironmentKey {
    static let defaultValue: WarrenTooltipCenter? = nil
}

public extension EnvironmentValues {
    /// The window's tooltip owner, or nil where no host was installed; there
    /// `warrenTooltip` falls back to the system tooltip.
    var warrenTooltipCenter: WarrenTooltipCenter? {
        get { self[WarrenTooltipCenterKey.self] }
        set { self[WarrenTooltipCenterKey.self] = newValue }
    }
}

public extension View {
    /// Names the control in the window's shared tooltip, with its shortcut
    /// when it has one (`"⌘K"`). Use it on chrome controls whose only label is
    /// a glyph. The accessibility label stays the control's own.
    func warrenTooltip(_ text: String, shortcut: String? = nil) -> some View {
        modifier(WarrenTooltipModifier(text: text, shortcut: shortcut, isRow: false))
    }

    /// The full name of a list row whose label may be cut short. It waits
    /// the system tooltip's dwell on every row and never glides between
    /// rows; see `WarrenTooltipCenter.Tip.isRow`.
    func warrenRowTooltip(_ text: String) -> some View {
        modifier(WarrenTooltipModifier(text: text, shortcut: nil, isRow: true))
    }

    /// Installs the shared tooltip for everything inside. Apply it once, at
    /// the root of a window.
    func warrenTooltipHost() -> some View {
        modifier(WarrenTooltipHostModifier())
    }
}

/// Holds the control's last laid-out frame without making the control
/// re-render each time it moves.
@MainActor
/// Reads the control's live frame (via AppKit when attached to a window,
/// falling back to SwiftUI GeometryProxy) and the live pointer position.
private final class WarrenTooltipAnchor {
    weak var view: NSView?
    var fallbackRead: (() -> CGRect)?

    func read(in hostView: NSView?) -> (anchor: CGRect, pointer: CGPoint?) {
        if let view, let window = view.window {
            let target = hostView ?? window.contentView
            if let target {
                let converted = target.convert(view.bounds, from: view)
                let anchorRect = Self.topLeftRect(converted, in: target)
                let windowPoint = window.mouseLocationOutsideOfEventStream
                let localPointer = target.convert(windowPoint, from: nil)
                let pointerPoint = Self.topLeftPoint(localPointer, in: target)
                return (anchorRect, pointerPoint)
            }
        }
        return (fallbackRead?() ?? .zero, nil)
    }

    private static func topLeftRect(_ rect: NSRect, in view: NSView) -> CGRect {
        if view.isFlipped {
            return rect
        }
        return CGRect(
            x: rect.minX,
            y: view.bounds.height - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    private static func topLeftPoint(_ point: NSPoint, in view: NSView) -> CGPoint {
        if view.isFlipped {
            return point
        }
        return CGPoint(x: point.x, y: view.bounds.height - point.y)
    }
}

private struct WarrenTooltipNSViewAnchor: NSViewRepresentable {
    let onAttach: (NSView) -> Void

    func makeNSView(context: Context) -> PassiveAnchorView {
        let view = PassiveAnchorView()
        onAttach(view)
        return view
    }

    func updateNSView(_ nsView: PassiveAnchorView, context: Context) {
        onAttach(nsView)
    }

    final class PassiveAnchorView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private struct WarrenTooltipModifier: ViewModifier {
    let text: String
    let shortcut: String?
    let isRow: Bool

    @Environment(\.warrenTooltipCenter) private var center
    @State private var id = UUID().uuidString
    @State private var anchor = WarrenTooltipAnchor()

    func body(content: Content) -> some View {
        if let center {
            content
                .background {
                    // Live AppKit anchor (scroll-accurate) with GeometryReader fallback.
                    WarrenTooltipNSViewAnchor { view in
                        anchor.view = view
                    }
                    .overlay {
                        GeometryReader { proxy in
                            let _ = anchor.fallbackRead = {
                                proxy.frame(in: .named(WarrenTooltipCenter.coordinateSpace))
                            }
                            Color.clear
                        }
                    }
                }
                .onHover { inside in
                    if inside {
                        let resolved = anchor.read(in: center.hostView)
                        center.enter(.init(
                            id: id,
                            text: text,
                            shortcut: shortcut,
                            anchor: resolved.anchor,
                            pointer: resolved.pointer,
                            isRow: isRow
                        ))
                    } else {
                        center.leave(id)
                    }
                }
                .onDisappear { center.leave(id) }
        } else {
            content.help(shortcut.map { "\(text) (\($0))" } ?? text)
        }
    }
}

private struct WarrenTooltipHostModifier: ViewModifier {
    @StateObject private var center = WarrenTooltipCenter()

    func body(content: Content) -> some View {
        content
            .environment(\.warrenTooltipCenter, center)
            .overlay { WarrenTooltipLayer(center: center) }
            .coordinateSpace(name: WarrenTooltipCenter.coordinateSpace)
            .onAppear { center.startMonitoring() }
            .onDisappear { center.stopMonitoring() }
    }
}

struct WarrenTooltipLayer: View {
    @ObservedObject var center: WarrenTooltipCenter

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var size: CGSize = .zero

    /// Gap between the control and the bubble, and the bubble's minimum
    /// distance from the window edge.
    private static let gap: CGFloat = 4
    private static let margin: CGFloat = 8
    /// Controls wider than this anchor the tooltip horizontally near the live
    /// hover pointer instead of jumping to the midpoint of a wide row.
    private static let wideAnchorThreshold: CGFloat = 96

    var body: some View {
        GeometryReader { proxy in
            if let tip = center.tip {
                WarrenTooltipBubble(text: tip.text, shortcut: tip.shortcut)
                    .background {
                        GeometryReader { bubble in
                            Color.clear
                                .onAppear { size = bubble.size }
                                .onChange(of: bubble.size) { size = $0 }
                        }
                    }
                    // Hidden for the one pass before its size is known, so it
                    // never flashes at the wrong place.
                    .opacity(size == .zero ? 0 : 1)
                    .position(Self.position(for: tip.anchor, pointer: tip.pointer, size: size, in: proxy.size))
                    .animation(
                        center.glides && !reduceMotion ? WarrenMotion.selection(reduceMotion: false) : nil,
                        value: tip.anchor
                    )
                    .transition(.opacity)
            }
        }
        .background {
            WarrenTooltipNSViewAnchor { view in
                center.hostView = view
            }
        }
        .animation(
            reduceMotion ? nil : .easeOut(duration: WarrenMotion.stateChangeDuration),
            value: center.tip == nil
        )
        .onChange(of: center.tip == nil) { isDismissed in
            if isDismissed {
                size = .zero
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Centred under narrow controls, inline near the pointer on wide rows,
    /// above when there is no room below, and kept inside the window.
    static func position(
        for anchor: CGRect,
        pointer: CGPoint? = nil,
        size: CGSize,
        in container: CGSize
    ) -> CGPoint {
        let halfWidth = size.width / 2
        let targetX: CGFloat
        if let pointer, anchor.width > wideAnchorThreshold {
            targetX = min(max(pointer.x, anchor.minX), anchor.maxX)
        } else {
            targetX = anchor.midX
        }
        let x = min(
            max(targetX, halfWidth + margin),
            max(halfWidth + margin, container.width - halfWidth - margin)
        )
        let halfHeight = size.height / 2
        let below = anchor.maxY + gap + halfHeight
        let y = below + halfHeight <= container.height - margin
            ? below
            : anchor.minY - gap - halfHeight
        // A control taller than the room around it (a full-height pane edge)
        // still keeps the bubble on screen.
        let clampedY = min(
            max(y, halfHeight + margin),
            max(halfHeight + margin, container.height - halfHeight - margin)
        )
        return CGPoint(x: x, y: clampedY)
    }
}

private struct WarrenTooltipBubble: View {
    let text: String
    let shortcut: String?

    /// Past this a tooltip wraps rather than growing wider.
    static let maxWidth: CGFloat = 320

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        HStack(alignment: .center, spacing: 6) {
            // A name fits on one line; a row's full title, a path or a
            // chart's breakdown wraps at the bubble's width instead of
            // running off the window.
            Text(text)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(tokens.foreground.opacity(0.92))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if let shortcut {
                Text(shortcut)
                    .font(.system(size: 10.5, weight: .medium))
                    .tracking(0.4)
                    .foregroundStyle(tokens.mutedForeground)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(
                        tokens.foreground.opacity(0.07),
                        in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                    )
            }
        }
        .frame(maxWidth: Self.maxWidth, alignment: .leading)
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tokens.popoverSurface, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(tokens.border.opacity(0.9), lineWidth: 0.5)
        )
        .shadow(color: tokens.elevationShadow, radius: 8, y: 4)
    }
}
#endif
