import AppKit
import SwiftUI
import WarrenDesignSystem

/// Presents the settings page in its own window.
///
/// The page keeps living in the root view's hierarchy, so its bindings and
/// callbacks stay the ones the app already wired; this only moves where it is
/// drawn. A separate window is what lets the user change a terminal font or the
/// translucency while watching the real terminal, which an in-window overlay
/// covered up.
@MainActor
struct WarrenDesktopSettingsWindowPresenter: NSViewRepresentable {
    let isPresented: Bool
    /// Bumped every time the page is asked for, so requesting it while its
    /// window is already open brings that window forward.
    let activation: Int
    /// The values the page draws from. The window takes a new root view only
    /// when these change: the root view re-renders on every Host, terminal and
    /// Agent event, and handing the page a fresh root each time re-ran its
    /// whole body while it was open.
    let contentKey: WarrenDesktopSettingsInputs
    /// Built only when the window is made or `contentKey` changes, so a closed
    /// page costs the root view nothing.
    let content: () -> AnyView
    let onClose: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        NSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.onClose = onClose
        context.coordinator.update(
            isPresented: isPresented,
            activation: activation,
            contentKey: contentKey,
            content: content
        )
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        var onClose: () -> Void = {}
        private var window: NSWindow?
        private var hosting: NSHostingView<AnyView>?
        private var lastActivation = Int.min
        private var lastContentKey: WarrenDesktopSettingsInputs?

        /// The window the presenter owns, once it has been asked to present.
        var presentedWindow: NSWindow? { window }

        func update(
            isPresented: Bool,
            activation: Int,
            contentKey: WarrenDesktopSettingsInputs,
            content: () -> AnyView
        ) {
            guard isPresented else {
                window?.orderOut(nil)
                return
            }
            let window: NSWindow
            if let existing = self.window {
                window = existing
                if contentKey != lastContentKey {
                    hosting?.rootView = Self.root(content())
                }
            } else {
                window = makeWindow(content: content())
            }
            lastContentKey = contentKey
            if !window.isVisible || activation != lastActivation {
                window.makeKeyAndOrderFront(nil)
            }
            lastActivation = activation
        }

        private func makeWindow(content: AnyView) -> NSWindow {
            let hosting = NSHostingView(rootView: Self.root(content))
            // A standard titled window put a system titlebar, a square frame
            // and the system's own grey above Warren's backdrop: next to the
            // main window it read as an app from another platform. The titlebar
            // stays (it is what gives the window its traffic lights, its drag,
            // its zoom and its shadow) but it is transparent and the page draws
            // under it, so the window is one surface like every other.
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 1120, height: 740),
                styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Settings"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.backgroundColor = .clear
            window.isOpaque = false
            window.contentView = hosting
            // The same subtle corner the main window wears: the contentView is
            // clipped, so the page's backdrop ends in a curve instead of a
            // square that the desktop shows through at the corners.
            hosting.wantsLayer = true
            hosting.layer?.cornerRadius = 8
            hosting.layer?.masksToBounds = true
            window.invalidateShadow()
            // Wide enough that a page column never drops below the width its
            // two-column rows and the Usage cards are laid out for.
            window.minSize = NSSize(width: 820, height: 540)
            window.isReleasedWhenClosed = false
            window.delegate = self
            if !window.setFrameAutosaveName("warren.settings") {
                window.center()
            }
            self.hosting = hosting
            self.window = window
            return window
        }

        private static func root(_ content: AnyView) -> AnyView {
            AnyView(WarrenDesktopSettingsWindowRoot(content: content))
        }

        func windowWillClose(_ notification: Notification) {
            onClose()
        }
    }
}

/// The settings window's own root.
///
/// A second `NSHostingView` inherits nothing from the main window's hierarchy,
/// so the menu surface and tooltip host the main root installs never reached
/// this window: every picker and menu button here found no menu center and a
/// click on it did nothing. The window gets its own, which also keeps its
/// menus drawn inside it rather than in the main window.
private struct WarrenDesktopSettingsWindowRoot: View {
    let content: AnyView

    @StateObject private var menuCenter = WarrenDesktopMenuCenter()
    @ObservedObject private var interfaceFontStore = WarrenInterfaceFontStore.shared

    var body: some View {
        content
            .font(WarrenTypography.ui(size: 13.5, weight: .regular, preference: interfaceFontStore.preference))
            .environment(\.warrenInterfaceFont, interfaceFontStore.preference)
            .warrenUnixTextEditing()
            .environment(\.warrenMenuCenter, menuCenter)
            .warrenMenuOverlay(menuCenter)
            .warrenTooltipHost()
    }
}
