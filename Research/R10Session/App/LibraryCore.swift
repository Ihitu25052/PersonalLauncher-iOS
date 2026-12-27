import Foundation

struct LibraryIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct QuestionPack: Codable, Identifiable, Equatable {
    var id: UUID
    var name: String
    var questions: [Question]
}

struct QuestionLibrary: Codable, Equatable {
    static let marker = "translate.question-library"
    static let maxBytes = 8 * 1024 * 1024
    static let maxQuestions = 10_000
    static let maxPacks = 100
    var format = Self.marker
    var version = 1
    var packs: [QuestionPack]
    var count: Int { packs.reduce(0) { $0 + $1.questions.count } }

    func validated() throws -> Self {
        guard format == Self.marker, version == 1 else { throw LibraryIssue("Định dạng hoặc phiên bản JSON không được hỗ trợ.") }
        guard packs.count <= Self.maxPacks, count <= Self.maxQuestions else { throw LibraryIssue("Tối đa 100 bộ đề và 10.000 câu hỏi.") }
        guard Set(packs.map(\.id)).count == packs.count else { throw LibraryIssue("ID bộ đề bị trùng.") }
        for pack in packs {
            guard !pack.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, pack.name.count <= 120 else { throw LibraryIssue("Tên bộ đề phải có từ 1–120 ký tự.") }
            guard !pack.questions.isEmpty else { throw LibraryIssue("Bộ đề '\(pack.name)' không có câu hỏi.") }
            var ids = Set<Int>()
            for q in pack.questions {
                guard (1...1_000_000_000).contains(q.id), ids.insert(q.id).inserted else { throw LibraryIssue("ID câu hỏi không hợp lệ hoặc bị trùng trong '\(pack.name)'.") }
                guard !q.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      !q.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      q.question.utf8.count <= 32_768, q.answer.utf8.count <= 32_768 else { throw LibraryIssue("Câu \(q.id) trong '\(pack.name)' bị thiếu nội dung hoặc vượt giới hạn.") }
            }
        }
        return self
    }

    static func decode(_ data: Data, fallbackName: String? = nil) throws -> Self {
        guard !data.isEmpty, data.count <= maxBytes else { throw LibraryIssue("File JSON rỗng hoặc lớn hơn 8 MB.") }
        let decoder = JSONDecoder()
        let payload = data.starts(with: [0xEF, 0xBB, 0xBF]) ? Data(data.dropFirst(3)) : data
        let value: Self
        // The native backup format must be complete and versioned. A legacy array is accepted only for import.
        if let name = fallbackName, let first = payload.first(where: { ![9,10,13,32].contains($0) }), first == 91 {
            let questions = try decoder.decode([Question].self, from: payload)
            value = Self(packs: [.init(id: UUID(), name: name, questions: questions)])
        } else {
            value = try decoder.decode(Self.self, from: payload)
        }
        return try value.validated()
    }

    func encoded() throws -> Data {
        _ = try validated()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= Self.maxBytes else { throw LibraryIssue("Thư viện vượt giới hạn 8 MB.") }
        return data
    }

    static func defaults(from data: Data) throws -> Self {
        let q = try JSONDecoder().decode([Question].self, from: data)
        guard q.map(\.id) == Array(1...1012) else { throw LibraryIssue("Dữ liệu mặc định không đúng phiên bản.") }
        // Stable IDs across restores; retain all source question and answer text unchanged.
        return try Self(packs: [
            .init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000001")!, name: "Психология", questions: Array(q.prefix(948))),
            .init(id: UUID(uuidString: "00000000-0000-4000-8000-000000000002")!, name: "Психология семьи", questions: Array(q.suffix(64)))
        ]).validated()
    }

    func appending(_ incoming: Self) throws -> Self {
        _ = try validated(); _ = try incoming.validated()
        guard !incoming.packs.isEmpty else { throw LibraryIssue("File không chứa bộ đề để bổ sung.") }
        var next = self
        for var pack in incoming.packs {
            guard !next.packs.contains(where: { $0.questions == pack.questions }) else {
                throw LibraryIssue("Bộ đề '\(pack.name)' đã có nội dung giống hệt trong thư viện. Không nhập trùng.")
            }
            while next.packs.contains(where: { $0.id == pack.id }) { pack.id = UUID() }
            next.packs.append(pack)
        }
        _ = try next.encoded()
        return next
    }

    func removing(_ id: UUID) throws -> Self {
        guard packs.contains(where: { $0.id == id }) else { throw LibraryIssue("Không tìm thấy bộ đề.") }
        return Self(packs: packs.filter { $0.id != id })
    }

    func renaming(_ id: UUID, to name: String) throws -> Self {
        var next = self
        guard let index = next.packs.firstIndex(where: { $0.id == id }) else { throw LibraryIssue("Không tìm thấy bộ đề.") }
        next.packs[index].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return try next.validated()
    }

    // Preserve original IDs when unique. When searching all packs, assign only colliding display IDs
    // above the largest source ID. This is a transient projection, never saved or exported.
    func searchableQuestions(packID: UUID?) -> [Question] {
        let all = packs.filter { packID == nil || $0.id == packID }.flatMap(\.questions)
        var used = Set<Int>()
        var next = (all.map(\.id).max() ?? 0) + 1
        return all.map { q in
            if used.insert(q.id).inserted { return q }
            defer { next += 1 }
            return Question(id: next, question: q.question, answer: q.answer)
        }
    }
}

struct TranslateLibraryStore {
    let directory: URL
    var current: URL { directory.appendingPathComponent("library.json") }
    var previous: URL { directory.appendingPathComponent("previous.json") }
    static func local() -> Self {
        Self(directory: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("TranslateLibrary", isDirectory: true))
    }
    static func readLimited(_ url: URL) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while data.count <= QuestionLibrary.maxBytes {
            let requested = min(65_536, QuestionLibrary.maxBytes + 1 - data.count)
            if requested == 0 { break }
            guard let chunk = try handle.read(upToCount: requested), !chunk.isEmpty else { break }
            data.append(chunk)
        }
        guard data.count <= QuestionLibrary.maxBytes else { throw LibraryIssue("File lớn hơn 8 MB.") }
        return data
    }
    // Returns nil only when nothing is saved and this build has no default questions.
    func load(defaults: QuestionLibrary?) throws -> QuestionLibrary? {
        guard FileManager.default.fileExists(atPath: current.path) else { return defaults }
        return try QuestionLibrary.decode(Self.readLimited(current))
    }
    func loadPrevious() throws -> QuestionLibrary { try QuestionLibrary.decode(Self.readLimited(previous)) }

    // Validate before touching disk. An atomic replacement of the current file happens only after
    // its old bytes are safely copied. A damaged current file is preserved separately on explicit recovery.
    func save(_ value: QuestionLibrary, fallback: QuestionLibrary?) throws {
        let data = try value.encoded()
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        if fm.fileExists(atPath: current.path) {
            let old = try? Self.readLimited(current)
            if let old, (try? QuestionLibrary.decode(old)) != nil {
                try old.write(to: previous, options: .atomic)
            } else {
                let quarantine = directory.appendingPathComponent("recovery-\(UUID().uuidString).json")
                try fm.copyItem(at: current, to: quarantine)
            }
        } else if let fallback {
            try fallback.encoded().write(to: previous, options: .atomic)
        }
        try data.write(to: current, options: .atomic)
    }
}
