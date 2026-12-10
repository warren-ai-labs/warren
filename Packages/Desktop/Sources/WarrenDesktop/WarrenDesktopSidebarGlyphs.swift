import SwiftUI
import WarrenDesignSystem

/// The 16×16 viewBox shape and the worktree mark now live in the shared design
/// system, so Desktop and iOS draw one branch glyph. This alias keeps the
/// sidebar's other viewBox glyphs on the same implementation.
typealias WarrenDesktopViewBoxShape = WarrenViewBoxShape

/// A 16-unit viewBox glyph stroked at the spec's width.
struct WarrenDesktopViewBoxGlyph: View {
    let shape: WarrenDesktopViewBoxShape
    let size: CGFloat
    let lineWidth: CGFloat
    var lineCap: CGLineCap = .butt

    var body: some View {
        shape
            .stroke(style: StrokeStyle(lineWidth: lineWidth * size / 16, lineCap: lineCap))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension WarrenDesktopViewBoxGlyph {
    /// The worktree branch, drawn by the shared design-system glyph so the
    /// iOS lists match.
    static func worktreeBranch(size: CGFloat) -> WarrenWorktreeGlyph {
        WarrenWorktreeGlyph(size: size)
    }
}

/// Crisp 24×24 Kubai line icons for desktop chrome, sidebar, and settings.
struct WarrenDesktopLucideGlyph: View {
    enum Kind {
        case panelLeftClose
        case panelLeft
        case panelRight
        case panelRightFilled
        case folder
        case squarePen
        case gitPullRequest
        case chartNoAxesColumn
        case search
        case palette
        case terminal
        case columns2
        case zap
        case code2
        case bell
        case folderTree
        case cpu
        case sparkles
        case radio
        case smartphone
        case globe
        case shieldCheck
        case link2
        case chevronDown
        case x
        case settings
        case arrowUpCircle
        case circleDashed
        case circleDotDashed
        case circleCheck
        case circleAlert
        case server
        case fileDiff
        case history
        case files
        case appWindow

        var kubaiIcon: WarrenKubaiIconName {
            switch self {
            case .panelLeftClose: .panelLeftClose
            case .panelLeft: .panelLeftOpen
            case .panelRight, .panelRightFilled: .panelRight
            case .folder: .folder
            case .squarePen: .squarePen
            case .gitPullRequest: .gitPullRequest
            case .chartNoAxesColumn: .chartBar
            case .search: .search
            case .palette: .palette
            case .terminal: .terminal
            case .columns2: .columns2
            case .zap: .zap
            case .code2: .code
            case .bell: .bell
            case .folderTree: .listTree
            case .cpu: .cpu
            case .sparkles: .sparkles
            case .radio: .radio
            case .smartphone: .smartphone
            case .globe: .globe
            case .shieldCheck: .shieldCheck
            case .link2: .link2
            case .chevronDown: .chevronDown
            case .x: .x
            case .settings: .settings
            case .arrowUpCircle: .circleArrowUp
            case .circleDashed: .circleDashed
            case .circleDotDashed: .circleDotDashed
            case .circleCheck: .circleCheck
            case .circleAlert: .circleAlert
            case .server: .server
            case .fileDiff: .fileDiff
            case .history: .history
            case .files: .files
            case .appWindow: .appWindow
            }
        }
    }

    let kind: Kind
    var size: CGFloat = 16
    var lineWidth: CGFloat = 1.5

    var body: some View {
        WarrenKubaiIcon(kind.kubaiIcon, size: size, lineWidth: lineWidth)
    }
}
