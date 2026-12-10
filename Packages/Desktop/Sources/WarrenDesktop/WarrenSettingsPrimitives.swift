import AppKit
import SwiftUI
import WarrenDesignSystem

// MARK: - Palette

/// The Settings page's own surface colors, taken from the redesign spec.
///
/// Settings deliberately does not follow the window's glass material: the spec
/// keeps it opaque so a group box reads as one object. The values are therefore
/// resolved per appearance and never blended, which also keeps the colored
/// navigation tiles legible on both grounds.
struct WarrenSettingsPalette {
    let windowBackdrop: Color
    let card: Color
    let cardBorder: Color
    let box: Color
    let boxBorder: Color
    let rowDivider: Color

    let ink: Color
    let inkBody: Color
    let inkQuiet: Color
    let inkFaint: Color
    let meta: Color
    let icon: Color

    let hover: Color
    let selected: Color

    let controlFill: Color
    let controlBorder: Color
    let controlSelected: Color
    let controlSelectedBorder: Color
    let segmentedTrack: Color
    let segmentedSelected: Color
    let segmentedBorder: Color

    let field: Color
    let fieldBorder: Color
    let fieldFocusBorder: Color
    let fieldErrorBorder: Color

    let primaryFill: Color
    let primaryText: Color
    let secondaryFill: Color
    let secondaryBorder: Color
    let secondaryText: Color
    let plainText: Color

    let dangerText: Color
    let errorText: Color
    let success: Color
    let warning: Color
    let info: Color
    let focusRing: Color

    let switchOffTrack: Color
    let switchOffBorder: Color
    let switchOffKnob: Color
    let switchOnTrack: Color
    let switchOnKnob: Color

    static func resolved(for colorScheme: ColorScheme) -> Self {
        colorScheme == .light ? .light : .dark
    }

    /// Every value is derived from `WarrenDesktopT3Theme` so Settings shares the
    /// exact same neutral ladder, sidebar ground, and accent as the main window.
    static let dark = Self.make(from: .dark, isLight: false)
    static let light = Self.make(from: .light, isLight: true)

    static func make(from tokens: WarrenColorTokens, isLight: Bool) -> Self {
        let t3 = WarrenDesktopT3Theme(colorScheme: isLight ? .light : .dark)
        let fg = t3.foreground
        let muted = t3.secondaryLabel
        let faint = t3.faintLabel
        let primary = t3.primary
        let danger = t3.failedTint
        let controlFill: Color = isLight ? .white : Color.white.opacity(0.035)
        let controlSelected: Color = isLight ? t3.segmentedTrack : Color.white.opacity(0.12)
        let controlSelectedBorder: Color = isLight ? t3.controlBorder : Color.white.opacity(0.16)
        return Self(
            windowBackdrop: t3.canvasBackground,
            card: t3.canvasBackground,
            cardBorder: t3.hairline,
            box: isLight ? .white : Color.white.opacity(0.025),
            boxBorder: isLight ? Color.black.opacity(0.07) : Color.white.opacity(0.06),
            rowDivider: isLight ? Color.black.opacity(0.06) : Color.white.opacity(0.05),
            ink: fg,
            inkBody: fg,
            inkQuiet: muted,
            inkFaint: faint,
            meta: muted,
            icon: muted,
            hover: isLight ? Color.black.opacity(0.04) : Color.white.opacity(0.04),
            selected: isLight ? Color.black.opacity(0.07) : t3.rowActive,
            controlFill: controlFill,
            controlBorder: t3.controlBorder,
            controlSelected: controlSelected,
            controlSelectedBorder: controlSelectedBorder,
            segmentedTrack: t3.segmentedTrack,
            segmentedSelected: t3.segmentedSelected,
            segmentedBorder: t3.segmentedBorder,
            field: controlFill,
            fieldBorder: t3.controlBorder,
            fieldFocusBorder: primary,
            fieldErrorBorder: danger.opacity(0.65),
            primaryFill: primary,
            primaryText: .white,
            secondaryFill: controlFill,
            secondaryBorder: t3.controlBorder,
            secondaryText: fg,
            plainText: muted,
            dangerText: danger,
            errorText: danger,
            success: t3.doneTint,
            warning: t3.warningTint,
            info: t3.workingTint,
            focusRing: primary,
            switchOffTrack: t3.controlBorder,
            switchOffBorder: .clear,
            switchOffKnob: isLight ? .white : muted,
            switchOnTrack: primary,
            switchOnKnob: isLight ? .white : t3.canvasBackground
        )
    }
}

