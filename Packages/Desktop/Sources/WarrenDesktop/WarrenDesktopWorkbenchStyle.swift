import SwiftUI
import WarrenDesignSystem
import WarrenDomain
import WarrenObservation

/// The Workbench's shared look: a dark window backdrop with rounded cards on
/// it, and a sidebar tree whose rows share one set of measurements.
///
/// Every row in the tree draws through the pieces here, so a project, a task,
/// a worktree and a Session stay on one grid and one palette.
enum WarrenDesktopSidebarMetrics {
    /// Inset of the tree from the sidebar card's edges. The top inset is the
    /// gap under the tab bar's hairline.
    static let contentHorizontalInset: CGFloat = 8
    static let contentVerticalInset: CGFloat = 8
    /// The tree's gaps, each wider than the one inside it: 0 between
    /// Sessions, 2 between one-line summaries, 10 between worktrees (0 between
    /// two with no Session), 13 between groups. No hairline divides groups; the
    /// gap does.
    ///
    /// Between Tasks and the Host sections, where both are listed.
    static let sectionSpacing: CGFloat = 28
    /// Between a section heading and its first group.
    static let sectionHeaderSpacing: CGFloat = 6
    /// Between two groups of one list, and from the last project to the
    /// inactive-projects row.
    ///
    /// The tree spaces by four steps: 0 inside a block, 2 between one-line
    /// summaries, 10 between worktrees, 13 between projects. Measured rather
    /// than chosen: thirteen leaves about 36 of white between a block's last
    /// line and the next project, against 27 to 29 between worktrees, so a
    /// project boundary reads a step wider than a worktree one. See
    /// `WarrenDesktopTreeGroupSeparator` for the second number a group that
    /// ends in a summary gets.
    static let groupSpacing: CGFloat = 13
    /// Between two groups when the one above ends in a one-line row.
    ///
    /// Two numbers rather than one, because the gap is read against the row it
    /// follows and ink, not points, is what the eye measures: ten after a 46pt
    /// block leaves about 36 of white, and eight after a 22pt "N idle
    /// worktrees" line leaves about 30. One number would make the summary row's
    /// boundary look looser than the block's, which is the complaint that
    /// started this.
    static let groupSpacingAfterOneLineRow: CGFloat = 8
    /// Added to the group gap above the inactive-projects row.
    ///
    /// The gap is read in ink: that row's avatar stack starts about nine points
    /// higher in its row than a project's tile does in its own, so with the
    /// group gap alone the row sat closer to the last project's Sessions than
    /// one project sits to the next, and read as that project's child.
    static let inactiveProjectsRowInkOffset: CGFloat = 9
    /// Above and below a folded group, so two folded neighbours sit 2pt apart.
    static let foldedGroupInset: CGFloat = 1
    /// Between a group row and its first worktree: the rows' heights carry it.
    static let groupContentSpacing: CGFloat = 0
    /// Between two worktrees of one group when either lists Sessions. Two
    /// worktrees with none pack with no gap, so a group of idle branches
    /// reads as one short list rather than a column of islands.
    ///
    /// Ten, measured rather than chosen: with the label sunk three points and
    /// the Session row 46, ten points of gap leaves 27 to 29 of visible white
    /// between a block's last line and the next label (the spread is the ink of
    /// the line above), against 20 between two Sessions and 15 from a label to
    /// its first Session. The label therefore sits closer to what it names than
    /// to what came before, in every row.
    static let worktreeSpacing: CGFloat = 10
    /// Between one-line summary rows (a folded worktree, an empty one, the
    /// idle row), which read together as one list.
    static let summarySpacing: CGFloat = 2
    /// A one-line summary row's height: a folded worktree, the row a project's
    /// Task worktrees fold into.
    ///
    /// The worktree row's own height. A folded row is a row among rows, and when
    /// it drew two points shorter than the row it folds, a project with one read
    /// as a list that trails off rather than one that ends.
    static let summaryRowHeight: CGFloat = 22
    /// Between a worktree row and its Sessions, and between two Sessions: the
    /// rows' own padding is the gap. A 2pt seam between Sessions was tried and
    /// taken back out: with the rows at 44 the seam was the thing making the
    /// column read as a list of cards rather than one tree.
    static let sessionSpacing: CGFloat = 0

    static let sectionHeaderHeight: CGFloat = 20
    /// The Projects / Tasks tab bar, and the gap under its hairline.
    static let tabBarHeight: CGFloat = 30
    static let groupRowHeight: CGFloat = 32
    static let worktreeRowHeight: CGFloat = 22
    /// A worktree with no Session, listed under its project's idle row, and
    /// the folded row that stands for them all.
    ///
    /// The worktree row's own height: a folded list is a row among the rows it
    /// folds, not a caption under them. At 20 the idle row sat a step lower than
    /// every neighbour, which read as a leftover strip once a project had one.
    static let idleWorktreeRowHeight: CGFloat = 22
    /// The row that folds a section's inactive projects away, and each row
    /// of its list.
    static let inactiveProjectsRowHeight: CGFloat = 26
    static let inactiveProjectRowHeight: CGFloat = 26
    static let inactiveProjectIconSize: CGFloat = 14
    static let inactiveProjectIconOpacity: Double = 1
    /// How far each avatar in the inactive row's stack tucks under the one
    /// before it, and how many it shows.
    static let inactiveStackOverlap: CGFloat = 4
    static let inactiveStackCount = 3
    /// Between the inactive-projects row and its list.
    static let inactiveProjectListSpacing: CGFloat = 0
    /// Inner horizontal padding every row shares, so all leading icons sit on
    /// one column.
    static let rowHorizontalPadding: CGFloat = 8
    static let rowRadius: CGFloat = 7
    /// Every row's leading icon sits centred in this column, and its text
    /// starts the same gap after it, at every level.
    ///
    /// The column is the widest mark it holds — a 16pt Session badge — so the
    /// 18pt it carried left two points of air that came out of the title.
    static let iconColumnWidth: CGFloat = 16
    static let iconTextSpacing: CGFloat = 8

