import Foundation

struct Module: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let kind: String
}
struct ModuleData: Codable, Equatable {
    var counter = 0
    var note = ""
}
struct Snapshot: Codable {
    let schema: Int
    let records: [String: ModuleData]
}
enum StoreError: Error { case invalidID, invalidBackup, unsupportedSchema }
struct PersistentStore {
    let root: URL
    init(root: URL) { self.root = root }
    static func valid(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 100 && id.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 } && id != "." && id != ".."
    }
    func location(_ id: String) throws -> URL {
        guard Self.valid(id) else { throw StoreError.invalidID }
        return root.appendingPathComponent(id, isDirectory: true).appendingPathComponent("state.json")
    }
    func read(_ id: String) throws -> ModuleData {
        let file = try location(id)
        if !FileManager.default.fileExists(atPath: file.path) { return ModuleData() }
        return try JSONDecoder().decode(ModuleData.self, from: Data(contentsOf: file))
    }
    func write(_ value: ModuleData, id: String) throws {
        let file = try location(id)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
    func backup() throws -> Snapshot {
        var records: [String: ModuleData] = [:]
        if FileManager.default.fileExists(atPath: root.path) {
            for item in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
                let id = item.lastPathComponent
                if Self.valid(id), FileManager.default.fileExists(atPath: try location(id).path) { records[id] = try read(id) }
            }
        }
        return Snapshot(schema: 1, records: records)
    }
}
