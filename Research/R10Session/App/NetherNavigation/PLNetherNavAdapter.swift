import SwiftUI

// PersonalLauncher adapter for Nether Navigation 1.0.0 (source: Ihitu25052/nether-navigation @ 7c97f68).
// Replaces the standalone app's @main NetherNavApp: same model, same screen, hosted as a retained session.
@MainActor
struct PLNetherNavView: View {
    @ObservedObject private var model = PLNNNavModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some View {
        PLNNContentView()
            .environmentObject(model)
            .onChange(of: phase) { _, p in if p == .active { model.watch.wake() } }
    }

    /// pllauncher-session://nethernav/go?text=…[&start=1] — the standalone app's nethernav://go link,
    /// moved under the launcher's own scheme so it never fights an installed standalone Nether Nav.
    static func handle(_ url: URL) -> Bool {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.scheme == "pllauncher-session", c.host == "nethernav", c.path == "/go" else { return false }
        PLNNNavModel.shared.handle(url: url)
        return true
    }
}