    static let groupIconSize: CGFloat = 16
    static let groupIconSpacing: CGFloat = iconTextSpacing
    static let worktreeIconSize: CGFloat = 12
    /// How far a project's name sits below its row's centre.
    ///
    /// The same move as the worktree's label, twice as far: a group's name is
    /// the head of the rows under it, and the air it leaves above belongs to the
    /// boundary with the group before.
    static let groupTextSink: CGFloat = 4
    /// The hover pill inside a project row: 22 of the row's 32 points, from 9
    /// below the top, so it centres on the sunk name.
    static let groupPillInset: CGFloat = 9
    static let groupPillHeight: CGFloat = 22
    /// How far a worktree's label sits below its row's centre.
    ///
    /// The air a row leaves above itself is what attaches it to what follows:
    /// a label that sits low in its row reads as the head of the Sessions under
    /// it rather than as a peer of the block above. Three points puts it 18
    /// below the project name and 14 above its first Session.
    static let worktreeTextSink: CGFloat = 3
    /// The hover and selection pill inside a worktree row.
    ///
    /// It follows the sunk text rather than the row: the row's last 17 points,
    /// centred on the label, so the air it leaves above reads as the gap over
    /// the block instead of as a clipped pill.
    static let worktreePillInset: CGFloat = 5
    static let worktreePillRadius: CGFloat = 6
    /// A Task worktree's project tile, in the icon column.
    static let worktreeProjectTileSize: CGFloat = 12
    static let worktreeProjectTileRadius: CGFloat = 3.5
    static let worktreeIconSpacing: CGFloat = iconTextSpacing

    static let sessionIconSize: CGFloat = 16
    static let sessionIconSpacing: CGFloat = iconTextSpacing
    /// The breathing room above and below a Session row's two lines.
    ///
    /// Seven. Five was tried and taken back out — at 42 consecutive Session rows
    /// touch and one row's second line reads as the third column of the block
    /// above — and six still left the row flat next to its own icon: the 16pt
    /// mark is what the eye measures the row against, and a two-line row only
    /// reads taller than its icon once the padding is over half of it.
    static let sessionVerticalPadding: CGFloat = 7
    /// A Session row's second line, the same height whether it is drawing the
    /// activity now or the last one.
    static let sessionActivityLineHeight: CGFloat = 15
    /// An Agent Session is always two lines and a shell always one, so rows
    /// keep their height whatever their state; state changes only colour.
    static let sessionRowHeight: CGFloat = sessionVerticalPadding * 2
        + sessionIconSize + sessionLineSpacing + sessionActivityLineHeight
    static let shellRowHeight: CGFloat = sessionVerticalPadding * 2 + sessionIconSize
    static let sessionRadius: CGFloat = 7
    static let sessionLineSpacing: CGFloat = 1
    static let sessionDotSize: CGFloat = 8
    static let sessionDotOffset: CGFloat = 3
    /// How much of an overflowing line fades out at its trailing end. 24 ate
    /// most of a word at the sidebar's edge, and 14 still read wide; 10 is
    /// about one and a half glyphs, enough to say the line goes on.
    static let sessionLineFadeWidth: CGFloat = 10

    /// How long the pointer rests on a Session row before its card opens.
    /// Longer than a control's tooltip: the pointer crosses rows on its way
    /// somewhere, and a card is a bigger interruption than a bubble.
    static let detailHoverDelay: TimeInterval = 0.8

    static let foldDotSize: CGFloat = 6
    static let foldDotSpacing: CGFloat = 3
    static let maximumFoldDots = 6
    /// The trailing chevron's column. Every foldable row draws its chevron in
    /// this width, so fold summaries and chevrons line up down the tree.
    static let chevronSize: CGFloat = 14

    static let headerTrafficRowHeight: CGFloat = 30
    static let headerHostRowHeight: CGFloat = 44
    static let topBarHeight: CGFloat = 52
    static let footerHeight: CGFloat = 38
}

/// Exact T3 Code surface, ink, and interaction tokens used by the full-bleed
/// sidebar and top bar so dark mode layers `#0A0A0A` sidebar over `#000000`
/// canvas and light mode layers `#FAFAFA` sidebar over `#FCFCFC` canvas.
struct WarrenDesktopT3Theme {
    let colorScheme: ColorScheme

    var canvasBackground: Color {
        colorScheme == .dark ? Color(warrenHex: 0x0000_00) : Color(warrenHex: 0xFCFC_FC)
    }

    var sidebarBackground: Color {
        colorScheme == .dark ? Color(warrenHex: 0x0A0A_0A) : Color(warrenHex: 0xFAFA_FA)
    }

    var terminalBackground: Color {
        colorScheme == .dark ? Color(warrenHex: 0x0000_00) : Color(warrenHex: 0xFCFC_FC)
    }

    var hairline: Color {
        colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
    }

    var foreground: Color {
        colorScheme == .dark ? Color(warrenHex: 0xF5F5_F5) : Color(warrenHex: 0x1818_1B)
    }

