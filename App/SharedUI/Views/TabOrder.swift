import SwiftUI

/// The main tabs: the tab bar on iPhone, the tab bar or sidebar on iPad and the sidebar
/// on the Mac. The raw values are what's saved for the tab order, so they never change.
enum MainTab: String, CaseIterable, Identifiable {
    case today, chart, cycles, share, sharedWithMe, settings

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .today: "Today"
        case .chart: "Chart"
        case .cycles: "Cycles"
        case .share: "Share"
        case .sharedWithMe: "Shared with me"
        case .settings: "Settings"
        }
    }

    var systemImage: String {
        switch self {
        case .today: "sun.horizon"
        case .chart: "chart.dots.scatter"
        case .cycles: "calendar"
        case .share: "person.2"
        case .sharedWithMe: "tray"
        case .settings: "gearshape"
        }
    }
}

/// The order of the main tabs, set in Settings › Tab Order (Sidebar Order on the Mac).
/// It's kept on each device, since an iPhone's tab bar and a Mac's sidebar can want
/// different orders. Saved as the tabs' raw values joined by commas; empty means the
/// default order.
enum TabOrder {
    static let key = "cana.tabs.order"

    static let defaultOrder = MainTab.allCases

    /// Every tab once, in the saved order. Names it doesn't know are dropped, and a tab
    /// missing from the saved order (one added in a later version) goes back to its
    /// place in the default order.
    static func decode(_ raw: String) -> [MainTab] {
        var order: [MainTab] = []
        for name in raw.split(separator: ",") {
            if let tab = MainTab(rawValue: String(name)), !order.contains(tab) {
                order.append(tab)
            }
        }
        for (index, tab) in defaultOrder.enumerated() where !order.contains(tab) {
            order.insert(tab, at: min(index, order.count))
        }
        return order
    }

    /// The saved form of an order; the default order saves as empty.
    static func encode(_ order: [MainTab]) -> String {
        order == defaultOrder ? "" : order.map(\.rawValue).joined(separator: ",")
    }

    static var saved: [MainTab] {
        decode(UserDefaults.standard.string(forKey: key) ?? "")
    }

    /// Moves tabs within the ones showing and keeps any hidden tab (Shared with me
    /// before anything is shared) where it was in the full order.
    static func moving(_ order: [MainTab], visible: [MainTab], fromOffsets source: IndexSet, toOffset destination: Int) -> [MainTab] {
        var moved = visible
        moved.move(fromOffsets: source, toOffset: destination)
        var next = moved.makeIterator()
        return order.map { visible.contains($0) ? (next.next() ?? $0) : $0 }
    }
}

/// Settings › Tab Order: drag the tabs into the order you want, or go back to the default.
struct TabOrderView: View {
    @Environment(ChartSession.self) private var session
    @AppStorage(TabOrder.key) private var savedOrder = ""

    private var order: [MainTab] { TabOrder.decode(savedOrder) }
    private var visible: [MainTab] { order.filter { session.showsTab($0) } }

    var body: some View {
        List {
            Section {
                ForEach(visible) { tab in
                    Label(tab.title, systemImage: tab.systemImage)
                }
                .onMove { source, destination in
                    savedOrder = TabOrder.encode(
                        TabOrder.moving(order, visible: visible, fromOffsets: source, toOffset: destination))
                }
            } footer: {
                Text(Self.footer)
            }
            Section {
                Button("Reset to Default Order") { savedOrder = "" }
                    .disabled(savedOrder.isEmpty)
            }
        }
        #if os(iOS)
        .environment(\.editMode, .constant(.active))
        #endif
        .navigationTitle(Self.title)
    }

    static var title: LocalizedStringKey {
        #if os(macOS)
        "Sidebar Order"
        #else
        "Tab Order"
        #endif
    }

    private static var footer: LocalizedStringKey {
        #if os(macOS)
        "Drag to change the order of the sidebar. The order is kept on this Mac."
        #else
        "Drag to change the order of the tabs. The order is kept on this device."
        #endif
    }
}

extension ChartSession {
    /// Shared with me shows only once someone has sent a cycle to this account.
    func showsTab(_ tab: MainTab) -> Bool {
        tab != .sharedWithMe || !receivedSnapshots.isEmpty
    }
}
