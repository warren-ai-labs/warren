#if canImport(AppKit) && !canImport(UIKit)
    import AppKit
    import Foundation

    /// Formats local file paths dropped onto a terminal surface as POSIX-shell
    /// safe arguments with a trailing space and never a newline.
    public enum TerminalDraggedPaths {
        private static let safeUnquotedScalars: Set<Unicode.Scalar> = Set(
            "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._-+=:@%~,".unicodeScalars
        )

        /// Quotes one or more filesystem paths for POSIX shells (`sh`, `zsh`,
        /// `bash`). Returns `nil` when `paths` is empty or any path is empty or
        /// contains a control character (such as `\n`, `\r`, `\t`, or ESC),
        /// which could trigger unintended execution in an unbracketed paste.
        public static func quoteForPOSIXShell(_ paths: [String]) -> String? {
            guard !paths.isEmpty else { return nil }
            var quoted: [String] = []
            quoted.reserveCapacity(paths.count)
            for path in paths {
                guard !path.isEmpty else { return nil }
                var needsQuotes = false
                for scalar in path.unicodeScalars {
                    if scalar.properties.generalCategory == .control {
                        return nil
                    }
                    if !safeUnquotedScalars.contains(scalar) {
                        needsQuotes = true
                    }
                }
                if needsQuotes {
                    let escaped = path.replacingOccurrences(of: "'", with: "'\\''")
                    quoted.append("'\(escaped)'")
                } else {
                    quoted.append(path)
                }
            }
            return quoted.joined(separator: " ") + " "
        }
    }

    extension AppTerminalView {
        override open func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation {
            let paths = Self.droppedFilePaths(from: sender.draggingPasteboard)
            return paths.isEmpty ? [] : .copy
        }

        override open func prepareForDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            !Self.droppedFilePaths(from: sender.draggingPasteboard).isEmpty
        }

        override open func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
            let paths = Self.droppedFilePaths(from: sender.draggingPasteboard)
            guard let text = TerminalDraggedPaths.quoteForPOSIXShell(paths) else {
                return false
            }
            if let window, window.firstResponder !== self {
                window.makeFirstResponder(self)
            }
            sendText(text)
            return true
        }

        private static func droppedFilePaths(from pasteboard: NSPasteboard) -> [String] {
            guard let urls = pasteboard.readObjects(
                forClasses: [NSURL.self],
                options: [.urlReadingFileURLsOnly: true]
            ) as? [URL] else {
                return []
            }
            return urls.compactMap { url in
                guard url.isFileURL else { return nil }
                let path = url.path
                return path.isEmpty ? nil : path
            }
        }
    }
#endif