// MARK: - Status

enum WarrenStatusTone: Equatable {
    case ok
    case warning
    case failed
    case busy
}

/// The 7pt corner dot. A status is a dot before it is a word.
///
/// The dot is centred on its own frame; the caller places it on the corner it
/// belongs to. Busy work pulses through `WarrenStatusIndicator`, whose ring is
/// driven by Core Animation and follows Reduce Motion as it changes, rather
/// than a SwiftUI `repeatForever` that redraws the whole hosting view.
struct WarrenSettingsStatusDot: View {
    let tone: WarrenStatusTone
    var ring: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        ZStack {
            Circle()
                .fill(ring)
                .frame(width: 10, height: 10)
            switch tone {
            case .busy:
                WarrenStatusIndicator(
                    color: palette.inkQuiet,
                    isActive: true,
                    size: 7,
                    intensity: .quiet,
                    accessibilityLabel: "Busy"
                )
            case .ok:
                Circle().fill(palette.success).frame(width: 7, height: 7)
            case .warning:
                Circle().fill(palette.warning).frame(width: 7, height: 7)
            case .failed:
                Circle().fill(palette.dangerText).frame(width: 7, height: 7)
            }
        }
        .frame(width: 10, height: 10)
        .accessibilityHidden(true)
    }
}

/// A status read-out placed after an action: one line saying what happened.
struct WarrenSettingsStatusLine: View {
    let tone: WarrenStatusTone
    let text: String
    var isError = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        HStack(spacing: 6) {
            if tone != .busy {
                Circle()
                    .fill(dotColor(palette))
                    .frame(width: 7, height: 7)
            }
            Text(text)
                .font(WarrenTypography.settingsMeta)
                .foregroundStyle(isError ? palette.errorText : palette.inkQuiet)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func dotColor(_ palette: WarrenSettingsPalette) -> Color {
        switch tone {
        case .ok: palette.success
        case .warning: palette.warning
        case .failed: palette.dangerText
        case .busy: palette.inkQuiet
        }
    }
}

// MARK: - Metrics

/// Shared sizes, so a control in one group lines up with its peers in the
/// next instead of each page picking its own width.
enum WarrenSettingsMetrics {
    /// Every text field that sits at the end of a row.
    static let fieldWidth: CGFloat = 320
    /// Every drop-down. One width, so the column has one right edge.
    static let controlWidth: CGFloat = 180
    /// How wide a paragraph may run before it stops. A footnote that spanned
    /// the page read as a banner rather than as an explanation.
    static let readingWidth: CGFloat = 560
}

// MARK: - Group

/// One rounded box of settings rows, with an optional noun heading above it and
/// an optional footnote below it.
///
/// The box holds no nested boxes: a group is the unit. Rows inside are
/// separated by a full-bleed hairline.
struct WarrenSettingsGroup<Content: View>: View {
    private let title: String?
    private let accessory: String?
    private let footnote: String?
    private let content: Content

    @Environment(\.colorScheme) private var colorScheme

    init(
        _ title: String? = nil,
        accessory: String? = nil,
        footnote: String? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.accessory = accessory
        self.footnote = footnote
        self.content = content()
    }

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack(alignment: .center, spacing: 8) {
                    Text(title)
                        .font(WarrenTypography.ui(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.meta)
                    Spacer(minLength: 8)
                    if let accessory {
                        Text(accessory)
                            .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                            .foregroundStyle(palette.inkFaint)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .padding(.bottom, 8)
            }

            VStack(alignment: .leading, spacing: 0) {
                content
                if let footnote {
                    Text(footnote)
                        .font(WarrenTypography.settingsMeta)
                        .lineSpacing(3)
                        .foregroundStyle(palette.meta)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: WarrenSettingsMetrics.readingWidth, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.bottom, 12)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.box)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(palette.boxBorder, lineWidth: 1)
            }
        }
    }
}

/// A full-bleed hairline between two rows of a group.
struct WarrenSettingsRowDivider: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Rectangle()
            .fill(WarrenSettingsPalette.resolved(for: colorScheme).rowDivider)
            .frame(height: 1)
    }
}

