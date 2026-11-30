import Foundation
let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for id in ["fixture-a", "fixture-b", "fixture-c"] {
    let r = RuntimeProbe.run(id: id, frameworkDirectory: root)
    precondition(r.passed, r.detail)
    print("PASS \(r.name): \(r.detail)")
}
precondition(!RuntimeProbe.run(id: "unknown", frameworkDirectory: root).passed)
let missing = root.appendingPathComponent("missing")
precondition(!RuntimeProbe.run(id: "fixture-a", frameworkDirectory: missing).passed)
print("PASS unknown ID and missing framework fail closed")
