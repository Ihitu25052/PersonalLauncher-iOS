import Foundation

// Stable internal IDs: never derive from a display name or version.
struct PLSession: Hashable, RawRepresentable {
    let rawValue: String
    init?(rawValue: String) {
        let bytes = Array(rawValue.utf8)
        guard (1...64).contains(bytes.count), (97...122).contains(bytes[0]),
              bytes.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }) else { return nil }
        self.rawValue = rawValue
    }
    static let translate = PLSession(rawValue: "translate")!
    static let tethercam = PLSession(rawValue: "tethercam")!
}
struct PLAdapter: Hashable, RawRepresentable {
    let rawValue: String
    init?(rawValue: String) {
        guard PLSession(rawValue: rawValue) != nil else { return nil }
        self.rawValue = rawValue
    }
    static let translate = PLAdapter(rawValue: "translate")!
    static let tethercam = PLAdapter(rawValue: "tethercam")!
}
struct PLAppEntry: Identifiable {
    let id: PLSession
    let title: String
    let symbol: String
    let sourceBundleID: String
    let iconAsset: String
    let adapter: PLAdapter
    var shortcutURL: URL { URL(string: "pllauncher-session://open/" + id.rawValue)! }
}
struct PLRegistry {
    let entries: [PLAppEntry]
    init?(_ entries: [PLAppEntry]) {
        guard Set(entries.map(\.id)).count == entries.count,
              Set(entries.map(\.sourceBundleID)).count == entries.count,
              Set(entries.map(\.adapter)).count == entries.count,
              entries.allSatisfy({ !$0.title.isEmpty && !$0.sourceBundleID.isEmpty }) else { return nil }
        self.entries = entries
    }
    static let builtIn = PLRegistry([
        .init(id: .translate, title: "Translate", symbol: "character.bubble", sourceBundleID: "com.psychologytest.offline", iconAsset: "PLTranslateIcon", adapter: .translate),
        .init(id: .tethercam, title: "TetherCam", symbol: "camera", sourceBundleID: "local.master.TetherCam", iconAsset: "PLTetherCamIcon", adapter: .tethercam)
    ])!
    func entry(_ id: PLSession) -> PLAppEntry? { entries.first { $0.id == id } }
    func route(_ url: URL) -> PLSession? {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false), c.scheme == "pllauncher-session", c.host == "open", c.query == nil, c.fragment == nil, c.user == nil, c.password == nil, c.port == nil,
              c.percentEncodedPath.hasPrefix("/"), let id = PLSession(rawValue: String(c.percentEncodedPath.dropFirst())), entry(id) != nil else { return nil }
        return id
    }
}
struct PLSessionState {
    let registry: PLRegistry
    private(set) var selected: PLSession?
    private(set) var mounted: Set<PLSession> = []
    init(registry: PLRegistry = .builtIn) { self.registry = registry }
    @discardableResult mutating func select(_ id: PLSession) -> Bool {
        guard registry.entry(id) != nil else { return false }
        mounted.insert(id); selected = id; return true
    }
    mutating func showMenu() { selected = nil }
    static func route(_ url: URL) -> PLSession? { PLRegistry.builtIn.route(url) }
}

extension PLAppEntry {
    static let netherLibrary = PLAppEntry(id: PLSession(rawValue: "app-4d712cdad067159f47f33b02")!, title: "NetherLibrary", symbol: "book.closed", sourceBundleID: "com.myvibecode.netherlibrary", iconAsset: "PLNetherLibraryIcon", adapter: PLAdapter(rawValue: "app-4d712cdad067159f47f33b02")!)
}