// MARK: - Row

/// A settings row: a title and an optional explanation on the left, one control
/// on the right.
struct WarrenSettingsRow<Control: View>: View {
    private let title: String
    private let description: String
    private let leading: AnyView?
    private let control: Control
    private let isEnabled: Bool
    private let onRowTap: (() -> Void)?

    @Environment(\.colorScheme) private var colorScheme

    init(
        _ title: String,
        description: String? = nil,
        isEnabled: Bool = true,
        onRowTap: (() -> Void)? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.description = description ?? ""
        self.leading = nil
        self.isEnabled = isEnabled
        self.onRowTap = onRowTap
        self.control = control()
    }

    init<Leading: View>(
        _ title: String,
        description: String? = nil,
        leading: Leading,
        isEnabled: Bool = true,
        onRowTap: (() -> Void)? = nil,
        @ViewBuilder control: () -> Control
    ) {
        self.title = title
        self.description = description ?? ""
        self.leading = AnyView(leading)
        self.isEnabled = isEnabled
        self.onRowTap = onRowTap
        self.control = control()
    }

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        HStack(alignment: .center, spacing: 24) {
            if let leading {
                leading
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(WarrenTypography.ui(size: 13, weight: .medium))
                    .lineSpacing(2)
                    .foregroundStyle(palette.ink)
                    .frame(minHeight: 18, alignment: .leading)
                if !description.isEmpty {
                    Text(description)
                        .font(WarrenTypography.ui(size: 12, weight: .regular))
                        .lineSpacing(3)
                        .foregroundStyle(palette.meta)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 480, minHeight: 16, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { onRowTap?() }

            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        // Disabled rows stay readable: at 0.42 the Launch Commands list's
        // unavailable preset could not be read at all. The switch keeps its
        // own state visible, and the row says why by being visibly quieter.
        .opacity(isEnabled ? 1 : 0.55)
        .allowsHitTesting(isEnabled)
    }
}

/// A row whose whole title area toggles the switch, as the spec requires.
struct WarrenSettingsToggleRow: View {
    let title: String
    let description: String?
    @Binding var isOn: Bool
    var isEnabled: Bool = true
    var accessibilityID: String? = nil

    var body: some View {
        WarrenSettingsRow(
            title,
            description: description,
            isEnabled: isEnabled,
            onRowTap: { isOn.toggle() }
        ) {
            WarrenSettingsSwitch(isOn: $isOn, isEnabled: isEnabled)
                .accessibilityLabel(title)
                .accessibilityIdentifier(accessibilityID ?? "")
                .warrenSemanticElement(
                    id: accessibilityID ?? title,
                    role: .button,
                    label: title,
                    value: isOn ? "On" : "Off",
                    isEnabled: isEnabled,
                    isSelected: isOn,
                    action: { isOn.toggle() }
                )
        }
    }
}

// MARK: - Switch

struct WarrenSettingsSwitch: View {
    @Binding var isOn: Bool
    var isEnabled = true

    var body: some View {
        Toggle("", isOn: $isOn)
            .labelsHidden()
            .toggleStyle(WarrenSettingsSwitchStyle())
            .disabled(!isEnabled)
    }
}

struct WarrenSettingsSwitchStyle: ToggleStyle {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        Button {
            configuration.isOn.toggle()
        } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? palette.switchOnTrack : palette.switchOffTrack)
                    .frame(width: 30, height: 18)
                Circle()
                    .fill(configuration.isOn ? palette.switchOnKnob : palette.switchOffKnob)
                    .frame(width: 14, height: 14)
                    .padding(2)
            }
            .animation(
                reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.78),
                value: configuration.isOn
            )
        }
        .buttonStyle(.plain)
        // A locked switch does not fade itself: the row it sits in fades as
        // a whole, once, at 0.42, so the switch still shows which way it is
        // set instead of nearly vanishing under a second fade.
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

// MARK: - Segmented

