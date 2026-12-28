import Foundation
import UIKit

/// Step 2 of the IPA plan: sign a small library on the phone, load it, call it, and load it again after a restart.
enum SigningLab {
    private static let probeID = "com.personal.launcher.ipalab.probe"
    private static var folder: URL {
        let url = URL.applicationSupportDirectory.appendingPathComponent("SigningLab", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    private static var signedProbe: URL { folder.appendingPathComponent("probe-signed.dylib") }
    private static var journal: URL { folder.appendingPathComponent("last-step.txt") }

    static var hasSignedProbe: Bool { FileManager.default.fileExists(atPath: signedProbe.path) }

    /// Set while a load is in progress. Still present at launch means iOS killed the app during that step.
    static func takeInterruptedStep() -> String? {
        defer { try? FileManager.default.removeItem(at: journal) }
        return try? String(contentsOf: journal, encoding: .utf8)
    }

    @MainActor static func deviceLine() -> String {
        var info = utsname(); uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        return "PL IPA Lab \(version), \(model), iOS \(UIDevice.current.systemVersion)"
    }

    private static func call(_ body: (UnsafeMutablePointer<CChar>, Int) -> Int32) throws {
        var log = [CChar](repeating: 0, count: 8192)
        if body(&log, log.count) != 1 {
            let text = String(cString: log).trimmingCharacters(in: .whitespacesAndNewlines)
            throw LabError(text.isEmpty ? "Lỗi không rõ" : text)
        }
    }

    private static func text<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private static func profilePath() throws -> String {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision") else {
            throw LabError("App không có embedded.mobileprovision.")
        }
        return path
    }

    /// Lines for the report. Throws when signing cannot work with this certificate.
    static func inspect(_ item: CertificateStore.Item) throws -> [String] {
        try CertificateStore.withFile(item) { p12 in
            var cert = PLCertInfo()
            try call { PLReadCertificate(p12, item.password, &cert, $0, $1) }
            let expiry = Date(timeIntervalSince1970: cert.notAfter)
            var lines = ["PASS đọc chứng chỉ, Team \(text(cert.team)), hết hạn \(expiry.formatted(date: .numeric, time: .omitted))"]
            var profile = PLProfileInfo()
            let path = try profilePath()
            try call { PLReadProfile(path, p12, item.password, &profile, $0, $1) }
            guard expiry > .now else { throw LabError("Chứng chỉ đã hết hạn.") }
            guard text(profile.team) == text(cert.team) else {
                throw LabError("Chứng chỉ thuộc Team \(text(cert.team)) nhưng app được ký bởi Team \(text(profile.team)).")
            }
            lines.append("PASS cùng Team với app")
            lines.append((profile.containsCert == 1 ? "PASS" : "CHÚ Ý: không") + " có chứng chỉ này trong hồ sơ ký của app")
            lines.append((profile.debuggable == 1 ? "PASS" : "CHÚ Ý: không") + " có get-task-allow")
            return lines
        }
    }

    static func signAndLoad(_ item: CertificateStore.Item) throws -> [String] {
        guard let source = Bundle.main.url(forResource: "probe", withExtension: "b64"),
              let probe = Data(base64Encoded: try Data(contentsOf: source), options: .ignoreUnknownCharacters) else {
            throw LabError("Thiếu thư viện thử trong app.")
        }
        // Fresh names: iOS remembers the signature state of a file it has already tried to load.
        let unsigned = folder.appendingPathComponent("probe-unsigned-\(UUID().uuidString).dylib")
        let work = folder.appendingPathComponent("probe-work-\(UUID().uuidString).dylib")
        defer { try? FileManager.default.removeItem(at: unsigned); try? FileManager.default.removeItem(at: work) }
        var lines = [String]()

        try probe.write(to: unsigned)
        do {
            _ = try load(unsigned, step: "nạp bản chưa ký")
            lines.append("CHÚ Ý: iOS nạp được cả bản chưa ký, nên kết quả dưới không chứng minh được việc ký")
        } catch {
            lines.append("PASS iOS từ chối bản chưa ký")
        }

        try probe.write(to: work)
        let path = try profilePath()
        try CertificateStore.withFile(item) { p12 in
            try call { PLSignMachO(work.path, probeID, p12, item.password, path, $0, $1) }
        }
        lines.append("PASS ký trên iPhone")
        try? FileManager.default.removeItem(at: signedProbe)
        try FileManager.default.moveItem(at: work, to: signedProbe)
        try lines.append(load(signedProbe, step: "nạp bản đã ký"))
        return lines
    }

    static func reload() throws -> [String] { [try load(signedProbe, step: "nạp lại bản đã ký trước đó")] }

    private static func load(_ url: URL, step: String) throws -> String {
        try step.write(to: journal, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: journal) }
        guard let handle = dlopen(url.path, RTLD_NOW | RTLD_LOCAL) else {
            throw LabError("Lỗi khi \(step): " + (dlerror().map { String(cString: $0) } ?? "không rõ"))
        }
        // Never dlclose: the signed copy stays mapped until the app exits.
        guard let symbol = dlsym(handle, "pl_probe") else { throw LabError("Không thấy hàm thử trong thư viện.") }
        let probe = unsafeBitCast(symbol, to: (@convention(c) (UInt32) -> UInt32).self)
        for _ in 0..<4 {
            let challenge = UInt32.random(in: .min ... .max)
            guard probe(challenge) == (challenge ^ 0x504C_4142) &* 2_654_435_761 else { throw LabError("Hàm thử trả kết quả sai.") }
        }
        return "PASS \(step) và chạy đúng 4 phép thử"
    }
}
