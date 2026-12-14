import SwiftUI

/// The Conversation pane's color contract (RFC 0023, `chat-view.html`).
///
/// The transcript follows the workbench's neutral dark scale rather than the
/// kit's warm browns: `card #0B0B0B` is the pane, `raise #141414` is the
/// composer and every panel resting on it, `bubble #1C1C1C` marks the person's
/// message, and `code #111111` holds code and command output. The orange accent
/// is spent in exactly three places — a decision's outline, the "needs you"
/// status dot, and context over 85% — so it never reads as decoration.
///
/// Kept apart from `WarrenColorTokens` on purpose: the workbench's global
/// surface palette (popovers, chrome, inputs) has its own values and consumers,
/// and a chat-only restyle must not repaint the sidebar it sits beside.
public struct WarrenConversationPalette: Sendable {
    /// The pane ground the transcript scrolls on.
    public let card: Color
    /// The composer and the panels stacked on it.
    public let raise: Color
    /// The person's message bubble and inline code.
    public let bubble: Color
    /// Fenced code, command output, and a decision's command text.
    public let code: Color
    /// Separators and quiet rules.
    public let line: Color
    /// Control and card outlines.
    public let line2: Color
    /// Answer, person's message, composer text.
    public let ink: Color
    /// Step names, file paths, table cells.
    public let ink2: Color
    /// The work trail, reasoning, and chip labels.
    public let ink3: Color
    /// Placeholders, footer icons, and times.
    public let ink4: Color
    /// The outline a focused control lifts to.
    public let focus: Color
    /// The quote rule inside a message bubble.
    public let quote: Color
    /// Hover fill for quiet rows.
    public let hover: Color
    /// Pressed fill for quiet rows.
    public let press: Color
    /// The one attention hue: decisions, the "needs you" dot, context > 85%.
    public let accent: Color
    public let green: Color
    public let red: Color
    public let blue: Color

    /// Calm neutral dark scale: deep canvas, soft surface elevation steps, and
    /// hairline dividers so prose carries the page rather than box outlines.
    public static let dark = WarrenConversationPalette(
        card: WarrenColorTokens.hex(0x0A0A_0B),
        raise: WarrenColorTokens.hex(0x1212_14),
        bubble: WarrenColorTokens.hex(0x1A1A_1E),
        code: WarrenColorTokens.hex(0x1111_14),
        line: Color.white.opacity(0.07),
        line2: Color.white.opacity(0.11),
        ink: WarrenColorTokens.hex(0xECEC_EF),
        ink2: WarrenColorTokens.hex(0xC9C9_D0),
        ink3: WarrenColorTokens.hex(0x8D8D_96),
        ink4: WarrenColorTokens.hex(0x6464_6D),
        focus: Color.white.opacity(0.22),
        quote: Color.white.opacity(0.20),
        hover: Color.white.opacity(0.045),
        press: Color.white.opacity(0.085),
        accent: WarrenColorTokens.hex(0xE574_3A),
        green: WarrenColorTokens.hex(0x52C4_7B),
        red: WarrenColorTokens.hex(0xEB6A_63),
        blue: WarrenColorTokens.hex(0x6BA4_FF)
    )

    /// Crisp zinc light scale: clean white ground, soft tonal surfaces, and
    /// restrained contrast that keeps long transcripts calm to read.
    public static let light = WarrenConversationPalette(
        card: WarrenColorTokens.hex(0xFFFF_FF),
        raise: WarrenColorTokens.hex(0xFAFA_FB),
        bubble: WarrenColorTokens.hex(0xF1F1_F4),
        code: WarrenColorTokens.hex(0xF6F6_F8),
        line: Color.black.opacity(0.07),
        line2: Color.black.opacity(0.12),
        ink: WarrenColorTokens.hex(0x1818_1B),
        ink2: WarrenColorTokens.hex(0x3F3F_46),
        ink3: WarrenColorTokens.hex(0x7171_7A),
        ink4: WarrenColorTokens.hex(0x8E8E_97),
        focus: Color.black.opacity(0.24),
        quote: Color.black.opacity(0.20),
        hover: Color.black.opacity(0.04),
        press: Color.black.opacity(0.075),
        accent: WarrenColorTokens.hex(0xC256_2B),
        green: WarrenColorTokens.hex(0x1D7A_48),
        red: WarrenColorTokens.hex(0xC42B_23),
        blue: WarrenColorTokens.hex(0x2563_EB)
    )

    public static func resolved(for colorScheme: ColorScheme) -> Self {
        colorScheme == .light ? light : dark
    }
}
