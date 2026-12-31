import Foundation

// Cooperative namespacing only; not a security sandbox between guest binaries.
struct PLDataStore {
    enum StoreError: Error { case invalidName, unsafePath, unknownApp, snapshotLimit, destinationExists }
    let root: URL
    let registry: PLRegistry
    init(root: URL, registry: PLRegistry = .builtIn) { self.root = root; self.registry = registry }
    static func defaultStore(registry: PLRegistry = .builtIn) throws -> PLDataStore {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return PLDataStore(root: base.appendingPathComponent("PersonalLauncherData", isDirectory: true), registry: registry)
    }
    private func checked(_ url: URL) throws {
        // Reject symlink at managed path, even if dangling. Root parent is supplied by caller/OS.
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil { throw StoreError.unsafePath }
    }
    func directory(for id: PLSession) throws -> URL {
        guard registry.entry(id) != nil else { throw StoreError.unknownApp }
        try checked(root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let dir = root.appendingPathComponent(id.rawValue, isDirectory: true)
        try checked(dir)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    private func file(_ id: PLSession, _ name: String) throws -> URL {
        let bytes = Array(name.utf8)
        guard (1...128).contains(bytes.count), !name.hasPrefix("."), !name.contains(".."), bytes.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) || (48...57).contains($0) || [45,46,95].contains($0) }) else { throw StoreError.invalidName }
        let url = try directory(for: id).appendingPathComponent(name)
        try checked(url)
        return url
    }
    // Snapshot one cooperative app directory only. Never includes legacy defaults or caches.
    // Caller must quiesce the adapter before backing up; no restore or deletion in R11A.
    func snapshot(app id: PLSession, to destination: URL) throws {
        let fm = FileManager.default
        try checked(destination)
        guard !fm.fileExists(atPath: destination.path) else { throw StoreError.destinationExists }
        let dir = try directory(for: id)
        let urls = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey], options: [])
        guard urls.count <= 256 else { throw StoreError.snapshotLimit }
        var files: [String: Data] = [:]; var total = 0
        for url in urls {
            let name = url.lastPathComponent
            _ = try file(id, name)
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true, let size = values.fileSize, size >= 0, size <= 16 * 1024 * 1024 - total else { throw StoreError.snapshotLimit }
            let bytes = try Data(contentsOf: url)
            guard bytes.count == size else { throw StoreError.unsafePath }
            total += size; files[name] = bytes
        }
        let payload = Snapshot(schema: 1, appID: id.rawValue, files: files)
        let data = try JSONEncoder().encode(payload)
        try data.write(to: destination, options: .withoutOverwriting)
    }
    struct Snapshot: Codable { let schema: Int; let appID: String; let files: [String: Data] }
    func write(_ data: Data, app: PLSession, name: String) throws { try data.write(to: file(app, name), options: .atomic) }
    func read(app: PLSession, name: String) throws -> Data { try Data(contentsOf: file(app, name)) }
}
