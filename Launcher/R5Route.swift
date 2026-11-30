import Foundation

// One-shot, local-only request. Never stores arbitrary executable paths or app IDs.
struct R5Route {
    let root: URL
    private var request: URL { root.appendingPathComponent("next-launch.txt") }
    private static let token = Data("r5-cold-v1\n".utf8)
    enum Failure: Error { case invalidRequest }
    func arm() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try Self.token.write(to: request, options: .atomic)
    }
    func cancel() throws {
        if FileManager.default.fileExists(atPath: request.path) {
            try FileManager.default.removeItem(at: request)
        }
    }
    func consume() throws -> Bool {
        guard FileManager.default.fileExists(atPath: request.path) else { return false }
        // Delete before entering any native code. Even a crash must not repeat the request.
        let data = try Data(contentsOf: request)
        try FileManager.default.removeItem(at: request)
        guard data == Self.token else { throw Failure.invalidRequest }
        return true
    }
}
