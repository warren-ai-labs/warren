import SwiftUI
import WarrenDesignSystem
import WarrenDomain

/// Agent state as one mark: a dot for the states that need nothing, a glyph
/// badge for the ones that want a person.
struct WarrenDesktopActivityIndicator: View {
    let mark: WarrenActivityMark
    var dotSize: CGFloat = 7
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        WarrenActivityMarkView(
            mark: mark,
            color: mark.color(WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)),
            dotSize: dotSize
        )
    }
}
