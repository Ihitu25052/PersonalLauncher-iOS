import Foundation
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let store = PersistentStore(root: root)
for (id, value) in [("fixture-a",5),("fixture-b",10),("fixture-c",15)] {
    try store.write(ModuleData(counter: value, note: id), id: id)
}
let initial = try store.backup().records
for (id, value) in [("r4-ui-a",2),("r4-ui-b",1)] {
    let file = try store.location(id)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Same JSON schema emitted by ObjC fixture, not a UIKit execution test.
    let record = try JSONSerialization.data(withJSONObject: ["counter": value,"note":id])
    try record.write(to: file, options: .atomic)
}
let after = try PersistentStore(root: root).backup().records
for (id, value) in initial { precondition(after[id] == value) }
precondition(after["r4-ui-a"] == ModuleData(counter:2,note:"r4-ui-a"))
precondition(after["r4-ui-b"] == ModuleData(counter:1,note:"r4-ui-b"))
print("PASS R4 JSON compatibility and A/B/C preservation (host simulation)")
