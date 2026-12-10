import SwiftUI
import WarrenDesignSystem

/// The one shape every empty content card takes: a mark in a tile, a title,
/// a line of explanation, then the way forward — buttons, or the shortcuts
/// that do the same. A stage that is a beginning rather than a message has no
/// mark: there is nothing to illustrate, only somewhere to go.
///
/// The content card used to say "nothing here" five different ways: a light
/// 20pt title with no mark when no Workspace was selected, a bare spinner
/// while connecting, a floating server glyph when the Host was gone, and a
/// column of plain-text shortcuts when a Workspace had no Session. One stage
/// keeps the mark, the type and the spacing the same, so each state differs
/// only in what it says.
public struct WarrenDesktopEmptyStage<Actions: View>: View {
    public enum Mark {
        case symbol(String)
        /// A Host on its way: the tile holds the spinner instead of a glyph.
        case progress
        /// A problem: the glyph takes the warning tone.
        case warning(String)
    }

    public struct Hint: Identifiable {
        public let keys: String
        public let label: String
        public let action: (() -> Void)?
        public var id: String { keys }

        public init(keys: String, label: String, action: (() -> Void)? = nil) {
            self.keys = keys
            self.label = label
            self.action = action
        }
    }

    let mark: Mark?
    let title: String
    let message: String?
    let hints: [Hint]
    @ViewBuilder let actions: () -> Actions

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    public init(
        mark: Mark? = nil,
        title: String,
        message: String? = nil,
        hints: [Hint] = [],
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.mark = mark
        self.title = title
        self.message = message
        self.hints = hints
        self.actions = actions
    }

    public var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        VStack(spacing: 0) {
            if let mark {
                tile(mark, tokens: tokens, t3: t3)
                    // T3 `EmptyMedia`: `mb-6` (24pt).
                    .padding(.bottom, 24)
            }

            Text(title)
                .font(WarrenTypography.emptyStageTitle)
                .foregroundStyle(t3.foreground)
                .multilineTextAlignment(.center)

            if let message {
                Text(message)
                    .font(WarrenTypography.emptyStageMessage)
                    .foregroundStyle(t3.secondaryLabel)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    // T3 `EmptyDescription`: `mt-1` (4pt).
                    .padding(.top, 4)
            }

            // A stage without buttons must not keep their padding, or the
            // hints float away from the message they belong to.
            if Actions.self != EmptyView.self {
                HStack(spacing: 8) {
                    actions()
                }
                .padding(.top, 20)
            }

            if !hints.isEmpty {
                hintRow(t3: t3)
                    .padding(.top, 20)
            }
        }
        // T3 `EmptyHeader` / `EmptyContent`: `max-w-sm` (384pt) centered.
        .frame(maxWidth: 384)
        .padding(.horizontal, WarrenSpacing.large)
        // The card sits below the tab bar; lift the stage so its optical
        // centre lands on the window's rather than the card's.
        .padding(.bottom, 48)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }

    /// T3 `EmptyMedia variant="icon"`: 36×36 r6 front tray backed by two
    /// ghost trays rotated ±10° and scaled to 84%.
    private func tile(_ mark: Mark, tokens: WarrenColorTokens, t3: WarrenDesktopT3Theme) -> some View {
        let shape = RoundedRectangle(cornerRadius: WarrenRadius.sm, style: .continuous)
        let ghostFill = colorScheme == .dark ? Color(warrenHex: 0x0B0B_0B) : Color.black.opacity(0.025)
        let frontFill = colorScheme == .dark ? Color(warrenHex: 0x1111_11) : Color.white
        let border = t3.hairline

        return ZStack {
            shape
                .fill(ghostFill)
                .overlay(shape.strokeBorder(border.opacity(0.8), lineWidth: 1))
                .frame(width: 36, height: 36)
                .scaleEffect(0.84)
                .rotationEffect(.degrees(-10))
                .offset(x: -10, y: 2)

            shape
                .fill(ghostFill)
                .overlay(shape.strokeBorder(border.opacity(0.8), lineWidth: 1))
                .frame(width: 36, height: 36)
                .scaleEffect(0.84)
                .rotationEffect(.degrees(10))
                .offset(x: 10, y: 2)

            Group {
                switch mark {
                case .symbol(let name):
                    WarrenKubaiIcon(systemName: name)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(t3.foreground)
                case .progress:
                    WarrenLoadingIndicator(size: 18, accessibilityLabel: title)
                case .warning(let name):
                    WarrenKubaiIcon(systemName: name)
                        .font(.system(size: 18, weight: .regular))
                        .foregroundStyle(tokens.warning)
                }
            }
            .frame(width: 36, height: 36)
            .background(shape.fill(frontFill))
            .overlay(shape.strokeBorder(border, lineWidth: 1))
        }
        .accessibilityHidden(true)
    }

    /// Shortcut actions rendered in T3 `h-7` (28pt) outline button shells.
    private func hintRow(t3: WarrenDesktopT3Theme) -> some View {
        let shape = RoundedRectangle(cornerRadius: WarrenRadius.sm, style: .continuous)
        let fill = colorScheme == .dark ? Color.white.opacity(0.035) : Color.white
        return HStack(spacing: 8) {
            ForEach(hints) { hint in
                let label = HStack(spacing: 8) {
                    Text(hint.label)
                        .font(WarrenTypography.ui(size: 13, weight: .medium))
                        .foregroundStyle(t3.foreground)
                    WarrenKeycap(hint.keys)
                }
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(shape.fill(fill))
                .overlay(shape.strokeBorder(t3.controlBorder, lineWidth: 1))
                .contentShape(shape)

                if let action = hint.action {
                    Button(action: action) { label }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(hint.label) (\(hint.keys))")
                } else {
                    label
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(hint.keys): \(hint.label)")
                }
            }
        }
    }
}

public extension WarrenDesktopEmptyStage where Actions == EmptyView {
    init(mark: Mark? = nil, title: String, message: String? = nil, hints: [Hint] = []) {
        self.init(mark: mark, title: title, message: message, hints: hints) { EmptyView() }
    }
}
