import AppKit
import WarrenDesktop
import WarrenDesktopFixtures
import WarrenObservation
import Foundation
import SwiftUI

private struct UIProbeReport: Codable {
    let width: Int
    let height: Int
    let interactionBefore: WarrenInteractionSnapshot
    let interactionAfter: WarrenInteractionSnapshot
    let semanticNodeCount: Int
    let observedActions: [String]
    let invariantViolations: [String]
}

private enum UIProbeError: Error, CustomStringConvertible {
    case noSemanticNodes

    var description: String {
        switch self {
        case .noSemanticNodes:
            "The real desktop view emitted no semantic UI nodes."
        }
    }
}

private struct ProbeTerminalSurface: View {
    let context: WarrenDesktopTerminalContext

    var body: some View {
        Text("probe:\(context.tab.id)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .foregroundStyle(Color.green)
            .font(.system(size: 12, design: .monospaced))
            .warrenSemanticElement(
                id: "terminal.\(context.tab.id)",
                role: .terminal,
                label: "Terminal \(context.tab.title)"
            )
    }
}

/// A non-visual, non-activating UI observer.
///
/// It mounts the production SwiftUI tree in an in-process hosting view, reads
/// the semantic contract emitted by that tree, and verifies that neither the
/// user's frontmost application nor the global mouse position changed. It
/// never creates a bitmap, screenshot, CGEvent, or key window.
@MainActor
private enum UIProbe {
    static func run() throws {
        let width: CGFloat = 1_280
        let height: CGFloat = 800
        let outputDirectory = URL(
            fileURLWithPath: ProcessInfo.processInfo.environment["WARREN_ARTIFACT_DIR"]
                ?? "/tmp/warren-observation/ui-probe",
            isDirectory: true
        )
        let recorder = WarrenSemanticRecorder()
        let before = WarrenInteractionGuard.capture()
        var actions: [WarrenDesktopAction] = []

        let root = WarrenDesktopRoot(
            projection: WarrenDesktopFixture.preview.projection,
            actions: WarrenDesktopActions { actions.append($0) },
            persistenceEnabled: false
        ) { context in
            ProbeTerminalSurface(context: context)
        }
        .environment(\.colorScheme, .dark)
        .environment(\.warrenForceHover, true)
        .environment(\.warrenSemanticRecorder, recorder)
        .frame(width: width, height: height)

        let hostingView = NSHostingView(rootView: root)
        hostingView.frame = NSRect(x: 0, y: 0, width: width, height: height)
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        hostingView.layoutSubtreeIfNeeded()

        let initialSnapshot = recorder.snapshot()
        guard !initialSnapshot.nodes.isEmpty else { throw UIProbeError.noSemanticNodes }
        // The sidebar renders a flat session feed with a collapsed Settled drawer.
        let initialFeedRows = initialSnapshot.nodes.filter {
            $0.id.hasPrefix("sidebar.feed.session.")
        }
        guard !initialFeedRows.isEmpty,
              initialFeedRows.allSatisfy({ !($0.value?.isEmpty ?? true) }) else {
            throw NSError(
                domain: "Warren.UIProbe",
                code: 2,
                userInfo: [NSLocalizedDescriptionKey: "Sidebar session feed rows must be present with non-empty values initially."]
            )
        }
        guard initialSnapshot.nodes.first(where: {
            $0.id == "sidebar.drawer.settled"
        })?.value?.hasSuffix(", Collapsed") == true else {
            throw NSError(
                domain: "Warren.UIProbe",
                code: 3,
                userInfo: [NSLocalizedDescriptionKey: "Settled drawer must start collapsed initially."]
            )
        }
        let targetSessionRow = initialFeedRows.first(where: { !$0.isSelected }) ?? initialFeedRows[0]
        try recorder.perform(.press, on: targetSessionRow.id)
        try recorder.perform(.press, on: "sidebar.drawer.settled")
        hostingView.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        hostingView.layoutSubtreeIfNeeded()
        let snapshot = recorder.snapshot()
        guard snapshot.nodes.first(where: {
            $0.id == "sidebar.drawer.settled"
        })?.value?.hasSuffix(", Expanded") == true else {
            throw NSError(
                domain: "Warren.UIProbe",
                code: 4,
                userInfo: [NSLocalizedDescriptionKey: "Settled drawer must expand after press."]
            )
        }
        guard !actions.isEmpty else {
            throw NSError(
                domain: "Warren.UIProbe",
                code: 5,
                userInfo: [NSLocalizedDescriptionKey: "Pressing a sidebar session row must emit a desktop action."]
            )
        }

        let after = WarrenInteractionGuard.capture()
        var violations: [String] = []
        do {
            try WarrenInteractionGuard.verifyUnchanged(from: before, to: after)
        } catch {
            violations.append(String(describing: error))
        }
        let duplicateIDs = Dictionary(grouping: snapshot.nodes, by: \.id)
            .filter { $0.value.count > 1 }
            .keys
            .sorted()
        if !duplicateIDs.isEmpty {
            violations.append("Duplicate semantic IDs: \(duplicateIDs.joined(separator: ", "))")
        }
        let invalidFrames = snapshot.nodes.filter {
            $0.frame.width <= 0 || $0.frame.height <= 0
        }.map(\.id)
        if !invalidFrames.isEmpty {
            violations.append("Non-positive semantic frames: \(invalidFrames.joined(separator: ", "))")
        }
        // A sidebar row draws its controls inside the same band, so the row's
        // navigation target ends where the first control begins. A target that
        // stops earlier leaves a strip that looks like part of the row and does
        // nothing, which a probe that only asks whether a target exists cannot
        // see. The allowance is the spacing the tree separates one row's
        // elements by; anything wider is an unhandled band.
        let rowElementSpacing: CGFloat = 8
        // The smallest row the tree draws. A navigation target under this is a
        // sliver however wide it is.
        let minimumRowTargetHeight: CGFloat = 22
        let sidebarRowPrefixes = [
            "sidebar.feed.session.",
            "sidebar.drawer.",
            "project.",
            "workspace.project-list.",
            "workspace-session.project-list.",
        ]
        let allIDs = Set(snapshot.nodes.map(\.id))
        let sidebarRows = snapshot.nodes.filter { node in
            guard sidebarRowPrefixes.contains(where: { node.id.hasPrefix($0) }) else { return false }
            // A control inside a row carries the row's id as its prefix; only
            // the row itself is a row.
            return !allIDs.contains { other in
                other != node.id && node.id.hasPrefix(other + ".")
            }
        }
        let sliverTargets = sidebarRows
            .filter { $0.frame.height < minimumRowTargetHeight }
            .map(\.id)
        if !sliverTargets.isEmpty {
            violations.append(
                "Sidebar navigation targets are too small to hit: " +
                    sliverTargets.sorted().joined(separator: ", ")
            )
        }
        // The sidebar's own column, so a window-wide surface that happens to be
        // centred in a row's band — the terminal — is not read as one of the
        // row's controls.
        let sidebarColumn = sidebarRows.map(\.frame.x).min().map { minX in
            let maxX = sidebarRows.map { $0.frame.x + $0.frame.width }.max() ?? minX
            return minX ..< maxX
        }
        var unhandledRowBands: [String] = []
        for row in sidebarRows {
            let trailingEdge = row.frame.x + row.frame.width
            let band = row.frame.y ..< (row.frame.y + row.frame.height)
            let controls = snapshot.nodes
                .filter { $0.id != row.id }
                .filter { node in
                    let center = node.frame.y + node.frame.height / 2
                    return band.contains(center)
                        && node.frame.x >= trailingEdge
                        && (sidebarColumn?.contains(node.frame.x) ?? true)
                }
                .sorted { $0.frame.x < $1.frame.x }
            var previous = trailingEdge
            for control in controls {
                if control.frame.x - previous > rowElementSpacing {
                    unhandledRowBands.append(row.id)
                    break
                }
                previous = control.frame.x + control.frame.width
            }
        }
        if !unhandledRowBands.isEmpty {
            violations.append(
                "Sidebar navigation targets leave part of their row unhandled: " +
                    unhandledRowBands.sorted().joined(separator: ", ")
            )
        }

        try WarrenArtifactWriter.writeJSON(
            snapshot,
            to: outputDirectory.appendingPathComponent("semantic-ui.json")
        )
        let report = UIProbeReport(
            width: Int(width),
            height: Int(height),
            interactionBefore: before,
            interactionAfter: after,
            semanticNodeCount: snapshot.nodes.count,
            observedActions: actions.map(String.init(describing:)),
            invariantViolations: violations
        )
        try WarrenArtifactWriter.writeJSON(
            report,
            to: outputDirectory.appendingPathComponent("result.json")
        )

        guard violations.isEmpty else {
            throw NSError(
                domain: "Warren.UIProbe",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: violations.joined(separator: "\n")]
            )
        }
        print("semantic UI OK: \(snapshot.nodes.count) nodes -> \(outputDirectory.path)")
    }
}

try UIProbe.run()