    var recededTitle: Color {
        colorScheme == .dark
            ? Color(warrenHex: 0xF5F5_F5).opacity(0.75)
            : Color(warrenHex: 0x1818_1B).opacity(0.75)
    }

    var mutedLabel: Color {
        colorScheme == .dark ? Color(warrenHex: 0xC4C4_C8) : Color(warrenHex: 0x5252_5B)
    }

    var secondaryLabel: Color {
        colorScheme == .dark ? Color(warrenHex: 0xA3A3_A3) : Color(warrenHex: 0x7171_7A)
    }

    var iconIdle: Color {
        colorScheme == .dark ? Color(warrenHex: 0xA3A3_A3) : Color(warrenHex: 0x7171_7A)
    }

    var rowHover: Color {
        colorScheme == .dark ? Color(warrenHex: 0x1111_11) : Color.black.opacity(0.04)
    }

    var rowActive: Color {
        colorScheme == .dark ? Color(warrenHex: 0x1717_17) : Color.white
    }

    var rowRecede: Color {
        .clear
    }

    var rowActiveBorder: Color {
        colorScheme == .dark ? .clear : Color.black.opacity(0.08)
    }

    /// T3 `--success-foreground`: Tailwind `emerald-400` / `emerald-700`.
    var doneTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0x34D3_99) : Color(warrenHex: 0x0478_57)
    }

    /// T3 `--info-foreground`: Tailwind `blue-400` / `blue-700`.
    var workingTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0x60A5_FA) : Color(warrenHex: 0x1D4E_D8)
    }

    /// T3 `--error-foreground`: Tailwind `red-400` / `red-700`.
    var failedTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0xF871_71) : Color(warrenHex: 0xB91C_1C)
    }

    /// Whisper-quiet desaturated tints for single-icon session status marks in
    /// the sidebar feed — legible at a glance without neon saturation.
    var quietDoneTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0x6F9E_87).opacity(0.82) : Color(warrenHex: 0x3D7A_5E).opacity(0.78)
    }

    var quietWorkingTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0x7E9B_BD).opacity(0.88) : Color(warrenHex: 0x4A6D_96).opacity(0.82)
    }

    var quietWaitingTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0xBFA2_70).opacity(0.85) : Color(warrenHex: 0x9C75_36).opacity(0.82)
    }

    var quietFailedTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0xC47B_7B).opacity(0.88) : Color(warrenHex: 0xA84A_4A).opacity(0.84)
    }

    var settledBadgeFill: Color {
        colorScheme == .dark ? Color.white.opacity(0.07) : Color.black.opacity(0.06)
    }

    var settledBadgeText: Color {
        colorScheme == .dark ? Color(warrenHex: 0x7A7A_80) : Color(warrenHex: 0x7171_7A)
    }

    /// T3 `--primary`: brand accent blue for active toggles, primary actions, and focus rings.
    var primary: Color {
        colorScheme == .dark ? Color(warrenHex: 0x346B_F1) : Color(warrenHex: 0x1B4E_D8)
    }

    /// T3 warning amber.
    var warningTint: Color {
        colorScheme == .dark ? Color(warrenHex: 0xFBBF_24) : Color(warrenHex: 0xD977_06)
    }

    /// Quietest neutral text tier (`neutral-500` / `zinc-400`).
    var faintLabel: Color {
        colorScheme == .dark ? Color(warrenHex: 0x7373_73) : Color(warrenHex: 0xA1A1_AA)
    }

    /// Secondary sidebar nav items and group headings (`secondaryLabel` × 0.80 over `#0A0A0A` ≈ `#848484`–`#868686`).
    var sidebarSecondaryLabel: Color {
        colorScheme == .dark ? secondaryLabel.opacity(0.81) : secondaryLabel
    }

    var sidebarHeadingLabel: Color {
        colorScheme == .dark ? secondaryLabel.opacity(0.80) : secondaryLabel
    }

    /// Settings grouped card surface (`bg-card/40` over `#000000` -> `#070707`, white in light).
    var settingsCardFill: Color {
        colorScheme == .dark ? Color(warrenHex: 0x0707_07) : .white
    }

    /// Settings card hairline (`#131313` over `#070707` in dark, `black/8%` in light).
    var settingsCardBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.08)
    }

    /// Settings internal row divider (`#111111` over `#070707` in dark, `black/6%` in light).
    var settingsRowDivider: Color {
        colorScheme == .dark ? Color.white.opacity(0.04) : Color.black.opacity(0.06)
    }

    /// Segmented control track (`input/40` `#0B0B0B` in dark, `#F4F4F5` in light).
    var segmentedTrack: Color {
        colorScheme == .dark ? Color(warrenHex: 0x0B0B_0B) : Color(warrenHex: 0xF4F4_F5)
    }

    /// Segmented control active pill (`input/72` `#141414` in dark, white in light).
    var segmentedSelected: Color {
        colorScheme == .dark ? Color(warrenHex: 0x1414_14) : .white
    }

    /// Segmented control hairline border.
    var segmentedBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.08) : Color(warrenHex: 0xD4D4_D8)
    }

    /// Light-mode control border (`zinc-300`), dark-mode subtle hairline.
    var controlBorder: Color {
        colorScheme == .dark ? Color.white.opacity(0.11) : Color(warrenHex: 0xD4D4_D8)
    }
}

