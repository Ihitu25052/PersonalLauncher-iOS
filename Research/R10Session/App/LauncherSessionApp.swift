import SwiftUI
import UIKit

private struct PLSessionVisibleKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var plSessionVisible: Bool {
        get { self[PLSessionVisibleKey.self] }
        set { self[PLSessionVisibleKey.self] = newValue }
    }
}

@main
struct LauncherSessionApp: App {
    var body: some Scene { WindowGroup { SessionRoot() } }
}

struct SessionRoot: View {
    @State private var state = PLSessionState()
    var body: some View {
        ZStack {
            if state.mounted.contains(.translate) {
                ContentView()
                    .environment(\.plSessionVisible, state.selected == .translate)
                    .opacity(state.selected == .translate ? 1 : 0)
                    .allowsHitTesting(state.selected == .translate)
                    .accessibilityHidden(state.selected != .translate)
                    .zIndex(state.selected == .translate ? 1 : 0)
            }
            if state.mounted.contains(.tethercam) {
                CameraScreen()
                    .environment(\.plSessionVisible, state.selected == .tethercam)
                    .opacity(state.selected == .tethercam ? 1 : 0)
                    .allowsHitTesting(state.selected == .tethercam)
                    .accessibilityHidden(state.selected != .tethercam)
                    .zIndex(state.selected == .tethercam ? 1 : 0)
            }
            if state.selected == nil {
                VStack(spacing: 16) {
                    Text("PL Session Lab").font(.title.bold())
                    Text("R10.2 • retained sessions").foregroundStyle(.secondary)
                    Text("Select an app. Both remain mounted after first opening.").multilineTextAlignment(.center)
                    Button("Copy Translate URL") { UIPasteboard.general.string = "pllauncher-session://open/translate" }
                    Button("Copy TetherCam URL") { UIPasteboard.general.string = "pllauncher-session://open/tethercam" }
                    Text("Experimental. Do not use important files.").font(.caption).foregroundStyle(.secondary)
                }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black).zIndex(2)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack(spacing: 12) {
                Button { state.showMenu() } label: { Image(systemName: "square.grid.2x2") }.accessibilityLabel("Launcher menu")
                Button("Translate") { state.select(.translate) }.tint(state.selected == .translate ? .white : .blue)
                Button("TetherCam") { state.select(.tethercam) }.tint(state.selected == .tethercam ? .white : .blue)
                Spacer(minLength: 0)
            }.padding(.horizontal, 12).padding(.vertical, 8).background(.ultraThinMaterial)
        }
        .preferredColorScheme(.dark)
        .onOpenURL { url in if let id = PLSessionState.route(url) { state.select(id) } }
    }
}
