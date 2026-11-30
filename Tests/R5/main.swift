import Foundation
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let route = R5Route(root: root.appendingPathComponent("PLBoot"))
func expect(_ condition: Bool) { precondition(condition) }
expect(try !route.consume()); try route.arm(); expect(try route.consume()); expect(try !route.consume())
try route.arm(); try route.cancel(); expect(try !route.consume())
try route.arm(); try Data("bad".utf8).write(to: route.root.appendingPathComponent("next-launch.txt"))
do { _ = try route.consume(); fatalError("bad token accepted") } catch R5Route.Failure.invalidRequest {}
expect(try !route.consume())
let store = PersistentStore(root: root.appendingPathComponent("PersistentData"))
for (id, count, note) in [("fixture-a",5,"DATA_APP_A_123"),("fixture-b",10,"DATA_APP_B_456"),("fixture-c",15,"DATA_APP_C_789"),("r4-ui-a",2,"r4-ui-a"),("r4-ui-b",1,"r4-ui-b")] { try store.write(ModuleData(counter:count,note:note),id:id) }
let before=try store.backup().records
let file=try store.location("r5-cold")
try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
try JSONSerialization.data(withJSONObject:["counter":3,"note":"r5-cold"]).write(to:file,options:.atomic)
let after=try store.backup().records
for (id,value) in before { expect(after[id] == value) }
expect(after["r5-cold"] == ModuleData(counter:3,note:"r5-cold"))
print("PASS R5 one-shot route, cancellation, invalid request, and five-record preservation (host simulation)")
