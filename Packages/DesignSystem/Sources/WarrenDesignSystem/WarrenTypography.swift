#if os(macOS)
import AppKit
#endif
import CoreText
import Foundation
import SwiftUI

/// Interface font preset for Warren's chrome and reading surfaces.
public enum WarrenInterfaceFontPreset: String, CaseIterable, Hashable, Sendable {
    /// Bundled Geist static faces (Regular, Medium, SemiBold, Bold).
    case geist
    /// Native macOS system font (SF Pro).
    case system
    /// Any user-chosen font family installed on this Mac.
    case custom

    public static let defaultValue = Self.geist

    public init(storedValue: String?) {
        self = storedValue.flatMap(Self.init(rawValue:)) ?? .defaultValue
    }

    public var displayName: String {
        switch self {
        case .geist: "Geist"
        case .system: "System"
        case .custom: "Custom"
        }
    }
}

/// Complete interface font preference (preset + optional custom family name).
public struct WarrenInterfaceFontPreference: Equatable, Hashable, Sendable {
    public static let presetKey = "appearance.interfaceFont"
    public static let customFamilyKey = "appearance.interfaceFontCustomFamily"

    public var preset: WarrenInterfaceFontPreset
    public var customFamily: String

    public static let defaultValue = Self(preset: .geist, customFamily: "")

    public init(preset: WarrenInterfaceFontPreset = .defaultValue, customFamily: String = "") {
        self.preset = preset
        self.customFamily = customFamily.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func load(from defaults: UserDefaults = .standard) -> Self {
        Self(
            preset: WarrenInterfaceFontPreset(storedValue: defaults.string(forKey: presetKey)),
            customFamily: defaults.string(forKey: customFamilyKey) ?? ""
        )
    }

    public var effectiveDisplayName: String {
        switch preset {
        case .geist: "Geist"
        case .system: "System (SF Pro)"
        case .custom: customFamily.isEmpty ? "System (SF Pro)" : customFamily
        }
    }
}

/// Observable store that keeps `WarrenTypography` and SwiftUI windows in sync
/// whenever the user changes the interface font in Settings.
@MainActor
public final class WarrenInterfaceFontStore: ObservableObject {
    public static let shared = WarrenInterfaceFontStore()

    @Published public private(set) var preference: WarrenInterfaceFontPreference

    public init(defaults: UserDefaults = .standard) {
        let loaded = WarrenInterfaceFontPreference.load(from: defaults)
        self.preference = loaded
        WarrenTypography.setInterfaceFont(loaded)
    }

    public func update(_ next: WarrenInterfaceFontPreference) {
        let normalized = WarrenInterfaceFontPreference(preset: next.preset, customFamily: next.customFamily)
        WarrenTypography.setInterfaceFont(normalized)
        if preference != normalized {
            preference = normalized
        }
    }

    public func reload(from defaults: UserDefaults = .standard) {
        update(WarrenInterfaceFontPreference.load(from: defaults))
    }
}

private struct WarrenInterfaceFontKey: EnvironmentKey {
    static let defaultValue: WarrenInterfaceFontPreference = .defaultValue
}

public extension EnvironmentValues {
    var warrenInterfaceFont: WarrenInterfaceFontPreference {
        get { self[WarrenInterfaceFontKey.self] }
        set { self[WarrenInterfaceFontKey.self] = newValue }
    }
}

/// System-wide interface typography supporting Geist (default, bundled Regular,
/// Medium, SemiBold, and Bold static faces), macOS System (SF Pro), or any
/// installed Custom family. Monospaced tiers stay reserved for code, paths,
/// and keyboard shortcuts.
public enum WarrenTypography {
    private static let fontFileNames = [
        "Geist-Regular",
        "Geist-Medium",
        "Geist-SemiBold",
        "Geist-Bold",
    ]