extension WarrenColorTokens {
    /// The fill of every card on the window backdrop: the sidebar, the pane
    /// cards and the top row's capsules.
    ///
    /// Opaque under both materials. Glass clears the region fills so the
    /// window's coat shows through, which under cards left nothing but a
    /// hairline between a card and the gutter beside it, and the whole window
    /// read as one flat sheet. The cards stay the terminal's own ground; the
    /// coat shows in the gutters.
    var workbenchCardFill: Color { background }
    /// Group names: projects and tasks, the loudest label in the tree,
    /// because a group is the name a person gave it.
    var treeGroupText: Color { sidebarInk.t1 }
    /// A live Session's title: working, waiting on a person, failed, or done
    /// and not yet looked at.
    var treeSessionText: Color { sidebarInk.t2 }
    /// A resting Session's title, a step down from a live one so the rows
    /// that want something stand out of a long list.
    var treeSessionRestingText: Color { sidebarInk.t3 }
    var treeSessionSelectedText: Color { sidebarInk.t1 }
    /// Branch names, a live second line, labels a step under a title.
    var treeSecondaryText: Color { sidebarInk.t4 }
    /// The high point of a working row's activity line, the live title's ink,
    /// so light moving across the line is visible without outranking it.
    var treeActivityHighlightText: Color { sidebarInk.t2 }
    /// Labels that name rather than say: the idle and inactive rows' words.
    var treeQuietText: Color { sidebarInk.t4 }
    var treeChevron: Color { sidebarInk.t4 }
    /// Times, counts, a branch's prefix, glyphs, a resting Session's second
    /// line. The same step as `treeQuietText`: the fifth ink was four points
    /// from this one, so it read as the same tier while failing contrast.
    var treeFaintText: Color { sidebarInk.t4 }
    /// A branch name sits a step under the Session lines it heads: the rows
    /// carry the content, the branch only says which checkout they are in.
    var treeBranchText: Color { sidebarInk.branch }
    /// The branch's `release/…/` prefix, one more step down.
    var treeBranchPrefixText: Color { sidebarInk.branch.opacity(0.7) }
    var treeGroupIcon: Color { sidebarInk.t4 }
    var treeRowHover: Color { sidebarInk.hover }
    var treeRowSelected: Color { sidebarInk.selected }
    /// The selected Tab's pill. Opaque, so a badge's ring can match it.
    var selectedTabPillFill: Color {
        material == .glass ? foreground.opacity(0.10) : sidebarSelectedPill
    }
    private var sidebarSelectedPill: Color { muted }
}

/// Group names, and the branch names of the worktrees under them. A group is a
/// name a person chose, so it is proportional and bold; a worktree is a git
/// branch, so it is monospaced and regular.
enum WarrenDesktopTreeTypography {
    static let groupNameSize: CGFloat = 14
    /// Chinese characters fill their em box, so at the Latin size a Chinese
    /// run reads a step larger than an English one beside it. Every mixed
    /// line in the tree draws its wide runs half a point down.
    static let groupNameWideSize: CGFloat = 13.5
    /// The group's name, in the window's own face.
    ///
    /// A rounded SF, Optima and Rockwell were each tried and each answered the
    /// same way: the tree is one column of system text and any face that is not
    /// the system's reads as an import, worst of all beside a Chinese name that
    /// falls back to PingFang anyway. What the reference interface does instead
    /// is set its names at 14 in medium and let weight, not family, carry the
    /// tier. That is what this is.
    ///
    /// Later the tree was one face top to bottom, so only size and weight told
    /// its tiers apart. Projects and Tasks are the rows a person reads first,
    /// so their names take Avenir Next. Only Latin runs change; a Chinese run
    /// keeps the system face, as Avenir Next has no CJK glyphs.
    static var groupName: Font { WarrenTypography.ui(size: groupNameSize, weight: .medium) }
    static var groupNameWide: Font { WarrenTypography.ui(size: groupNameWideSize, weight: .medium) }
    /// A Session's title, the group name's size in regular weight.
    ///
    /// It used to be 13 against an 11.5 second line: a 1.13× step, which the eye
    /// cannot separate, so the tree leaned on ink alone to say which line is the
    /// name. 13.5 against 11 is 1.23×, and weight still separates a group name
    /// from a title at the same size. Regular, not medium: a column of medium
    /// titles read heavier than the project names above them.
    static var sessionTitle: Font { WarrenTypography.ui(size: 13.5, weight: .regular) }
    static var sessionTitleWide: Font { WarrenTypography.ui(size: 13, weight: .regular) }
    /// A branch name: proportional, like every other label in the tree.
    static var branchName: Font { WarrenTypography.branchName }
    static var branchNameWide: Font { WarrenTypography.ui(size: 11, weight: .medium) }
    /// The project a Task's worktree belongs to, ahead of its branch.
    static var worktreeProjectName: Font { WarrenTypography.ui(size: 11.5, weight: .medium) }
    /// "N idle worktrees" and "N inactive projects".
    static var foldedCount: Font { WarrenTypography.ui(size: 12, weight: .regular).italic() }
    static var foldedCountNumber: Font { WarrenTypography.ui(size: 12, weight: .medium).monospacedDigit() }
    static var inactiveProjectName: Font { WarrenTypography.ui(size: 11.5, weight: .regular) }
    /// Times and counts: SF Mono, so a column of them lines up. One step under
    /// the second line, and large enough to stay legible on `t4`.
    static let age = Font.system(size: 11, weight: .regular, design: .monospaced)
    /// The Projects / Tasks tabs, and the count after each.
    static var tabTitle: Font { WarrenTypography.ui(size: 13.5, weight: .regular) }
    static var tabTitleSelected: Font { WarrenTypography.ui(size: 13.5, weight: .medium) }
    static var tabCount: Font { WarrenTypography.ui(size: 12, weight: .regular).monospacedDigit() }
    /// The `⌘T` hint on the Task worktree a new Session opens in.
    static let keyHint = Font.system(size: 11, weight: .medium, design: .monospaced)
    /// A section heading where one remains: the multi-Host "Projects · Hosts".
    static var sectionTitle: Font { WarrenTypography.ui(size: 11.5, weight: .semibold) }
    static var sectionCount: Font { WarrenTypography.ui(size: 11, weight: .medium).monospacedDigit() }

