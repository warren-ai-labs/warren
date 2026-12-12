// Generated from kubai087/kubai-icons (MIT License, icons-line w=1.5).
// Do not hand-edit path data; regenerate from kubai-icons when adding glyphs.

import Foundation

public struct WarrenKubaiPathSegment: Hashable, Sendable {
    public let d: String
    public let isSolid: Bool

    public init(d: String, isSolid: Bool = false) {
        self.d = d
        self.isSolid = isSolid
    }
}

public enum WarrenKubaiIconName: String, CaseIterable, Hashable, Sendable {
    case activity = "activity"
    case appWindow = "app-window"
    case arrowDown = "arrow-down"
    case arrowRight = "arrow-right"
    case arrowUp = "arrow-up"
    case arrowUpRight = "arrow-up-right"
    case bell = "bell"
    case bellOff = "bell-off"
    case blocks = "blocks"
    case braces = "braces"
    case brain = "brain"
    case chartBar = "chart-bar"
    case check = "check"
    case checkbox = "checkbox"
    case chevronDown = "chevron-down"
    case chevronLeft = "chevron-left"
    case chevronRight = "chevron-right"
    case chevronUp = "chevron-up"
    case chevronsUpDown = "chevrons-up-down"
    case circle = "circle"
    case circleAlert = "circle-alert"
    case circleArrowDown = "circle-arrow-down"
    case circleArrowUp = "circle-arrow-up"
    case circleCheck = "circle-check"
    case circleDashed = "circle-dashed"
    case circleDotDashed = "circle-dot-dashed"
    case circleStop = "circle-stop"
    case circleX = "circle-x"
    case clipboardList = "clipboard-list"
    case clock = "clock"
    case cloud = "cloud"
    case code = "code"
    case columns2 = "columns-2"
    case copy = "copy"
    case cpu = "cpu"
    case currencyDollar = "currency-dollar"
    case exclamationMark = "exclamation-mark"
    case externalLink = "external-link"
    case file = "file"
    case fileDiff = "file-diff"
    case fileText = "file-text"
    case files = "files"
    case filter = "filter"
    case flag = "flag"
    case foldVertical = "fold-vertical"
    case folder = "folder"
    case folderPlus = "folder-plus"
    case forward = "forward"
    case function = "function"
    case gitBranch = "git-branch"
    case gitPullRequest = "git-pull-request"
    case globe = "globe"
    case hammer = "hammer"
    case hand = "hand"
    case history = "history"
    case info = "info"
    case infoMark = "info-mark"
    case laptop = "laptop"
    case layers = "layers"
    case layoutPanelLeft = "layout-panel-left"
    case lightbulb = "lightbulb"
    case link2 = "link-2"
    case list = "list"
    case listChecks = "list-checks"
    case listTree = "list-tree"
    case lock = "lock"
    case maximize = "maximize"
    case messageSquare = "message-square"
    case minimize = "minimize"
    case minus = "minus"
    case monitorSmartphone = "monitor-smartphone"
    case moreHorizontal = "more-horizontal"
    case network = "network"
    case octagonAlert = "octagon-alert"
    case palette = "palette"
    case panelLeftClose = "panel-left-close"
    case panelLeftOpen = "panel-left-open"
    case panelRight = "panel-right"
    case pencil = "pencil"
    case pin = "pin"
    case plus = "plus"
    case questionMark = "question-mark"
    case radio = "radio"
    case rotateCw = "rotate-cw"
    case rows = "rows"
    case search = "search"
    case server = "server"
    case settings = "settings"
    case shield = "shield"
    case shieldAlert = "shield-alert"
    case shieldCheck = "shield-check"
    case sliders = "sliders"
    case smartphone = "smartphone"
    case sparkles = "sparkles"
    case square = "square"
    case squarePen = "square-pen"
    case terminal = "terminal"
    case trash = "trash"
    case trendingUp = "trending-up"
    case triangleAlert = "triangle-alert"
    case unfoldVertical = "unfold-vertical"
    case users = "users"
    case wandSparkles = "wand-sparkles"
    case wifiOff = "wifi-off"
    case x = "x"
    case zap = "zap"
}

public enum WarrenKubaiIconCatalog {
    public static func icon(forSystemName systemName: String) -> WarrenKubaiIconName? {
        sfSymbolMap[systemName]
    }

