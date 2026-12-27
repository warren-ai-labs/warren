import Foundation

/// Commands sent to the running Warren desktop application by launchers such
/// as Raycast, the `warren open` CLI, Finder "Open With", or macOS Services.
///
/// Resource selectors are deliberately strings: Warren resolves either a UUID
/// or the current display name against the live Host roster, so links do not
/// embed a second resource database. Filesystem path requests (`warren://open`
/// or `file://` URLs) are routed by the Host's `workspace.resolvePath` RPC.
struct WarrenTerminalOpenRequest: Equatable, Sendable {
    static let scheme = "warren"
    static let terminalHost = "terminal"
    static let openHost = "open"

    enum SplitDirection: String, Equatable, Sendable {
        case right
        case down

        init?(rawQueryValue: String) {
            switch rawQueryValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "right", "horizontal", "h":
                self = .right
            case "down", "vertical", "v":
                self = .down
            default:
                return nil
            }
        }
    }

    let project: String?
    let workspace: String?
    let session: String?
    let path: String?
    let newTab: Bool
    let split: SplitDirection?
    let command: String?

    init(
        filePath: String,
        newTab: Bool = false,
        split: SplitDirection? = nil,
        command: String? = nil
    ) {
        self.project = nil
        self.workspace = nil
        self.session = nil
        self.path = filePath
        self.newTab = newTab
        self.split = split
        self.command = command
    }

    init?(url: URL) {
        if url.isFileURL {
            let resolvedPath = url.path.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !resolvedPath.isEmpty else { return nil }
            self.project = nil
            self.workspace = nil
            self.session = nil
            self.path = resolvedPath
            self.newTab = false
            self.split = nil
            self.command = nil
            return
        }

        guard url.scheme?.lowercased() == Self.scheme else {
            return nil
        }

        let host = url.host?.lowercased() ?? ""
        let queryItems = URLComponents(
            url: url,
            resolvingAgainstBaseURL: false
        )?.queryItems ?? []

        if host == Self.openHost {
            var rawPath: String?
            var requestedNewTab = false
            var requestedSplit: SplitDirection?
            var requestedCommand: String?

            for item in queryItems {
                let key = item.name.lowercased()
                let value = item.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                switch key {
                case "path":
                    if !value.isEmpty, rawPath == nil {
                        rawPath = value
                    }
                case "newtab", "new_tab", "new-tab":
                    if ["1", "true", "yes", ""].contains(value.lowercased()) {
                        requestedNewTab = true
                    }
                case "split":
                    if requestedSplit == nil, let dir = SplitDirection(rawQueryValue: value) {
                        requestedSplit = dir
                    }
                case "cmd", "command":
                    if !value.isEmpty, requestedCommand == nil {
                        requestedCommand = value
                    }
                default:
                    continue
                }
            }

            if rawPath == nil {
                let pathComponent = url.path.trimmingCharacters(in: .whitespacesAndNewlines)
                if !pathComponent.isEmpty, pathComponent != "/" {
                    rawPath = pathComponent
                }
            }
            guard let resolvedPath = rawPath else { return nil }

            self.project = nil
            self.workspace = nil
            self.session = nil
            self.path = resolvedPath
            self.newTab = requestedNewTab
            self.split = requestedSplit
            self.command = requestedCommand
            return
        }

        let allowedHosts = [Self.terminalHost, "project", "workspace", "session"]
        guard allowedHosts.contains(host) else {
            return nil
        }

        var selectors: [String: String] = [:]
        for item in queryItems {
            let key = item.name.lowercased()
            guard ["project", "workspace", "session"].contains(key),
                  let rawValue = item.value else { continue }
            let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, selectors[key] == nil else { continue }
            selectors[key] = value
        }

        // `warren://project/<selector>` is a compact spelling for callers
        // that prefer a resource-shaped URL. The query spelling remains the
        // canonical form and supports all three levels in one link.
        var pathParts = url.path.split(separator: "/").map(String.init)
        if host != Self.terminalHost, pathParts.count == 1,
           selectors[host] == nil {
            selectors[host] = pathParts.removeFirst()
        } else if host == Self.terminalHost, !pathParts.isEmpty {
            var index = 0
            while index + 1 < pathParts.count {
                let key = pathParts[index].lowercased()
                let value = pathParts[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                guard ["project", "workspace", "session"].contains(key), !value.isEmpty else {
                    index += 1
                    continue
                }
                selectors[key] = selectors[key] ?? value
                index += 2
            }
        }

        if host != Self.terminalHost, selectors[host] == nil {
            return nil
        }

        project = selectors["project"]
        workspace = selectors["workspace"]
        session = selectors["session"]
        path = nil
        newTab = false
        split = nil
        command = nil
    }

    var hasResourceTarget: Bool {
        project != nil || workspace != nil || session != nil
    }

    var hasPathTarget: Bool {
        path != nil
    }
}

enum WarrenAppCommand {
    static let openTerminal = Notification.Name("WarrenAppCommand.openTerminal")
}