    /// A project or task name drawn script by script, so a Chinese name and an
    /// English one share one optical size on their rows.
    static func groupNameText(_ name: String) -> Text {
        scriptText(name, latin: groupName, wide: groupNameWide)
    }

    /// `text` drawn script by script in `latin` and `wide`, so a Chinese run
    /// and a Latin one share one optical size.
    static func scriptText(_ text: String, latin: Font, wide: Font) -> Text {
        var result: Text?
        for run in scriptRuns(text) {
            let part = Text(run.text).font(run.isWide ? wide : latin)
            result = result.map { $0 + part } ?? part
        }
        return result ?? Text(text).font(latin)
    }

    /// A Session's title, script by script.
    static func sessionTitleText(_ title: String) -> Text {
        scriptText(title, latin: sessionTitle, wide: sessionTitleWide)
    }

    /// The name cut into runs of one script, in order, so each run can take
    /// its own font.
    static func scriptRuns(_ name: String) -> [(text: String, isWide: Bool)] {
        var runs: [(text: String, isWide: Bool)] = []
        for character in name {
            let isWide = character.unicodeScalars.contains(where: isWideScript)
            if var last = runs.last, last.isWide == isWide {
                last.text.append(character)
                runs[runs.count - 1] = last
            } else {
                runs.append((String(character), isWide))
            }
        }
        return runs
    }

    /// Whether a scalar is drawn on a full square rather than a narrow Latin
    /// advance: the CJK ideographs, kana, Hangul, and their punctuation and
    /// fullwidth forms.
    static func isWideScript(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x1100...0x115F, 0x2E80...0x2FDF, 0x2FF0...0x2FFF,
             0x3000...0x303F, 0x3041...0x30FF, 0x3100...0x312F,
             0x3130...0x318F, 0x31A0...0x31BF, 0x3400...0x4DBF,
             0x4E00...0x9FFF, 0xA960...0xA97F, 0xAC00...0xD7FF,
             0xF900...0xFAFF, 0xFE30...0xFE4F, 0xFF00...0xFF60,
             0xFFE0...0xFFE6, 0x20000...0x3FFFF:
            true
        default:
            false
        }
    }
}

/// The room around one group of a section: a gap frames a group that is open,
/// while a run of folded groups packs into a compact list.
///
/// A folded group is its one 30pt row with 1pt above and below, so two folded
/// neighbours sit 2pt apart. Wherever an open group meets a neighbour, the
/// 14pt gap divides them; no hairline is drawn, since a line between every
/// project cut the list into cells. The first group of a section has no gap.
struct WarrenDesktopTreeGroupSeparator: ViewModifier {
    let isFirst: Bool
    var isFolded = false
    var followsFolded = false
    /// The group above ends in a one-line row rather than a block.
    var followsOneLineRow = false
    var isLast = false
    /// Added to the gap when this row's ink starts higher or lower in its row
    /// than a project row's does.
    var inkOffset: CGFloat = 0

    private var separatorHeight: CGFloat {
        if isFolded && followsFolded {
            return WarrenDesktopSidebarMetrics.summarySpacing
        }
        return (followsOneLineRow
            ? WarrenDesktopSidebarMetrics.groupSpacingAfterOneLineRow
            : WarrenDesktopSidebarMetrics.groupSpacing) + inkOffset
    }

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Groups are 16 apart; folded groups in a run pack 2 apart and
            // read as one list, and a group that ends in a one-line row gets a
            // smaller gap than one that ends in a block.
            if !isFirst {
                Color.clear
                    .frame(height: separatorHeight)
                    .accessibilityHidden(true)
            }
            content
        }
    }
}

extension View {
    func warrenTreeGroupSeparator(
        isFirst: Bool,
        isFolded: Bool = false,
        followsFolded: Bool = false,
        followsOneLineRow: Bool = false,
        isLast: Bool = false,
        inkOffset: CGFloat = 0
    ) -> some View {
        modifier(WarrenDesktopTreeGroupSeparator(
            isFirst: isFirst,
            isFolded: isFolded,
            followsFolded: followsFolded,
            followsOneLineRow: followsOneLineRow,
            isLast: isLast,
            inkOffset: inkOffset
        ))
    }

    /// The separator for `item` among a section's `items`.
    ///
    /// `isFollowed` says another group comes after `items`, as the
    /// inactive-projects row follows the projects above it.
    func warrenTreeGroupSeparator<Item: Identifiable>(
        of item: Item,
        in items: [Item],
        isFollowed: Bool = false,
        isFolded: (Item) -> Bool,
        endsWithOneLineRow: (Item) -> Bool = { _ in false }
    ) -> some View {
        let neighbours = WarrenDesktopTreeGroupNeighbours(of: item, in: items, isFolded: isFolded)
        return warrenTreeGroupSeparator(
            isFirst: neighbours.isFirst,
            isFolded: isFolded(item),
            followsFolded: neighbours.followsFolded,
            followsOneLineRow: neighbours.previous.map(endsWithOneLineRow) ?? false,
            isLast: neighbours.isLast && !isFollowed
        )
    }
}

