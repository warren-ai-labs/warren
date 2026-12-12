import SwiftUI
import WarrenDesignSystem
import WarrenDomain

enum WarrenDesktopDeletionRequest {
    case task(WarrenTask)
    case workspace(Workspace, project: Project?)
    case project(Project, workspaceCount: Int)
}

/// Fades the overflowing edge of a single line instead of drawing an ellipsis
/// around text it cannot show.
struct WarrenDesktopFadingLine<Content: View>: View {
    /// Which end of an overflowing line fades. A name keeps its start and
    /// fades its end; a location keeps its tail and fades its start.
    enum FadeEdge {
        case trailing
        case leading
    }

    private let content: Content
    private let edge: FadeEdge
    /// The content's natural width, measured so a line that fits is not faded
    /// or pushed to one end just because it *could* overflow.
    @State private var contentWidth: CGFloat = 0

    init(edge: FadeEdge = .trailing, @ViewBuilder content: () -> Content) {
        self.content = content()
        self.edge = edge
    }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let overflows = contentWidth > width
            let alignment: Alignment = edge == .leading && overflows ? .trailing : .leading
            content
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .background(
                    GeometryReader { measured in
                        Color.clear.preference(
                            key: WarrenDesktopFadingLineWidthKey.self,
                            value: measured.size.width
                        )
                    }
                )
                .frame(width: width, alignment: alignment)
                // A `GeometryReader` pins its content to its top-leading corner.
                // A single line given a taller slot — a Tab, a pill, a row's
                // band — belongs on that slot's middle, not its top edge.
                .frame(height: proxy.size.height, alignment: alignment)
                .clipped()
                .mask(alignment: alignment) {
                    if overflows {
                        LinearGradient(
                            stops: stops(in: width),
                            startPoint: edge == .leading ? .trailing : .leading,
                            endPoint: edge == .leading ? .leading : .trailing
                        )
                        .frame(width: width)
                    } else {
                        Color.black
                    }
                }
                .onPreferenceChange(WarrenDesktopFadingLineWidthKey.self) { contentWidth = $0 }
        }
    }

    private func stops(in width: CGFloat) -> [Gradient.Stop] {
        [
            .init(color: .black, location: 0),
            .init(color: .black, location: Self.fadeStart(in: width)),
            .init(color: .clear, location: 1),
        ]
    }

    /// Where the fade begins, as a share of the line's width.
    static func fadeStart(in width: CGFloat) -> CGFloat {
        let fade = WarrenDesktopSidebarMetrics.sessionLineFadeWidth
        guard width > fade else { return 0 }
        return (width - fade) / width
    }
}

/// The measured width of a `WarrenDesktopFadingLine`'s content, so the line
/// knows whether it is actually overflowing.
private struct WarrenDesktopFadingLineWidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct WarrenDesktopDeleteTaskConfirmation: View {
    let task: WarrenTask
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let isConfirmEnabled: Bool
    let validationMessage: String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        WarrenDesktopConfirmationDialog(
            title: "Delete task?",
            message: "\u{201C}\(task.name)\u{201D} will be removed from Warren.\n"
                + "Linked workspaces and their terminal sessions will be kept and detached from this task.",
            isConfirmEnabled: isConfirmEnabled,
            validationMessage: validationMessage,
            onCancel: onCancel,
            onConfirm: onConfirm
        )
    }
}

struct WarrenDesktopDeleteWorkspaceConfirmation: View {
    let workspace: Workspace
    let project: Project?
    @Binding var removeWorktree: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let isConfirmEnabled: Bool
    let validationMessage: String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    private var isWorktree: Bool {
        workspaceIsWorktree(workspace, project: project)
    }

    private var canRemoveWorktree: Bool {
        isWorktree && workspace.managedWorktree && !workspace.worktreeLocked
    }

    var body: some View {
        let tokens = WarrenColorTokens.resolved(for: colorScheme, material: windowMaterial)
        WarrenDesktopConfirmationDialog(
            title: "Delete workspace?",
            message: "\u{201C}\(workspace.name)\u{201D} and every session it owns will be removed from Warren.",
            isConfirmEnabled: isConfirmEnabled,
            validationMessage: validationMessage,
            onCancel: onCancel,
            onConfirm: onConfirm
        ) {
            Group {
                if canRemoveWorktree {
                    Toggle("Also delete the local worktree directory", isOn: $removeWorktree)
                        .toggleStyle(.checkbox)
                        .font(WarrenTypography.dialogBody)
                        .foregroundStyle(tokens.foreground)
                        .tint(tokens.highlight)
                        .warrenTooltip("Leave unchecked to keep the Git worktree and branch on disk.")
                        .disabled(!isConfirmEnabled)
                } else if isWorktree && workspace.worktreeLocked {
                    Text("This Git worktree is locked and will be kept on disk.")
                        .font(WarrenTypography.dialogBody)
                        .foregroundStyle(tokens.mutedForeground)
                        .fixedSize(horizontal: false, vertical: true)
                } else if isWorktree && project != nil {
                    Text("This checkout is managed outside Warren and will be kept on disk.")
                        .font(WarrenTypography.dialogBody)
                        .foregroundStyle(tokens.mutedForeground)
                }
            }
        }
    }
}

func workspaceIsWorktree(_ workspace: Workspace, project: Project?) -> Bool {
    guard let project else { return true }
    return URL(fileURLWithPath: workspace.path)
        .standardizedFileURL.path
        != URL(fileURLWithPath: project.rootPath)
            .standardizedFileURL.path
}

struct WarrenDesktopDeleteProjectConfirmation: View {
    let project: Project
    let workspaceCount: Int
    let onCancel: () -> Void
    let onConfirm: () -> Void
    let isConfirmEnabled: Bool
    let validationMessage: String?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.warrenWindowMaterial) private var windowMaterial

    var body: some View {
        WarrenDesktopConfirmationDialog(
            title: "Delete project?",
            message: "\u{201C}\(project.name)\u{201D} and its \(workspaceCount) workspaces will be removed from Warren.\n"
                + "Local Git worktree directories are kept on disk.",
            isConfirmEnabled: isConfirmEnabled,
            validationMessage: validationMessage,
            onCancel: onCancel,
            onConfirm: onConfirm
        )
    }
}
