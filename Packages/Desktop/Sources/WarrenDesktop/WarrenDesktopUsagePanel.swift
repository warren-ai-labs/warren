import SwiftUI
import WarrenDesignSystem

/// Selectable ranges for the usage panel.
public enum WarrenUsageRange: String, CaseIterable, Identifiable, Sendable {
    case week = "7d"
    case month = "30d"
    case quarter = "90d"
    case year = "1y"

    public var id: String { rawValue }

    public var days: Int {
        switch self {
        case .week: 7
        case .month: 30
        case .quarter: 90
        case .year: 365
        }
    }

    public var label: String {
        switch self {
        case .week: "7 days"
        case .month: "30 days"
        case .quarter: "90 days"
        case .year: "Year"
        }
    }
}

/// Load state, so the panel can tell "nothing recorded yet" apart from
/// "not fetched yet" and from an outright failure.
public enum WarrenUsageLoadState: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case failed(String)
}

/// Which part of Usage a settings page should render.
public enum WarrenUsagePanelMode: Sendable {
    /// Range totals, the activity heatmap, and the range breakdowns.
    case overview
    /// One day: its intraday curve and its own breakdowns.
    case detail
}

/// The Usage panels.
///
/// One view drives both settings surfaces so the range picker, heatmap, and
/// day scoping have a single implementation. The Overview heatmap and the
/// Detail heatmap are the same control: picking a day in either one selects it,
/// so there is never a day the UI shows but cannot fetch.
public struct WarrenDesktopUsagePanel: View {
    let stats: WarrenUsageStats
    let state: WarrenUsageLoadState
    let tokens: WarrenColorTokens
    @Binding var range: WarrenUsageRange
    /// The day the person picked, or nil to follow the Host's most recent day.
    @Binding var selectedDay: String?
    /// Requests a fetch for a day range and an optional detail day.
    let onLoad: (_ days: Int, _ day: String?, _ force: Bool) -> Void
    /// Switches to the detail surface. Overview uses it to open the day the
    /// person clicked instead of leaving the click inert.
    let onOpenDetail: ((String) -> Void)?
    let mode: WarrenUsagePanelMode
    /// The redesigned Settings page moves the range control into its header, so
    /// the panel can be told to leave its own copy out.
    let showsRangePicker: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var curveGranularity: WarrenUsageCurveGranularity = .halfHour
    @State private var curveMetric: WarrenUsageCurveMetric = .tokens
    @State private var selectedAgentFilter: String? = nil
    @State private var selectedModelFilter: String? = nil
    /// The panel's laid-out width. Columns are chosen from it so the cards
    /// fill a wide window and fold instead of truncating in a narrow one.
    @State private var contentWidth: CGFloat = 0

    /// Wide enough for four summary cards, four legend columns and three
    /// breakdown cards side by side without cutting an amount short.
    private var isWide: Bool { contentWidth == 0 || contentWidth >= 760 }

    /// Rows shown per breakdown card before the rest collapse into a count.
    ///
    /// Four, because the three cards share one height: Agents and projects rarely
    /// exceed four, so a taller model list only buys blank space in its
    /// neighbours. Five left the Agent card with ~400pt of nothing under it.
    private let breakdownRowLimit = 4

    public init(
        stats: WarrenUsageStats,
        state: WarrenUsageLoadState,
        tokens: WarrenColorTokens,
        range: Binding<WarrenUsageRange>,
        selectedDay: Binding<String?>,
        onLoad: @escaping (_ days: Int, _ day: String?, _ force: Bool) -> Void,
        onOpenDetail: ((String) -> Void)? = nil,
        mode: WarrenUsagePanelMode = .detail,
        showsRangePicker: Bool = true
    ) {
        self.stats = stats
        self.state = state
        self.tokens = tokens
        self._range = range
        self._selectedDay = selectedDay
        self.onLoad = onLoad
        self.onOpenDetail = onOpenDetail
        self.mode = mode
        self.showsRangePicker = showsRangePicker
    }

    private var heatmap: WarrenUsageHeatmap {
        WarrenUsageHeatmapBuilder.build(
            days: stats.days, fromDay: stats.fromDay, toDay: stats.toDay
        )
    }

    /// The day every detail surface renders. Falls back to the Host's default
    /// so the curve has something to draw before a day is picked.
    private var detailDay: String? {
        stats.resolvedDetailDay(selected: selectedDay)
    }

