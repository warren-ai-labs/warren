import Foundation
import WarrenDomain

/// Cross-process (within the app) command names used by the AppKit menu. The
/// Desktop shell observes these so the host executable can own the menu while
/// the reusable UI package stays free of AppDelegate dependencies.
public enum WarrenDesktopCommand {
    public static let commandPalette = Notification.Name("WarrenDesktopCommand.commandPalette")
    public static let openFolder = Notification.Name("WarrenDesktopCommand.openFolder")
    public static let newSession = Notification.Name("WarrenDesktopCommand.newSession")
    public static let nextTab = Notification.Name("WarrenDesktopCommand.nextTab")
    public static let previousTab = Notification.Name("WarrenDesktopCommand.previousTab")
    /// Posted with a 1-based `selectTabIndexKey` value for ⌘1…⌘9.
    public static let selectTab = Notification.Name("WarrenDesktopCommand.selectTab")
    public static let selectTabIndexKey = "WarrenDesktopCommand.selectTabIndex"
    public static let findInTerminal = Notification.Name("WarrenDesktopCommand.findInTerminal")
    public static let jumpToPreviousPrompt = Notification.Name("WarrenDesktopCommand.jumpToPreviousPrompt")
    public static let jumpToNextPrompt = Notification.Name("WarrenDesktopCommand.jumpToNextPrompt")
    public static let copyLastCommandOutput = Notification.Name("WarrenDesktopCommand.copyLastCommandOutput")
    public static let showCommandHistory = Notification.Name("WarrenDesktopCommand.showCommandHistory")
    public static let sendLastCommandToAgent = Notification.Name("WarrenDesktopCommand.sendLastCommandToAgent")
    public static let toggleSidebar = Notification.Name("WarrenDesktopCommand.toggleSidebar")
    public static let toggleInspector = Notification.Name("WarrenDesktopCommand.toggleInspector")
    /// Posted with a `WarrenDesktopSettingsDeepLink` object to open Settings
    /// at a section and optionally prefill Public Access configuration.
    public static let openSettings = Notification.Name("WarrenDesktopCommand.openSettings")
    /// Posted when the in-app Settings page closes. The shell stays mounted
    /// underneath Settings, so the composition root uses this to return
    /// keyboard focus and force a repaint of the terminal.
    public static let settingsDismissed = Notification.Name("WarrenDesktopCommand.settingsDismissed")
    /// Posted with a `WarrenDesktopReviewFileRequest` to show one changed
    /// file's diff on the right sidebar's Changes page. The Conversation pane
    /// raises it when a changed-file card is clicked.
    public static let reviewFile = Notification.Name("WarrenDesktopCommand.reviewFile")

    // Split screen commands (Emacs C-x 2, C-x 3, C-x 0, C-x 1, C-x o)
    public static let splitBelow = Notification.Name("WarrenDesktopCommand.splitBelow")
    public static let splitRight = Notification.Name("WarrenDesktopCommand.splitRight")
    public static let closePane = Notification.Name("WarrenDesktopCommand.closePane")
    public static let maximizePane = Notification.Name("WarrenDesktopCommand.maximizePane")
    public static let otherPane = Notification.Name("WarrenDesktopCommand.otherPane")
    /// Steps to another arrangement of the same scope. Pane geometry is relative
    /// to the whole content area, so swapping the arrangement swaps the screen;
    /// only one is rendered at a time.
    public static let nextPaneGroup = Notification.Name("WarrenDesktopCommand.nextPaneGroup")
    public static let previousPaneGroup = Notification.Name("WarrenDesktopCommand.previousPaneGroup")
}

/// The payload of `WarrenDesktopCommand.reviewFile`.
public struct WarrenDesktopReviewFileRequest: Hashable, Sendable {
    public let workspaceID: WorkspaceID
    public let path: String

    public init(workspaceID: WorkspaceID, path: String) {
        self.workspaceID = workspaceID
        self.path = path
    }
}