    private static let fontsRegistered: Bool = {
        for name in fontFileNames {
            if let url = WarrenDesignSystemResources.bundle?.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
        return true
    }()

    private final class InterfaceFontBox: @unchecked Sendable {
        private let lock = NSLock()
        private var value: WarrenInterfaceFontPreference = .load()

        func get() -> WarrenInterfaceFontPreference {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func set(_ next: WarrenInterfaceFontPreference) {
            lock.lock()
            value = next
            lock.unlock()
        }
    }

    private static let interfaceFontBox = InterfaceFontBox()

    /// The active interface font preference used by `ui(size:weight:)` and all
    /// proportional `WarrenTypography` tokens.
    public static var interfaceFont: WarrenInterfaceFontPreference {
        interfaceFontBox.get()
    }

    public static func setInterfaceFont(_ preference: WarrenInterfaceFontPreference) {
        interfaceFontBox.set(preference)
    }

    /// Registers the bundled Geist interface font faces for the current process.
    /// Safe to call multiple times; registration happens at most once.
    public static func registerInterfaceFonts() {
        _ = fontsRegistered
    }

    /// Resolves a prose font for long-form reading surfaces (Conversation
    /// transcript and Markdown). Uses macOS native SF Pro for balanced Latin +
    /// CJK optical weight (matching T3 Code's `-apple-system`), while still
    /// honouring an explicitly configured custom font family.
    public static func prose(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let pref = interfaceFont
        if pref.preset == .custom, !pref.customFamily.isEmpty {
            return custom(family: pref.customFamily, size: size, weight: weight)
        }
        return Font.system(size: size, weight: weight)
    }

    #if os(macOS)
    /// AppKit counterpart to `prose(size:weight:)` for selectable rich-text
    /// views that draw custom inline-code backgrounds via `NSLayoutManager`.
    public static func proseNSFont(size: CGFloat, weight: NSFont.Weight = .regular) -> NSFont {
        let pref = interfaceFont
        if pref.preset == .custom, !pref.customFamily.isEmpty {
            let appKitWeight: Int = switch weight {
            case .bold, .heavy, .black: 9
            case .semibold: 8
            case .medium: 6
            default: 5
            }
            if let resolved = NSFontManager.shared.font(
                withFamily: pref.customFamily,
                traits: [],
                weight: appKitWeight,
                size: size
            ) {
                return resolved
            }
        }
        return NSFont.systemFont(ofSize: size, weight: weight)
    }
    #endif

    /// Returns the active interface font at the requested point size and weight.
    public static func ui(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        ui(size: size, weight: weight, preference: interfaceFont)
    }

    /// Resolves an interface font for an explicit preference (useful for live
    /// previews and unit tests).
    public static func ui(
        size: CGFloat,
        weight: Font.Weight = .regular,
        preference: WarrenInterfaceFontPreference
    ) -> Font {
        switch preference.preset {
        case .geist:
            return geist(size: size, weight: weight)
        case .system:
            return Font.system(size: size, weight: weight)
        case .custom:
            return custom(family: preference.customFamily, size: size, weight: weight)
        }
    }

    /// Returns the bundled Geist interface font at the requested point size and
    /// weight.
    public static func geist(size: CGFloat, weight: Font.Weight = .regular) -> Font {
        _ = fontsRegistered
        let fontName: String
        switch weight {
        case .bold, .heavy, .black:
            fontName = "Geist-Bold"
        case .semibold:
            fontName = "Geist-SemiBold"
        case .medium:
            fontName = "Geist-Medium"
        default:
            fontName = "Geist-Regular"
        }
        return Font.custom(fontName, size: size)
    }

    /// Returns a custom installed font family at the requested point size and
    /// weight, falling back to the system font when the family is blank.
    public static func custom(family: String, size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let trimmed = family.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Font.system(size: size, weight: weight)
        }
        #if os(macOS)
        let appKitWeight = appKitFontWeight(for: weight)
        if let resolved = NSFontManager.shared.font(
            withFamily: trimmed,
            traits: [],
            weight: appKitWeight,
            size: size
        ) {
            return Font(resolved)
        }
        #endif
        return Font.custom(trimmed, size: size).weight(weight)
    }

    #if os(macOS)
    private static func appKitFontWeight(for weight: Font.Weight) -> Int {
        switch weight {
        case .ultraLight: 1
        case .thin: 2
        case .light: 3
        case .regular: 5
        case .medium: 6
        case .semibold: 8
        case .bold: 9
        case .heavy: 10
        case .black: 11
        default: 5
        }
    }
    #endif

    // MARK: - Navigation & Chrome

    public static var navigationGroup: Font { ui(size: 13, weight: .medium) }
    public static var navigationItem: Font { ui(size: 13, weight: .regular) }
    public static var navigationMeta: Font { ui(size: 12, weight: .regular) }
    public static let externalIDEPath = Font.system(size: 11, weight: .regular, design: .monospaced)
    public static var chromeLabel: Font { ui(size: 12, weight: .regular) }
    public static var sidebarContainerRow: Font { navigationGroup }
    public static var workspaceRow: Font { navigationItem }
    public static var sectionLabel: Font { ui(size: 11, weight: .medium) }
    public static var tabTitle: Font { ui(size: 12.5, weight: .regular) }
    public static var paneHeader: Font { ui(size: 12.5, weight: .medium) }
    public static var badge: Font { ui(size: 10.5, weight: .medium) }
    public static var count: Font { ui(size: 11.5, weight: .medium).monospacedDigit() }
    public static var statusChip: Font { ui(size: 11.5, weight: .medium) }
    public static let shortcut = Font.system(size: 12, weight: .medium)
    public static var footnote: Font { ui(size: 11.5, weight: .regular) }

    // MARK: - Settings

    public static var settingsGroupLabel: Font { ui(size: 11.5, weight: .medium) }
    public static var settingsBody: Font { ui(size: 13.5, weight: .regular) }
    public static var settingsBodyEmphasis: Font { ui(size: 13.5, weight: .medium) }
    public static var settingsSupporting: Font { ui(size: 12.5, weight: .regular) }
    public static var settingsMeta: Font { ui(size: 12, weight: .regular) }
    public static var settingsPageTitle: Font { ui(size: 18, weight: .semibold) }
    public static var settingsGroupTitle: Font { ui(size: 15, weight: .semibold) }
    public static var settingsNavigationLabel: Font { ui(size: 12, weight: .medium) }
    public static var settingsNavigationItem: Font { ui(size: 13.5, weight: .medium) }
    public static var settingsNavigationScope: Font { ui(size: 11.5, weight: .regular) }

    // MARK: - Empty States & Headings

    public static var emptyState: Font { ui(size: 18, weight: .regular) }
    public static var emptyStateTitle: Font { ui(size: 20, weight: .medium) }
    public static var emptyStageTitle: Font { ui(size: 20, weight: .semibold) }
    public static var emptyStageMessage: Font { ui(size: 14, weight: .regular) }
    public static var sidebarEmptyState: Font { ui(size: 13, weight: .regular) }
    public static var sidebarEmptyStateDetail: Font { ui(size: 12, weight: .regular) }
    public static var screenTitle: Font { ui(size: 18, weight: .semibold) }
    public static var pageTitle: Font { ui(size: 20, weight: .semibold) }

    // MARK: - Menus, Popovers & Dialogs

    public static var menuGroupHeader: Font { ui(size: 12, weight: .medium) }
    public static var menuPageTitle: Font { ui(size: 13, weight: .semibold) }
    public static var tooltip: Font { ui(size: 12, weight: .medium) }
    public static var hoverCardLabel: Font { ui(size: 11.5, weight: .medium) }
    public static var dialogTitle: Font { ui(size: 15.5, weight: .semibold) }
    public static var dialogBody: Font { ui(size: 13, weight: .regular) }
    public static var fieldLabel: Font { ui(size: 12, weight: .medium) }
    public static var dialogFieldLabel: Font { fieldLabel }
    public static var dialogInput: Font { ui(size: 13, weight: .regular) }
    public static var dialogAction: Font { ui(size: 13, weight: .medium) }
    public static var dialogCriticalAction: Font { ui(size: 13, weight: .medium) }
    public static var dialogMeta: Font { ui(size: 12, weight: .regular) }
    public static var popoverTitle: Font { ui(size: 13, weight: .semibold) }
    public static var toastTitle: Font { ui(size: 12.5, weight: .semibold) }
    public static var popoverItem: Font { ui(size: 13, weight: .regular) }
    public static var popoverMeta: Font { ui(size: 12, weight: .regular) }
    public static var popoverGlyph: Font { ui(size: 13, weight: .regular) }

    // MARK: - Sidebar Entities & Panel Tabs

    public static var branchName: Font { ui(size: 12, weight: .regular) }
    public static var sidebarHostTitle: Font { ui(size: 13.5, weight: .semibold) }
    public static var sidebarHostTitleWide: Font { ui(size: 13.5, weight: .semibold) }
    public static var panelTab: Font { ui(size: 12.5, weight: .medium) }
    public static var panelTabSelected: Font { ui(size: 12.5, weight: .semibold) }
    public static var hostHeaderName: Font { ui(size: 13.5, weight: .semibold) }
    public static var hostHeaderNameWide: Font { ui(size: 13.5, weight: .semibold) }
    public static var hostHeaderMeta: Font { ui(size: 11.5, weight: .regular) }
    public static var hostName: Font { ui(size: 13, weight: .medium) }

    // MARK: - Body, Reading & Monospace

    public static var body: Font { ui(size: 13, weight: .regular) }
    public static var bodyEmphasis: Font { ui(size: 13, weight: .medium) }
    public static var supporting: Font { ui(size: 12, weight: .regular) }
    public static let code = Font.system(size: 12, weight: .regular, design: .monospaced)
    public static let codeSmall = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    public static var reading: Font { prose(size: 14, weight: .regular) }
    public static var readingEmphasis: Font { prose(size: 14, weight: .medium) }
    public static var readingStrong: Font { prose(size: 14, weight: .semibold) }
    public static var readingHeading1: Font { prose(size: 18, weight: .semibold) }
    public static var readingTitle: Font { prose(size: 16, weight: .semibold) }
    public static var readingSubheading: Font { prose(size: 14.5, weight: .semibold) }
    public static var readingMessage: Font { prose(size: 13.5, weight: .regular) }
    public static var readingMessageStrong: Font { prose(size: 13.5, weight: .semibold) }
    public static var readingTableHeader: Font { prose(size: 12.5, weight: .medium) }
    public static var readingTableBody: Font { prose(size: 13.5, weight: .regular) }
    public static var conversationEmptyTitle: Font { prose(size: 20, weight: .medium) }
    public static var caption: Font { ui(size: 12, weight: .regular) }
    public static var captionEmphasis: Font { ui(size: 12, weight: .medium) }
    public static let mono = Font.system(size: 12.5, weight: .regular, design: .monospaced)
    public static let monoSmall = Font.system(size: 11.5, weight: .regular, design: .monospaced)
    public static let terminalSearchField = Font.custom("Menlo", size: 12)
}