/// Two or three mutually exclusive options, applied immediately.
struct WarrenSettingsSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var accessibilityID: String? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                segment(option.value, label: option.label, palette: palette)
            }
        }
        .padding(2)
        .background(palette.segmentedTrack)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        // The selection moves at once: the spec keeps a segmented control
        // still, with no plate sliding between segments.
        .accessibilityIdentifier(accessibilityID ?? "")
    }

    private func segment(_ value: Value, label: String, palette: WarrenSettingsPalette) -> some View {
        let isSelected = selection == value
        return Button {
            selection = value
        } label: {
            Text(label)
                .font(WarrenTypography.ui(size: 12, weight: .medium))
                .foregroundStyle(isSelected ? palette.ink : palette.inkQuiet)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(palette.segmentedSelected)
                    }
                }
                .overlay {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(palette.segmentedBorder, lineWidth: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

// MARK: - Picker

/// A drop-down that shows the current value and opens the shared floating
/// surface with a checkmark on the current row.
///
/// The trigger is a real button, so it sits in the key-view loop and
/// VoiceOver can press it; the list answers the arrow keys and Return, and a
/// choice closes it, as every menu in the app does.
struct WarrenSettingsPicker<Value: Hashable>: View {
    let label: String
    let value: String
    let options: [(value: Value, label: String, detail: String?)]
    @Binding var selection: Value
    var monospaced = false
    /// One width for every drop-down on every page. It used to open at 120 and
    /// grow to 240 with its label, so the right edge of the column moved from
    /// row to row and "Dark" sat in a different box from a font family name.
    var minWidth: CGFloat = WarrenSettingsMetrics.controlWidth
    var maxWidth: CGFloat = WarrenSettingsMetrics.controlWidth
    var sourceNote: String? = nil
    var accessibilityID: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool
    @State private var isPresented = false

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        Button {
            isPresented.toggle()
        } label: {
            HStack(spacing: 8) {
                Text(value)
                    .font(monospaced
                        ? .system(size: 12.5, design: .monospaced)
                        : WarrenTypography.ui(size: 14, weight: .regular))
                    .foregroundStyle(palette.inkBody)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                WarrenDesktopLucideGlyph(kind: .chevronDown, size: 14, lineWidth: 1.75)
                    .foregroundStyle(palette.inkQuiet.opacity(0.7))
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(minWidth: minWidth, maxWidth: maxWidth, minHeight: 32)
            .background(palette.controlFill)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isFocused ? palette.focusRing : palette.controlBorder, lineWidth: 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .warrenTooltip(value)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityIdentifier(accessibilityID ?? "")
        .warrenMenuPanel(isPresented: $isPresented, width: WarrenDesktopMenuMetrics.menuWidth) {
            WarrenSettingsPickerPanel(
                options: options,
                selection: $selection,
                sourceNote: sourceNote,
                onChoose: { isPresented = false }
            )
        }
    }
}

/// The picker's list: the menu's check rows, with one highlighted row that
/// the pointer and the arrow keys share.
private struct WarrenSettingsPickerPanel<Value: Hashable>: View {
    let options: [(value: Value, label: String, detail: String?)]
    @Binding var selection: Value
    let sourceNote: String?
    let onChoose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hot: Int?
    @State private var hotFromKeyboard = false

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                let isChecked = selection == option.value
                Button {
                    choose(index)
                } label: {
                    HStack(spacing: WarrenDesktopMenuMetrics.checkSpacing) {
                        WarrenDesktopMenuCheckColumn(isChecked: isChecked)
                        Text(option.label)
                            .font(WarrenTypography.popoverItem)
                            .foregroundStyle(palette.inkBody)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        if let detail = option.detail {
                            Text(detail)
                                .font(WarrenTypography.popoverMeta)
                                .foregroundStyle(palette.meta)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
                    .frame(maxWidth: .infinity, minHeight: WarrenDesktopMenuMetrics.rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .id(index)
                .buttonStyle(WarrenDesktopMenuRowStyle(forceHover: hot == index))
                .onHover { inside in
                    hotFromKeyboard = false
                    hot = inside ? index : (hot == index ? nil : hot)
                }
                .accessibilityAddTraits(isChecked ? .isSelected : [])
            }

            if let sourceNote {
                Text(sourceNote)
                    .font(WarrenTypography.popoverMeta)
                    .foregroundStyle(palette.meta)
                    .padding(.horizontal, WarrenDesktopMenuMetrics.rowHorizontalPadding)
                    .padding(.top, 4)
            }
        }
        .preference(
            key: WarrenDesktopMenuHotItemKey.self,
            value: hotFromKeyboard ? hot : nil
        )
        .overlay { WarrenDesktopKeyCatcher(onKey: handle) }
    }

    private func choose(_ index: Int) {
        guard options.indices.contains(index) else { return }
        selection = options[index].value
        onChoose()
    }

    private func handle(_ event: NSEvent) -> Bool {
        guard !options.isEmpty else { return false }
        switch event.keyCode {
        case 125: // down
            hotFromKeyboard = true
            hot = ((hot ?? currentIndex ?? -1) + 1) % options.count
        case 126: // up
            hotFromKeyboard = true
            hot = ((hot ?? currentIndex ?? options.count) - 1 + options.count) % options.count
        case 115: // home
            hotFromKeyboard = true
            hot = 0
        case 119: // end
            hotFromKeyboard = true
            hot = options.count - 1
        case 36, 76: // return
            guard let hot else { return true }
            choose(hot)
        default:
            return false
        }
        return true
    }

    /// The row the list opened on, so the first arrow moves from the value
    /// already chosen rather than from the top.
    private var currentIndex: Int? {
        options.firstIndex { $0.value == selection }
    }
}

// MARK: - Stepper

struct WarrenSettingsStepper: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var unit: String? = nil
    var display: (Double) -> String
    var accessibilityID: String? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        HStack(spacing: 0) {
            stepButton(symbol: "minus", enabled: value > range.lowerBound, palette: palette) {
                value = max(range.lowerBound, value - step)
            }
            Rectangle().fill(palette.controlBorder).frame(width: 1, height: 32)
            HStack(spacing: 2) {
                Text(display(value))
                    .font(WarrenTypography.settingsMeta)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkBody)
                if let unit {
                    Text(unit)
                        .font(WarrenTypography.settingsMeta)
                        .foregroundStyle(palette.inkFaint)
                }
            }
            .frame(minWidth: 44)
            .frame(height: 32)
            Rectangle().fill(palette.controlBorder).frame(width: 1, height: 32)
            stepButton(symbol: "plus", enabled: value < range.upperBound, palette: palette) {
                value = min(range.upperBound, value + step)
            }
        }
        .background(palette.controlFill)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(palette.controlBorder, lineWidth: 1)
        }
        .accessibilityIdentifier(accessibilityID ?? "")
    }

    private func stepButton(
        symbol: String,
        enabled: Bool,
        palette: WarrenSettingsPalette,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            WarrenKubaiIcon(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkQuiet)
                .frame(width: 28, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(WarrenChromeButtonStyle())
        .disabled(!enabled)
        .accessibilityLabel(symbol == "minus" ? "Decrease" : "Increase")
    }
}

// MARK: - Input

/// A text field whose machine-read values render in the monospaced face.
struct WarrenSettingsTextField: View {
    let placeholder: String
    @Binding var text: String
    var isSecure = false
    var monospaced = false
    var width: CGFloat? = nil
    var errorMessage: String? = nil
    var isEnabled = true
    var onSubmit: (() -> Void)? = nil
    var accessibilityID: String? = nil

    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var isFocused: Bool

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        VStack(alignment: .leading, spacing: 4) {
            field(palette: palette)
                .frame(width: width)
                .frame(minHeight: 32)
                // The plain field only takes clicks on its line of text, so a
                // click on the box's padding used to do nothing at all. The
                // catcher sits behind the field, so clicks on the text still
                // place the caret.
                .background {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture { isFocused = true }
                }
                .background(palette.field)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(borderColor(palette), lineWidth: 1)
                }

            if let errorMessage {
                Text(errorMessage)
                    .font(WarrenTypography.settingsMeta)
                    .foregroundStyle(palette.errorText)
            }
        }
        // Disabled rows stay readable: at 0.42 the Launch Commands list's
        // unavailable preset could not be read at all. The switch keeps its
        // own state visible, and the row says why by being visibly quieter.
        .opacity(isEnabled ? 1 : 0.55)
        .allowsHitTesting(isEnabled)
        .accessibilityIdentifier(accessibilityID ?? "")
    }

    @ViewBuilder
    private func field(palette: WarrenSettingsPalette) -> some View {
        let font: Font = monospaced
            ? .system(size: 12, design: .monospaced)
            : WarrenTypography.ui(size: 13, weight: .regular)
        Group {
            if isSecure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(font)
        .foregroundStyle(palette.inkBody)
        .focused($isFocused)
        .onSubmit { onSubmit?() }
        .padding(.horizontal, 8)
    }

    private func borderColor(_ palette: WarrenSettingsPalette) -> Color {
        if errorMessage != nil { return palette.fieldErrorBorder }
        if isFocused { return palette.fieldFocusBorder }
        return palette.fieldBorder
    }
}

