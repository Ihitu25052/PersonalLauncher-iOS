import SwiftUI
import UniformTypeIdentifiers

@main struct LabApp: App {
    var body: some Scene { WindowGroup { LabView() } }
}

struct LabView: View {
    @State private var certificate = CertificateStore.load()
    @State private var pickedFile: Data?
    @State private var password = ""
    @State private var picking = false
    @State private var report = [String]()
    @State private var signed = SigningLab.hasSignedProbe

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if certificate == nil {
                        Button(pickedFile == nil ? "Chọn file .p12" : "Đã chọn file, bấm để chọn lại") { picking = true }
                        SecureField("Mật khẩu (để trống nếu không có)", text: $password)
                        Button("Lưu chứng chỉ") { run("Lưu chứng chỉ") { try saveCertificate() } }
                            .disabled(pickedFile == nil)
                    } else {
                        Label("Đã có chứng chỉ", systemImage: "checkmark.seal")
                        Button("Xóa chứng chỉ khỏi máy", role: .destructive) {
                            CertificateStore.remove(); certificate = nil
                        }
                    }
                } header: { Text("1. Chứng chỉ") } footer: {
                    Text("Chỉ lưu trong Keychain của iPhone này. Lưu xong, hãy xóa file .p12 trong app Tệp.")
                }
                Section {
                    Button("Ký và nạp thử") {
                        run("Ký và nạp thử") {
                            guard let certificate else { return [] }
                            return try SigningLab.inspect(certificate) + SigningLab.signAndLoad(certificate)
                        }
                    }.disabled(certificate == nil)
                    Button("Nạp lại bản đã ký") { run("Nạp lại bản đã ký") { try SigningLab.reload() } }
                        .disabled(!signed)
                } header: { Text("2. Thử") } footer: {
                    Text("Sau lần thử đầu, khởi động lại iPhone rồi bấm Nạp lại bản đã ký.")
                }
                if !report.isEmpty {
                    Section("Kết quả") {
                        Text(report.joined(separator: "\n")).font(.footnote).textSelection(.enabled)
                        Button("Sao chép kết quả") { UIPasteboard.general.string = report.joined(separator: "\n") }
                    }
                }
            }
            .navigationTitle("PL IPA Lab")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pkcs12, .data]) { result in
            run(nil) {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                pickedFile = try Data(contentsOf: url)
                return []
            }
        }
        .onAppear {
            guard report.isEmpty else { return }
            report = [SigningLab.deviceLine()]
            if let step = SigningLab.takeInterruptedStep() { report.append("FAIL iOS đã đóng app khi \(step)") }
        }
    }

    private func saveCertificate() throws -> [String] {
        guard let pickedFile else { return [] }
        let item = CertificateStore.Item(p12: pickedFile, password: password)
        let lines = try SigningLab.inspect(item)
        try CertificateStore.save(item)
        certificate = item; self.pickedFile = nil; password = ""
        return lines
    }

    private func run(_ title: String?, _ work: () throws -> [String]) {
        if let title { report.append("— \(title), \(Date.now.formatted(date: .omitted, time: .standard))") }
        do { report += try work() } catch { report.append("FAIL " + error.localizedDescription) }
        signed = SigningLab.hasSignedProbe
    }
}
