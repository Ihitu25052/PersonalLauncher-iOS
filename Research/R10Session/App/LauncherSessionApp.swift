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
    @State private var controlAnchor = CGPoint(x: 0, y: 0.08)
    @GestureState private var dragOffset = CGSize.zero
    @State private var switcherOpen = false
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
                    Text("R10.3 • retained sessions").foregroundStyle(.secondary)
                    Button { select(.translate) } label: { Label("Translate", systemImage: "character.bubble").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Button { select(.tethercam) } label: { Label("TetherCam", systemImage: "camera").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Text("Select an app. Both remain mounted after first opening.").multilineTextAlignment(.center)
                    Button("Copy Translate URL") { UIPasteboard.general.string = "pllauncher-session://open/translate" }
                    Button("Copy TetherCam URL") { UIPasteboard.general.string = "pllauncher-session://open/tethercam" }
                    Text("Experimental. Do not use important files.").font(.caption).foregroundStyle(.secondary)
                }.padding().frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black).zIndex(2)
            }
        }
        .overlay {
            if state.selected != nil {
                GeometryReader { proxy in
                    let base = FloatingControlLayout.center(in: proxy.size, anchor: controlAnchor)
                    let point = FloatingControlLayout.bounded(in: proxy.size,
                        point: CGPoint(x: base.x + dragOffset.width, y: base.y + dragOffset.height))
                    Button { switcherOpen.toggle() } label: {
                        Image(systemName: "square.grid.2x2")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: FloatingControlLayout.diameter, height: FloatingControlLayout.diameter)
                            .background(.black.opacity(0.72), in: Circle())
                            .overlay { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Switch app")
                    .accessibilityHint("Opens the launcher app list. Drag to move the button.")
                    .highPriorityGesture(
                        DragGesture(minimumDistance: 12, coordinateSpace: .named("PLFloatingArea"))
                            .updating($dragOffset) { value, offset, _ in offset = value.translation }
                            .onEnded { value in
                                switcherOpen = false
                                controlAnchor = FloatingControlLayout.snappedAnchor(in: proxy.size,
                                    point: CGPoint(x: base.x + value.translation.width, y: base.y + value.translation.height))
                            }
                    )
                    .popover(isPresented: $switcherOpen, attachmentAnchor: .rect(.bounds), arrowEdge: controlAnchor.x == 0 ? .leading : .trailing) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Switch app").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            appChoice(.translate, title: "Translate", symbol: "character.bubble")
                            appChoice(.tethercam, title: "TetherCam", symbol: "camera")
                            Divider()
                            Button { switcherOpen = false; state.showMenu() } label: {
                                Label("Launcher menu", systemImage: "square.grid.2x2")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }.buttonStyle(.plain).padding(.vertical, 6)
                        }
                        .padding(14)
                        .frame(width: 210)
                        .presentationCompactAdaptation(.popover)
                    }
                    .position(point)
                }
                .coordinateSpace(name: "PLFloatingArea")
            }
        }
        .preferredColorScheme(.dark)
        .onOpenURL { url in if let id = PLSessionState.route(url) { select(id) } }
    }

    private func select(_ id: PLSession) {
        switcherOpen = false
        state.select(id)
    }

    private func appChoice(_ id: PLSession, title: String, symbol: String) -> some View {
        Button { select(id) } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                if state.selected == id { Image(systemName: "checkmark").foregroundStyle(.blue) }
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}