/// A read-only machine value with a copy affordance.
struct WarrenSettingsReadout: View {
    let value: String
    var copyable = false
    var maxWidth: CGFloat = 320

    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var copyFeedback = WarrenCopyFeedback.shared

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        let copied = copyFeedback.confirms("settings.readout.\(value)")
        HStack(spacing: 6) {
            Text(value)
                .font(WarrenTypography.codeSmall)
                .foregroundStyle(palette.inkBody)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: maxWidth, alignment: .trailing)
                .warrenTooltip(value)
            if copyable {
                WarrenSettingsInlineButton(
                    systemImage: copied ? "checkmark" : "doc.on.doc",
                    label: copied ? "Copied" : "Copy"
                ) {
                    copyFeedback.copy(value, confirmingIn: "settings.readout.\(value)")
                }
            }
        }
    }
}

// MARK: - Buttons

enum WarrenSettingsButtonKind {
    case primary
    case secondary
    case plain
    case danger
}

/// Settings' buttons are the app's buttons: a primary, a secondary and a
/// destructive action look and behave here exactly as they do in a dialog.
/// Only the text-only `plain` kind, which the shared styles have no peer
/// for, draws itself.
struct WarrenSettingsButtonStyle: ButtonStyle {
    let kind: WarrenSettingsButtonKind

