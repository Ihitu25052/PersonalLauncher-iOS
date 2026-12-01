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

@MainActor
struct SessionRoot: View {
    @State private var state = PLSessionState(registry: PLAdditionalAdapters.registry)
    @State private var controlAnchor = CGPoint(x: 0, y: 0.08)
    @GestureState private var dragOffset = CGSize.zero
    @State private var switcherOpen = false
    @AppStorage("pl.netherlibrary.theme") private var netherTheme = "system"
    private var activeColorScheme: ColorScheme? {
        guard state.selected == PLAppEntry.netherLibrary.id else { return .dark }
        switch netherTheme { case "dark": return .dark; case "light": return .light; default: return nil }
    }
    var body: some View {
        ZStack {
            ForEach(state.registry.entries) { app in
                if state.mounted.contains(app.id) {
                    mountedApp(app.adapter)
                        .environment(\.plSessionVisible, state.selected == app.id)
                        .opacity(state.selected == app.id ? 1 : 0)
                        .allowsHitTesting(state.selected == app.id)
                        .accessibilityHidden(state.selected != app.id)
                        .zIndex(state.selected == app.id ? 1 : 0)
                }
            }
            if state.selected == nil {
                VStack(spacing: 16) {
                    Text("PL Session Lab").font(.title.bold())
                    Text("R11C • retained sessions").foregroundStyle(.secondary)
                    ForEach(state.registry.entries) { app in
                        Button { select(app.id) } label: { Label(app.title, systemImage: app.symbol).frame(maxWidth: .infinity) }
                            .buttonStyle(.borderedProminent)
                        HStack {
                            Button("Copy \(app.title) URL") { UIPasteboard.general.string = app.shortcutURL.absoluteString }
                            if let image = UIImage(named: app.iconAsset) {
                                ShareLink(item: Image(uiImage: image), preview: SharePreview(app.title, image: Image(uiImage: image))) { Label("Icon", systemImage: "square.and.arrow.up") }
                            }
                        }.font(.caption)
                    }
                    Text("Select an app. Apps remain mounted after first opening.").multilineTextAlignment(.center)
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
                            ForEach(state.registry.entries) { app in
                                appChoice(app.id, title: app.title, symbol: app.symbol)
                            }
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
        .preferredColorScheme(activeColorScheme)
        .onOpenURL { url in if let id = state.registry.route(url) { select(id) } }
    }

    @ViewBuilder private func mountedApp(_ adapter: PLAdapter) -> some View {
        switch adapter {
        case .translate: ContentView()
        case .tethercam: CameraScreen()
        default: PLAdditionalAdapters.view(adapter)
        }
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
