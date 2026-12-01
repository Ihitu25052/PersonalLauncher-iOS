import Foundation
var checks = 0
func check(_ value: @autoclosure () -> Bool) { precondition(value()); checks += 1 }
var s = PLSessionState()
check(s.selected == nil && s.mounted.isEmpty)
for _ in 0..<100 { s.select(.translate); s.select(.tethercam); check(s.mounted == [.translate,.tethercam] && s.selected == .tethercam) }
s.showMenu(); check(s.selected == nil && s.mounted.count == 2)
for a in s.registry.entries { check(s.registry.route(a.shortcutURL) == a.id) }
for x in ["pllauncher-session://open/unknown", "pllauncher-session://open/%74ranslate", "pllauncher-session://open/translate?x=1", "pllauncher-session://open/translate#x", "pllauncher-session://user@open/translate", "pllauncher-session://open:42/translate", "pllauncher-session://open/translate/", "pllauncher-session://other/translate", "pllauncher-r9://open/translate"] { check(s.registry.route(URL(string:x)!) == nil) }
check(!s.select(PLSession(rawValue:"unknown")!)); check(s.selected == nil)
check(PLRegistry([s.registry.entries[0],s.registry.entries[0]]) == nil)
for x in ["../x","a/b","A","",".x","a b"] { check(PLSession(rawValue:x) == nil) }
let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let store = PLDataStore(root: root)
try store.write(Data("a".utf8), app:.translate,name:"settings.json")
try store.write(Data("b".utf8), app:.tethercam,name:"settings.json")
let a = try store.read(app:.translate,name:"settings.json"); let b = try store.read(app:.tethercam,name:"settings.json")
check(a == Data("a".utf8) && b == Data("b".utf8))
let reopened = PLDataStore(root:root); let persisted = try reopened.read(app:.translate,name:"settings.json"); check(persisted == a)
for name in ["../x","a/b",".hidden","a\\b","a..b"] { do { try store.write(Data(),app:.translate,name:name); preconditionFailure("unsafe name accepted") } catch { checks += 1 } }
let backup = root.appendingPathComponent("backup.json")
try store.snapshot(app:.translate,to:backup)
let snapshot = try JSONDecoder().decode(PLDataStore.Snapshot.self,from:Data(contentsOf:backup))
check(snapshot.schema == 1 && snapshot.appID == "translate" && snapshot.files == ["settings.json":a])
do { try store.snapshot(app:.tethercam,to:backup); preconditionFailure("backup overwritten") } catch { checks += 1 }
let other = PLSession(rawValue:"new-app")!
let candidate = PLAppEntry(id:other,title:"Example",symbol:"app",sourceBundleID:"example.new",iconAsset:"example",adapter:.translate)
let custom = PLRegistry([candidate])!
var customState = PLSessionState(registry:custom)
check(customState.registry.route(candidate.shortcutURL) == other && customState.select(other))
check(!customState.select(.translate) && customState.selected == other)
let dir = try store.directory(for:.translate); try FileManager.default.createSymbolicLink(at:dir.appendingPathComponent("link"),withDestinationURL:root.appendingPathComponent("outside"))
do { try store.write(Data(),app:.translate,name:"link"); preconditionFailure("symlink accepted") } catch { checks += 1 }
let adapter3 = PLAdapter(rawValue: "new-app")!
let third = PLAppEntry(id: other, title: "Third fixture", symbol: "app", sourceBundleID: "test.third", iconAsset: "fixture", adapter: adapter3)
let three = PLRegistry(PLRegistry.builtIn.entries + [third])!
var threeState = PLSessionState(registry: three)
for _ in 0..<100 {
    for id in [PLSession.translate,.tethercam,other] { check(threeState.select(id)) }
    check(threeState.mounted.count == 3 && threeState.selected == other)
}
check(three.route(third.shortcutURL) == other)
check(PLRegistry(three.entries + [third]) == nil)
check(PLAdapter(rawValue: "../guest") == nil)
let threeStore = PLDataStore(root: root, registry: three)
try threeStore.write(Data("third".utf8), app: other, name: "settings.json")
let thirdData = try threeStore.read(app: other, name: "settings.json")
check(thirdData == Data("third".utf8))
let existingData = try threeStore.read(app: .tethercam, name: "settings.json")
check(existingData == b)
print("PASS \(checks) Foundation checks, including 100 switching cycles and cooperative storage")

let actualThird = PLAppEntry.netherLibrary
let actualRegistry = PLRegistry(PLRegistry.builtIn.entries + [actualThird])!
var actualState = PLSessionState(registry: actualRegistry)
for _ in 0..<100 {
    for entry in actualRegistry.entries {
        check(actualRegistry.route(entry.shortcutURL) == entry.id)
        check(actualState.select(entry.id))
    }
    check(actualState.selected == actualThird.id && actualState.mounted.count == 3)
}
actualState.showMenu(); check(actualState.mounted.count == 3 && actualState.selected == nil)
print("PASS \(checks) Foundation checks including actual NetherLibrary registry ID")
