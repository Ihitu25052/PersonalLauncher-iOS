import Foundation

enum PLSession: String, CaseIterable, Hashable { case translate, tethercam }
struct PLSessionState {
    private(set) var selected: PLSession?
    private(set) var mounted: Set<PLSession> = []
    mutating func select(_ id: PLSession) { mounted.insert(id); selected = id }
    mutating func showMenu() { selected = nil }
    static func route(_ url: URL) -> PLSession? {
        guard url.scheme == "pllauncher-session", url.host == "open", url.query == nil, url.fragment == nil, url.user == nil, url.password == nil, url.port == nil else { return nil }
        switch url.path { case "/translate": return .translate; case "/tethercam": return .tethercam; default: return nil }
    }
}
