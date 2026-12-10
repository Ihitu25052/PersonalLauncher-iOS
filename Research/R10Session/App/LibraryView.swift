import SwiftUI
import UniformTypeIdentifiers

private struct LibraryDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw LibraryIssue("Không đọc được JSON.") }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct LibraryManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var library: QuestionLibrary?
    @Binding var selection: UUID?
    let defaults: QuestionLibrary?
    let store: TranslateLibraryStore
    let loadError: String?
    let commit: (QuestionLibrary) throws -> Void

    @State private var importing = false
    @State private var exporting = false
    @State private var document: LibraryDocument?
    @State private var exportName = "Translate-backup"
    @State private var incoming: QuestionLibrary?
    @State private var confirmImport = false
    @State private var confirmation = false
    @State private var pending: Pending?
    @State private var renaming: QuestionPack?
    @State private var renameText = ""
    @State private var renameAlert = false
    @State private var notice = ""
    @State private var showNotice = false

    private enum Pending {
        case delete(QuestionPack), clear, restoreDefaults, restorePrevious
        var title: String {
            switch self {
            case .delete(let pack): return "Xóa bộ đề '\(pack.name)'?"
            case .clear: return "Xóa toàn bộ bộ đề?"
            case .restoreDefaults: return "Khôi phục 1.012 câu mặc định?"
            case .restorePrevious: return "Khôi phục phiên bản dữ liệu trước?"
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("\(library?.packs.count ?? 0) bộ đề · \(library?.count ?? 0) câu hỏi")
                    if let loadError { Text(loadError).foregroundStyle(.red).font(.footnote) }
                    if let library {
                        Button { selection = nil } label: { choice("Tất cả bộ đề", count: library.count, active: selection == nil) }
                        ForEach(library.packs) { pack in
                            HStack {
                                Button { selection = pack.id } label: { choice(pack.name, count: pack.questions.count, active: selection == pack.id) }
                                    .buttonStyle(.borderless)
                                Spacer()
                                Menu {
                                    Button("Đổi tên", systemImage: "pencil") { renaming = pack; renameText = pack.name; renameAlert = true }
                                    Button("Xuất JSON", systemImage: "square.and.arrow.up") { prepareExport(QuestionLibrary(packs: [pack]), name: "Translate-pack") }
                                    Button("Xóa", systemImage: "trash", role: .destructive) { ask(.delete(pack)) }
                                } label: { Image(systemName: "ellipsis.circle").font(.title3).padding(5) }
                                    .accessibilityLabel("Quản lý \(pack.name)")
                            }
                        }
                    }
                } header: { Text("Thư viện") }
                Section {
                    Button("Nhập JSON", systemImage: "square.and.arrow.down") { importing = true }
                        .disabled(defaults == nil)
                    Button("Xuất toàn bộ JSON", systemImage: "square.and.arrow.up") {
                        if let library { prepareExport(library, name: "Translate-backup") }
                    }.disabled(library == nil)
                } header: { Text("Nhập và xuất") } footer: {
                    Text("Hỗ trợ JSON của Translate hoặc mảng id/question/answer. Tối đa 8 MB, 100 bộ đề, 10.000 câu. Chọn bổ sung hoặc thay thế sau khi xem trước.")
                }
                Section {
                    Button("Khôi phục bản trước", systemImage: "arrow.uturn.backward") { ask(.restorePrevious) }
                        .disabled(defaults == nil || !FileManager.default.fileExists(atPath: store.previous.path))
                    Button("Khôi phục dữ liệu mặc định", systemImage: "arrow.clockwise") { ask(.restoreDefaults) }
                        .disabled(defaults == nil)
                    Button("Xóa toàn bộ", systemImage: "trash", role: .destructive) { ask(.clear) }
                        .disabled(defaults == nil || library == nil || library?.packs.isEmpty == true)
                } header: { Text("Khôi phục và xóa") } footer: {
                    Text("Mỗi lần thay đổi giữ một bản trước trong app. Hãy xuất JSON ra Files để sao lưu lâu dài trước khi gỡ/cài lại app.")
                }
            }
            .navigationTitle("Quản lý bộ đề")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Xong") { dismiss() } } }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                do {
                    let url = try result.get()
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    // File providers (including iCloud Drive) may require coordinated reads.
                    var coordinationError: NSError?
                    var readResult: Result<Data, Error>?
                    NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { coordinatedURL in
                        readResult = Result { try TranslateLibraryStore.readLimited(coordinatedURL) }
                    }
                    if let coordinationError { throw coordinationError }
                    guard let readResult else { throw LibraryIssue("Không đọc được file JSON.") }
                    let data = try readResult.get()
                    let name = String(url.deletingPathExtension().lastPathComponent.prefix(120))
                    incoming = try QuestionLibrary.decode(data, fallbackName: name.isEmpty ? "Bộ đề mới" : name)
                    confirmImport = true
                } catch { notify("Không nhập được: \(error.localizedDescription)") }
            }
            .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: exportName) { result in
                switch result {
                case .success: notify("Đã xuất JSON.")
                case .failure(let error): notify("Không xuất được: \(error.localizedDescription)")
                }
            }
            .confirmationDialog("Nhập JSON", isPresented: $confirmImport, titleVisibility: .visible) {
                if let incoming {
                    if let library, !incoming.packs.isEmpty {
                        Button("Bổ sung vào thư viện") { execute { try commit(library.appending(incoming)) } }
                    }
                    Button("Thay thế toàn bộ thư viện", role: .destructive) { execute { try commit(incoming) } }
                }
                Button("Hủy", role: .cancel) { incoming = nil }
            } message: {
                if let incoming { Text("\(incoming.packs.count) bộ đề · \(incoming.count) câu hỏi\n\(incoming.packs.prefix(5).map(\.name).joined(separator: ", "))\nThay thế sẽ bỏ dữ liệu hiện tại (giữ bản trước trong app).") }
            }
            .confirmationDialog(pending?.title ?? "Xác nhận", isPresented: $confirmation, titleVisibility: .visible) {
                Button("Xác nhận", role: .destructive) { performPending() }
                Button("Hủy", role: .cancel) { pending = nil }
            } message: { Text("Dữ liệu hiện tại được giữ làm bản trước nếu có thể đọc hợp lệ.") }
            .alert("Đổi tên bộ đề", isPresented: $renameAlert) {
                TextField("Tên bộ đề", text: $renameText)
                Button("Lưu") {
                    if let renaming, let library { execute { try commit(library.renaming(renaming.id, to: renameText)) } }
                }
                Button("Hủy", role: .cancel) {}
            }
            .alert("Translate", isPresented: $showNotice) { Button("OK", role: .cancel) {} } message: { Text(notice) }
        }
    }

    private func choice(_ name: String, count: Int, active: Bool) -> some View {
        HStack {
            Image(systemName: active ? "checkmark.circle.fill" : "circle").foregroundStyle(active ? Color.accentColor : Color.secondary)
            VStack(alignment: .leading) {
                Text(name).foregroundStyle(Color.primary)
                Text("\(count) câu hỏi").font(.caption).foregroundStyle(.secondary)
            }
        }.accessibilityAddTraits(active ? .isSelected : [])
    }
    private func notify(_ text: String) { notice = text; showNotice = true }
    private func execute(_ action: () throws -> Void) {
        do { try action(); notify("Đã lưu dữ liệu.") }
        catch { notify("Không thay đổi dữ liệu: \(error.localizedDescription)") }
    }
    private func prepareExport(_ value: QuestionLibrary, name: String) {
        do { document = LibraryDocument(data: try value.encoded()); exportName = name; exporting = true }
        catch { notify(error.localizedDescription) }
    }
    private func ask(_ action: Pending) { pending = action; confirmation = true }
    private func performPending() {
        guard let pending else { return }
        execute {
            switch pending {
            case .delete(let pack):
                guard let library else { throw LibraryIssue("Không có thư viện.") }
                try commit(library.removing(pack.id))
            case .clear: try commit(QuestionLibrary(packs: []))
            case .restoreDefaults:
                guard let defaults else { throw LibraryIssue("Không có dữ liệu mặc định.") }
                try commit(defaults)
            case .restorePrevious: try commit(store.loadPrevious())
            }
        }
        self.pending = nil
    }
}
