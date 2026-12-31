import SwiftUI

// Compile-time integration point. Only reviewed source adapters are added here.
// Never instantiate a foreign UIApplicationMain or load an arbitrary IPA.
@MainActor
struct PLSourceAdapter {
    let entry: PLAppEntry
    let makeView: () -> AnyView
}

@MainActor
enum PLAdditionalAdapters {
    // Add a reviewed adapter with a unique ID and view factory in one place.
    static let approved: [PLSourceAdapter] = [PLSourceAdapter(entry: .netherLibrary, makeView: { AnyView(PLNetherLibraryView()) }), PLSourceAdapter(entry: .netTimer, makeView: { AnyView(PLNetTimerView()) }), PLSourceAdapter(entry: .netherNav, makeView: { AnyView(PLNetherNavView()) })]
    static let registry = PLRegistry(PLRegistry.builtIn.entries + approved.map(\.entry)) ?? .builtIn
    static func view(_ adapter: PLAdapter) -> AnyView {
        guard registry.entries.contains(where: { $0.adapter == adapter }),
              let item = approved.first(where: { $0.entry.adapter == adapter }) else {
            return AnyView(Text("Adapter unavailable"))
        }
        return item.makeView()
    }
}

private extension PLAppEntry {
    static let netTimer = PLAppEntry(id: PLSession(rawValue: "nettimer")!, title: "NetTimer", symbol: "timer", sourceBundleID: "com.myvibecode.nettimer", iconAsset: "PLNetTimerIcon", adapter: PLAdapter(rawValue: "nettimer")!)
    static let netherNav = PLAppEntry(id: PLSession(rawValue: "nethernav")!, title: "Nether Navigation", symbol: "location.north.line.fill", sourceBundleID: "local.nethernav.app", iconAsset: "PLNetherNavIcon", adapter: PLAdapter(rawValue: "nethernav")!)
}