/// Where one group sits among its section's groups, for its separator.
struct WarrenDesktopTreeGroupNeighbours<Item> {
    let isFirst: Bool
    let followsFolded: Bool
    let isLast: Bool
    /// The group directly above, so a separator can ask what it ends with.
    let previous: Item?

    init(of item: Item, in items: [Item], isFolded: (Item) -> Bool) where Item: Identifiable {
        let index = items.firstIndex { $0.id == item.id }
        isFirst = index == nil || index == items.startIndex
        if let index, index > items.startIndex {
            let above = items[items.index(before: index)]
            followsFolded = isFolded(above)
            previous = above
        } else {
            followsFolded = false
            previous = nil
        }
        isLast = index == nil || index == items.index(before: items.endIndex)
    }
}

/// The disclosure chevron at the trailing edge of every foldable row: pointing
/// down while open, turned a quarter to the left while folded.
struct WarrenDesktopTreeChevron: View {
    let isExpanded: Bool
    var color: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        WarrenKubaiIcon(systemName: "chevron.down")
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(color ?? tokens.treeChevron)
            .rotationEffect(.degrees(isExpanded ? 0 : -90))
            .animation(
                WarrenMotion.animation(.stateChange, reduceMotion: reduceMotion),
                value: isExpanded
            )
            .frame(
                width: WarrenDesktopSidebarMetrics.chevronSize,
                height: WarrenDesktopSidebarMetrics.chevronSize
            )
            .accessibilityHidden(true)
    }
}

/// One dot per Session with a state, drawn by a folded row so those states
/// stay in sight. Status lives in the dot's colour and nothing else; an idle
/// Session draws nothing and holds no room.
///
/// What a folded row keeps of the rows it hides is those dots, at most six,
/// and nothing else. A Session count used to follow them: a second number on a
/// row whose whole job is to say that something is in here, and one that pushed
/// the dots away from the chevron that stands for the fold.
struct WarrenDesktopFoldSummary: View {
    let marks: [WarrenActivityMark?]

    /// The gap between the summary and the fold chevron.
    static let spacing: CGFloat = 6

    var body: some View {
        WarrenDesktopTreeFoldDots(marks: marks)
            .fixedSize()
            .accessibilityHidden(true)
    }

    /// The summary's drawn width, so a row can leave room for it.
    static func width(marks: [WarrenActivityMark?]) -> CGFloat {
        let dots = CGFloat(WarrenDesktopTreeFoldDots.visibleMarks(of: marks).count)
        guard dots > 0 else { return 0 }
        return dots * WarrenDesktopSidebarMetrics.foldDotSize
            + (dots - 1) * WarrenDesktopSidebarMetrics.foldDotSpacing
    }
}

struct WarrenDesktopTreeFoldDots: View {
    let marks: [WarrenActivityMark?]

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        HStack(spacing: WarrenDesktopSidebarMetrics.foldDotSpacing) {
            ForEach(Array(visibleMarks.enumerated()), id: \.offset) { _, mark in
                WarrenDesktopStatusDot(
                    mark: mark,
                    size: WarrenDesktopSidebarMetrics.foldDotSize,
                    ring: nil,
                    tokens: tokens
                )
            }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var visibleMarks: [WarrenActivityMark] {
        Self.visibleMarks(of: marks)
    }

    /// The marks a folded row draws: only Sessions with a state, capped so
    /// the dots still read as individual Sessions.
    static func visibleMarks(of marks: [WarrenActivityMark?]) -> [WarrenActivityMark] {
        Array(
            marks.compactMap { $0?.isDrawn == true ? $0 : nil }
                .prefix(WarrenDesktopSidebarMetrics.maximumFoldDots)
        )
    }

    /// Whether a folded row with these marks draws any dot.
    static func drawsAny(_ marks: [WarrenActivityMark?]) -> Bool {
        marks.contains { $0?.isDrawn == true }
    }
}

/// A Session's status as one dot.
///
/// A Session with no drawn state is idle and draws nothing, ring included.
struct WarrenDesktopStatusDot: View {
    let mark: WarrenActivityMark?
    let size: CGFloat
    /// The surface the dot sits on, drawn as a ring around it so the dot reads
    /// as attached to an icon's corner. `nil` draws no ring.
    let ring: Color?
    let tokens: WarrenColorTokens
    /// A translucent wash over the ring, for a dot on a hovered or selected
    /// row whose fill is itself a wash over the surface.
    var ringTint: Color? = nil

