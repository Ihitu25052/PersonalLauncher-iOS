import SwiftUI
import UIKit
import Darwin
import UniformTypeIdentifiers

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct IntakeEntry: Decodable, Identifiable {
    let id: String
    let name: String
    let version: String
    let status: String
    let reason: String
}

// Choose exactly one app lifecycle before SwiftUI or UIKit creates UIApplication.
@main struct PLMain {
    @MainActor static func main() {
        if R5Boot.tryLaunch() { return }
        LauncherApp.main()
    }
}
struct LauncherApp: App {
    var body: some Scene { WindowGroup { HomeView() } }
}
struct HomeView: View {
    @State private var modules: [Module] = []
    @State private var intake: [IntakeEntry] = []
    @State private var selected: Module?
    @State private var message: String?
    @State private var export = false
    @State private var backup = BackupDocument(data: Data())
    @State private var pendingID: String?
    @State private var probeResults: [String] = []
    @State private var entryResult: String?
    @State private var selectedR4: R4Selection?
    private let store = PersistentStore(root: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("PersistentData", isDirectory: true))
    var body: some View {
        NavigationStack {
            List {
                Section("Ứng dụng mẫu") {
                    ForEach(modules) { module in
                        Button { selected = module } label: {
                            Label(module.name, systemImage: "square.grid.2x2")
                        }
                    }
                }
                Section("IPA đã tiếp nhận — chưa chạy được") {
                    ForEach(intake) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Label("\(entry.name) • \(entry.version)", systemImage: "lock.shield")
                            Text(entry.reason).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Runtime Engine — kiểm tra mã nhúng") {
                    Button("Chạy toàn bộ runtime probe") {
                        probeResults = modules.map { module in
                            let r = RuntimeProbe.run(id: module.id)
                            return "\(r.passed ? "PASS" : "FAIL") \(r.name): \(r.detail)"
                        }
                    }.disabled(modules.isEmpty)
                    ForEach(probeResults.indices, id: \.self) { index in
                        Text(probeResults[index]).font(.footnote).textSelection(.enabled)
                    }
                    Text("Chỉ thử framework mẫu đã đóng gói trước. Không thực thi các IPA thật.").font(.footnote).foregroundStyle(.secondary)
                }
                if RuntimeProbe.deviceEntryAvailable {
                    Section("R3 — executable mẫu iOS") {
                        Button("Chạy R3 Device Entry") {
                            let r = RuntimeProbe.runDeviceEntry()
                            entryResult = "\(r.passed ? "PASS" : "FAIL") \(r.name): \(r.detail)"
                        }
                        if let entryResult { Text(entryResult).font(.footnote).textSelection(.enabled) }
                        Text("Chỉ chạy executable mẫu tự viết đã được ký. Chưa chạy 3 IPA thật.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if R4Fixture.available {
                    Section("R4 — UIKit và dữ liệu mẫu") {
                        Button("Mở R4 UI A") { selectedR4 = R4Selection(id: "r4-ui-a") }
                        Button("Mở R4 UI B") { selectedR4 = R4Selection(id: "r4-ui-b") }
                        Text("Hai phiên UIKit của executable mẫu chuyển đổi; không phải hai tiến trình iOS độc lập.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if R5Boot.available {
                    Section("R5 — khởi động lạnh UIKit") {
                        Button("Chuẩn bị R5 Cold Launch") {
                            do {
                                try R5Boot.route.arm()
                                message = "Đã đặt yêu cầu một lần. Đóng hoàn toàn Launcher trong đa nhiệm rồi mở lại biểu tượng Launcher."
                            } catch { message = error.localizedDescription }
                        }
                        Button("Hủy yêu cầu R5") {
                            do { try R5Boot.route.cancel(); message = "Đã hủy." }
                            catch { message = error.localizedDescription }
                        }
                        if let result = R5Boot.lastMessage { Text(result).font(.footnote).textSelection(.enabled) }
                        Text("Chỉ thử executable UIKit tự viết; lần mở sau trở về Launcher. Không chạy IPA thật.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("Dữ liệu") {
                    Button("Xuất bản sao lưu JSON") {
                        do {
                            backup = BackupDocument(data: try JSONEncoder().encode(store.backup()))
                            export = true
                        } catch { message = error.localizedDescription }
                    }
                    Text("Bản sao lưu chỉ gồm dữ liệu module mẫu, kể cả R4 nếu đã lưu. Lưu ra iCloud Drive hoặc máy tính, không lưu trong Launcher.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Trạng thái") {
                    Text("V\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?") • Runtime probe + lưu dữ liệu")
                    Text("Chưa có runtime khởi chạy IPA độc lập.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Personal Launcher")
            .sheet(item: $selected) { module in ModuleView(module: module, store: store) }
            .sheet(item: $selectedR4) { item in
                NavigationStack {
                    R4FixtureView(id: item.id, store: store)
                        .navigationTitle(item.id)
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { selectedR4 = nil } } }
                }
            }
        }
        .task { loadRegistry(); loadIntake() }
        .onOpenURL { url in
            guard url.scheme == "personallauncher", url.host == "open" else { return }
            let id = String(url.path.dropFirst())
            guard PersistentStore.valid(id) else { return }
            if modules.isEmpty { pendingID = id } else { open(id) }
        }
        .fileExporter(isPresented: $export, document: backup, contentType: .json, defaultFilename: "PersonalLauncher-backup") { result in
            if case .failure(let error) = result { message = error.localizedDescription }
        }
        .alert("Thông báo", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) { message = nil }
        } message: { Text(message ?? "") }
    }
    private func loadRegistry() {
        do {
            guard let url = Bundle.main.url(forResource: "registry", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
            let decoded = try JSONDecoder().decode([Module].self, from: Data(contentsOf: url))
            guard Set(decoded.map(\.id)).count == decoded.count, decoded.allSatisfy({ PersistentStore.valid($0.id) && $0.kind == "fixture" }) else { throw StoreError.invalidID }
            modules = decoded
            if let id = pendingID { pendingID = nil; open(id) }
        } catch { message = "Không đọc được danh mục: \(error.localizedDescription)" }
    }
    private func loadIntake() {
        do {
            guard let url = Bundle.main.url(forResource: "intake", withExtension: "json") else { throw CocoaError(.fileNoSuchFile) }
            let entries = try JSONDecoder().decode([IntakeEntry].self, from: Data(contentsOf: url))
            guard Set(entries.map(\.id)).count == entries.count, entries.allSatisfy({ PersistentStore.valid($0.id) && $0.status == "blocked" }) else { throw StoreError.invalidID }
            intake = entries
        } catch { message = "Không đọc được danh mục IPA: \(error.localizedDescription)" }
    }
    private func open(_ id: String) {
        if let module = modules.first(where: { $0.id == id }) { selected = module }
        else { message = "Ứng dụng không có trong phiên bản này." }
    }
}
struct ModuleView: View {
    let module: Module
    let store: PersistentStore
    @Environment(\.dismiss) private var dismiss
    @State private var value = ModuleData()
    @State private var loaded = false
    @State private var error: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Dữ liệu độc lập") {
                    Text("Bộ đếm: \(value.counter)")
                    Button("Tăng bộ đếm") { value.counter += 1; save() }.disabled(!loaded)
                    TextField("Ghi chú thử nghiệm", text: $value.note).disabled(!loaded)
                    Button("Lưu ghi chú") { save() }.disabled(!loaded)
                }
                Section("Shortcut") {
                    Text("personallauncher://open/\(module.id)").textSelection(.enabled)
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle(module.name)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
            .task {
                do { value = try store.read(module.id); loaded = true }
                catch { self.error = "Không đọc được dữ liệu; không ghi đè: \(error.localizedDescription)" }
            }
        }
    }
    private func save() {
        guard loaded else { return }
        do { try store.write(value, id: module.id); error = nil }
        catch { self.error = error.localizedDescription }
    }
}


struct R4Selection: Identifiable { let id: String }

// Fixed, self-authored framework only. Keep the handle alive for ObjC class lifetime.
@MainActor enum R4Fixture {
    private static var handle: UnsafeMutableRawPointer?
    private static var binary: URL? {
        Bundle.main.privateFrameworksURL?.appendingPathComponent("PLUIKitProbe.framework/PLUIKitProbe")
    }
    static var available: Bool { binary.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    static func make(id: String, store: PersistentStore) throws -> UIViewController {
        guard ["r4-ui-a", "r4-ui-b"].contains(id), let binary else { throw Failure("Invalid fixture") }
        if handle == nil { handle = dlopen(binary.path, RTLD_NOW | RTLD_LOCAL) }
        guard let h = handle else { throw Failure(dlerror().map { String(cString: $0) } ?? "Load failed") }
        guard let marker = dlsym(h, "pl_r4_marker"), let create = dlsym(h, "pl_r4_create") else { throw Failure("Missing fixture symbols") }
        let check = unsafeBitCast(marker, to: (@convention(c) () -> Int32).self)
        guard check() == 0x5234 else { throw Failure("Wrong fixture marker") }
        let f = unsafeBitCast(create, to: (@convention(c) (UnsafePointer<CChar>, UnsafePointer<CChar>) -> UnsafeMutableRawPointer?).self)
        let path = try store.location(id).path
        guard let ptr = id.withCString({ ident in path.withCString { f(ident, $0) } }) else { throw Failure("Factory returned nil") }
        return Unmanaged<UIViewController>.fromOpaque(ptr).takeRetainedValue()
    }
    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }
}

struct R4FixtureView: UIViewControllerRepresentable {
    let id: String
    let store: PersistentStore
    func makeUIViewController(context: Context) -> UIViewController {
        do { return try R4Fixture.make(id: id, store: store) }
        catch { return UIHostingController(rootView: Text("FAIL R4: \(error.localizedDescription)").padding().textSelection(.enabled)) }
    }
    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

// Fixed self-authored framework. No guest-controlled path, global bundle patch,
// second UIApplicationMain, extra entitlement, or dynamic download.
@MainActor enum R5Boot {
    static var lastMessage: String?
    private static var support: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    static var route: R5Route { R5Route(root: support.appendingPathComponent("PLBoot", isDirectory: true)) }
    private static var binary: URL? {
        Bundle.main.privateFrameworksURL?.appendingPathComponent("PLColdProbe.framework/PLColdProbe")
    }
    static var available: Bool { binary.map { FileManager.default.fileExists(atPath: $0.path) } ?? false }
    static func tryLaunch() -> Bool {
        do {
            guard try route.consume() else { return false }
            guard let binary, let h = dlopen(binary.path, RTLD_NOW | RTLD_LOCAL) else {
                lastMessage = "FAIL R5 load: " + (dlerror().map { String(cString: $0) } ?? "missing framework")
                return false
            }
            // Never unload Objective-C classes once the image is loaded.
            guard let marker = dlsym(h, "pl_r5_marker"), let prepare = dlsym(h, "pl_r5_prepare"), let start = dlsym(h, "pl_r5_start") else {
                lastMessage = "FAIL R5 symbols"; return false
            }
            let check = unsafeBitCast(marker, to: (@convention(c) () -> Int32).self)
            guard check() == 0x5235 else { lastMessage = "FAIL R5 marker"; return false }
            let store = PersistentStore(root: support.appendingPathComponent("PersistentData", isDirectory: true))
            let path = try store.location("r5-cold").path
            let setup = unsafeBitCast(prepare, to: (@convention(c) (UnsafePointer<CChar>) -> Int32).self)
            let status = path.withCString { setup($0) }
            guard status == 0 else { lastMessage = "FAIL R5 prepare: \(status)"; return false }
            let run = unsafeBitCast(start, to: (@convention(c) (Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>) -> Int32).self)
            _ = run(CommandLine.argc, CommandLine.unsafeArgv)
            // UIApplicationMain normally never returns. Do not start SwiftUI if it does.
            return true
        } catch { lastMessage = "FAIL R5 route: \(error.localizedDescription)"; return false }
    }
}
