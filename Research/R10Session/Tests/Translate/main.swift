import Foundation

// The CI build has no questions.json, so the Translate library must work without defaults.
func check(_ name: String, _ condition: Bool) {
    guard condition else { print("FAIL \(name)"); exit(1) }
    print("PASS \(name)")
}

func pack(_ name: String, _ question: String) -> QuestionLibrary {
    QuestionLibrary(packs: [.init(id: UUID(), name: name, questions: [Question(id: 1, question: question, answer: "A")])])
}

let directory = FileManager.default.temporaryDirectory.appendingPathComponent("translate-\(UUID().uuidString)", isDirectory: true)
defer { try? FileManager.default.removeItem(at: directory) }
let store = TranslateLibraryStore(directory: directory)
let defaults = pack("Default", "Default question")
let first = pack("First", "First question")
let second = pack("Second", "Second question")

check("nothing saved, no defaults", try store.load(defaults: nil) == nil)
check("nothing saved, defaults used", try store.load(defaults: defaults) == defaults)

let legacy = Data(#"[{"id":1,"question":"Imported question","answer":"A"}]"#.utf8)
let imported = try QuestionLibrary.decode(legacy, fallbackName: "Imported")
try store.save(imported, fallback: nil)
check("import saved without defaults", try store.load(defaults: nil) == imported)
check("no previous version invented", !FileManager.default.fileExists(atPath: store.previous.path))

try store.save(first, fallback: nil)
try store.save(second, fallback: nil)
check("previous version kept without defaults", try store.loadPrevious() == first)
check("saved library wins over defaults", try store.load(defaults: defaults) == second)

let damaged = Data("[broken".utf8)
try damaged.write(to: store.current)
check("damaged library is reported", (try? store.load(defaults: nil)) == nil)
try store.save(first, fallback: nil)
check("recovered after damage", try store.load(defaults: nil) == first)
let kept = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    .filter { $0.lastPathComponent.hasPrefix("recovery-") }
check("damaged file kept", try kept.count == 1 && Data(contentsOf: kept[0]) == damaged)

let fresh = TranslateLibraryStore(directory: directory.appendingPathComponent("fresh", isDirectory: true))
try fresh.save(first, fallback: defaults)
check("defaults kept as previous version", try fresh.loadPrevious() == defaults)
print("Translate library checks PASS")