    var body: some View {
        if let drawn = mark.flatMap({ $0.isDrawn ? $0 : nil }) {
            ZStack {
                if let ring {
                    Circle()
                        .fill(ring)
                        .frame(width: size + 4, height: size + 4)
                    if let ringTint {
                        Circle()
                            .fill(ringTint)
                            .frame(width: size + 4, height: size + 4)
                    }
                }
                // The shared indicator, so `working` pulses here exactly as it
                // does through `WarrenActivityMarkView`: one quiet,
                // compositor-driven ring, and only for the live tier. Its slot
                // is wider than the dot; the frame below keeps the layout at
                // the dot's own size and lets the ring overflow.
                WarrenStatusIndicator(
                    color: Self.color(for: drawn, tokens: tokens),
                    isActive: drawn.isAnimated,
                    size: size,
                    intensity: .quiet,
                    accessibilityLabel: drawn.accessibilityLabel
                )
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
        }
    }

    /// The Desktop's one dot palette: green while an Agent works, Ember orange
    /// when it wants a person, red on failure, blue once it is done.
    ///
    /// `WarrenActivityMark.color` forwards here, so every surface that draws a
    /// mark — tree, tabs, tray, palette, peek — agrees on the hue.
    nonisolated static func color(for mark: WarrenActivityMark, tokens: WarrenColorTokens) -> Color {
        switch mark {
        case .failed: tokens.destructive
        case .approvalNeeded, .inputNeeded, .attentionUnspecified: tokens.highlight
        case .working: tokens.success
        case .ready: tokens.info
        case .exited: tokens.treeQuietText
        }
    }
}

/// Whether a Host answers, as the dot on its tile's corner.
///
/// One rule for every Host tile: green while reachable, red when it is not,
/// the info hue while a connection is being made. A Host nothing has probed
/// yet has no value here and draws no dot.
enum WarrenDesktopHostReachability: Equatable, Sendable {
    case reachable
    case connecting
    case unreachable

    init(_ state: WarrenDesktopConnectionState) {
        switch state {
        case .attached: self = .reachable
        case .connecting, .reconnecting: self = .connecting
        case .disconnected, .failed: self = .unreachable
        }
    }

    init(isOnline: Bool) {
        self = isOnline ? .reachable : .unreachable
    }

    func color(_ tokens: WarrenColorTokens) -> Color {
        switch self {
        case .reachable: tokens.success
        case .connecting: tokens.info
        case .unreachable: tokens.destructive
        }
    }
}

/// A Host's lettered tile: the name's lowercase initial in the monospaced
/// face on a neutral square, with its reachability on the corner.
///
/// Only the collapsed rail's Host button draws it: with the rail open the
/// Host's name stands alone in the header, and the connection is spelled out
/// on the line under it. A project wears a filled colour square with a bold
/// capital, so the two never read as one another.
struct WarrenDesktopHostInitialTile: View {
    let name: String
    let size: CGFloat
    /// `nil` draws no dot.
    let reachability: WarrenDesktopHostReachability?
    /// The surface under the tile, drawn as a ring around the dot.
    var surface: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    static func initial(of name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1)).lowercased()
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let dotSize: CGFloat = size >= 24 ? 8 : 6
        Text(Self.initial(of: name))
            .font(.system(size: (size * 0.55).rounded(), weight: .medium, design: .monospaced))
            .foregroundStyle(tokens.foreground.opacity(0.8))
            .frame(width: size, height: size)
            .background(
                tokens.foreground.opacity(0.07),
                in: RoundedRectangle(cornerRadius: (size * 0.27).rounded(), style: .continuous)
            )
            .overlay(alignment: .bottomTrailing) {
                if let reachability {
                    Circle()
                        .fill(reachability.color(tokens))
                        .frame(width: dotSize, height: dotSize)
                        .padding(dotSize >= 8 ? 2 : 1.5)
                        .background(surface ?? tokens.workbenchCardFill, in: Circle())
                        .offset(x: dotSize / 2, y: dotSize / 2)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A project's lettered avatar in a stable identity colour.
///
/// The tile is a wash of that colour with the letter in it. A Session's app
/// icon is a solid tile with a white mark, so solid reads as a program and
/// the tinted tile as the container it lives in.
struct WarrenDesktopProjectAvatar: View {
    let name: String
    let identity: String
    var size: CGFloat = WarrenDesktopSidebarMetrics.groupIconSize
    /// The corner, 5/18 of the size unless a row's design gives its own.
    var cornerRadius: CGFloat? = nil
    /// Whether the tile carries the name's initial. A tile too small to read
    /// it is a solid swatch of the project's colour instead.
    var showsInitial = true
    /// How many letters to render in the monogram (`1` for compact tree tiles,
    /// `2` for feed badges like `PN` or `T3`).
    var monogramLength: Int = 1

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tint = Self.t3Tint(for: identity, colorScheme: colorScheme)
        let label = showsInitial ? Self.monogram(for: name, length: monogramLength) : ""
        let fontRatio: CGFloat = label.count > 1 ? 0.46 : 0.58
        Text(label)
            .font(.system(size: size * fontRatio, weight: .bold, design: .monospaced))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(
                tint.opacity(showsInitial ? (colorScheme == .dark ? 0.16 : 0.13) : 0.55),
                in: RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.25, style: .continuous)
            )
            .accessibilityHidden(true)
    }

    static func monogram(for name: String, length: Int) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if length <= 1 {
            return String(trimmed.prefix(1)).uppercased()
        }
        let segments = trimmed
            .split { $0 == " " || $0 == "-" || $0 == "_" || $0 == "." || $0 == "/" }
            .filter { !$0.isEmpty }
        if segments.count >= 2 {
            let first = String(segments[0].prefix(1))
            let second = String(segments[1].prefix(1))
            return (first + second).uppercased()
        }
        let chars = Array(trimmed)
        if chars.count <= 2 {
            return trimmed.uppercased()
        }
        // Prefer letter + digit (e.g. "t3code" -> "T3") or camelCase boundary
        // (e.g. "postPlan" -> "PP").
        if chars[1].isNumber {
            return String(chars.prefix(2)).uppercased()
        }
        if let upper = chars.dropFirst().first(where: { $0.isUppercase }) {
            return "\(chars[0])\(upper)".uppercased()
        }
        return String(chars.prefix(2)).uppercased()
    }

