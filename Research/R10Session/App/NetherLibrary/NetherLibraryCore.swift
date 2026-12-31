import Foundation

public typealias LocalText = [String: String]
public enum NodeKind: String, Codable, CaseIterable {
    case field, person, section, article, theory, concept, work, method, instrument, research_direction
    case problem, disorder, technique, exercise, protocol_guide
    public var isContainer: Bool { self == .field || self == .person || self == .section || self == .problem || self == .disorder }
    public var requiresV2: Bool { [.problem,.disorder,.technique,.exercise,.protocol_guide].contains(self) }
    public var isPractice: Bool { requiresV2 || self == .method || self == .instrument }
}
public struct Source: Codable, Equatable, Identifiable {
    public var id: String; public var revision: Int; public var author: String; public var title: String
    public var year: String?; public var locator: String?; public var doi: String?; public var url: String?
    public var citation: String { [author, year, title, locator, doi].compactMap{$0}.filter{ !$0.isEmpty }.joined(separator: ". ") }
}
public struct Picture: Codable, Equatable {
    public var mimeType: String; public var base64: String; public var credit: String; public var license: String; public var sourceURL: String?
    public var data: Data? { Data(base64Encoded: base64) }
}
public enum BlockKind: String, Codable { case heading, paragraph, quote, list, callout }
public enum ClaimKind: String, Codable { case original, interpretation, evidence, proposal }
public struct ContentBlock: Codable, Equatable {
    public var kind: BlockKind; public var text: LocalText; public var claim: ClaimKind; public var sourceRefs: [String]
}
public enum RelationKind: String, Codable { case related_to, authored_by, develops, applies_to, critiques }
public struct Relation: Codable, Equatable {
    public var targetId: String; public var kind: RelationKind; public var sourceRefs: [String]
}
public struct Node: Codable, Equatable, Identifiable {
    public var id: String; public var revision: Int; public var type: NodeKind; public var titles: LocalText
    public var aliases: [String]; public var summary: LocalText; public var parentIds: [String]; public var relations: [Relation]
    public var blocks: [ContentBlock]; public var sourceRefs: [String]; public var reviewStatus: String
    public var image: Picture?; public var years: String?
    public func title(_ lang: String) -> String { localized(titles, lang) }
    public func subtitle(_ lang: String) -> String { localized(titles.filter{$0.key != lang}, lang) }
}
public func localized(_ text: LocalText, _ lang: String) -> String {
    text[lang] ?? text["ru"] ?? text["vi"] ?? text["en"] ?? ""
}
public struct KnowledgePackage: Codable, Equatable {
    public var schemaVersion: Int; public var packageId: String; public var packageVersion: Int
    public var createdAt: String; public var mode: String; public var nodes: [Node]; public var sources: [Source]
}
public struct LibraryError: LocalizedError, Equatable {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}
public struct ImportReport: Equatable {
    public var added = 0; public var updated = 0; public var unchanged = 0; public var stale = 0
    public var sourcesAdded = 0; public var sourcesUpdated = 0; public var sourcesUnchanged = 0; public var sourcesStale = 0
}
public struct LibrarySnapshot: Codable, Equatable {
    public var schemaVersion = 1; public var nodes: [String: Node] = [:]; public var sources: [String: Source] = [:]
    public init() {}
}
public struct UserState: Codable, Equatable {
    public var history: [String] = []; public var bookmarks: Set<String> = []; public var notes: [String: String] = [:]
    public init() {}
    public mutating func record(_ query: String) {
        let q = String(query.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        guard !q.isEmpty else { return }; history.removeAll { $0 == q }; history.insert(String(q.prefix(300)), at: 0); history = Array(history.prefix(100))
    }
}
public struct Backup: Codable {
    public var format = "netherlibrary-backup"; public var schemaVersion = 1; public var library: LibrarySnapshot; public var user: UserState
    public init(library: LibrarySnapshot, user: UserState) { self.library = library; self.user = user; self.schemaVersion = library.schemaVersion }
}
public struct PreparedImport { public let snapshot: LibrarySnapshot; public let report: ImportReport }

public enum LibraryEngine {
    public static let packageLimit = 32 * 1024 * 1024
    public static let snapshotLimit = 128 * 1024 * 1024
    static let languages = Set(["ru", "vi", "en"])
    static func require(_ condition: @autoclosure () -> Bool, _ message: String) throws { if !condition() { throw LibraryError(message) } }
    static func validId(_ id: String) -> Bool { id.range(of: "^[a-z][a-z0-9._-]{1,95}$", options: .regularExpression) != nil }
    static func nonblank(_ s: String) -> Bool { !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    static func checkText(_ t: LocalText, required: Bool, limit: Int) throws {
        try require(!required || !t.isEmpty, "Missing localized text")
        try require(t.allSatisfy{ languages.contains($0.key) && nonblank($0.value) && $0.value.utf8.count <= limit }, "Invalid language or text length")
    }
    static func safeURL(_ value: String?) -> Bool {
        guard let value else { return true }
        guard let c = URLComponents(string: value), let scheme = c.scheme?.lowercased(), let host = c.host else { return false }
        return ["http","https"].contains(scheme) && !host.isEmpty && c.user == nil && c.password == nil && value.utf8.count <= 2048
    }
    public static func decodePackage(_ data: Data) throws -> KnowledgePackage {
        try require(data.count <= packageLimit, "Package exceeds 32 MiB")
        return try JSONDecoder().decode(KnowledgePackage.self, from: data)
    }
    public static func prepare(_ package: KnowledgePackage, against old: LibrarySnapshot, allowTest: Bool = false) throws -> PreparedImport {
        try require([1,2].contains(package.schemaVersion), "Unsupported schema version")
        try require(package.schemaVersion == 2 || !package.nodes.contains(where: {$0.type.requiresV2}), "Practice types require schema 2")
        try require(validId(package.packageId) && package.packageVersion > 0 && ISO8601DateFormatter().date(from: package.createdAt) != nil, "Invalid package metadata")
        try require(package.mode == "production" || (allowTest && package.mode == "test"), "TEST package not allowed in production library")
        try require(!package.nodes.isEmpty || !package.sources.isEmpty, "Empty package")
        try require(Set(package.nodes.map(\.id)).count == package.nodes.count, "Duplicate node IDs in package")
        try require(Set(package.sources.map(\.id)).count == package.sources.count, "Duplicate source IDs in package")
        var next = old; next.schemaVersion = max(old.schemaVersion,package.schemaVersion); var report = ImportReport()
        for s in package.sources {
            try validateSource(s)
            if let prior = next.sources[s.id] {
                if s.revision < prior.revision { report.sourcesStale += 1 }
                else if s.revision == prior.revision { try require(s == prior, "Source revision conflict: \(s.id)"); report.sourcesUnchanged += 1 }
                else { next.sources[s.id] = s; report.sourcesUpdated += 1 }
            } else { next.sources[s.id] = s; report.sourcesAdded += 1 }
        }
        for n in package.nodes {
            try validateNode(n, allowTest: allowTest)
            if let prior = next.nodes[n.id] {
                try require(n.type == prior.type, "Node type cannot change: \(n.id)")
                if n.revision < prior.revision { report.stale += 1 }
                else if n.revision == prior.revision { try require(n == prior, "Node revision conflict: \(n.id)"); report.unchanged += 1 }
                else { next.nodes[n.id] = n; report.updated += 1 }
            } else { next.nodes[n.id] = n; report.added += 1 }
        }
        try validate(next, allowTest: allowTest)
        return PreparedImport(snapshot: next, report: report)
    }
    static func validateSource(_ s: Source) throws {
        try require(validId(s.id) && s.revision > 0 && nonblank(s.author) && nonblank(s.title), "Invalid source: \(s.id)")
        try require([s.author,s.title,s.year ?? "",s.locator ?? "",s.doi ?? ""].allSatisfy{$0.utf8.count <= 8192} && safeURL(s.url), "Invalid source metadata: \(s.id)")
    }
    static func validateNode(_ n: Node, allowTest: Bool) throws {
        try require(validId(n.id) && n.revision > 0, "Invalid node ID/revision: \(n.id)")
        try require(n.reviewStatus == "verified" || (allowTest && n.reviewStatus == "test"), "Unreviewed node: \(n.id)")
        try checkText(n.titles, required:true, limit:1024); try checkText(n.summary, required:false, limit:65536)
        try require(n.aliases.count <= 100 && n.aliases.allSatisfy{nonblank($0) && $0.utf8.count <= 512}, "Invalid aliases: \(n.id)")
        try require(n.parentIds.count <= 100 && Set(n.parentIds).count == n.parentIds.count && !n.parentIds.contains(n.id), "Invalid parents: \(n.id)")
        try require(n.relations.count <= 500 && n.blocks.count <= 1000 && n.sourceRefs.count <= 500, "Record too large: \(n.id)")
        if n.type == .field || n.type == .person { try require(n.parentIds.isEmpty, "Field/person must be a root: \(n.id)") }
        else if !n.type.requiresV2 { try require(!n.parentIds.isEmpty, "Missing parent: \(n.id)") }
        if !n.type.isContainer { try require(!n.blocks.isEmpty, "Empty article: \(n.id)") }
        if n.reviewStatus == "verified" { try require(!n.sourceRefs.isEmpty, "Missing node sources: \(n.id)") }
        for b in n.blocks {
            try checkText(b.text, required:true, limit:65536)
            if n.reviewStatus == "verified" && b.kind != .heading && b.claim != .proposal { try require(!b.sourceRefs.isEmpty, "Missing block citation: \(n.id)") }
        }
        if let image = n.image {
            try require(nonblank(image.credit) && nonblank(image.license) && safeURL(image.sourceURL), "Missing image rights: \(n.id)")
            try require(image.base64.utf8.count <= 3_000_000, "Image too large: \(n.id)")
            guard let d = image.data else { throw LibraryError("Invalid image data: \(n.id)") }
            let png = image.mimeType == "image/png" && d.starts(with: [137,80,78,71,13,10,26,10]); let jpg = image.mimeType == "image/jpeg" && d.starts(with: [255,216,255])
            try require(d.count <= 2*1024*1024 && (png || jpg), "Unsupported image: \(n.id)")
        }
    }
    public static func validate(_ s: LibrarySnapshot, allowTest: Bool = false) throws {
        try require([1,2].contains(s.schemaVersion) && s.nodes.count <= 50000 && s.sources.count <= 50000, "Unsupported or oversized library")
        for (k,v) in s.sources { try require(k == v.id, "Source key mismatch"); try validateSource(v) }
        for (k,n) in s.nodes {
            try require(k == n.id, "Node key mismatch"); try require(s.schemaVersion == 2 || !n.type.requiresV2, "Practice types require schema 2"); try validateNode(n, allowTest: allowTest)
            for p in n.parentIds { try require(s.nodes[p]?.type.isContainer == true, "Missing/non-container parent \(p) for \(k)") }
            for r in n.relations { try require(r.targetId != k && s.nodes[r.targetId] != nil, "Invalid link \(r.targetId) from \(k)"); if n.reviewStatus == "verified" && r.kind != .related_to { try require(!r.sourceRefs.isEmpty,"Missing relation citation: \(k)") } }
            let refs = n.sourceRefs + n.blocks.flatMap(\.sourceRefs) + n.relations.flatMap(\.sourceRefs)
            for r in refs { try require(s.sources[r] != nil, "Missing source \(r) for \(k)") }
        }
        // Kahn topological check, iterative; shared descendants allowed, cycles rejected.
        var degree = s.nodes.mapValues { $0.parentIds.count }; var children: [String:[String]] = [:]
        for n in s.nodes.values { for p in n.parentIds { children[p, default: []].append(n.id) } }
        var queue = degree.filter{$0.value == 0}.map(\.key); var i = 0
        while i < queue.count { let id = queue[i]; i += 1; for c in children[id,default:[]] { degree[c,default:0] -= 1; if degree[c] == 0 { queue.append(c) } } }
        try require(i == s.nodes.count, "Containment cycle detected")
    }
    public static func validateBackup(_ backup: Backup) throws {
        try require(backup.format == "netherlibrary-backup" && [1,2].contains(backup.schemaVersion) && backup.schemaVersion == backup.library.schemaVersion, "Unsupported backup")
        try validate(backup.library)
        try require(backup.user.history.count <= 100 && backup.user.history.allSatisfy{$0.count <= 300}, "Invalid history")
        try require(backup.user.bookmarks.allSatisfy{backup.library.nodes[$0] != nil} && backup.user.notes.allSatisfy{backup.library.nodes[$0.key] != nil && $0.value.utf8.count <= 65536}, "Invalid user references")
    }
    public static func encodeBackup(_ backup: Backup) throws -> Data {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; let data = try e.encode(backup)
        try require(data.count <= snapshotLimit, "Library exceeds 128 MiB MVP storage cap")
        return data
    }
    public static func decodeBackup(_ data: Data) throws -> Backup {
        try require(data.count <= snapshotLimit, "Backup too large")
        let b = try JSONDecoder().decode(Backup.self, from: data); try validateBackup(b); return b
    }
}
public func normalized(_ s: String) -> String {
    s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
      .replacingOccurrences(of: "đ", with: "d").replacingOccurrences(of: "ё", with: "е").lowercased()
}
public struct SearchIndex {
    public let nodes: [String: Node]; private let childMap: [String: [String]]; private let index: [String:(title:String,body:String)]
    public init(_ snapshot: LibrarySnapshot) {
        nodes = snapshot.nodes; var children: [String:[String]] = [:]; var data: [String:(String,String)] = [:]
        for n in nodes.values {
            for p in n.parentIds { children[p, default: []].append(n.id) }
            let t = normalized((Array(n.titles.values)+n.aliases).joined(separator:" "))
            let b = normalized((Array(n.summary.values)+n.blocks.flatMap{Array($0.text.values)}).joined(separator:" "))
            data[n.id] = (t,b)
        }; childMap = children; index = data
    }
    public func descendants(_ scope: String) -> Set<String> {
        var seen: Set<String> = []; var stack = childMap[scope,default:[]]
        while let id = stack.popLast() { if seen.insert(id).inserted { stack.append(contentsOf: childMap[id,default:[]]) } }; return seen
    }
    public func children(_ scope: String, language: String) -> [Node] { childMap[scope,default:[]].compactMap{nodes[$0]}.sorted{ $0.title(language).localizedStandardCompare($1.title(language)) == .orderedAscending } }
    /// Exclude entries already shown in a container's Contents, retaining all other links.
    public func relatedIDs(for node: Node) -> Set<String> {
        var ids = Set(node.relations.map(\.targetId) + node.parentIds)
        ids.remove(node.id)
        if node.type.isContainer { ids.subtract(childMap[node.id, default: []]) }
        return ids.filter { nodes[$0] != nil }
    }
    public func practiceIDs(kinds: Set<NodeKind>? = nil, includeDescendants: Bool = true) -> Set<String> {
        let roots = nodes.values.filter { kinds?.contains($0.type) ?? $0.type.isPractice }
        var ids = Set(roots.map(\.id))
        if includeDescendants { for root in roots where root.type.isContainer { ids.formUnion(descendants(root.id)) } }
        return ids
    }
    public func search(_ q: String, scope: String? = nil, type: NodeKind? = nil, language: String = "ru", limit: Int = 200, allowedIDs: Set<String>? = nil, includeScope: Bool = false) -> [Node] {
        let terms = normalized(q).split(whereSeparator: { $0.isWhitespace }).map(String.init); let allowed = scope.map{ id in includeScope ? descendants(id).union([id]) : descendants(id) }
        let candidates = nodes.values.filter { (allowed?.contains($0.id) ?? true) && (allowedIDs?.contains($0.id) ?? true) && (type == nil || $0.type == type) }
        return candidates.compactMap { n -> (Node,Int)? in
            guard let item = index[n.id], terms.allSatisfy({item.title.contains($0) || item.body.contains($0)}) else {return nil}
            let score = terms.reduce(0){$0 + (item.title.contains($1) ? 5 : 1)}
            return (n,score)
        }.sorted { if $0.1 != $1.1 { return $0.1 > $1.1 }; let c = $0.0.title(language).localizedStandardCompare($1.0.title(language)); return c == .orderedSame ? $0.0.id < $1.0.id : c == .orderedAscending }.prefix(max(0,limit)).map{$0.0}
    }
}
