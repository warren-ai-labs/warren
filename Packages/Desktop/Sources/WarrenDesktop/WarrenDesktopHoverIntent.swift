import SwiftUI

/// The hover-open rhythm shared by the controls that open a popover shelf
/// under the pointer: the pane-group pill and the sidebar's host foot.
///
/// A short rest arms the control, a brief dwell opens its popover, and a short
/// grace on leaving keeps a pointer moving between trigger and panel from
/// closing it.
enum WarrenDesktopHoverIntent {
    static let liftDelay: TimeInterval = 0.08
    static let pullDelay: TimeInterval = 0.24
    static let dropDelay: TimeInterval = 0.16

    /// Calm, critically-damped transition without bounce or overshoot.
    static let spring = Animation.easeOut(duration: 0.16)

    static func animation(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : spring
    }
}
