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
        .onOpenURL { url in
            if let id = state.registry.route(url) { select(id) }
            else if PLNetherNavView.handle(url) { select(PLSession(rawValue: "nethernav")!) }
        }
    }

    private func edgeSwitcher(in size: CGSize) -> some View {
        let anchor = PLEdgeSwitcherLayout.draggedAnchor(in: size,
            from: controlAnchor, translation: dragOffset)
        let open = switcherOpen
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

            Color.clear
                .frame(width: layout.tagWidth, height: layout.tagHeight)
                .overlay(alignment: anchor.x < 0.5 ? .leading : .trailing) {
                    Capsule()
                        .fill(Color.primary.opacity(0.38))
                        .frame(width: min(4, layout.tagWidth), height: min(44, layout.tagHeight))
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(open ? "Close app switcher" : "Open app switcher")
                .accessibilityHint("Swipe toward the center to open. Drag vertically to move; hold then drag to change sides.")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { switcherOpen.toggle() }
                .highPriorityGesture(handleGesture(in: size))
            .position(layout.tagCenter)
            .zIndex(2)
        }
        .frame(width: size.width, height: size.height)
        .animation(.easeInOut(duration: 0.18), value: open)
    }

    private func handleGesture(in size: CGSize) -> some Gesture {
        let reposition = LongPressGesture(minimumDuration: 0.35, maximumDistance: 10)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("PLFloatingArea")))
        let swipe = DragGesture(minimumDistance: 8, coordinateSpace: .named("PLFloatingArea"))
        return reposition.exclusively(before: swipe)
            .updating($dragOffset) { value, offset, _ in
                switch value {
                case .first(.second(true, let drag?)):
                    offset = drag.translation
                case .second(let drag):
                    offset = PLEdgeSwitcherLayout.verticalTranslation(drag.translation)
                default:
                    offset = .zero
                }
            }
            .onEnded { value in
                switch value {
                case .first(.second(true, let drag?)):
                    // A deliberate hold-and-drag can move to either edge.
                    switcherOpen = false
                    controlAnchor = PLEdgeSwitcherLayout.draggedAnchor(in: size,
                        from: controlAnchor, translation: drag.translation)
                case .second(let drag):
                    switch PLEdgeSwitcherLayout.action(for: drag.translation,
                        from: controlAnchor, open: switcherOpen) {
                    case .open: switcherOpen = true
                    case .close: switcherOpen = false
                    case .move:
                        controlAnchor = PLEdgeSwitcherLayout.draggedAnchor(in: size,
                            from: controlAnchor, translation: PLEdgeSwitcherLayout.verticalTranslation(drag.translation))
                    case .none: break
                    }
                default: break
                }
            }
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

    enum Action: Equatable { case open, close, move, none }

    static func verticalTranslation(_ translation: CGSize) -> CGSize {
        abs(translation.height) >= abs(translation.width)
            ? CGSize(width: 0, height: translation.height) : .zero
    }

    static func action(for translation: CGSize, from anchor: CGPoint, open: Bool) -> Action {
        let dx = translation.width, dy = translation.height
        if abs(dy) >= abs(dx) { return abs(dy) >= 8 ? .move : .none }
        let inward = anchor.x < 0.5 ? dx : -dx
        if !open && inward >= 28 { return .open }
        if open && inward <= -28 { return .close }
        return .none
    }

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
    }
}