    func makeBody(configuration: Configuration) -> some View {
        WarrenSettingsT3ButtonBody(kind: kind, configuration: configuration)
    }
}

/// T3 Code-aligned Settings button (`h-8`, `rounded-lg`, crisp outline/primary/ghost).
private struct WarrenSettingsT3ButtonBody: View {
    let kind: WarrenSettingsButtonKind
    let configuration: ButtonStyleConfiguration

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        let shape = RoundedRectangle(cornerRadius: kind == .primary ? WarrenRadius.sm : 7, style: .continuous)
        let hot = hovering && isEnabled
        let pressed = configuration.isPressed && isEnabled

        configuration.label
            .font(WarrenTypography.ui(size: 13, weight: .medium))
            .foregroundStyle(foreground(palette: palette, hot: hot))
            .padding(.horizontal, kind == .plain ? 8 : 12)
            .frame(minHeight: 32)
            .background {
                shape.fill(background(palette: palette, hot: hot, pressed: pressed))
            }
            .overlay(alignment: .top) {
                if kind == .primary, !(isFocused && isEnabled) {
                    Rectangle()
                        .fill(Color.white.opacity(0.16))
                        .frame(height: 1)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(shape)
            .overlay {
                if isFocused, isEnabled {
                    shape.strokeBorder(palette.focusRing, lineWidth: 1)
                } else if let border = borderColor(palette: palette, hot: hot) {
                    shape.strokeBorder(border, lineWidth: 1)
                }
            }
            .contentShape(shape)
            .opacity(isEnabled ? 1 : (kind == .primary ? 0.50 : 0.45))
            .onHover { hovering = $0 }
    }

    private func foreground(palette: WarrenSettingsPalette, hot: Bool) -> Color {
        switch kind {
        case .primary: palette.primaryText
        case .secondary: palette.ink
        case .danger: palette.dangerText
        case .plain: hot ? palette.ink : palette.plainText
        }
    }

    private func background(palette: WarrenSettingsPalette, hot: Bool, pressed: Bool) -> Color {
        switch kind {
        case .primary:
            return pressed ? palette.primaryFill.opacity(0.85) : (hot ? palette.primaryFill.opacity(0.90) : palette.primaryFill)
        case .secondary:
            return pressed ? palette.selected : (hot ? palette.hover : palette.secondaryFill)
        case .danger:
            return pressed ? palette.dangerText.opacity(0.18) : (hot ? palette.dangerText.opacity(0.12) : palette.secondaryFill)
        case .plain:
            return pressed ? palette.selected : (hot ? palette.hover : .clear)
        }
    }

    private func borderColor(palette: WarrenSettingsPalette, hot: Bool) -> Color? {
        switch kind {
        case .primary: nil
        case .secondary: palette.secondaryBorder
        case .danger: hot ? palette.dangerText.opacity(0.45) : palette.secondaryBorder
        case .plain: nil
        }
    }
}

/// A small icon-only action that stays inside its row.
struct WarrenSettingsInlineButton: View {
    let systemImage: String
    let label: String
    var isActive = false
    var action: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        Button(action: action) {
            WarrenKubaiIcon(systemName: systemImage)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(hovering || isActive ? palette.ink : palette.inkQuiet)
                .frame(width: 22, height: 22)
                .background {
                    RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                        .fill(hovering ? palette.controlSelected : .clear)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .warrenTooltip(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Width

extension View {
    /// Writes this view's laid-out width into `width`, so a layout can choose
    /// its columns from the room it actually has instead of a guessed constant.
    ///
    /// Only for views whose width comes from their container (a flexible
    /// frame), never from their own content; otherwise the measurement feeds
    /// back into the layout it measures.
    func warrenMeasureWidth(_ width: Binding<CGFloat>) -> some View {
        background {
            GeometryReader { proxy in
                Color.clear
                    .onAppear { width.wrappedValue = proxy.size.width }
                    .onChange(of: proxy.size.width) { width.wrappedValue = $0 }
            }
        }
    }
}

// MARK: - List row

/// One entry in a list of like things: presets, devices, editors.
struct WarrenSettingsListRow<Leading: View, Trailing: View>: View {
    let title: String
    let subtitle: String?
    var isDimmed = false
    let leading: Leading
    let trailing: Trailing

    @Environment(\.colorScheme) private var colorScheme

    init(
        title: String,
        subtitle: String? = nil,
        isDimmed: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.isDimmed = isDimmed
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        HStack(alignment: .center, spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(WarrenTypography.settingsBodyEmphasis)
                    .foregroundStyle(isDimmed ? palette.inkFaint : palette.inkBody)
                if let subtitle {
                    Text(subtitle)
                        .font(WarrenTypography.settingsMeta)
                        .foregroundStyle(palette.meta)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: subtitle == nil ? 42 : 48)
        .opacity(isDimmed ? 0.75 : 1)
    }
}

/// The empty state of a list: one quiet line.
struct WarrenSettingsEmptyRow: View {
    let text: String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(text)
            .font(WarrenTypography.settingsMeta)
            .foregroundStyle(WarrenSettingsPalette.resolved(for: colorScheme).meta)
            .padding(.horizontal, 16)
            .frame(minHeight: 44, alignment: .leading)
    }
}

// MARK: - Reveal

/// Content that a row's action produces, inserted directly under the trigger
/// rather than in a sheet.
/// A short-lived credential's remaining life, as a thin bar under its text.
/// An invite and a pairing PIN both expire on their own, so the row shows how
/// long is left instead of only a sentence.
struct WarrenSettingsCountdownBar: View {
    let expiresAt: Date?
    let total: Int

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = WarrenSettingsPalette.resolved(for: colorScheme)
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(
                0,
                expiresAt.map { $0.timeIntervalSince(context.date) } ?? Double(total)
            )
            let fraction = total > 0 ? min(1, remaining / Double(total)) : 0
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(palette.controlFill)
                    Capsule()
                        .fill(palette.ink.opacity(0.45))
                        .frame(width: proxy.size.width * fraction)
                }
            }
            .frame(height: 4)
        }
        .accessibilityHidden(true)
    }
}

struct WarrenSettingsReveal<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(.vertical, 16)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Token chip

/// A fixed snippet that inserts a token into a template field.
struct WarrenSettingsTokenChip: View {
    let token: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            WarrenDesktopCodeChip(text: token)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Insert \(token)")
    }
}

// MARK: - Shortcut

/// A chord, as one run of quiet text.
///
/// It used to be one 18×18 cap per key, which is the same decoration the menus
/// stopped drawing: two boxes for `⌘D` beside a row label read as a second
/// control. The glyphs are the key.
struct WarrenSettingsKeycaps: View {
    let keys: [String]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Text(keys.joined())
            .font(WarrenTypography.codeSmall)
            .foregroundStyle(WarrenSettingsPalette.resolved(for: colorScheme).inkQuiet)
            .accessibilityHidden(true)
    }
}