    /// T3 Code's vivid Tailwind `-400` (dark) / `-600` (light) project icon palette,
    /// indexed by a stable hash of the project's identity.
    static func t3Tint(for identity: String, colorScheme: ColorScheme) -> Color {
        let darkPalette: [UInt32] = [
            0x34D3_99, // emerald-400
            0xA78B_FA, // violet-400
            0x60A5_FA, // blue-400
            0xFB71_85, // rose-400
            0xFBBF_24, // amber-400
            0x22D3_EE, // cyan-400
            0xFB92_3C, // orange-400
            0xE879_F9, // fuchsia-400
            0x2DD4_BF, // teal-400
            0x38BD_F8, // sky-400
            0x818C_F8, // indigo-400
            0xF472_B6, // pink-400
            0xA3E6_35, // lime-400
            0xF871_71, // red-400
        ]
        let lightPalette: [UInt32] = [
            0x0596_69, // emerald-600
            0x7C3A_ED, // violet-600
            0x2563_EB, // blue-600
            0xE11D_48, // rose-600
            0xD977_06, // amber-600
            0x0891_B2, // cyan-600
            0xEA58_0C, // orange-600
            0xC026_D3, // fuchsia-600
            0x0D94_88, // teal-600
            0x0284_C7, // sky-600
            0x4F46_E5, // indigo-600
            0xDB27_77, // pink-600
            0x65A3_0D, // lime-600
            0xDC26_26, // red-600
        ]
        let hexes = colorScheme == .dark ? darkPalette : lightPalette
        return Color(warrenHex: hexes[stableIndex(for: identity, count: hexes.count)])
    }

    /// The identity palette indexed by a stable hash of the project's ID, so a
    /// project keeps its colour across launches and reorderings.
    static func tint(for identity: String, in tokens: WarrenColorTokens) -> Color {
        let palette = tokens.hostSectionTints
        guard !palette.isEmpty else { return tokens.muted }
        return palette[stableIndex(for: identity, count: palette.count)]
    }

    static func stableIndex(for identity: String, count: Int) -> Int {
        guard count > 0 else { return 0 }
        var hash: UInt32 = 2_166_136_261
        for byte in identity.utf8 {
            hash = (hash ^ UInt32(byte)) &* 16_777_619
        }
        return Int(hash % UInt32(count))
    }
}

/// A Session's display icon: a crisp vector brand/program glyph used across
/// the sidebar, top split bar, tabs, pane headers, folded rail, command
/// palette, presets, and settings.
public struct WarrenDesktopSessionKindBadge: View {
    let icon: WarrenDesktopAppIcon
    var size: CGFloat = WarrenDesktopSidebarMetrics.sessionIconSize

    init(icon: WarrenDesktopAppIcon, size: CGFloat = WarrenDesktopSidebarMetrics.sessionIconSize) {
        self.icon = icon
        self.size = size
    }

    public init(kind: TerminalSessionKind, size: CGFloat) {
        self.init(icon: WarrenDesktopAppIcon(kind: kind), size: size)
    }

    public init(session: WarrenDesktopSession, size: CGFloat) {
        self.init(icon: WarrenDesktopAppIcon.resolve(session), size: size)
    }

    public var body: some View {
        WarrenDesktopAppIconGlyph(icon: icon, size: size)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A rounded card on the window backdrop.
struct WarrenDesktopCardModifier: ViewModifier {
    var isFocused = false
    var fill: Color? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    func body(content: Content) -> some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let shape = RoundedRectangle(
            cornerRadius: WarrenLayoutMetrics.cardRadius,
            style: .continuous
        )
        content
            .background(fill ?? tokens.workbenchCardFill)
            .clipShape(shape)
            .overlay {
                shape
                    .strokeBorder(
                        isFocused ? tokens.cardBorderFocused : tokens.cardBorder,
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            }
    }
}

extension View {
    func warrenCard(isFocused: Bool = false, fill: Color? = nil) -> some View {
        modifier(WarrenDesktopCardModifier(isFocused: isFocused, fill: fill))
    }
}

/// A capsule of small controls in the top row: the Tabs, or the panels and "+"
/// buttons.
struct WarrenDesktopChromeCapsule<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        let shape = RoundedRectangle(
            cornerRadius: WarrenLayoutMetrics.tabCapsuleRadius,
            style: .continuous
        )
        content
            .padding(WarrenLayoutMetrics.tabCapsulePadding)
            .frame(height: WarrenLayoutMetrics.tabBarHeight)
            .background(tokens.workbenchCardFill, in: shape)
            .overlay {
                shape
                    .strokeBorder(tokens.cardBorder, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// A name that fades its last 28pt when it does not fit, the tree's one way
/// of cutting a name or a title. A name that fits takes only its own width,
/// so whatever follows it on the row stays beside it.
struct WarrenDesktopFadingName: View {
    let text: Text

    var body: some View {
        ViewThatFits(in: .horizontal) {
            text
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            WarrenDesktopFadingLine { text }
        }
    }
}

/// The Task mark: a flag. It leads a Task's row, and marks a Projects
/// worktree that belongs to a Task.
struct WarrenDesktopTaskGlyph: View {
    var size: CGFloat = 11
    var color: Color

    var body: some View {
        WarrenKubaiIcon(systemName: "flag")
            .font(.system(size: size, weight: .medium))
            .foregroundStyle(color)
            .accessibilityHidden(true)
    }
}
