import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

struct ProbeResult {
    let name: String
    let passed: Bool
    let detail: String
}

enum RuntimeProbe {
    typealias Fn = @convention(c) (UInt64) -> UInt64
    typealias ABI = @convention(c) () -> UInt64
    static let tags: [String: UInt64] = ["fixture-a": 1, "fixture-b": 2, "fixture-c": 3]
    static func run(id: String) -> ProbeResult {
        guard let dir = Bundle.main.privateFrameworksURL else {
            return ProbeResult(name: id, passed: false, detail: "Missing Frameworks directory")
        }
        return run(id: id, frameworkDirectory: dir)
    }
    // Internal test seam; UI only calls the fixed bundle path above.
    static func run(id: String, frameworkDirectory dir: URL) -> ProbeResult {
        guard let tag = tags[id] else {
            return ProbeResult(name: id, passed: false, detail: "Unknown test module or missing Frameworks directory")
        }
        let name = "RuntimeProbe" + String(UnicodeScalar(64 + Int(tag))!)
        let path = dir.appendingPathComponent(name + ".framework").appendingPathComponent(name).path
        guard FileManager.default.fileExists(atPath: path) else {
            return ProbeResult(name: name, passed: false, detail: "Missing embedded framework: \(name)")
        }
        // Only load the named, build-time embedded test frameworks. No external IPA loading.
        guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else {
            return ProbeResult(name: name, passed: false, detail: dlerror().map { String(cString: $0) } ?? "dlopen failed")
        }
        defer { dlclose(handle) }
        guard let abiSymbol = dlsym(handle, "pl_probe_abi"), let runSymbol = dlsym(handle, "pl_probe_run") else {
            return ProbeResult(name: name, passed: false, detail: "Missing exported probe symbol")
        }
        let abi = unsafeBitCast(abiSymbol, to: ABI.self)
        let call = unsafeBitCast(runSymbol, to: Fn.self)
        let challenge = UInt64.random(in: 0...UInt64.max)
        let expected = (challenge ^ 0x504C52554E54494D) &+ tag
        guard abi() == 1, call(challenge) == expected else {
            return ProbeResult(name: name, passed: false, detail: "ABI or challenge mismatch")
        }
        return ProbeResult(name: name, passed: true, detail: "dlopen + dlsym + native call passed; tag \(tag)")
    }
}
