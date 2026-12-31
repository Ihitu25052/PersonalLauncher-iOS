import SwiftUI
import Foundation
import ImageIO

@MainActor final class LibraryStore: ObservableObject {
    @Published private(set) var snapshot = LibrarySnapshot()
    @Published private(set) var user = UserState()
    @Published private(set) var blocked: String?
    private(set) var index = SearchIndex(LibrarySnapshot())
    private var location: URL?
    private var previous: URL? { location?.deletingLastPathComponent().appendingPathComponent("previous.json") }
    init() {
        do {
            let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("NetherLibrary", isDirectory: true)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            let url = root.appendingPathComponent("library.json"); location = url
            if FileManager.default.fileExists(atPath:url.path) { let b = try LibraryEngine.decodeBackup(Self.read(url, limit:LibraryEngine.snapshotLimit)); try Self.checkImages(b.library); install(b) }
        } catch { blocked = "Cannot read library. Original file retained. \(error.localizedDescription)" }
    }
    private func install(_ b: Backup) { index = SearchIndex(b.library); snapshot = b.library; user = b.user; blocked = nil }
    static func read(_ url: URL, limit: Int) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource(); defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let h = try FileHandle(forReadingFrom: url); defer { try? h.close() }
        var all = Data()
        while all.count <= limit {
            let chunk = try h.read(upToCount: min(1024*1024, limit + 1 - all.count)) ?? Data()
            if chunk.isEmpty { break }; all.append(chunk)
        }
        guard all.count <= limit else { throw LibraryError("File exceeds size limit") }; return all
    }
    static func checkImages(_ s: LibrarySnapshot) throws {
        for n in s.nodes.values {
            guard let img = n.image else { continue }
            guard let data = img.data, let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(src) == 1,
                let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
                let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int,
                w > 0, h > 0, w <= 4096, h <= 4096, w*h <= 12_000_000,
                CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:128] as CFDictionary) != nil
            else { throw LibraryError("Invalid image dimensions or decode: \(n.id)") }
        }
    }
    func prepare(_ data: Data) throws -> PreparedImport {
        guard blocked == nil else { throw LibraryError("Restore or recover the library first") }
        let p = try LibraryEngine.prepare(LibraryEngine.decodePackage(data), against: snapshot)
        try Self.checkImages(p.snapshot); _ = try LibraryEngine.encodeBackup(Backup(library:p.snapshot,user:user)); return p
    }
    func commit(_ p: PreparedImport, expected: LibrarySnapshot) throws {
        guard blocked == nil, snapshot == expected else { throw LibraryError("Library changed; preview the file again") }
        try save(Backup(library:p.snapshot,user:user), preservePrevious:true)
    }
    func restore(_ b: Backup) throws { try LibraryEngine.validateBackup(b); try Self.checkImages(b.library); try save(b, preservePrevious:true) }
    func readPrevious() throws -> Backup { guard let url = previous else { throw LibraryError("No recovery file") }; return try LibraryEngine.decodeBackup(Self.read(url, limit:LibraryEngine.snapshotLimit)) }
    func export() throws -> Data { guard blocked == nil else { throw LibraryError("Library unreadable; do not export an empty replacement") }; return try LibraryEngine.encodeBackup(Backup(library:snapshot,user:user)) }
    func updateUser(_ change: (inout UserState)->Void) throws { guard blocked == nil else {throw LibraryError("Library unavailable")}; var u = user; change(&u); let b = Backup(library:snapshot,user:u); try LibraryEngine.validateBackup(b); try save(b, preservePrevious:false) }
    private func save(_ b: Backup, preservePrevious: Bool) throws {
        guard let url = location else { throw LibraryError("No writable storage") }
        let data = try LibraryEngine.encodeBackup(b)
        if preservePrevious && FileManager.default.fileExists(atPath:url.path) {
            // Preserve even a damaged original, but never overwrite an existing recovery with damaged bytes.
            if blocked == nil, let previous { let old = try Self.read(url, limit:LibraryEngine.snapshotLimit); try old.write(to:previous,options:.atomic) }
            else { let damaged = url.deletingLastPathComponent().appendingPathComponent("damaged-\(UUID().uuidString).json"); try FileManager.default.copyItem(at:url,to:damaged) }
        }
        try data.write(to:url, options:.atomic)
        if snapshot != b.library { install(b) } else { user = b.user; blocked = nil }
    }
}
