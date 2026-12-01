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
    @State private var controlAnchor = CGPoint(x: 1, y: 0.5)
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
                    edgeSwitcher(in: proxy.size)
                }
                .coordinateSpace(name: "PLFloatingArea")
            }
        }
        .preferredColorScheme(activeColorScheme)
        .onOpenURL { url in if let id = state.registry.route(url) { select(id) } }
    }

    private func edgeSwitcher(in size: CGSize) -> some View {
        let anchor = PLEdgeSwitcherLayout.draggedAnchor(in: size,
            from: controlAnchor, translation: dragOffset)
        let open = switcherOpen && dragOffset == .zero
        let layout = PLEdgeSwitcherLayout(in: size, anchor: anchor,
            open: open, appCount: state.registry.entries.count)
        return ZStack {
            if open {
                Color.black.opacity(0.16)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { switcherOpen = false }
                    .accessibilityHidden(true)

                ScrollView {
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
                    .padding(12)
                }
                .scrollIndicators(.hidden)
                .frame(width: layout.panelWidth, height: layout.panelHeight)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
                .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.primary.opacity(0.14), lineWidth: 1) }
                .shadow(color: .black.opacity(0.18), radius: 8, x: 0, y: 3)
                .position(layout.panelCenter)
                .zIndex(1)
            }

            Button { switcherOpen.toggle() } label: {
                Image(systemName: layout.chevron)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)
                    .frame(width: layout.tagWidth, height: layout.tagHeight)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 9))
                    .overlay { RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.18), lineWidth: 1) }
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(open ? "Close app switcher" : "Open app switcher")
            .accessibilityHint("Drag along either screen edge to move the tab.")
            .highPriorityGesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .named("PLFloatingArea"))
                    .updating($dragOffset) { value, offset, _ in offset = value.translation }
                    .onEnded { value in
                        switcherOpen = false
                        controlAnchor = PLEdgeSwitcherLayout.draggedAnchor(in: size,
                            from: controlAnchor, translation: value.translation)
                    }
            )
            .position(layout.tagCenter)
            .zIndex(2)
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeInOut(duration: 0.18), value: open)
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


// MARK: - Edge switcher geometry (pure Foundation-compatible values)
private struct PLEdgeSwitcherLayout {
    let tagWidth: CGFloat
    let tagHeight: CGFloat
    let panelWidth: CGFloat
    let panelHeight: CGFloat
    let tagCenter: CGPoint
    let panelCenter: CGPoint
    let chevron: String

    private static func clamp(_ value: CGFloat, _ lower: CGFloat, _ upper: CGFloat) -> CGFloat {
        min(max(value, lower), upper)
    }

    private static func tagSize(in size: CGSize) -> CGSize {
        CGSize(width: min(24, max(0, size.width)), height: min(56, max(0, size.height)))
    }

    private static func centerY(in size: CGSize, anchor: CGPoint) -> CGFloat {
        let half = tagSize(in: size).height / 2
        return half + max(0, size.height - 2 * half) * clamp(anchor.y, 0, 1)
    }

    static func draggedAnchor(in size: CGSize, from anchor: CGPoint, translation: CGSize) -> CGPoint {
        let width = max(0, size.width)
        let half = tagSize(in: size).width / 2
        let left = anchor.x < 0.5
        let baseX = left ? half : width - half
        let x = baseX + translation.width
        let side: CGFloat = x == width / 2 ? (left ? 0 : 1) : (x < width / 2 ? 0 : 1)
        let range = max(0, size.height - tagSize(in: size).height)
        let y = range > 0 ? clamp((centerY(in: size, anchor: anchor) + translation.height - tagSize(in: size).height / 2) / range, 0, 1) : clamp(anchor.y, 0, 1)
        return CGPoint(x: side, y: y)
    }

    init(in size: CGSize, anchor: CGPoint, open: Bool, appCount: Int) {
        let width = max(0, size.width), height = max(0, size.height)
        let tag = Self.tagSize(in: size)
        let left = anchor.x < 0.5
        let y = Self.centerY(in: size, anchor: anchor)
        tagWidth = tag.width
        tagHeight = tag.height
        panelWidth = min(210, max(0, width - tag.width))
        panelHeight = min(CGFloat(max(0, appCount)) * 44 + 84, max(0, height - 12))
        let inset = open ? panelWidth : 0
        tagCenter = CGPoint(x: left ? inset + tag.width / 2 : width - inset - tag.width / 2, y: y)
        panelCenter = CGPoint(x: left ? panelWidth / 2 : width - panelWidth / 2,
            y: Self.clamp(y, panelHeight / 2, height - panelHeight / 2))
        chevron = (left != open) ? "chevron.right" : "chevron.left"
    }
}
