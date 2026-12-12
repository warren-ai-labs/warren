import SwiftUI
import WarrenDesignSystem
import WarrenObservation

/// A Host the sidebar's foot lists: one to switch to, or the window's own.
struct WarrenDesktopSidebarOtherHost: Identifiable, Equatable {
    /// The endpoint ID.
    let id: String
    let name: String
    let isLocal: Bool
    /// Where the Host is reached: an address, an SSH target or a machine
    /// name. `nil` when the endpoint names none.
    let address: String?
    let isOnline: Bool
    /// The states of its Sessions that have one, most urgent first. Only a
    /// Host whose sections this window loads can report them.
    let marks: [WarrenActivityMark]
    /// Whether its tree is listed in the sidebar beside the window's Host.
    let isDisplayedInSidebar: Bool
    /// Whether the panel may add or remove this Host's tree.
    let canToggleSidebarMembership: Bool

    init(
        id: String,
        name: String,
        isLocal: Bool = false,
        address: String? = nil,
        isOnline: Bool = true,
        marks: [WarrenActivityMark] = [],
        isDisplayedInSidebar: Bool = false,
        canToggleSidebarMembership: Bool = true
    ) {
        self.id = id
        self.name = name
        self.isLocal = isLocal
        self.address = address
        self.isOnline = isOnline
        self.marks = marks
        self.isDisplayedInSidebar = isDisplayedInSidebar
        self.canToggleSidebarMembership = canToggleSidebarMembership
    }

    static func current(
        option: WarrenDesktopEndpointOption,
        isOnline: Bool,
        isDisplayedInSidebar: Bool,
        canToggleSidebarMembership: Bool
    ) -> WarrenDesktopSidebarOtherHost {
        WarrenDesktopSidebarOtherHost(
            id: option.id,
            name: option.label,
            isLocal: option.isLocal,
            address: address(fromDetail: option.detail),
            isOnline: isOnline,
            isDisplayedInSidebar: isDisplayedInSidebar,
            canToggleSidebarMembership: canToggleSidebarMembership
        )
    }

    /// This Mac is not an entry in the Host catalog, so it cannot be deleted.
    var canDelete: Bool {
        id != "local"
    }

    /// The address an endpoint's detail names, without the route it is
    /// reached by: "SSH · dev@fsn1" names `dev@fsn1`.
    static func address(fromDetail detail: String?) -> String? {
        guard var value = detail?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else { return nil }
        if value.hasPrefix("SSH · ") {
            value = String(value.dropFirst("SSH · ".count))
        }
        return value.isEmpty ? nil : value
    }

    /// Whether one of its Sessions is waiting for a person.
    var needsAttention: Bool {
        marks.contains { $0.tier == .actionable }
    }

    /// The tile's letter: the name's initial, lowercase, the way hostnames
    /// are typed.
    var initial: String {
        String(name.prefix(1)).lowercased()
    }

    /// The panel row's second line: where the Host is and what it is, or
    /// that it is offline.
    var panelSubtitle: String {
        let place = isOnline ? (isLocal ? "Local" : "Server") : "Offline"
        guard let address = distinctAddress else { return place }
        return "\(place) · \(address)"
    }

    /// What the foot's label says beside the name while this Host is under
    /// the pointer.
    var pickDetail: String? {
        isOnline ? distinctAddress : "offline"
    }

    private var distinctAddress: String? {
        guard let address, !address.isEmpty,
              address.caseInsensitiveCompare(name) != .orderedSame else { return nil }
        return address
    }
}

/// Measurements shared by the sidebar footer and anchored overlays.
enum WarrenDesktopSidebarHostStackMetrics {
    static let height: CGFloat = 44
    static let panelGap: CGFloat = 6
    static let panelInset: CGFloat = 8
}

/// Confirms forgetting a Host from its context menu.
struct WarrenDesktopDeleteHostConfirmation: View {
    let hostName: String
    /// Deleting the window's own Host hands the window to this Mac.
    let isWindowHost: Bool
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        WarrenDesktopConfirmationDialog(
            title: "Delete host?",
            message: "\u{201C}\(hostName)\u{201D} will be removed from Warren's hosts. "
                + "Its sessions keep running on that machine."
                + (isWindowHost ? "\nThis window switches to this Mac." : ""),
            onCancel: onCancel,
            onConfirm: onConfirm
        )
    }
}