    private var detailDayStats: WarrenUsageDay? {
        guard let detailDay else { return nil }
        return stats.days.first { $0.day == detailDay }
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: WarrenSpacing.large) {
            if showsRangePicker {
                rangePicker
            }
            switch state {
            case .failed(let message):
                failureNotice(message)
            case .loading where stats.isEmpty:
                placeholder("Loading usage…")
            case .idle where stats.isEmpty:
                placeholder("Loading usage…")
            default:
                if stats.isEmpty {
                    placeholder("No Agent token usage recorded in this range.")
                } else {
                    content
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .warrenMeasureWidth($contentWidth)
        .onChange(of: range) { _ in
            selectedDay = nil
            onLoad(range.days, nil, false)
        }
    }

    private func flexibleColumns(_ count: Int) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: WarrenSpacing.standard, alignment: .topLeading), count: count)
    }

    @ViewBuilder
    private var content: some View {
        switch mode {
        case .overview:
            overviewContent
        case .detail:
            detailContent
        }
    }

    // MARK: - Overview

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 28) {
            summaryGrid
            completenessNotice
            hairlineDivider
            compositionCard
            hairlineDivider
            heatmapCard(subtitle: heatmapSubtitle)
                // Its readout can overhang the section's edge onto the bars below.
                .zIndex(1)
            hairlineDivider
            WarrenDesktopUsageBarsView(
                days: stats.days,
                fromDay: stats.fromDay,
                toDay: stats.toDay,
                tokens: tokens,
                selectedDay: heatmapSelection,
                filterNote: activeFilterLabel.map { _ in "All Agents and models" }
            )
            hairlineDivider
            breakdowns(providers: stats.providers, models: stats.models, projects: stats.projects)
            footnote
        }
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(tokens.border)
            .frame(height: WarrenSpacing.hairline)
    }

    private var compositionCard: some View {
        let buckets = activeFilteredBuckets
        let cost = activeFilteredCost
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: WarrenSpacing.xs) {
                Text("Composition")
                    .font(WarrenTypography.ui(size: 11.5, weight: .medium))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(tokens.mutedForeground)
                if let activeFilterLabel {
                    Text("· \(activeFilterLabel)")
                        .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                        .foregroundStyle(tokens.mutedForeground)
                }
            }
            if activeFilterIsEmpty {
                Text("\(activeFilterLabel ?? "This selection") recorded no usage in this range.")
                    .font(WarrenTypography.settingsSupporting)
                    .foregroundStyle(tokens.mutedForeground)
            } else {
                bucketBars(buckets, cost: cost)
                bucketLegend(buckets, cost: cost)
            }
        }
        .accessibilityIdentifier("usage.composition")
    }

    /// Nil unless the grid disagrees with the cards above it.
    ///
    /// The calendar always shows every Agent and model, because the Host sends one
    /// total per day rather than a per-model breakdown for each. Saying so while a
    /// filter is on is the honest option; saying "daily activity across the
    /// selected range" when nothing is filtered describes a calendar to someone
    /// looking at one, and the range itself is already printed beside it.
    private var heatmapSubtitle: String? {
        activeFilterLabel.map { "All Agents and models, not just \($0)" }
    }

    // MARK: - Detail

    private var detailContent: some View {
        VStack(alignment: .leading, spacing: WarrenSpacing.standard) {
            detailStrip
            completenessNotice
            WarrenDesktopUsageCurveView(
                intervals: stats.intervals,
                day: detailDay,
                baseBucketMinutes: stats.intervalBucketMinutes,
                tokens: tokens,
                granularity: $curveGranularity,
                metric: $curveMetric,
                // The filter narrows the curve rather than only tinting a chip.
                // The Host sends one row per Agent and model per bucket, so this
                // is the same day summed over fewer rows, not another request.
                scopeLabel: activeFilterLabel,
                include: intervalMatchesFilter
            )
            dayBreakdowns
            footnote
        }
    }

    private var detailStrip: some View {
        // Filtered figures, so the strip agrees with the curve and the breakdown
        // rows underneath it rather than describing a day the filter excluded.
        let buckets = activeFilteredBuckets
        let cost = activeFilteredCost
        let dayTitle = detailDay.map { WarrenUsageFormatting.dayLabel($0) }
            ?? "\(range.label) total"
        let title = activeFilterLabel.map { "\(dayTitle) · \($0)" } ?? dayTitle
        let share = buckets.cacheHitRate.map(WarrenUsageFormatting.percent) ?? "—"

        return VStack(alignment: .leading, spacing: WarrenSpacing.medium) {
            HStack(alignment: .center, spacing: WarrenSpacing.small) {
                VStack(alignment: .leading, spacing: WarrenSpacing.xxs) {
                    HStack(spacing: WarrenSpacing.xs) {
                        Circle()
                            .fill(tokens.highlight)
                            .frame(width: 7, height: 7)
                        Text(title)
                            .font(WarrenTypography.settingsBodyEmphasis)
                            .foregroundStyle(tokens.foreground)
                            .lineLimit(1)

                        if let curDay = detailDay, let idx = stats.days.firstIndex(where: { $0.day == curDay }), stats.days.count > 1 {
                            HStack(spacing: 2) {
                                Button {
                                    if idx > 0 {
                                        withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                                            selectedDay = stats.days[idx - 1].day
                                        }
                                        onLoad(range.days, selectedDay, false)
                                    }
                                } label: {
                                    WarrenKubaiIcon(systemName: "chevron.left")
                                        .font(.system(size: 9, weight: .regular))
                                        .frame(width: 20, height: 20)
                                        .background(tokens.border.opacity(0.18))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(idx == 0)
                                .opacity(idx == 0 ? 0.35 : 1)
                                .warrenTooltip("Previous day")

                                Button {
                                    if idx < stats.days.count - 1 {
                                        withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                                            selectedDay = stats.days[idx + 1].day
                                        }
                                        onLoad(range.days, selectedDay, false)
                                    }
                                } label: {
                                    WarrenKubaiIcon(systemName: "chevron.right")
                                        .font(.system(size: 9, weight: .regular))
                                        .frame(width: 20, height: 20)
                                        .background(tokens.border.opacity(0.18))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .disabled(idx >= stats.days.count - 1)
                                .opacity(idx >= stats.days.count - 1 ? 0.35 : 1)
                                .warrenTooltip("Next day")
                            }
                            .padding(.leading, WarrenSpacing.xxs)
                        }
                    }
                    Text("Cache hit rate \(share) · \(WarrenUsageFormatting.calls(cost.calls))")
                        .font(WarrenTypography.settingsMeta)
                        .foregroundStyle(tokens.mutedForeground)
                }

                Spacer(minLength: 0)

                if selectedDay != nil {
                    Button {
                        withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                            selectedDay = nil
                        }
                        onLoad(range.days, nil, false)
                    } label: {
                        HStack(spacing: 2) {
                            Text("Latest")
                            WarrenKubaiIcon(systemName: "xmark")
                                .font(.system(size: 9, weight: .medium))
                        }
                    }
                    .buttonStyle(.plain)
                    .font(WarrenTypography.settingsGroupLabel)
                    .foregroundStyle(tokens.link)
                    .padding(.horizontal, WarrenSpacing.compact)
                    .padding(.vertical, WarrenSpacing.xxs)
                    .background(tokens.link.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }

                // The day's two headline figures, not one. Reading the strip and
                // then hunting the token total in the legend below made the count
                // look like a detail of the amount, which it is not: tokens are
                // what was measured and the amount is derived from them.
                VStack(alignment: .trailing, spacing: 0) {
                    Text(WarrenUsageFormatting.money(cost))
                        .font(WarrenTypography.pageTitle)
                        .foregroundStyle(tokens.highlight)
                        .warrenNumericTransition(value: cost.nanoUSD)
                        .fixedSize()
                    Text("\(WarrenUsageFormatting.tokens(buckets.total)) tokens")
                        .font(WarrenTypography.settingsMeta)
                        .foregroundStyle(tokens.mutedForeground)
                        .warrenNumericTransition(value: buckets.total)
                }
                .monospacedDigit()
            }

            if activeFilterIsEmpty {
                Text("\(activeFilterLabel ?? "This selection") recorded no usage on this day.")
                    .font(WarrenTypography.settingsSupporting)
                    .foregroundStyle(tokens.mutedForeground)
            } else {
                bucketBars(buckets, cost: cost)
                bucketLegend(buckets, cost: cost)
            }
        }
        .padding(WarrenSpacing.standard)
        .background(
            RoundedRectangle(cornerRadius: WarrenRadius.large, style: .continuous)
                .fill(tokens.cardSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: WarrenRadius.large, style: .continuous)
                .strokeBorder(tokens.border, lineWidth: WarrenSpacing.hairline)
        )
        .accessibilityIdentifier("usage.detail")
    }

    private var dayBreakdowns: some View {
        breakdowns(
            providers: scopedProviders,
            models: scopedModels,
            projects: scopedProjects,
            heading: detailDay == nil ? "Range breakdown" : "Day breakdown"
        )
    }

    // MARK: - Shared pieces

    // MARK: - Scope

    // Every figure on a surface is scoped the same way: the Overview describes
    // the whole range, the Detail surface describes one day.
    //
    // The scope used to be chosen by whether the Host had named a detail day,
    // which it does by default. Applying a filter on the Overview therefore
    // silently swapped the range total for the latest day's, while the list the
    // filter was picked from still described the range.

    private var scopedProviders: [WarrenUsageGroup] {
        mode == .overview ? stats.providers : stats.dayProviders
    }

    private var scopedModels: [WarrenUsageGroup] {
        mode == .overview ? stats.models : stats.dayModels
    }

    private var scopedProjects: [WarrenUsageGroup] {
        mode == .overview ? stats.projects : stats.dayProjects
    }

    /// Exposes the resolved scope so a test can prove which one a surface used.
    /// The scope is not observable from a rendered hosting view.
    var scopedProvidersForTesting: [WarrenUsageGroup] { scopedProviders }

    /// The group the active filter selects, or nil when nothing is filtered.
    ///
    /// A filter naming something absent from this scope resolves to an empty
    /// group rather than nil, because falling back to the unfiltered figure would
    /// label the whole range as one model that did not run.
    private var activeFilterGroup: WarrenUsageGroup? {
        if let model = selectedModelFilter {
            return scopedModels.first { $0.key == model }
                ?? WarrenUsageGroup(key: model, buckets: WarrenUsageBuckets(), cost: WarrenUsageCost())
        }
        if let agent = selectedAgentFilter {
            return scopedProviders.first { $0.key == agent }
                ?? WarrenUsageGroup(key: agent, buckets: WarrenUsageBuckets(), cost: WarrenUsageCost())
        }
        return nil
    }

    private var activeFilteredBuckets: WarrenUsageBuckets {
        activeFilterGroup?.buckets ?? (mode == .overview ? stats.total : detailDayStats?.buckets ?? WarrenUsageBuckets())
    }

    private var activeFilteredCost: WarrenUsageCost {
        activeFilterGroup?.cost ?? (mode == .overview ? stats.cost : detailDayStats?.cost ?? WarrenUsageCost())
    }

    private var activeFilterLabel: String? {
        activeFilterGroup?.displayName
    }

    /// Whether the active filter selects something that has no activity in scope.
    /// Saying so is the alternative to showing an unexplained row of zeroes.
    private var activeFilterIsEmpty: Bool {
        guard let group = activeFilterGroup else { return false }
        return group.buckets.total == 0
    }

    /// Keeps the intraday rows the active filter selects. Rows from a Host that
    /// sends no Agent or model cannot be narrowed, so they are kept: showing the
    /// unfiltered curve is better than showing an empty one.
    private func intervalMatchesFilter(_ interval: WarrenUsageInterval) -> Bool {
        if let model = selectedModelFilter, !interval.model.isEmpty {
            return interval.model == model
        }
        if let agent = selectedAgentFilter, !interval.provider.isEmpty {
            return interval.provider == agent
        }
        return true
    }

    private var rangePicker: some View {
        HStack(spacing: WarrenSpacing.small) {
            // Only where the range is what is being shown. The detail surface is
            // one day -- its strip, curve, and breakdowns all describe that day --
            // so every segment here changed nothing a reader could see, which
            // reads as a broken control rather than an inapplicable one. The day
            // itself is chosen in the calendar and stepped with the arrows beside
            // the date.
            if mode == .overview {
                // The app's own segmented control: the system one draws in the
                // platform accent, which is the one colour Warren reserves for
                // live state, and it cannot slide its plate.
                WarrenSettingsSegmented(
                    options: WarrenUsageRange.allCases.map { ($0, $0.label) },
                    selection: $range,
                    accessibilityID: "usage.range"
                )
                .frame(maxWidth: 260)
                .warrenSemanticElement(
                    id: "usage.range",
                    role: .group,
                    label: "Usage range"
                )
            }

            // Agent filter
            HStack(spacing: 4) {
                WarrenKubaiIcon(systemName: "person.2")
                    .font(.system(size: 11, weight: .regular))
                Text(selectedAgentFilter.flatMap { key in scopedProviders.first { $0.key == key }?.displayName } ?? "All Agents")
                    .font(WarrenTypography.settingsGroupLabel)
                    .lineLimit(1)
                WarrenKubaiIcon(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .regular))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            // A filter that is on is a selection, and a selection in Warren is
            // the neutral wash — the accent belongs to agent activity and to a
            // destructive confirm, nowhere else.
            .background(selectedAgentFilter != nil ? tokens.fillSelected : tokens.cardSurface)
            .foregroundStyle(tokens.foreground)
            .clipShape(RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                    .strokeBorder(selectedAgentFilter != nil ? tokens.ring : tokens.border.opacity(0.4), lineWidth: WarrenSpacing.hairline)
            )
            .warrenMenuButton(agentFilterActions)
            .accessibilityIdentifier("usage.filter.agent")

            // Model filter
            HStack(spacing: 4) {
                WarrenKubaiIcon(systemName: "cpu")
                    .font(.system(size: 11, weight: .regular))
                Text(selectedModelFilter.flatMap { key in scopedModels.first { $0.key == key }?.displayName } ?? "All Models")
                    .font(WarrenTypography.settingsGroupLabel)
                    .lineLimit(1)
                WarrenKubaiIcon(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .regular))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(selectedModelFilter != nil ? tokens.fillSelected : tokens.cardSurface)
            .foregroundStyle(tokens.foreground)
            .clipShape(RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: WarrenRadius.small, style: .continuous)
                    .strokeBorder(selectedModelFilter != nil ? tokens.ring : tokens.border.opacity(0.4), lineWidth: WarrenSpacing.hairline)
            )
            .warrenMenuButton(modelFilterActions)
            .accessibilityIdentifier("usage.filter.model")

            if selectedAgentFilter != nil || selectedModelFilter != nil {
                Button {
                    withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                        selectedAgentFilter = nil
                        selectedModelFilter = nil
                    }
                } label: {
                    HStack(spacing: 2) {
                        WarrenKubaiIcon(systemName: "xmark.circle")
                            .font(.system(size: 11, weight: .regular))
                        Text("Reset")
                            .font(WarrenTypography.settingsMeta)
                    }
                    .foregroundStyle(tokens.mutedForeground)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("usage.filter.reset")
            }

            Spacer(minLength: 0)

            // The button carries the busy state itself. A spinner beside it was a
            // second loading mark on a page whose first load already shows its
            // placeholder, and it moved the controls when it came and went.
            Button {
                onLoad(range.days, selectedDay, true)
            } label: {
                HStack(spacing: 6) {
                    WarrenKubaiIcon(systemName: "arrow.clockwise")
                    Text(state == .loading ? "Updating…" : "Refresh")
                }
            }
            // The page's own button, like Rebuild beside it, rather than the
            // system's bordered style.
            .buttonStyle(WarrenSettingsButtonStyle(kind: .secondary))
            .disabled(state == .loading)
            .accessibilityIdentifier("usage.refresh")
        }
    }

    /// The Agent filter's single-choice list, scoped so it cannot offer an
    /// Agent that did not run on the day being shown and then resolve to an
    /// empty selection.
    private var agentFilterActions: [WarrenDesktopContextMenuAction] {
        let reset = {
            withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                selectedAgentFilter = nil
            }
        }
        var actions: [WarrenDesktopContextMenuAction] = [
            .check(title: "All Agents", isOn: selectedAgentFilter == nil, action: reset),
            .divider,
        ]
        actions.append(contentsOf: scopedProviders.map { group in
            .check(title: group.displayName, isOn: selectedAgentFilter == group.key) {
                withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                    selectedAgentFilter = (selectedAgentFilter == group.key) ? nil : group.key
                }
            }
        })
        return actions
    }

    private var modelFilterActions: [WarrenDesktopContextMenuAction] {
        let reset = {
            withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                selectedModelFilter = nil
            }
        }
        var actions: [WarrenDesktopContextMenuAction] = [
            .check(title: "All Models", isOn: selectedModelFilter == nil, action: reset),
            .divider,
        ]
        actions.append(contentsOf: scopedModels.map { group in
            .check(title: group.displayName, isOn: selectedModelFilter == group.key) {
                withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                    selectedModelFilter = (selectedModelFilter == group.key) ? nil : group.key
                }
            }
        })
        return actions
    }

    private func heatmapCard(subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: WarrenSpacing.xxs) {
                    Text("Activity")
                        .font(WarrenTypography.ui(size: 11.5, weight: .medium))
                        .textCase(.uppercase)
                        .tracking(0.6)
                        .foregroundStyle(tokens.mutedForeground)
                    if let subtitle {
                        Text(subtitle)
                            .font(WarrenTypography.settingsMeta)
                            .foregroundStyle(tokens.mutedForeground)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: WarrenSpacing.standard)
                if stats.fromDay.isEmpty == false {
                    Text("\(WarrenUsageFormatting.dayLabel(stats.fromDay)) – \(WarrenUsageFormatting.dayLabel(stats.toDay))")
                        .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                        .foregroundStyle(tokens.mutedForeground)
                        .lineLimit(1)
                }
            }
            WarrenDesktopUsageHeatmapView(
                heatmap: heatmap,
                tokens: tokens,
                selectedDay: heatmapSelection
            )
        }
    }

    private var heatmapSelection: Binding<String?> {
        Binding(
            get: { selectedDay },
            set: { day in
                guard let day else {
                    selectedDay = nil
                    return
                }
                selectedDay = day
                if mode == .overview, let onOpenDetail {
                    onOpenDetail(day)
                } else {
                    onLoad(range.days, day, false)
                }
            }
        )
    }

    private var summaryGrid: some View {
        let buckets = activeFilteredBuckets
        let cost = activeFilteredCost
        let activeDays = stats.days.filter { $0.buckets.total > 0 }.count

        let items: [(label: String, value: String, subtitle: String)] = [
            (
                "Estimated Spend",
                WarrenUsageFormatting.money(cost),
                cost.usdPerPricedCall.map {
                    "\(WarrenUsageFormatting.money($0)) / priced call"
                } ?? "No priced calls"
            ),
            (
                "Total Tokens",
                WarrenUsageFormatting.tokens(buckets.total),
                "\(WarrenUsageFormatting.tokens(buckets.freshInput)) fresh · \(WarrenUsageFormatting.tokens(buckets.output)) out"
            ),
            (
                "Model Calls",
                WarrenUsageFormatting.exact(cost.calls),
                activeFilterLabel.map { "In \($0)" }
                    ?? "\(activeDays) active \(activeDays == 1 ? "day" : "days")"
            ),
            (
                "Cache Hit Rate",
                buckets.cacheHitRate.map(WarrenUsageFormatting.percent) ?? "—",
                "\(WarrenUsageFormatting.tokens(buckets.cacheRead)) read · \(WarrenUsageFormatting.tokens(buckets.cacheWrite)) write"
            ),
        ]

        return Group {
            if isWide {
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                        if index > 0 {
                            Rectangle()
                                .fill(tokens.border)
                                .frame(width: WarrenSpacing.hairline)
                                .padding(.vertical, 2)
                                .padding(.horizontal, 18)
                        }
                        metricCell(item.label, item.value, subtitle: item.subtitle)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                LazyVGrid(
                    columns: flexibleColumns(2),
                    alignment: .leading,
                    spacing: 20
                ) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        metricCell(item.label, item.value, subtitle: item.subtitle)
                    }
                }
            }
        }
    }

    private func metricCell(
        _ label: String,
        _ value: String,
        subtitle: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(WarrenTypography.ui(size: 11.5, weight: .medium))
                .foregroundStyle(tokens.mutedForeground)
                .lineLimit(1)

            Text(value)
                .font(WarrenTypography.ui(size: 26, weight: .medium).monospacedDigit())
                .foregroundStyle(tokens.foreground)
                .warrenNumericTransition(value: value)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(subtitle)
                .font(WarrenTypography.ui(size: 11.5, weight: .regular).monospacedDigit())
                .foregroundStyle(tokens.mutedForeground)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The four bucket colors, in the order the bars and legend always use them.
    private var bucketColors: (fresh: Color, cacheWrite: Color, cacheRead: Color, output: Color) {
        (
            WarrenUsageBucket.freshInput.color(tokens),
            WarrenUsageBucket.cacheWrite.color(tokens),
            WarrenUsageBucket.cacheRead.color(tokens),
            WarrenUsageBucket.output.color(tokens)
        )
    }

    /// Two stacked bars: what the tokens were, and what they cost.
    ///
    /// One bar could not carry this. Drawn from tokens it is 94% one color, with
    /// cache write and output at 0.2% and 0.3% rendering as two invisible pixels;
    /// drawn from cost the same data is four legible segments. Showing both, on
    /// labelled rows, is what makes the disagreement the point rather than a
    /// discrepancy the reader has to catch.
    private func bucketBars(_ buckets: WarrenUsageBuckets, cost: WarrenUsageCost) -> some View {
        let money = cost.byBucket
        return VStack(alignment: .leading, spacing: WarrenSpacing.xs) {
            barRow(
                "Tokens",
                parts: [
                    (buckets.freshInput, bucketColors.fresh),
                    (buckets.cacheWrite, bucketColors.cacheWrite),
                    (buckets.cacheRead, bucketColors.cacheRead),
                    (buckets.output, bucketColors.output),
                ]
            )
            if money.total > 0 {
                barRow(
                    "Cost",
                    parts: [
                        (money.freshInput, bucketColors.fresh),
                        (money.cacheWrite, bucketColors.cacheWrite),
                        (money.cacheRead, bucketColors.cacheRead),
                        (money.output, bucketColors.output),
                    ]
                )
            }
        }
    }

    private func barRow(_ label: String, parts: [(Int64, Color)]) -> some View {
        let total = max(parts.reduce(0) { $0 + $1.0 }, 1)
        return HStack(spacing: 10) {
            Text(label)
                .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                .foregroundStyle(tokens.mutedForeground)
                .frame(width: 44, alignment: .leading)
            GeometryReader { geometry in
                HStack(spacing: 1) {
                    ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                        if part.0 > 0 {
                            Rectangle()
                                .fill(part.1.opacity(0.82))
                                .frame(width: max(geometry.size.width * CGFloat(part.0) / CGFloat(total), 2))
                        }
                    }
                }
            }
            .frame(height: 6)
            .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }

    private func bucketLegend(_ buckets: WarrenUsageBuckets, cost: WarrenUsageCost) -> some View {
        let total = max(buckets.total, 1)
        let money = cost.byBucket
        return VStack(alignment: .leading, spacing: WarrenSpacing.small) {
            // Two by two when four columns would cut "US$638.15 · 524.3M" short.
            LazyVGrid(columns: flexibleColumns(isWide ? 4 : 2), alignment: .leading, spacing: WarrenSpacing.medium) {
                bucketKey("Fresh input", buckets.freshInput, total, money.freshInput, money.share(money.freshInput), bucketColors.fresh)
                bucketKey("Cache write", buckets.cacheWrite, total, money.cacheWrite, money.share(money.cacheWrite), bucketColors.cacheWrite)
                bucketKey("Cache read", buckets.cacheRead, total, money.cacheRead, money.share(money.cacheRead), bucketColors.cacheRead)
                bucketKey("Output", buckets.output, total, money.output, money.share(money.output), bucketColors.output)
            }
            // Reasoning is a subset of output rather than a fifth bucket: it is
            // billed at the output rate and already counted there, so it is shown
            // as a share of output and never added to the bar above.
            if buckets.reasoning > 0 {
                Text("Output includes \(WarrenUsageFormatting.tokens(buckets.reasoning)) reasoning")
                    .font(WarrenTypography.settingsGroupLabel)
                    .foregroundStyle(tokens.mutedForeground)
            }
        }
    }

    /// One class of tokens, with the share of tokens and the share of money it
    /// accounts for.
    ///
    /// Both shares are shown because they routinely disagree by an order of
    /// magnitude: cache reads dominate the token count while costing a tenth of
    /// the input rate, so a bar drawn from tokens alone points at the wrong line
    /// item. The money share is omitted when nothing here could be priced, rather
    /// than rendered as 0%.
    private func bucketKey(
        _ label: String,
        _ value: Int64,
        _ total: Int64,
        _ costNanoUSD: Int64,
        _ costShare: Double?,
        _ color: Color
    ) -> some View {
        let tokenShare = Double(value) / Double(total)
        return VStack(alignment: .leading, spacing: WarrenSpacing.xxs) {
            HStack(spacing: WarrenSpacing.xs) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(label)
                    .font(WarrenTypography.settingsGroupLabel)
                    .foregroundStyle(tokens.mutedForeground)
                    .lineLimit(1)
            }
            // Money and tokens are both measurements this panel exists to report,
            // so they share one line at one size. Neither is a caption of the
            // other: the amount answers "what did this cost", the count answers
            // "how much did it move", and the whole point of this card is that the
            // two rank differently.
            HStack(alignment: .firstTextBaseline, spacing: WarrenSpacing.xs) {
                if costShare != nil {
                    Text(WarrenUsageFormatting.money(Double(costNanoUSD) / 1_000_000_000))
                        .foregroundStyle(tokens.foreground)
                    // Without a separator "US$638.15 524.3M" reads as one figure.
                    Text("·")
                        .foregroundStyle(tokens.mutedForeground.opacity(0.5))
                }
                Text(WarrenUsageFormatting.tokens(value))
                    .foregroundStyle(tokens.mutedForeground)
            }
            .font(WarrenTypography.settingsBody)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            // The shares are derived from those two, so they sit below in small
            // print rather than competing with them.
            HStack(spacing: WarrenSpacing.xs) {
                if let costShare {
                    Text("\(WarrenUsageFormatting.percent(costShare)) cost")
                        .foregroundStyle(tokens.mutedForeground)
                }
                Text("\(WarrenUsageFormatting.percent(tokenShare)) tok")
                    .foregroundStyle(tokens.mutedForeground.opacity(0.75))
            }
            .font(WarrenTypography.ui(size: 11.5, weight: .regular).monospacedDigit())
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .warrenTooltip(
            "\(label)\n\(WarrenUsageFormatting.exact(value)) tokens"
                + " · \(WarrenUsageFormatting.percent(tokenShare)) of tokens"
                + (costShare.map {
                    "\n\(WarrenUsageFormatting.money(Double(costNanoUSD) / 1_000_000_000))"
                        + " · \(WarrenUsageFormatting.percent($0)) of cost"
                } ?? "")
        )
    }

    private func breakdowns(
        providers: [WarrenUsageGroup],
        models: [WarrenUsageGroup],
        projects: [WarrenUsageGroup],
        heading: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: WarrenSpacing.medium) {
            if let heading {
                Text(heading)
                    .font(WarrenTypography.settingsBodyEmphasis)
                    .foregroundStyle(tokens.foreground)
            }
            // Three across where each card can hold a name and its amount, one
            // under another where it cannot: at a third of a narrow column the
            // model names and the amounts beside them were both cut short.
            let layout = isWide
                ? AnyLayout(HStackLayout(alignment: .top, spacing: WarrenSpacing.standard))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: WarrenSpacing.standard))
            layout {
                breakdownCard(
                    "By Agent",
                    icon: "person.2",
                    groups: providers,
                    selectedKey: selectedAgentFilter,
                    onSelect: { group in
                        withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                            selectedAgentFilter = (selectedAgentFilter == group.key) ? nil : group.key
                        }
                    }
                )
                breakdownCard(
                    "By Model",
                    icon: "cpu",
                    groups: models,
                    selectedKey: selectedModelFilter,
                    onSelect: { group in
                        withAnimation(WarrenMotion.selection(reduceMotion: reduceMotion)) {
                            selectedModelFilter = (selectedModelFilter == group.key) ? nil : group.key
                        }
                    }
                )
                // Projects are not a filter dimension: the Host does not break the
                // intraday curve down by project, so a project row is deliberately
                // not tappable rather than tappable and inert.
                breakdownCard(
                    "By Project",
                    icon: "folder",
                    groups: projects,
                    selectedKey: nil,
                    onSelect: nil
                )
            }
            // The cards fill this row's height so they end on one baseline instead
            // of stair-stepping. Pinning the row to its own ideal height is what
            // keeps that from becoming a licence to absorb the whole surface: with
            // spare space below, three cards of four rows each grew ~600pt of empty
            // background.
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Color for one breakdown row, by its rank within its own card.
    ///
    /// Rank rather than brand. Guessing a vendor color from substrings of the key
    /// put three meanings on one color in a single screen -- green was Codex here,
    /// "Model Calls" in the summary, and Output in the composition bar -- and it
    /// collided anyway: `deepseek-v4.1-flash` matches no vendor and fell through
    /// to the same accent as `claude-opus-5`. The design system's identity palette
    /// exists for exactly this, is low-saturation enough not to compete with the
    /// four semantic bucket colors, and keeps the leading row emphatic because it
    /// is the largest one.
    private func rankColor(_ index: Int) -> Color {
        let palette = tokens.tabGroupTints
        guard !palette.isEmpty else { return tokens.highlight }
        return palette[index % palette.count]
    }

    private func breakdownCard(
        _ title: String,
        icon: String,
        groups: [WarrenUsageGroup],
        selectedKey: String? = nil,
        onSelect: ((WarrenUsageGroup) -> Void)? = nil
    ) -> some View {
        // Ranked and measured by cost, matching the amount on each row and the
        // order the Host sorted them into. Sizing the bars by tokens instead put
        // the shortest bar next to the largest amount: locally `claude` showed a
        // near-empty bar labelled 5.7% beside $933, while `codex` showed a full bar
        // labelled 79% beside $516. Tokens move to the second line, where nothing
        // suggests they explain the money.
        let total = groups.map(\.cost.nanoUSD).reduce(0, +)
        let visible = Array(groups.prefix(breakdownRowLimit))
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: WarrenSpacing.xs) {
                Text(title)
                    .font(WarrenTypography.ui(size: 11.5, weight: .medium))
                    .textCase(.uppercase)
                    .tracking(0.6)
                    .foregroundStyle(tokens.mutedForeground)
                Spacer()
                if !groups.isEmpty {
                    Text("\(groups.count)")
                        .font(WarrenTypography.ui(size: 11.5, weight: .regular).monospacedDigit())
                        .foregroundStyle(tokens.mutedForeground)
                }
            }

            if groups.isEmpty {
                Text("No activity")
                    .font(WarrenTypography.settingsSupporting)
                    .foregroundStyle(tokens.mutedForeground)
                    .padding(.vertical, WarrenSpacing.medium)
            } else {
                VStack(spacing: 6) {
                    ForEach(Array(visible.enumerated()), id: \.element.id) { index, group in
                        groupRow(
                            group,
                            rank: index,
                            total: total,
                            isSelected: selectedKey == group.key,
                            onSelect: onSelect != nil ? { onSelect?(group) } : nil
                        )
                    }
                }
                if groups.count > breakdownRowLimit {
                    Text("+\(groups.count - breakdownRowLimit) more")
                        .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                        .foregroundStyle(tokens.mutedForeground)
                        .padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func groupRow(
        _ group: WarrenUsageGroup,
        rank: Int,
        total: Int64,
        isSelected: Bool = false,
        onSelect: (() -> Void)? = nil
    ) -> some View {
        let share = total > 0 ? Double(group.cost.nanoUSD) / Double(total) : nil

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(group.displayName)
                    .font(WarrenTypography.ui(size: 12.5, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(tokens.foreground)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: WarrenSpacing.xs)

                Text(WarrenUsageFormatting.money(group.cost))
                    .font(WarrenTypography.ui(size: 12.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(tokens.foreground)
                    .fixedSize()
            }

            GeometryReader { geometry in
                let ratio = CGFloat(share ?? 0)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(tokens.border.opacity(0.65))
                    Capsule()
                        .fill(tokens.foreground.opacity(isSelected ? 0.85 : 0.42))
                        .frame(width: max(geometry.size.width * ratio, ratio > 0 ? 3 : 0))
                }
            }
            .frame(height: 3)

            HStack(spacing: WarrenSpacing.xs) {
                if let share {
                    Text(WarrenUsageFormatting.percent(share))
                        .monospacedDigit()
                }
                if group.buckets.total > 0 {
                    if share != nil {
                        Text("·")
                    }
                    Text("\(WarrenUsageFormatting.tokens(group.buckets.total)) tok")
                        .monospacedDigit()
                }
            }
            .font(WarrenTypography.ui(size: 11, weight: .regular))
            .foregroundStyle(tokens.mutedForeground)
            .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? tokens.fillSelected : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onSelect?()
        }
        .warrenTooltip(
            "\(group.displayName)\n"
                + WarrenUsageFormatting.money(group.cost)
                + " · \(WarrenUsageFormatting.calls(group.cost.calls))\n"
                + "\(WarrenUsageFormatting.exact(group.buckets.total)) tokens"
                + (onSelect != nil ? "\nClick to filter" : "")
        )
    }

    @ViewBuilder
    private var completenessNotice: some View {
        if let reason = WarrenUsageFormatting.incompleteReason(stats.cost) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                WarrenKubaiIcon(systemName: "info.circle")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(tokens.mutedForeground)
                Text("Amounts marked ≥ are lower bounds · \(reason)")
                    .font(WarrenTypography.ui(size: 11.5, weight: .regular))
                    .foregroundStyle(tokens.mutedForeground)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .accessibilityIdentifier("usage.incomplete")
        }
    }

    /// One quiet line of provenance: where the prices came from, and how old the
    /// counts are. Both were paragraphs explaining that cost is derived on read
    /// and that a rebuild recounts from transcripts -- true, and of no use to
    /// someone reading a total. The detail lives in the tooltip.
    private var footnote: some View {
        HStack(spacing: WarrenSpacing.xs) {
            Text(priceProvenance)
            Text("·")
                .foregroundStyle(tokens.mutedForeground.opacity(0.5))
            Text(WarrenUsageFormatting.rebuildAge(stats.lastRebuild))
                .accessibilityIdentifier("usage.rebuildAge")
            Spacer(minLength: 0)
        }
        .font(WarrenTypography.settingsGroupLabel)
        .foregroundStyle(tokens.mutedForeground)
        .lineLimit(1)
        .padding(.horizontal, WarrenSpacing.xxs)
        .warrenTooltip(
            "Costs are derived from token counts each time this panel loads, "
                + "so a price correction restates history.\n"
                + "A rebuild re-reads the stored transcripts and recounts every call."
        )
    }

    private var priceProvenance: String {
        guard let fetched = stats.pricesFetchedAt else {
            return "Prices unavailable"
        }
        return "Prices from models.dev, \(fetched.formatted(.relative(presentation: .named)))"
    }

    private func placeholder(_ text: String) -> some View {
        HStack(spacing: WarrenSpacing.compact) {
            WarrenKubaiIcon(systemName: "chart.bar.xaxis")
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(tokens.mutedForeground)
                .accessibilityHidden(true)
            Text(text)
                .font(WarrenTypography.settingsSupporting)
                .foregroundStyle(tokens.mutedForeground)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, WarrenSpacing.large)
        .accessibilityIdentifier("usage.placeholder")
    }

    private func failureNotice(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: WarrenSpacing.compact) {
            HStack(spacing: 6) {
                WarrenKubaiIcon(systemName: "exclamationmark.triangle")
                Text(message)
            }
                .font(WarrenTypography.settingsSupporting)
                .foregroundStyle(tokens.destructive)
            Button("Try Again") { onLoad(range.days, selectedDay, true) }
                .buttonStyle(WarrenSettingsButtonStyle(kind: .secondary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("usage.error")
    }
}

/// Daily totals and cost breakdowns. The detailed `WarrenDesktopUsagePanel`
/// remains a separate view so the settings secondary navigation can keep the
/// overview and intraday curve surfaces independent.
public struct WarrenDesktopUsageOverviewPanel: View {
    private let stats: WarrenUsageStats
    private let state: WarrenUsageLoadState
    private let tokens: WarrenColorTokens
    @Binding private var range: WarrenUsageRange
    @Binding private var selectedDay: String?
    private let onLoad: (Int, String?, Bool) -> Void
    private let onOpenDetail: ((String) -> Void)?
    private let showsRangePicker: Bool

    public init(
        stats: WarrenUsageStats,
        state: WarrenUsageLoadState,
        tokens: WarrenColorTokens,
        range: Binding<WarrenUsageRange>,
        selectedDay: Binding<String?>,
        onLoad: @escaping (Int, String?, Bool) -> Void,
        onOpenDetail: ((String) -> Void)? = nil,
        showsRangePicker: Bool = true
    ) {
        self.stats = stats
        self.state = state
        self.tokens = tokens
        self._range = range
        self._selectedDay = selectedDay
        self.onLoad = onLoad
        self.onOpenDetail = onOpenDetail
        self.showsRangePicker = showsRangePicker
    }

    public var body: some View {
        WarrenDesktopUsagePanel(
            stats: stats,
            state: state,
            tokens: tokens,
            range: $range,
            selectedDay: $selectedDay,
            onLoad: onLoad,
            onOpenDetail: onOpenDetail,
            mode: .overview,
            showsRangePicker: showsRangePicker
        )
    }
}
