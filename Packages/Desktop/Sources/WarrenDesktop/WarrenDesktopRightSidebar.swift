import AppKit
import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

/// The Inspector panels hosted in the right sidebar.
///
/// Mirrors T3 Code's extensible right-panel kind model (`diff` / `files` +
/// Warren's git `history`) so additional panels (preview, terminal, PR) can be
/// registered here without changing the sidebar shell.
public enum WarrenDesktopInspectorTab: String, CaseIterable, Identifiable, Sendable {
    case changes
    case history
    case files

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .changes: "Changes"
        case .history: "History"
        case .files: "Files"
        }
    }
}

/// Live summary published by the Inspector surface to the right sidebar chrome.
@MainActor
public final class WarrenDesktopInspectorActivity: ObservableObject {
    @Published public var changeCount: Int
    @Published public private(set) var hasKeyboardFocus: Bool = false
    private var focusedSources: Set<String> = []

    public init(changeCount: Int = 0) {
        self.changeCount = changeCount
    }

    public func setKeyboardFocus(_ focused: Bool, source: String) {
        if focused {
            focusedSources.insert(source)
        } else {
            focusedSources.remove(source)
        }
        let next = !focusedSources.isEmpty
        if hasKeyboardFocus != next {
            hasKeyboardFocus = next
        }
    }
}

/// T3-aligned right sidebar hosting the workspace Inspector (`Changes`,
/// `History`, `Files`), with drag-resizable split width persisted across
/// launches and an explicit close control.
struct WarrenDesktopRightSidebar: View {
    let tab: WarrenDesktopInspectorTab
    let changeCount: Int
    let content: (WarrenDesktopInspectorTab) -> AnyView
    let onSelectTab: (WarrenDesktopInspectorTab) -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredTab: WarrenDesktopInspectorTab?
    @State private var isCloseHovered = false

    private var headerHeight: CGFloat { 38 }

    var body: some View {
        let t3 = WarrenDesktopT3Theme(colorScheme: colorScheme)
        VStack(spacing: 0) {
            headerRow(t3: t3)
            Rectangle()
                .fill(t3.hairline)
                .frame(height: 1)
            content(tab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(t3.sidebarBackground)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(t3.hairline)
                .frame(width: 1)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Inspector")
    }

    private func headerRow(t3: WarrenDesktopT3Theme) -> some View {
        HStack(spacing: 2) {
            ForEach(WarrenDesktopInspectorTab.allCases) { item in
                tabButton(item, t3: t3)
            }
            Spacer(minLength: 4)
            closeButton(t3: t3)
        }
        .padding(.horizontal, 8)
        .frame(height: headerHeight)
    }

    private func iconKind(for item: WarrenDesktopInspectorTab) -> WarrenDesktopLucideGlyph.Kind {
        switch item {
        case .changes: .fileDiff
        case .history: .history
        case .files: .files
        }
    }

    private func tabButton(
        _ item: WarrenDesktopInspectorTab,
        t3: WarrenDesktopT3Theme
    ) -> some View {
        let isSelected = tab == item
        let isHovered = hoveredTab == item
        return Button {
            onSelectTab(item)
        } label: {
            HStack(spacing: 6) {
                WarrenDesktopLucideGlyph(kind: iconKind(for: item), size: 13, lineWidth: 1.55)
                Text(item.title)
                    .font(WarrenTypography.ui(size: 12, weight: isSelected ? .medium : .regular))
                    .lineLimit(1)
                if item == .changes, changeCount > 0 {
                    Text("\(changeCount)")
                        .font(WarrenTypography.ui(size: 10.5, weight: .medium).monospacedDigit())
                        .warrenNumericTransition(value: changeCount)
                        .foregroundStyle(isSelected ? t3.foreground.opacity(0.75) : t3.mutedLabel)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(
                            t3.settledBadgeFill,
                            in: Capsule()
                        )
                }
            }
            .foregroundStyle(isSelected ? t3.foreground : (isHovered ? t3.foreground : t3.secondaryLabel))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                isSelected
                    ? t3.rowActive
                    : (isHovered ? t3.rowHover : Color.clear),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay {
                if isSelected && colorScheme == .light {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(t3.rowActiveBorder, lineWidth: 1)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hoveredTab = $0 ? item : (hoveredTab == item ? nil : hoveredTab) }
        .accessibilityLabel(item.title)
        .accessibilityValue(accessibilityValue(for: item))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .warrenSemanticElement(
            id: "right-sidebar.tab.\(item.rawValue)",
            role: .button,
            label: item.title,
            value: accessibilityValue(for: item),
            isSelected: isSelected,
            action: { onSelectTab(item) }
        )
    }

    private func closeButton(t3: WarrenDesktopT3Theme) -> some View {
        Button {
            onClose()
        } label: {
            WarrenDesktopLucideGlyph(kind: .x, size: 13, lineWidth: 1.65)
                .foregroundStyle(isCloseHovered ? t3.foreground : t3.secondaryLabel)
                .frame(width: 24, height: 24)
                .background(
                    isCloseHovered ? t3.rowHover : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isCloseHovered = $0 }
        .warrenTooltip("Close Inspector")
        .accessibilityLabel("Close Inspector")
        .warrenSemanticElement(
            id: "right-sidebar.close",
            role: .button,
            label: "Close Inspector",
            action: onClose
        )
    }

    private func accessibilityValue(for item: WarrenDesktopInspectorTab) -> String {
        if item == .changes, changeCount > 0 {
            return changeCount == 1 ? "1 change" : "\(changeCount) changes"
        }
        return ""
    }
}