    public static func segments(for icon: WarrenKubaiIconName) -> [WarrenKubaiPathSegment] {
        switch icon {
        case .activity:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12L7 12L9.5 4L14.5 20L17 12L21.25 12", isSolid: false),
            ]
        case .appWindow:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.5 9L20.5 9", isSolid: false),
            ]
        case .arrowDown:
            return [
                WarrenKubaiPathSegment(d: "M12 3.05L12 19.55M17 14.55L12 19.55L7 14.55", isSolid: false),
            ]
        case .arrowRight:
            return [
                WarrenKubaiPathSegment(d: "M3.05 12L19.55 12M14.55 7L19.55 12L14.55 17", isSolid: false),
            ]
        case .arrowUp:
            return [
                WarrenKubaiPathSegment(d: "M12 20.95L12 4.45M7 9.45L12 4.45L17 9.45", isSolid: false),
            ]
        case .arrowUpRight:
            return [
                WarrenKubaiPathSegment(d: "M5.333 18.667L17 7M9.929 7L17 7L17 14.071", isSolid: false),
            ]
        case .bell:
            return [
                WarrenKubaiPathSegment(d: "M5.75 10C5.75 6.548 8.548 3.75 12 3.75L12 3.75C15.452 3.75 18.25 6.548 18.25 10L18.25 15L5.75 15Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 15L20.25 15", isSolid: false),
                WarrenKubaiPathSegment(d: "M10 18.35C10 18.279 10 18.043 10.146 17.896C10.293 17.75 10.528 17.75 10.6 17.75L13.4 17.75C13.472 17.75 13.707 17.75 13.854 17.896C14 18.043 14 18.279 14 18.35L14 18.75C14 19.855 13.105 20.75 12 20.75L12 20.75C10.895 20.75 10 19.855 10 18.75Z", isSolid: true),
            ]
        case .bellOff:
            return [
                WarrenKubaiPathSegment(d: "M6.714 6.664C7.821 4.913 9.775 3.75 12 3.75L12 3.75C15.452 3.75 18.25 6.548 18.25 10L18.25 15M17.1 15L5.75 15L5.75 10C5.75 8.248 6.471 6.664 7.632 5.529", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 15L17.1 15", isSolid: false),
                WarrenKubaiPathSegment(d: "M10 18.35C10 18.279 10 18.043 10.146 17.896C10.293 17.75 10.528 17.75 10.6 17.75L13.4 17.75C13.472 17.75 13.707 17.75 13.854 17.896C14 18.043 14 18.279 14 18.35L14 18.75C14 19.855 13.105 20.75 12 20.75L12 20.75C10.895 20.75 10 19.855 10 18.75Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M4.03 4.03L19.97 19.97", isSolid: false),
            ]
        case .blocks:
            return [
                WarrenKubaiPathSegment(d: "M3.75 9.1C3.75 8.543 3.75 8.189 3.97 7.97C4.189 7.75 4.543 7.75 5.1 7.75L7.9 7.75C8.457 7.75 8.811 7.75 9.03 7.97C9.25 8.189 9.25 8.543 9.25 9.1L9.25 14.75L14.9 14.75C15.457 14.75 15.811 14.75 16.03 14.97C16.25 15.189 16.25 15.543 16.25 16.1L16.25 18.9C16.25 19.457 16.25 19.811 16.03 20.03C15.811 20.25 15.457 20.25 14.9 20.25L5.1 20.25C4.543 20.25 4.189 20.25 3.97 20.03C3.75 19.811 3.75 19.457 3.75 18.9Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 14.75L9.25 14.75M9.25 14.75L9.25 20.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M14.75 5.1C14.75 4.543 14.75 4.189 14.97 3.97C15.189 3.75 15.543 3.75 16.1 3.75L18.9 3.75C19.457 3.75 19.811 3.75 20.03 3.97C20.25 4.189 20.25 4.543 20.25 5.1L20.25 7.9C20.25 8.457 20.25 8.811 20.03 9.03C19.811 9.25 19.457 9.25 18.9 9.25L16.1 9.25C15.543 9.25 15.189 9.25 14.97 9.03C14.75 8.811 14.75 8.457 14.75 7.9Z", isSolid: false),
            ]
        case .braces:
            return [
                WarrenKubaiPathSegment(d: "M10 4H9A2 2 0 0 0 7 6V9A3 3 0 0 1 4 12A3 3 0 0 1 7 15V18A2 2 0 0 0 9 20H10", isSolid: false),
                WarrenKubaiPathSegment(d: "M14 4H15A2 2 0 0 1 17 6V9A3 3 0 0 0 20 12A3 3 0 0 0 17 15V18A2 2 0 0 1 15 20H14", isSolid: false),
            ]
        case .brain:
            return [
                WarrenKubaiPathSegment(d: "M12 18.392A4 4 0 1 1 4.689 15.178A4 4 0 0 1 5.004 8.151A4 4 0 0 1 12 4.418A4 4 0 0 1 18.996 8.151A4 4 0 0 1 19.311 15.178A4 4 0 1 1 12 18.392Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 4.418L12 18.392M4.689 15.178L7.439 14.428M19.311 15.178L16.561 14.428", isSolid: false),
            ]
        case .chartBar:
            return [
                WarrenKubaiPathSegment(d: "M3.75 20.25L20.25 20.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M7 17.5L7 11", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 17.5L12 3", isSolid: false),
                WarrenKubaiPathSegment(d: "M17 17.5L17 8", isSolid: false),
            ]
        case .check:
            return [
                WarrenKubaiPathSegment(d: "M3.75 11.788L9.543 17.58L20.25 5.82", isSolid: false),
            ]
        case .checkbox:
            return [
                WarrenKubaiPathSegment(d: "M3.75 10.5C3.75 7.714 3.75 5.947 4.848 4.848C5.947 3.75 7.714 3.75 10.5 3.75L13.5 3.75C16.286 3.75 18.053 3.75 19.152 4.848C20.25 5.947 20.25 7.714 20.25 10.5L20.25 13.5C20.25 16.286 20.25 18.053 19.152 19.152C18.053 20.25 16.286 20.25 13.5 20.25L10.5 20.25C7.714 20.25 5.947 20.25 4.848 19.152C3.75 18.053 3.75 16.286 3.75 13.5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M6.947 12.415L10.495 15.962L17.052 8.76", isSolid: false),
            ]
        case .chevronDown:
            return [
                WarrenKubaiPathSegment(d: "M6 9.5L12 15.5L18 9.5", isSolid: false),
            ]
        case .chevronLeft:
            return [
                WarrenKubaiPathSegment(d: "M14.5 6L8.5 12L14.5 18", isSolid: false),
            ]
        case .chevronRight:
            return [
                WarrenKubaiPathSegment(d: "M9.5 18L15.5 12L9.5 6", isSolid: false),
            ]
        case .chevronUp:
            return [
                WarrenKubaiPathSegment(d: "M18 14.5L12 8.5L6 14.5", isSolid: false),
            ]
        case .chevronsUpDown:
            return [
                WarrenKubaiPathSegment(d: "M17 9L12 4L7 9", isSolid: false),
                WarrenKubaiPathSegment(d: "M7 15L12 20L17 15", isSolid: false),
            ]
        case .circle:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
            ]
        case .circleAlert:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 6L12 13.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.638 17.5A1.362 1.362 0 1 1 13.362 17.5A1.362 1.362 0 1 1 10.638 17.5Z", isSolid: true),
            ]
        case .circleArrowDown:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 3.8L12 18.8M17 13.8L12 18.8L7 13.8", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 18.8L17 13.8L17 12.3L7 12.3L7 13.8Z", isSolid: true),
            ]
        case .circleArrowUp:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 20.2L12 5.2M7 10.2L12 5.2L17 10.2", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 5.2L7 10.2L7 11.7L17 11.7L17 10.2Z", isSolid: true),
            ]
        case .circleCheck:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M6.947 12.415L10.495 15.962L17.052 8.76", isSolid: false),
            ]
        case .circleDashed:
            return [
                WarrenKubaiPathSegment(d: "M21.005 9.886A9.25 9.25 0 0 1 21.005 14.114M19.862 16.873A9.25 9.25 0 0 1 16.873 19.862M14.114 21.005A9.25 9.25 0 0 1 9.886 21.005M7.127 19.862A9.25 9.25 0 0 1 4.138 16.873M2.995 14.114A9.25 9.25 0 0 1 2.995 9.886M4.138 7.127A9.25 9.25 0 0 1 7.127 4.138M9.886 2.995A9.25 9.25 0 0 1 14.114 2.995M16.873 4.138A9.25 9.25 0 0 1 19.862 7.127", isSolid: false),
            ]
        case .circleDotDashed:
            return [
                WarrenKubaiPathSegment(d: "M21.005 9.886A9.25 9.25 0 0 1 21.005 14.114M19.862 16.873A9.25 9.25 0 0 1 16.873 19.862M14.114 21.005A9.25 9.25 0 0 1 9.886 21.005M7.127 19.862A9.25 9.25 0 0 1 4.138 16.873M2.995 14.114A9.25 9.25 0 0 1 2.995 9.886M4.138 7.127A9.25 9.25 0 0 1 7.127 4.138M9.886 2.995A9.25 9.25 0 0 1 14.114 2.995M16.873 4.138A9.25 9.25 0 0 1 19.862 7.127", isSolid: false),
                WarrenKubaiPathSegment(d: "M9.25 12A2.75 2.75 0 1 1 14.75 12A2.75 2.75 0 1 1 9.25 12Z", isSolid: true),
            ]
        case .circleStop:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.5 9.1C5.5 7.614 5.5 6.672 6.086 6.086C6.672 5.5 7.614 5.5 9.1 5.5L14.9 5.5C16.386 5.5 17.328 5.5 17.914 6.086C18.5 6.672 18.5 7.614 18.5 9.1L18.5 14.9C18.5 16.386 18.5 17.328 17.914 17.914C17.328 18.5 16.386 18.5 14.9 18.5L9.1 18.5C7.614 18.5 6.672 18.5 6.086 17.914C5.5 17.328 5.5 16.386 5.5 14.9Z", isSolid: false),
            ]
        case .circleX:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.1 8.1L15.9 15.9M15.9 8.1L8.1 15.9", isSolid: false),
            ]
        case .clipboardList:
            return [
                WarrenKubaiPathSegment(d: "M15.25 4.75H16A3.25 3.25 0 0 1 19.25 8V18A3.25 3.25 0 0 1 16 21.25H8A3.25 3.25 0 0 1 4.75 18V8A3.25 3.25 0 0 1 8 4.75H8.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.75 5C8.75 4.071 8.75 3.482 9.116 3.116C9.482 2.75 10.071 2.75 11 2.75L13 2.75C13.929 2.75 14.518 2.75 14.884 3.116C15.25 3.482 15.25 4.071 15.25 5L15.25 5C15.25 5.929 15.25 6.518 14.884 6.884C14.518 7.25 13.929 7.25 13 7.25L11 7.25C10.071 7.25 9.482 7.25 9.116 6.884C8.75 6.518 8.75 5.929 8.75 5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8 12A0.75 0.75 0 1 1 9.5 12A0.75 0.75 0 1 1 8 12ZM8 16A0.75 0.75 0 1 1 9.5 16A0.75 0.75 0 1 1 8 16Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M12.25 12L15 12M12.25 16L13.5 16", isSolid: false),
            ]
        case .clock:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 12L12 6.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 12L15.9 14.25", isSolid: false),
            ]
        case .cloud:
            return [
                WarrenKubaiPathSegment(d: "M7.1 19.25A4.35 4.35 0 0 1 6.45 10.599A6.15 6.15 0 1 1 18.58 12.084A3.65 3.65 0 0 1 17.6 19.25Z", isSolid: false),
            ]
        case .code:
            return [
                WarrenKubaiPathSegment(d: "M7.5 7L3 12L7.5 17", isSolid: false),
                WarrenKubaiPathSegment(d: "M13 4L11 20", isSolid: false),
                WarrenKubaiPathSegment(d: "M16.5 7L21 12L16.5 17", isSolid: false),
            ]
        case .columns2:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 5.5L12 18.5", isSolid: false),
            ]
        case .copy:
            return [
                WarrenKubaiPathSegment(d: "M3.75 8.25C3.75 6.393 3.75 5.214 4.482 4.482C5.214 3.75 6.393 3.75 8.25 3.75L10.75 3.75C12.607 3.75 13.786 3.75 14.518 4.482C15.25 5.214 15.25 6.393 15.25 8.25L15.25 10.75C15.25 12.607 15.25 13.786 14.518 14.518C13.786 15.25 12.607 15.25 10.75 15.25L8.25 15.25C6.393 15.25 5.214 15.25 4.482 14.518C3.75 13.786 3.75 12.607 3.75 10.75Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.75 13.25C8.75 11.393 8.75 10.214 9.482 9.482C10.214 8.75 11.393 8.75 13.25 8.75L15.75 8.75C17.607 8.75 18.786 8.75 19.518 9.482C20.25 10.214 20.25 11.393 20.25 13.25L20.25 15.75C20.25 17.607 20.25 18.786 19.518 19.518C18.786 20.25 17.607 20.25 15.75 20.25L13.25 20.25C11.393 20.25 10.214 20.25 9.482 19.518C8.75 18.786 8.75 17.607 8.75 15.75Z", isSolid: false),
            ]
        case .cpu:
            return [
                WarrenKubaiPathSegment(d: "M9 3.75L9 5.75M9 20.25L9 18.25M3.75 9L5.75 9M20.25 9L18.25 9M15 3.75L15 5.75M15 20.25L15 18.25M3.75 15L5.75 15M20.25 15L18.25 15", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.75 10.7C5.75 8.657 5.75 7.361 6.555 6.555C7.361 5.75 8.657 5.75 10.7 5.75L13.3 5.75C15.343 5.75 16.639 5.75 17.445 6.555C18.25 7.361 18.25 8.657 18.25 10.7L18.25 13.3C18.25 15.343 18.25 16.639 17.445 17.445C16.639 18.25 15.343 18.25 13.3 18.25L10.7 18.25C8.657 18.25 7.361 18.25 6.555 17.445C5.75 16.639 5.75 15.343 5.75 13.3Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M9.75 11.1C9.75 10.543 9.75 10.189 9.97 9.97C10.189 9.75 10.543 9.75 11.1 9.75L12.9 9.75C13.457 9.75 13.811 9.75 14.03 9.97C14.25 10.189 14.25 10.543 14.25 11.1L14.25 12.9C14.25 13.457 14.25 13.811 14.03 14.03C13.811 14.25 13.457 14.25 12.9 14.25L11.1 14.25C10.543 14.25 10.189 14.25 9.97 14.03C9.75 13.811 9.75 13.457 9.75 12.9Z", isSolid: false),
            ]
        case .currencyDollar:
            return [
                WarrenKubaiPathSegment(d: "M17 5H9.5A3.5 3.5 0 0 0 9.5 12H14.5A3.5 3.5 0 0 1 14.5 19H7", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 2.75L12 21.25", isSolid: false),
            ]
        case .exclamationMark:
            return [
                WarrenKubaiPathSegment(d: "M12 2.75L12 16.49", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.62 20.62A1.38 1.38 0 1 1 13.38 20.62A1.38 1.38 0 1 1 10.62 20.62Z", isSolid: true),
            ]
        case .externalLink:
            return [
                WarrenKubaiPathSegment(d: "M10 6.75H6.5A2.75 2.75 0 0 0 3.75 9.5V17.5A2.75 2.75 0 0 0 6.5 20.25H14.5A2.75 2.75 0 0 0 17.25 17.5V14", isSolid: false),
                WarrenKubaiPathSegment(d: "M11 13L20.25 3.75M14.593 3.75L20.25 3.75L20.25 9.407", isSolid: false),
            ]
        case .file:
            return [
                WarrenKubaiPathSegment(d: "M4.75 8.6C4.75 6.185 4.75 4.654 5.702 3.702C6.654 2.75 8.185 2.75 10.6 2.75L13.4 2.75C15.815 2.75 17.346 2.75 18.298 3.702C19.25 4.654 19.25 6.185 19.25 8.6L19.25 15.4C19.25 17.815 19.25 19.346 18.298 20.298C17.346 21.25 15.815 21.25 13.4 21.25L10.6 21.25C8.185 21.25 6.654 21.25 5.702 20.298C4.75 19.346 4.75 17.815 4.75 15.4Z", isSolid: false),
            ]
        case .fileDiff:
            return [
                WarrenKubaiPathSegment(d: "M4.75 8.6C4.75 6.185 4.75 4.654 5.702 3.702C6.654 2.75 8.185 2.75 10.6 2.75L13.4 2.75C15.815 2.75 17.346 2.75 18.298 3.702C19.25 4.654 19.25 6.185 19.25 8.6L19.25 15.4C19.25 17.815 19.25 19.346 18.298 20.298C17.346 21.25 15.815 21.25 13.4 21.25L10.6 21.25C8.185 21.25 6.654 21.25 5.702 20.298C4.75 19.346 4.75 17.815 4.75 15.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 10.25L15 10.25M12 7.25L12 13.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 16.75L15 16.75", isSolid: false),
            ]
        case .fileText:
            return [
                WarrenKubaiPathSegment(d: "M4.75 8.6C4.75 6.185 4.75 4.654 5.702 3.702C6.654 2.75 8.185 2.75 10.6 2.75L13.4 2.75C15.815 2.75 17.346 2.75 18.298 3.702C19.25 4.654 19.25 6.185 19.25 8.6L19.25 15.4C19.25 17.815 19.25 19.346 18.298 20.298C17.346 21.25 15.815 21.25 13.4 21.25L10.6 21.25C8.185 21.25 6.654 21.25 5.702 20.298C4.75 19.346 4.75 17.815 4.75 15.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.25 8L15.75 8", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.25 12L15.75 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.25 16L12.375 16", isSolid: false),
            ]
        case .files:
            return [
                WarrenKubaiPathSegment(d: "M4.75 7.25C4.75 5.393 4.75 4.214 5.482 3.482C6.214 2.75 7.393 2.75 9.25 2.75L10.75 2.75C12.607 2.75 13.786 2.75 14.518 3.482C15.25 4.214 15.25 5.393 15.25 7.25L15.25 12.75C15.25 14.607 15.25 15.786 14.518 16.518C13.786 17.25 12.607 17.25 10.75 17.25L9.25 17.25C7.393 17.25 6.214 17.25 5.482 16.518C4.75 15.786 4.75 14.607 4.75 12.75Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.75 11.25C8.75 9.393 8.75 8.214 9.482 7.482C10.214 6.75 11.393 6.75 13.25 6.75L14.75 6.75C16.607 6.75 17.786 6.75 18.518 7.482C19.25 8.214 19.25 9.393 19.25 11.25L19.25 16.75C19.25 18.607 19.25 19.786 18.518 20.518C17.786 21.25 16.607 21.25 14.75 21.25L13.25 21.25C11.393 21.25 10.214 21.25 9.482 20.518C8.75 19.786 8.75 18.607 8.75 16.75Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 12L16.25 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 16L14.45 16", isSolid: false),
            ]
        case .filter:
            return [
                WarrenKubaiPathSegment(d: "M3.75 6L20.25 6", isSolid: false),
                WarrenKubaiPathSegment(d: "M7.25 13L16.75 13", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.75 20L13.25 20", isSolid: false),
            ]
        case .flag:
            return [
                WarrenKubaiPathSegment(d: "M5 3.75L5 20.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M5 3.75H20.25A5.628 5.628 0 0 0 20.25 14.25H5Z", isSolid: false),
            ]
        case .foldVertical:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12L5.25 12M10.75 12L13.25 12M18.75 12L21.25 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 2.75L12 8M16 4L12 8L8 4", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 21.25L12 16M8 20L12 16L16 20", isSolid: false),
            ]
        case .folder:
            return [
                WarrenKubaiPathSegment(d: "M2.75 7.675C2.75 6.468 2.75 5.702 3.226 5.226C3.702 4.75 4.468 4.75 5.675 4.75L7.923 4.75C8.45 4.75 8.825 4.75 9.123 4.901C9.422 5.052 9.643 5.355 9.955 5.78L10.915 7.088C11.115 7.361 11.257 7.556 11.449 7.653C11.641 7.75 11.882 7.75 12.221 7.75L16.3 7.75C18.343 7.75 19.639 7.75 20.445 8.555C21.25 9.361 21.25 10.657 21.25 12.7L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M6.9 11.25L17.1 11.25", isSolid: false),
            ]
        case .folderPlus:
            return [
                WarrenKubaiPathSegment(d: "M15 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4L2.75 7.675C2.75 6.468 2.75 5.702 3.226 5.226C3.702 4.75 4.468 4.75 5.675 4.75L7.923 4.75C8.45 4.75 8.825 4.75 9.123 4.901C9.422 5.052 9.643 5.355 9.955 5.78L10.915 7.088C11.115 7.361 11.257 7.556 11.449 7.653C11.641 7.75 11.882 7.75 12.221 7.75L16.3 7.75C18.343 7.75 19.639 7.75 20.445 8.555C21.25 9.361 21.25 10.657 21.25 12.7", isSolid: false),
                WarrenKubaiPathSegment(d: "M6.9 11.25L15.4 11.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M18 12.75L18 19.25M14.75 16L21.25 16", isSolid: false),
            ]
        case .forward:
            return [
                WarrenKubaiPathSegment(d: "M20.25 9H9A5 5 0 0 0 4 14V20.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.25 4L20.25 9L15.25 14", isSolid: false),
            ]
        case .function:
            return [
                WarrenKubaiPathSegment(d: "M7 20V7A3 3 0 0 1 10 4H12", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 11L10.25 11", isSolid: false),
                WarrenKubaiPathSegment(d: "M14 14L20 20M20 14L14 20", isSolid: false),
            ]
        case .gitBranch:
            return [
                WarrenKubaiPathSegment(d: "M6 4.25L6 16", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.5 18.5A9.5 9.5 0 0 0 18 9", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.5 6.5A2.5 2.5 0 1 1 20.5 6.5A2.5 2.5 0 1 1 15.5 6.5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.5 18.5A2.5 2.5 0 1 1 8.5 18.5A2.5 2.5 0 1 1 3.5 18.5Z", isSolid: false),
            ]
        case .gitPullRequest:
            return [
                WarrenKubaiPathSegment(d: "M6 8.5L6 15.5", isSolid: false),
                WarrenKubaiPathSegment(d: "M18 15.5V9A3 3 0 0 0 15 6H13", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.5 6A2.5 2.5 0 1 1 8.5 6A2.5 2.5 0 1 1 3.5 6Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.5 18A2.5 2.5 0 1 1 8.5 18A2.5 2.5 0 1 1 3.5 18Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.5 18A2.5 2.5 0 1 1 20.5 18A2.5 2.5 0 1 1 15.5 18Z", isSolid: false),
            ]
        case .globe:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 2.75A4.6 9.25 0 0 0 12 21.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 2.75A4.6 9.25 0 0 1 12 21.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M2.75 12L21.25 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 2.75A8.993 9.25 0 0 0 12 21.25", isSolid: false),
            ]
        case .hammer:
            return [
                WarrenKubaiPathSegment(d: "M2.549 21.451L13.367 10.633", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.069 8.335C10.412 7.678 9.996 7.261 9.996 6.744C9.996 6.226 10.412 5.809 11.069 5.153L11.423 4.799C12.079 4.142 12.496 3.726 13.014 3.726C13.531 3.726 13.948 4.142 14.605 4.799L19.201 9.395C19.858 10.052 20.274 10.469 20.274 10.986C20.274 11.504 19.858 11.921 19.201 12.577L18.847 12.931C18.191 13.588 17.774 14.004 17.256 14.004C16.739 14.004 16.322 13.588 15.665 12.931Z", isSolid: false),
            ]
        case .hand:
            return [
                WarrenKubaiPathSegment(d: "M8 12.757V6.5A1.5 1.5 0 0 1 11 6.5V5.5A1.5 1.5 0 0 1 14 5.5V6.5A1.5 1.5 0 0 1 17 6.5V8.5A1.5 1.5 0 0 1 20 8.5V14A6 6 0 0 1 14 20H11L4.438 13.438A1.5 1.5 0 0 1 6.559 11.317Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M11 6.5L11 12M14 6.5L14 12M17 8.5L17 12", isSolid: false),
            ]
        case .history:
            return [
                WarrenKubaiPathSegment(d: "M4.523 10.304A8 8 0 1 1 6.593 18.032", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.26 7.04L4.523 10.304L7.787 9.042", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 12.375L12 7.375", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 12.375L15.897 14.625", isSolid: false),
            ]
        case .info:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12A9.25 9.25 0 1 1 21.25 12A9.25 9.25 0 1 1 2.75 12Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.638 6.5A1.362 1.362 0 1 1 13.362 6.5A1.362 1.362 0 1 1 10.638 6.5Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M12 10.75L12 18", isSolid: false),
            ]
        case .infoMark:
            return [
                WarrenKubaiPathSegment(d: "M10.62 3.38A1.38 1.38 0 1 1 13.38 3.38A1.38 1.38 0 1 1 10.62 3.38Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M12 7.51L12 21.25", isSolid: false),
            ]
        case .laptop:
            return [
                WarrenKubaiPathSegment(d: "M4.75 8.8C4.75 7.128 4.75 6.068 5.409 5.409C6.068 4.75 7.128 4.75 8.8 4.75L15.2 4.75C16.872 4.75 17.932 4.75 18.591 5.409C19.25 6.068 19.25 7.128 19.25 8.8L19.25 11.2C19.25 12.872 19.25 13.932 18.591 14.591C17.932 15.25 16.872 15.25 15.2 15.25L8.8 15.25C7.128 15.25 6.068 15.25 5.409 14.591C4.75 13.932 4.75 12.872 4.75 11.2Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M2.75 19L21.25 19", isSolid: false),
            ]
        case .layers:
            return [
                WarrenKubaiPathSegment(d: "M4 16.66L12 20.02L20 16.66", isSolid: false),
                WarrenKubaiPathSegment(d: "M4 12.56L12 15.92L20 12.56", isSolid: false),
                WarrenKubaiPathSegment(d: "M7.218 9.811C5.261 8.989 4.375 8.618 4.375 7.82C4.375 7.022 5.261 6.651 7.218 5.829L10.954 4.259C11.386 4.078 11.698 3.947 12 3.947C12.302 3.947 12.614 4.078 13.046 4.259L16.782 5.829C18.739 6.651 19.625 7.022 19.625 7.82C19.625 8.618 18.739 8.989 16.782 9.811L13.046 11.381C12.614 11.562 12.302 11.693 12 11.693C11.698 11.693 11.386 11.562 10.954 11.381Z", isSolid: false),
            ]
        case .layoutPanelLeft:
            return [
                WarrenKubaiPathSegment(d: "M3.75 6C3.75 5.071 3.75 4.482 4.116 4.116C4.482 3.75 5.071 3.75 6 3.75L8 3.75C8.929 3.75 9.518 3.75 9.884 4.116C10.25 4.482 10.25 5.071 10.25 6L10.25 18C10.25 18.929 10.25 19.518 9.884 19.884C9.518 20.25 8.929 20.25 8 20.25L6 20.25C5.071 20.25 4.482 20.25 4.116 19.884C3.75 19.518 3.75 18.929 3.75 18Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.75 6C13.75 5.071 13.75 4.482 14.116 4.116C14.482 3.75 15.071 3.75 16 3.75L18 3.75C18.929 3.75 19.518 3.75 19.884 4.116C20.25 4.482 20.25 5.071 20.25 6L20.25 8C20.25 8.929 20.25 9.518 19.884 9.884C19.518 10.25 18.929 10.25 18 10.25L16 10.25C15.071 10.25 14.482 10.25 14.116 9.884C13.75 9.518 13.75 8.929 13.75 8Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.75 16C13.75 15.071 13.75 14.482 14.116 14.116C14.482 13.75 15.071 13.75 16 13.75L18 13.75C18.929 13.75 19.518 13.75 19.884 14.116C20.25 14.482 20.25 15.071 20.25 16L20.25 18C20.25 18.929 20.25 19.518 19.884 19.884C19.518 20.25 18.929 20.25 18 20.25L16 20.25C15.071 20.25 14.482 20.25 14.116 19.884C13.75 19.518 13.75 18.929 13.75 18Z", isSolid: false),
            ]
        case .lightbulb:
            return [
                WarrenKubaiPathSegment(d: "M9 18.25V13.405A5.75 5.75 0 1 1 15 13.405V18.25A3 3 0 0 1 9 18.25Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 16L15 16", isSolid: false),
            ]
        case .link2:
            return [
                WarrenKubaiPathSegment(d: "M7.227 10.409L4.08 13.556A4.5 4.5 0 0 0 10.444 19.92L13.591 16.773", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.409 7.227L13.556 4.08A4.5 4.5 0 0 1 19.92 10.444L16.773 13.591", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.818 15.182L15.182 8.818", isSolid: false),
            ]
        case .list:
            return [
                WarrenKubaiPathSegment(d: "M3.68 5A1.32 1.32 0 1 1 6.32 5A1.32 1.32 0 1 1 3.68 5Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M3.68 12A1.32 1.32 0 1 1 6.32 12A1.32 1.32 0 1 1 3.68 12Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M3.68 19A1.32 1.32 0 1 1 6.32 19A1.32 1.32 0 1 1 3.68 19Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M11.75 5L20.25 5", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 12L20.25 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 19L20.25 19", isSolid: false),
            ]
        case .listChecks:
            return [
                WarrenKubaiPathSegment(d: "M4 7L5.7 8.7L8.4 4.8", isSolid: false),
                WarrenKubaiPathSegment(d: "M4 17L5.7 18.7L8.4 14.8", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 4L20.25 4", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 9L20.25 9", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 14L20.25 14", isSolid: false),
                WarrenKubaiPathSegment(d: "M11.75 19L20.25 19", isSolid: false),
            ]
        case .listTree:
            return [
                WarrenKubaiPathSegment(d: "M3.75 4L20.25 4M12.75 12L20.25 12M12.75 20L20.25 20", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 4V10A2 2 0 0 0 5.75 12H9M3.75 10V18A2 2 0 0 0 5.75 20H9", isSolid: false),
            ]
        case .lock:
            return [
                WarrenKubaiPathSegment(d: "M7.75 10.75V7A4.25 4.25 0 0 1 16.25 7V10.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M4.75 16C4.75 14.185 4.75 12.654 5.702 11.702C6.654 10.75 8.185 10.75 10 10.75L14 10.75C15.815 10.75 17.346 10.75 18.298 11.702C19.25 12.654 19.25 14.185 19.25 16L19.25 16C19.25 17.815 19.25 19.346 18.298 20.298C17.346 21.25 15.815 21.25 14 21.25L10 21.25C8.185 21.25 6.654 21.25 5.702 20.298C4.75 19.346 4.75 17.815 4.75 16Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 14.3L12 17.625", isSolid: false),
            ]
        case .maximize:
            return [
                WarrenKubaiPathSegment(d: "M9.75 3.75L3.75 3.75L3.75 9.75M3.75 3.75L10.25 10.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M14.25 20.25L20.25 20.25L20.25 14.25M20.25 20.25L13.75 13.75", isSolid: false),
            ]
        case .messageSquare:
            return [
                WarrenKubaiPathSegment(d: "M2.75 11.5C2.75 8.714 2.75 6.947 3.848 5.848C4.947 4.75 6.714 4.75 9.5 4.75L14.5 4.75C17.286 4.75 19.053 4.75 20.152 5.848C21.25 6.947 21.25 8.714 21.25 11.5L21.25 12.5C21.25 15.286 21.25 17.053 20.152 18.152C19.053 19.25 17.286 19.25 14.5 19.25L3.2 19.25C3.014 19.25 2.896 19.25 2.823 19.177C2.75 19.104 2.75 18.986 2.75 18.8Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.895 12A1.305 1.305 0 1 1 8.505 12A1.305 1.305 0 1 1 5.895 12Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M10.695 12A1.305 1.305 0 1 1 13.305 12A1.305 1.305 0 1 1 10.695 12Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M15.495 12A1.305 1.305 0 1 1 18.105 12A1.305 1.305 0 1 1 15.495 12Z", isSolid: true),
            ]
        case .minimize:
            return [
                WarrenKubaiPathSegment(d: "M4 10L10 10L10 4M10 10L3.75 3.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M20 14L14 14L14 20M14 14L20.25 20.25", isSolid: false),
            ]
        case .minus:
            return [
                WarrenKubaiPathSegment(d: "M3.75 12L20.25 12", isSolid: false),
            ]
        case .monitorSmartphone:
            return [
                WarrenKubaiPathSegment(d: "M15.25 10.2C15.25 11.872 15.25 12.932 14.591 13.591C13.932 14.25 12.872 14.25 11.2 14.25L6.8 14.25C5.128 14.25 4.068 14.25 3.409 13.591C2.75 12.932 2.75 11.872 2.75 10.2L2.75 6.8C2.75 5.128 2.75 4.068 3.409 3.409C4.068 2.75 5.128 2.75 6.8 2.75L11.2 2.75C12.872 2.75 13.932 2.75 14.591 3.409C15.25 4.068 15.25 5.128 15.25 6.8", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 14.25L9 20M5.75 20L12.25 20", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.75 11.5C15.75 10.6 15.75 9.775 16.263 9.263C16.775 8.75 17.6 8.75 18.5 8.75L18.5 8.75C19.4 8.75 20.225 8.75 20.737 9.263C21.25 9.775 21.25 10.6 21.25 11.5L21.25 18.5C21.25 19.4 21.25 20.225 20.737 20.737C20.225 21.25 19.4 21.25 18.5 21.25L18.5 21.25C17.6 21.25 16.775 21.25 16.263 20.737C15.75 20.225 15.75 19.4 15.75 18.5Z", isSolid: false),
            ]
        case .moreHorizontal:
            return [
                WarrenKubaiPathSegment(d: "M3.5 12A1.5 1.5 0 1 1 6.5 12A1.5 1.5 0 1 1 3.5 12Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M10.5 12A1.5 1.5 0 1 1 13.5 12A1.5 1.5 0 1 1 10.5 12Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M17.5 12A1.5 1.5 0 1 1 20.5 12A1.5 1.5 0 1 1 17.5 12Z", isSolid: true),
            ]
        case .network:
            return [
                WarrenKubaiPathSegment(d: "M12 7.25V11M7 14.75V13A2 2 0 0 1 9 11H15A2 2 0 0 1 17 13V14.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.75 4.1C8.75 3.543 8.75 3.189 8.97 2.97C9.189 2.75 9.543 2.75 10.1 2.75L13.9 2.75C14.457 2.75 14.811 2.75 15.03 2.97C15.25 3.189 15.25 3.543 15.25 4.1L15.25 5.9C15.25 6.457 15.25 6.811 15.03 7.03C14.811 7.25 14.457 7.25 13.9 7.25L10.1 7.25C9.543 7.25 9.189 7.25 8.97 7.03C8.75 6.811 8.75 6.457 8.75 5.9Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 16.1C3.75 15.543 3.75 15.189 3.97 14.97C4.189 14.75 4.543 14.75 5.1 14.75L8.9 14.75C9.457 14.75 9.811 14.75 10.03 14.97C10.25 15.189 10.25 15.543 10.25 16.1L10.25 17.9C10.25 18.457 10.25 18.811 10.03 19.03C9.811 19.25 9.457 19.25 8.9 19.25L5.1 19.25C4.543 19.25 4.189 19.25 3.97 19.03C3.75 18.811 3.75 18.457 3.75 17.9Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.75 16.1C13.75 15.543 13.75 15.189 13.97 14.97C14.189 14.75 14.543 14.75 15.1 14.75L18.9 14.75C19.457 14.75 19.811 14.75 20.03 14.97C20.25 15.189 20.25 15.543 20.25 16.1L20.25 17.9C20.25 18.457 20.25 18.811 20.03 19.03C19.811 19.25 19.457 19.25 18.9 19.25L15.1 19.25C14.543 19.25 14.189 19.25 13.97 19.03C13.75 18.811 13.75 18.457 13.75 17.9Z", isSolid: false),
            ]
        case .octagonAlert:
            return [
                WarrenKubaiPathSegment(d: "M14.527 2.75C15.065 2.75 15.455 2.75 15.776 2.883C16.098 3.016 16.373 3.292 16.754 3.673L20.327 7.246C20.708 7.627 20.984 7.902 21.117 8.224C21.25 8.545 21.25 8.935 21.25 9.473L21.25 14.527C21.25 15.065 21.25 15.455 21.117 15.776C20.984 16.098 20.708 16.373 20.327 16.754L16.754 20.327C16.373 20.708 16.098 20.984 15.776 21.117C15.455 21.25 15.065 21.25 14.527 21.25L9.473 21.25C8.935 21.25 8.545 21.25 8.224 21.117C7.902 20.984 7.627 20.708 7.246 20.327L3.673 16.754C3.292 16.373 3.016 16.098 2.883 15.776C2.75 15.455 2.75 15.065 2.75 14.527L2.75 9.473C2.75 8.935 2.75 8.545 2.883 8.224C3.016 7.902 3.292 7.627 3.673 7.246L7.246 3.673C7.627 3.292 7.902 3.016 8.224 2.883C8.545 2.75 8.935 2.75 9.473 2.75Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 6L12 13.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.638 17.5A1.362 1.362 0 1 1 13.362 17.5A1.362 1.362 0 1 1 10.638 17.5Z", isSolid: true),
            ]
        case .palette:
            return [
                WarrenKubaiPathSegment(d: "M14.238 20.975A9.25 9.25 0 1 1 20.975 14.238A4.967 4.967 0 0 0 14.238 20.975Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M6.308 12.401A1.11 1.11 0 1 1 8.528 12.401A1.11 1.11 0 1 1 6.308 12.401Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M8.252 8.232A1.11 1.11 0 1 1 10.472 8.232A1.11 1.11 0 1 1 8.252 8.232Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M12.834 7.831A1.11 1.11 0 1 1 15.054 7.831A1.11 1.11 0 1 1 12.834 7.831Z", isSolid: true),
            ]
        case .panelLeftClose:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 5.5L9 18.5", isSolid: false),
                WarrenKubaiPathSegment(d: "M16.5 9L13.5 12L16.5 15", isSolid: false),
            ]
        case .panelLeftOpen:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 5.5L9 18.5", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.5 15L16.5 12L13.5 9", isSolid: false),
            ]
        case .panelRight:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M15 5.5L15 18.5", isSolid: false),
            ]
        case .pencil:
            return [
                WarrenKubaiPathSegment(d: "M5.536 20.537C4.2 21.017 3.56 21.247 3.157 20.843C2.753 20.44 2.983 19.8 3.463 18.464L4.245 16.291L16.69 3.846C17.077 3.458 17.676 2.859 18.422 2.859C19.168 2.859 19.767 3.458 20.154 3.846L20.154 3.846C20.542 4.233 21.141 4.832 21.141 5.578C21.141 6.324 20.542 6.923 20.154 7.31L7.709 19.755Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.417 5.118L18.882 8.583", isSolid: false),
            ]
        case .pin:
            return [
                WarrenKubaiPathSegment(d: "M12 17.25L12 21.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M7.75 5C7.75 4.071 7.75 3.482 8.116 3.116C8.482 2.75 9.071 2.75 10 2.75L14 2.75C14.929 2.75 15.518 2.75 15.884 3.116C16.25 3.482 16.25 4.071 16.25 5L16.25 5.75C16.25 6.207 16.25 6.561 16.03 6.78C15.811 7 15.457 7 15 7L15 7L15 11L18.691 14.473C18.851 14.624 19.053 14.815 19.152 15.043C19.25 15.27 19.25 15.548 19.25 15.768L19.25 15.768C19.25 16.193 19.25 16.664 18.957 16.957C18.664 17.25 18.193 17.25 17.768 17.25L6.232 17.25C5.807 17.25 5.336 17.25 5.043 16.957C4.75 16.664 4.75 16.193 4.75 15.768L4.75 15.768C4.75 15.548 4.75 15.27 4.848 15.043C4.947 14.815 5.149 14.624 5.309 14.473L9 11L9 7L9 7C8.543 7 8.189 7 7.97 6.78C7.75 6.561 7.75 6.207 7.75 5.75Z", isSolid: false),
            ]
        case .plus:
            return [
                WarrenKubaiPathSegment(d: "M12 3.75L12 20.25M3.75 12L20.25 12", isSolid: false),
            ]
        case .questionMark:
            return [
                WarrenKubaiPathSegment(d: "M7.653 6.585A4.5 4.5 0 1 1 12 12.25V16.99", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.62 21.12A1.38 1.38 0 1 1 13.38 21.12A1.38 1.38 0 1 1 10.62 21.12Z", isSolid: true),
            ]
        case .radio:
            return [
                WarrenKubaiPathSegment(d: "M7 7L17 3", isSolid: false),
                WarrenKubaiPathSegment(d: "M2.75 11.7C2.75 9.657 2.75 8.361 3.555 7.555C4.361 6.75 5.657 6.75 7.7 6.75L16.3 6.75C18.343 6.75 19.639 6.75 20.445 7.555C21.25 8.361 21.25 9.657 21.25 11.7L21.25 14.3C21.25 16.343 21.25 17.639 20.445 18.445C19.639 19.25 18.343 19.25 16.3 19.25L7.7 19.25C5.657 19.25 4.361 19.25 3.555 18.445C2.75 17.639 2.75 16.343 2.75 14.3Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M6 13A3 3 0 1 1 12 13A3 3 0 1 1 6 13Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.25 11L18.25 11M15.25 15L18.25 15", isSolid: false),
            ]
        case .rotateCw:
            return [
                WarrenKubaiPathSegment(d: "M19.72 13.072A8 8 0 1 1 16.339 5.822", isSolid: false),
                WarrenKubaiPathSegment(d: "M15.207 2.51L16.339 5.822L13.027 6.953", isSolid: false),
            ]
        case .rows:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.5 12L20.5 12", isSolid: false),
            ]
        case .search:
            return [
                WarrenKubaiPathSegment(d: "M3.75 10A6.25 6.25 0 1 1 16.25 10A6.25 6.25 0 1 1 3.75 10Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M14.419 14.419L20.25 20.25", isSolid: false),
            ]
        case .server:
            return [
                WarrenKubaiPathSegment(d: "M3.75 9.6C3.75 7.185 3.75 5.654 4.702 4.702C5.654 3.75 7.185 3.75 9.6 3.75L14.4 3.75C16.815 3.75 18.346 3.75 19.298 4.702C20.25 5.654 20.25 7.185 20.25 9.6L20.25 14.4C20.25 16.815 20.25 18.346 19.298 19.298C18.346 20.25 16.815 20.25 14.4 20.25L9.6 20.25C7.185 20.25 5.654 20.25 4.702 19.298C3.75 18.346 3.75 16.815 3.75 14.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M4.5 12L19.5 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M7.16 8A0.84 0.84 0 1 1 8.84 8A0.84 0.84 0 1 1 7.16 8Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M7.16 16A0.84 0.84 0 1 1 8.84 16A0.84 0.84 0 1 1 7.16 16Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M12 8L16 8M12 16L16 16", isSolid: false),
            ]
        case .settings:
            return [
                WarrenKubaiPathSegment(d: "M9.381 5.678C9.273 5.723 9.163 5.616 9.205 5.507L9.898 3.677C9.965 3.501 10.102 3.14 10.384 2.945C10.667 2.75 11.053 2.75 11.242 2.75L12.758 2.75C12.947 2.75 13.333 2.75 13.616 2.945C13.898 3.14 14.035 3.501 14.102 3.677L14.795 5.507C14.837 5.616 14.727 5.723 14.619 5.678L14.619 5.678C14.51 5.633 14.508 5.48 14.615 5.432L16.399 4.629C16.571 4.551 16.923 4.393 17.261 4.455C17.598 4.516 17.871 4.789 18.004 4.923L19.077 5.996C19.211 6.129 19.484 6.402 19.545 6.739C19.607 7.077 19.449 7.429 19.371 7.601L18.568 9.385C18.52 9.492 18.367 9.49 18.322 9.381L18.322 9.381C18.277 9.273 18.384 9.163 18.493 9.205L20.323 9.898C20.499 9.965 20.86 10.102 21.055 10.384C21.25 10.667 21.25 11.053 21.25 11.242L21.25 12.758C21.25 12.947 21.25 13.333 21.055 13.616C20.86 13.898 20.499 14.035 20.323 14.102L18.493 14.795C18.384 14.837 18.277 14.727 18.322 14.619L18.322 14.619C18.367 14.51 18.52 14.508 18.568 14.615L19.371 16.399C19.449 16.571 19.607 16.923 19.545 17.261C19.484 17.598 19.211 17.871 19.077 18.004L18.004 19.077C17.871 19.211 17.598 19.484 17.261 19.545C16.923 19.607 16.571 19.449 16.399 19.371L14.615 18.568C14.508 18.52 14.51 18.367 14.619 18.322L14.619 18.322C14.727 18.277 14.837 18.384 14.795 18.493L14.102 20.323C14.035 20.499 13.898 20.86 13.616 21.055C13.333 21.25 12.947 21.25 12.758 21.25L11.242 21.25C11.053 21.25 10.667 21.25 10.384 21.055C10.102 20.86 9.965 20.499 9.898 20.323L9.205 18.493C9.163 18.384 9.273 18.277 9.381 18.322L9.381 18.322C9.49 18.367 9.492 18.52 9.385 18.568L7.601 19.371C7.429 19.449 7.077 19.607 6.739 19.545C6.402 19.484 6.129 19.211 5.996 19.077L4.923 18.004C4.789 17.871 4.516 17.598 4.455 17.261C4.393 16.923 4.551 16.571 4.629 16.399L5.432 14.615C5.48 14.508 5.633 14.51 5.678 14.619L5.678 14.619C5.723 14.727 5.616 14.837 5.507 14.795L3.677 14.102C3.501 14.035 3.14 13.898 2.945 13.616C2.75 13.333 2.75 12.947 2.75 12.758L2.75 11.242C2.75 11.053 2.75 10.667 2.945 10.384C3.14 10.102 3.501 9.965 3.677 9.898L5.507 9.205C5.616 9.163 5.723 9.273 5.678 9.381L5.678 9.381C5.633 9.49 5.48 9.492 5.432 9.385L4.629 7.601C4.551 7.429 4.393 7.077 4.455 6.739C4.516 6.402 4.789 6.129 4.923 5.996L5.996 4.923C6.129 4.789 6.402 4.516 6.739 4.455C7.077 4.393 7.429 4.551 7.601 4.629L9.385 5.432C9.492 5.48 9.49 5.633 9.381 5.678Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.875 12A3.125 3.125 0 1 1 15.125 12A3.125 3.125 0 1 1 8.875 12Z", isSolid: false),
            ]
        case .shield:
            return [
                WarrenKubaiPathSegment(d: "M4.75 6A3.25 3.25 0 0 1 8 2.75H16A3.25 3.25 0 0 1 19.25 6V11.5A10.181 10.181 0 0 1 12 21.25A10.181 10.181 0 0 1 4.75 11.5Z", isSolid: false),
            ]
        case .shieldAlert:
            return [
                WarrenKubaiPathSegment(d: "M4.75 6A3.25 3.25 0 0 1 8 2.75H16A3.25 3.25 0 0 1 19.25 6V11.5A10.181 10.181 0 0 1 12 21.25A10.181 10.181 0 0 1 4.75 11.5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 7.25L12 10.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.8 14.75A1.2 1.2 0 1 1 13.2 14.75A1.2 1.2 0 1 1 10.8 14.75Z", isSolid: true),
            ]
        case .shieldCheck:
            return [
                WarrenKubaiPathSegment(d: "M4.75 6A3.25 3.25 0 0 1 8 2.75H16A3.25 3.25 0 0 1 19.25 6V11.5A10.181 10.181 0 0 1 12 21.25A10.181 10.181 0 0 1 4.75 11.5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M8.1 11.5L10.8 14.2L15.9 9.1", isSolid: false),
            ]
        case .sliders:
            return [
                WarrenKubaiPathSegment(d: "M3.75 7L20.25 7", isSolid: false),
                WarrenKubaiPathSegment(d: "M3.75 17L20.25 17", isSolid: false),
                WarrenKubaiPathSegment(d: "M13 7A3 3 0 1 1 19 7A3 3 0 1 1 13 7Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M5 17A3 3 0 1 1 11 17A3 3 0 1 1 5 17Z", isSolid: false),
            ]
        case .smartphone:
            return [
                WarrenKubaiPathSegment(d: "M5.75 8.6C5.75 6.185 5.75 4.654 6.702 3.702C7.654 2.75 9.185 2.75 11.6 2.75L12.4 2.75C14.815 2.75 16.346 2.75 17.298 3.702C18.25 4.654 18.25 6.185 18.25 8.6L18.25 15.4C18.25 17.815 18.25 19.346 17.298 20.298C16.346 21.25 14.815 21.25 12.4 21.25L11.6 21.25C9.185 21.25 7.654 21.25 6.702 20.298C5.75 19.346 5.75 17.815 5.75 15.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.2 6.25L13.8 6.25", isSolid: false),
                WarrenKubaiPathSegment(d: "M2 9L2 15", isSolid: false),
                WarrenKubaiPathSegment(d: "M22 9L22 15", isSolid: false),
            ]
        case .sparkles:
            return [
                WarrenKubaiPathSegment(d: "M9.435 8.005C10.081 5.601 10.31 4.751 11 4.751C11.69 4.751 11.919 5.601 12.565 8.005L13.156 10.208C13.212 10.415 13.251 10.56 13.346 10.654C13.44 10.749 13.585 10.788 13.792 10.844L15.995 11.435C18.399 12.081 19.249 12.31 19.249 13C19.249 13.69 18.399 13.919 15.995 14.565L13.792 15.156C13.585 15.212 13.44 15.251 13.346 15.346C13.251 15.44 13.212 15.585 13.156 15.792L12.565 17.995C11.919 20.399 11.69 21.249 11 21.249C10.31 21.249 10.081 20.399 9.435 17.995L8.844 15.792C8.788 15.585 8.749 15.44 8.654 15.346C8.56 15.251 8.415 15.212 8.208 15.156L6.005 14.565C3.601 13.919 2.751 13.69 2.751 13C2.751 12.31 3.601 12.081 6.005 11.435L8.208 10.844C8.415 10.788 8.56 10.749 8.654 10.654C8.749 10.56 8.788 10.415 8.844 10.208Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M18.396 3.148C18.646 2.314 18.739 2 19 2C19.261 2 19.354 2.314 19.604 3.148L19.835 3.923C19.858 4 19.875 4.054 19.91 4.09C19.946 4.125 20 4.142 20.077 4.165L20.852 4.396C21.686 4.646 22 4.739 22 5C22 5.261 21.686 5.354 20.852 5.604L20.077 5.835C20 5.858 19.946 5.875 19.91 5.91C19.875 5.946 19.858 6 19.835 6.077L19.604 6.852C19.354 7.686 19.261 8 19 8C18.739 8 18.646 7.686 18.396 6.852L18.165 6.077C18.142 6 18.125 5.946 18.09 5.91C18.054 5.875 18 5.858 17.923 5.835L17.148 5.604C16.314 5.354 16 5.261 16 5C16 4.739 16.314 4.646 17.148 4.396L17.923 4.165C18 4.142 18.054 4.125 18.09 4.09C18.125 4.054 18.142 4 18.165 3.923Z", isSolid: true),
            ]
        case .square:
            return [
                WarrenKubaiPathSegment(d: "M3.75 10.5C3.75 7.714 3.75 5.947 4.848 4.848C5.947 3.75 7.714 3.75 10.5 3.75L13.5 3.75C16.286 3.75 18.053 3.75 19.152 4.848C20.25 5.947 20.25 7.714 20.25 10.5L20.25 13.5C20.25 16.286 20.25 18.053 19.152 19.152C18.053 20.25 16.286 20.25 13.5 20.25L10.5 20.25C7.714 20.25 5.947 20.25 4.848 19.152C3.75 18.053 3.75 16.286 3.75 13.5Z", isSolid: false),
            ]
        case .squarePen:
            return [
                WarrenKubaiPathSegment(d: "M3.75 10.5C3.75 7.714 3.75 5.947 4.848 4.848C5.947 3.75 7.714 3.75 10.5 3.75L13.5 3.75C16.286 3.75 18.053 3.75 19.152 4.848C20.25 5.947 20.25 7.714 20.25 10.5L20.25 13.5C20.25 16.286 20.25 18.053 19.152 19.152C18.053 20.25 16.286 20.25 13.5 20.25L10.5 20.25C7.714 20.25 5.947 20.25 4.848 19.152C3.75 18.053 3.75 16.286 3.75 13.5Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.288 12.792C11.931 13.29 11.286 13.527 10.88 13.12C10.473 12.714 10.71 12.069 11.208 10.712L11.52 9.863L16.541 4.843C16.541 4.843 17.103 4.28 17.849 4.28C18.594 4.28 19.157 4.843 19.157 4.843L19.157 4.843C19.157 4.843 19.72 5.406 19.72 6.151C19.72 6.897 19.157 7.459 19.157 7.459L14.137 12.48Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M16.046 5.338L18.662 7.954", isSolid: false),
            ]
        case .terminal:
            return [
                WarrenKubaiPathSegment(d: "M2.75 10.6C2.75 8.185 2.75 6.654 3.702 5.702C4.654 4.75 6.185 4.75 8.6 4.75L15.4 4.75C17.815 4.75 19.346 4.75 20.298 5.702C21.25 6.654 21.25 8.185 21.25 10.6L21.25 13.4C21.25 15.815 21.25 17.346 20.298 18.298C19.346 19.25 17.815 19.25 15.4 19.25L8.6 19.25C6.185 19.25 4.654 19.25 3.702 18.298C2.75 17.346 2.75 15.815 2.75 13.4Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M7 9L10 12L7 15", isSolid: false),
                WarrenKubaiPathSegment(d: "M12.5 15L16.5 15", isSolid: false),
            ]
        case .trash:
            return [
                WarrenKubaiPathSegment(d: "M5.75 9.5V18.75A2.5 2.5 0 0 0 8.25 21.25H15.75A2.5 2.5 0 0 0 18.25 18.75V9.5", isSolid: false),
                WarrenKubaiPathSegment(d: "M9.925 11.9L9.925 18.05", isSolid: false),
                WarrenKubaiPathSegment(d: "M14.075 11.9L14.075 18.05", isSolid: false),
                WarrenKubaiPathSegment(d: "M9 6V3.75A1 1 0 0 1 10 2.75H14A1 1 0 0 1 15 3.75V6M4.75 6L19.25 6", isSolid: false),
            ]
        case .trendingUp:
            return [
                WarrenKubaiPathSegment(d: "M1.75 17.25L9 10L13 14L20 7", isSolid: false),
                WarrenKubaiPathSegment(d: "M14 7L20 7L20 13", isSolid: false),
            ]
        case .triangleAlert:
            return [
                WarrenKubaiPathSegment(d: "M8.119 6.923C9.721 4.194 10.569 2.75 12 2.75C13.431 2.75 14.279 4.194 15.881 6.923L19.138 12.472C20.78 15.27 21.64 16.734 20.92 17.992C20.199 19.25 18.501 19.25 15.257 19.25L8.743 19.25C5.499 19.25 3.801 19.25 3.08 17.992C2.36 16.734 3.22 15.27 4.862 12.472Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 6.6L12 12.026", isSolid: false),
                WarrenKubaiPathSegment(d: "M10.638 15.638A1.362 1.362 0 1 1 13.362 15.638A1.362 1.362 0 1 1 10.638 15.638Z", isSolid: true),
            ]
        case .unfoldVertical:
            return [
                WarrenKubaiPathSegment(d: "M2.75 12L5.25 12M10.75 12L13.25 12M18.75 12L21.25 12", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 8L12 2.75M8 6.75L12 2.75L16 6.75", isSolid: false),
                WarrenKubaiPathSegment(d: "M12 16L12 21.25M16 17.25L12 21.25L8 17.25", isSolid: false),
            ]
        case .users:
            return [
                WarrenKubaiPathSegment(d: "M13.9 7.6A2.85 2.85 0 1 1 19.6 7.6A2.85 2.85 0 1 1 13.9 7.6Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M13.75 18C13.75 16.205 15.205 14.75 17 14.75L18 14.75C19.795 14.75 21.25 16.205 21.25 18L21.25 18C21.25 18.69 20.69 19.25 20 19.25L15 19.25C14.31 19.25 13.75 18.69 13.75 18Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M5 8.25A3.5 3.5 0 1 1 12 8.25A3.5 3.5 0 1 1 5 8.25Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M2.75 18.227C2.75 16.307 4.307 14.75 6.227 14.75L10.773 14.75C12.693 14.75 14.25 16.307 14.25 18.227L14.25 18.227C14.25 18.792 13.792 19.25 13.227 19.25L3.773 19.25C3.208 19.25 2.75 18.792 2.75 18.227Z", isSolid: false),
            ]
        case .wandSparkles:
            return [
                WarrenKubaiPathSegment(d: "M3.125 20.875L13.75 10.25M16.25 7.75L20.875 3.125", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.66 5.097C6.213 3.695 6.456 3.08 7 3.08C7.544 3.08 7.787 3.695 8.34 5.097L8.499 5.501L8.903 5.66C10.305 6.213 10.92 6.456 10.92 7C10.92 7.544 10.305 7.787 8.903 8.34L8.499 8.499L8.34 8.903C7.787 10.305 7.544 10.92 7 10.92C6.456 10.92 6.213 10.305 5.66 8.903L5.501 8.499L5.097 8.34C3.695 7.787 3.08 7.544 3.08 7C3.08 6.456 3.695 6.213 5.097 5.66L5.501 5.501Z", isSolid: false),
                WarrenKubaiPathSegment(d: "M16.425 16.425C16.713 15.695 16.956 15.08 17.5 15.08C18.044 15.08 18.287 15.695 18.575 16.425L18.575 16.425L18.575 16.425C19.305 16.713 19.92 16.956 19.92 17.5C19.92 18.044 19.305 18.287 18.575 18.575L18.575 18.575L18.575 18.575C18.287 19.305 18.044 19.92 17.5 19.92C16.956 19.92 16.713 19.305 16.425 18.575L16.425 18.575L16.425 18.575C15.695 18.287 15.08 18.044 15.08 17.5C15.08 16.956 15.695 16.713 16.425 16.425L16.425 16.425Z", isSolid: false),
            ]
        case .wifiOff:
            return [
                WarrenKubaiPathSegment(d: "M10.68 19.85A1.32 1.32 0 1 1 13.32 19.85A1.32 1.32 0 1 1 10.68 19.85Z", isSolid: true),
                WarrenKubaiPathSegment(d: "M8.86 15.831A5.1 5.1 0 0 1 15.14 15.831", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.843 11.97A10 10 0 0 1 18.157 11.97", isSolid: false),
                WarrenKubaiPathSegment(d: "M2.827 8.109A14.9 14.9 0 0 1 21.173 8.109", isSolid: false),
                WarrenKubaiPathSegment(d: "M5.03 5.03L18.97 18.97", isSolid: false),
            ]
        case .x:
            return [
                WarrenKubaiPathSegment(d: "M5.75 5.75L18.25 18.25M18.25 5.75L5.75 18.25", isSolid: false),
            ]
        case .zap:
            return [
                WarrenKubaiPathSegment(d: "M13.25 6.905C13.452 4.405 13.528 3.469 12.832 3.2C12.135 2.931 11.562 3.675 10.031 5.66L5.836 11.101C4.913 12.298 4.462 12.882 4.736 13.441C5.011 14 5.75 14 7.261 14L11 14L10.75 17.095C10.548 19.595 10.472 20.531 11.168 20.8C11.865 21.069 12.438 20.325 13.969 18.34L18.164 12.899C19.087 11.702 19.538 11.118 19.264 10.559C18.989 10 18.25 10 16.739 10L13 10Z", isSolid: false),
            ]
        }
    }

    private static let sfSymbolMap: [String: WarrenKubaiIconName] = [
        "apple.terminal": .terminal,
        "arrow.clockwise": .rotateCw,
        "arrow.clockwise.circle.fill": .rotateCw,
        "arrow.down": .arrowDown,
        "arrow.down.circle.fill": .circleArrowDown,
        "arrow.down.right.and.arrow.up.left": .minimize,
        "arrow.right": .arrowRight,
        "arrow.triangle.2.circlepath": .rotateCw,
        "arrow.triangle.branch": .gitBranch,
        "arrow.triangle.pull": .gitPullRequest,
        "arrow.up": .arrowUp,
        "arrow.up.circle": .circleArrowUp,
        "arrow.up.left.and.arrow.down.right": .maximize,
        "arrow.up.right": .arrowUpRight,
        "arrow.up.right.square": .externalLink,
        "arrowshape.turn.up.right": .forward,
        "bell": .bell,
        "bell.slash": .bellOff,
        "bolt": .zap,
        "bolt.horizontal.circle": .zap,
        "bolt.shield": .shield,
        "brain": .brain,
        "bubble.left": .messageSquare,
        "chart.bar.xaxis": .chartBar,
        "chart.line.uptrend.xyaxis": .trendingUp,
        "checklist": .listChecks,
        "checkmark": .check,
        "checkmark.circle": .circleCheck,
        "checkmark.circle.fill": .circleCheck,
        "checkmark.shield": .shieldCheck,
        "checkmark.square.fill": .checkbox,
        "chevron.backward": .chevronLeft,
        "chevron.down": .chevronDown,
        "chevron.left": .chevronLeft,
        "chevron.left.forwardslash.chevron.right": .code,
        "chevron.right": .chevronRight,
        "chevron.up": .chevronUp,
        "chevron.up.chevron.down": .chevronsUpDown,
        "circle": .circle,
        "circle.dashed": .circleDashed,
        "circle.dotted": .circleDotDashed,
        "clock": .clock,
        "cpu": .cpu,
        "curlybraces": .braces,
        "doc": .file,
        "doc.on.doc": .copy,
        "doc.questionmark": .questionMark,
        "doc.text": .fileText,
        "dollarsign.circle": .currencyDollar,
        "dot.radiowaves.left.and.right": .radio,
        "ellipsis": .moreHorizontal,
        "exclamationmark": .exclamationMark,
        "exclamationmark.circle": .circleAlert,
        "exclamationmark.circle.fill": .circleAlert,
        "exclamationmark.octagon": .octagonAlert,
        "exclamationmark.shield": .shieldAlert,
        "exclamationmark.triangle": .triangleAlert,
        "exclamationmark.triangle.fill": .triangleAlert,
        "externaldrive.badge.icloud": .cloud,
        "flag": .flag,
        "folder": .folder,
        "folder.badge.plus": .folderPlus,
        "folder.fill": .folder,
        "function": .function,
        "gearshape": .settings,
        "globe": .globe,
        "globe.badge.xmark": .globe,
        "hammer": .hammer,
        "hand.raised": .hand,
        "info": .infoMark,
        "info.circle": .info,
        "iphone": .smartphone,
        "laptopcomputer": .laptop,
        "laptopcomputer.and.iphone": .monitorSmartphone,
        "lightbulb": .lightbulb,
        "line.3.horizontal.decrease": .filter,
        "list.bullet": .list,
        "list.bullet.clipboard": .clipboardList,
        "list.bullet.indent": .listTree,
        "lock.fill": .lock,
        "magnifyingglass": .search,
        "minus": .minus,
        "network": .network,
        "network.slash": .wifiOff,
        "paintpalette": .palette,
        "pencil": .pencil,
        "person.2": .users,
        "pin.fill": .pin,
        "plus": .plus,
        "puzzlepiece": .blocks,
        "rectangle": .appWindow,
        "rectangle.compress.vertical": .foldVertical,
        "rectangle.expand.vertical": .unfoldVertical,
        "rectangle.split.1x2.fill": .rows,
        "rectangle.split.2x1.fill": .columns2,
        "server.rack": .server,
        "sidebar.left": .layoutPanelLeft,
        "slider.horizontal.3": .sliders,
        "sparkle": .sparkles,
        "sparkle.magnifyingglass": .search,
        "sparkles": .sparkles,
        "square": .square,
        "square.on.square": .copy,
        "square.split.2x1": .columns2,
        "square.stack.3d.up": .layers,
        "stop.circle": .circleStop,
        "terminal": .terminal,
        "terminal.fill": .terminal,
        "trash": .trash,
        "wand.and.sparkles": .wandSparkles,
        "waveform.path.ecg": .activity,
        "xmark": .x,
        "xmark.circle": .circleX,
        "xmark.circle.fill": .circleX,
    ]
}
