import Foundation
import Combine
import Darwin

struct ReceiverEndpoint: Identifiable, Hashable, Sendable {
    let host: String
    let machineName: String?

    var id: String { host }

    var displayName: String {
        if let machineName, !machineName.isEmpty {
            return machineName
        }

        return "TetherCam Receiver"
    }
}

@MainActor
final class TransferClient: ObservableObject {
    enum PreflightAction: String, Decodable {
        case transferAll = "TRANSFER_ALL"
        case tetherCamPhotos = "TETHERCAM_PHOTOS"
        case transferRequired = "TRANSFER_REQUIRED"
        case pending = "PENDING"
        case photosOnly = "PHOTOS_ONLY"
        case cancelled = "CANCELLED"
    }

    enum ReceiverMode: Equatable { case tetherCam, tetherTransfer }
    @Published private(set) var receiverMode: ReceiverMode = .tetherCam
    enum State: Equatable {
        case disconnected
        case checking
        case discovering
        case connected
        case sending
        case error(String)

        var title: String {
            switch self {
            case .disconnected:
                return "Disconnected"
            case .checking:
                return "Checking…"
            case .discovering:
                return "Searching local network…"
            case .connected:
                return "Connected"
            case .sending:
                return "Sending photo…"
            case .error(let message):
                return message
            }
        }

        var isConnected: Bool {
            switch self {
            case .connected, .sending:
                return true
            default:
                return false
            }
        }
    }

    @Published private(set) var state: State = .disconnected
    @Published private(set) var lastTransferredFileName: String?
    @Published private(set) var discoveredReceivers: [ReceiverEndpoint] = []
    @Published private(set) var isDiscovering = false

    private let session: URLSession

    init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 30
        configuration.waitsForConnectivity = false

        session = URLSession(configuration: configuration)
    }

    func queryMode(host: String) async {
        receiverMode = .tetherCam
        guard let base = try? Self.makeBaseURL(from: host) else {
            return
        }
        var request = URLRequest(url: base.appendingPathComponent("api/mode"))
        request.httpMethod = "GET"
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return
            }
            let payload = try JSONDecoder().decode(ModeResponse.self, from: data)
            receiverMode = payload.mode == "tethertransfer" ? .tetherTransfer : .tetherCam
        } catch {
            receiverMode = .tetherCam
        }
    }

    func preflight(source: String, items: [PreflightItem], host: String) async -> PreflightAction? {
        guard let base = try? Self.makeBaseURL(from: host) else { return nil }
        var request = URLRequest(url: base.appendingPathComponent("api/transfer/preflight"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        guard let body = try? JSONEncoder().encode(PreflightRequest(source: source, items: items)) else { return nil }
        request.httpBody = body
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return nil }
            let initial = try JSONDecoder().decode(PreflightResponse.self, from: data)
            if initial.action != .pending { return initial.action }
            guard let requestId = initial.requestId else { return nil }
            for _ in 0..<120 {
                try? await Task.sleep(nanoseconds: 500_000_000)
                do {
                    let statusURL = base.appendingPathComponent("api/transfer/preflight/\(requestId)")
                    let (statusData, statusResponse) = try await session.data(for: URLRequest(url: statusURL))
                    guard let statusHTTP = statusResponse as? HTTPURLResponse,
                          (200...299).contains(statusHTTP.statusCode) else { continue }
                    let result = try JSONDecoder().decode(PreflightResponse.self, from: statusData)
                    if result.action != .pending { return result.action }
                } catch {
                    continue
                }
            }
            return nil
        } catch {
            return nil
        }
    }

    @discardableResult
    func checkConnection(
        host: String,
        showProgress: Bool = true
    ) async -> Bool {
        #if targetEnvironment(simulator)
        if showProgress {
            state = .checking
        }

        try? await Task.sleep(nanoseconds: 180_000_000)
        state = .connected
        return true
        #else
        guard case .sending = state else {
            if showProgress {
                state = .checking
            }

            if let _ = await Self.probeReceiver(host: host, timeout: 1.2) {
                state = .connected
                return true
            }

            state = .disconnected
            return false
        }

        return true
        #endif
    }

    func discoverReceivers(lastKnownHost: String = "") async -> [ReceiverEndpoint] {
        #if targetEnvironment(simulator)
        state = .discovering
        isDiscovering = true
        try? await Task.sleep(nanoseconds: 250_000_000)

        let result = [
            ReceiverEndpoint(
                host: "192.168.1.25",
                machineName: "MOCK-LAPTOP"
            )
        ]

        discoveredReceivers = result
        isDiscovering = false
        state = .connected
        return result
        #else
        guard !isDiscovering else {
            return discoveredReceivers
        }

        isDiscovering = true
        state = .discovering
        defer {
            isDiscovering = false
        }

        var candidates: [String] = []
        var seen = Set<String>()

        func appendCandidate(_ host: String) {
            guard Self.isPrivateIPv4(host) else { return }
            guard seen.insert(host).inserted else { return }
            candidates.append(host)
        }

        if let remembered = Self.hostOnly(from: lastKnownHost) {
            appendCandidate(remembered)
        }

        let localAddresses = Self.localPrivateIPv4Addresses()

        // Fast path for Apple's common Personal Hotspot subnet.
        for hostNumber in 2...15 {
            appendCandidate("172.20.10.\(hostNumber)")
        }

        // General LAN discovery. We intentionally scan /24 because the typical
        // classroom/home LAN and iPhone hotspot use small local subnets.
        for localIP in localAddresses {
            let parts = localIP.split(separator: ".")
            guard parts.count == 4 else { continue }

            let prefix = "\(parts[0]).\(parts[1]).\(parts[2])"

            for hostNumber in 1...254 {
                let host = "\(prefix).\(hostNumber)"
                if host != localIP {
                    appendCandidate(host)
                }
            }
        }

        var found: [ReceiverEndpoint] = []

        // Small batches keep the scan responsive without creating hundreds
        // of simultaneous sockets.
        let batchSize = 28

        for batchStart in stride(from: 0, to: candidates.count, by: batchSize) {
            if Task.isCancelled {
                break
            }

            let end = min(batchStart + batchSize, candidates.count)
            let batch = Array(candidates[batchStart..<end])

            let batchResults = await withTaskGroup(
                of: ReceiverEndpoint?.self,
                returning: [ReceiverEndpoint].self
            ) { group in
                for host in batch {
                    group.addTask {
                        await Self.probeReceiver(host: host, timeout: 0.55)
                    }
                }

                var results: [ReceiverEndpoint] = []

                for await result in group {
                    if let result {
                        results.append(result)
                    }
                }

                return results
            }

            found.append(contentsOf: batchResults)

            // A remembered receiver or a single receiver is enough for the
            // normal automatic-connect case. Stop early to avoid needless scan time.
            if let remembered = Self.hostOnly(from: lastKnownHost),
               found.contains(where: { $0.host == remembered }) {
                break
            }

            if found.count == 1 && batchStart >= 14 {
                break
            }
        }

        // De-duplicate and put remembered receiver first.
        var unique: [ReceiverEndpoint] = []
        var foundHosts = Set<String>()

        for receiver in found where foundHosts.insert(receiver.host).inserted {
            unique.append(receiver)
        }

        if let remembered = Self.hostOnly(from: lastKnownHost),
           let index = unique.firstIndex(where: { $0.host == remembered }) {
            let preferred = unique.remove(at: index)
            unique.insert(preferred, at: 0)
        } else {
            unique.sort {
                ($0.machineName ?? $0.host)
                    .localizedCaseInsensitiveCompare($1.machineName ?? $1.host) == .orderedAscending
            }
        }

        discoveredReceivers = unique
        state = unique.isEmpty ? .disconnected : .connected
        return unique
        #endif
    }

    @discardableResult
    func sendJPEG(
        _ data: Data,
        host: String,
        fileName: String? = nil,
        importBatchId: String? = nil,
        importIndex: Int? = nil,
        importCount: Int? = nil
    ) async -> Bool {
        #if targetEnvironment(simulator)
        let resolvedFileName = fileName ?? Self.makeFileName()
        state = .sending
        try? await Task.sleep(nanoseconds: 350_000_000)
        lastTransferredFileName = resolvedFileName
        state = .connected
        return true
        #else
        do {
            let baseURL = try Self.makeBaseURL(from: host)
            let url = baseURL.appendingPathComponent("api/photos")

            let resolvedFileName = fileName ?? Self.makeFileName()

            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.httpBody = data
            request.timeoutInterval = 30
            request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
            request.setValue(resolvedFileName, forHTTPHeaderField: "X-Filename")
            request.setValue(
                ISO8601DateFormatter().string(from: Date()),
                forHTTPHeaderField: "X-Captured-At"
            )

            if let importBatchId,
               !importBatchId.isEmpty {
                request.setValue(
                    importBatchId,
                    forHTTPHeaderField: "X-TetherCam-Import-Batch"
                )
            }

            if let importIndex,
               importIndex > 0 {
                request.setValue(
                    String(importIndex),
                    forHTTPHeaderField: "X-TetherCam-Import-Index"
                )
            }

            if let importCount,
               importCount > 0 {
                request.setValue(
                    String(importCount),
                    forHTTPHeaderField: "X-TetherCam-Import-Count"
                )
            }

            state = .sending

            let (_, response) = try await session.data(for: request)

            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                throw TransferError.serverRejected
            }

            lastTransferredFileName = resolvedFileName
            state = .connected
            return true
        } catch {
            state = .error(error.localizedDescription)
            return false
        }
        #endif
    }

    nonisolated
    private static func probeReceiver(
        host: String,
        timeout: TimeInterval
    ) async -> ReceiverEndpoint? {
        do {
            let baseURL = try makeBaseURL(from: host)
            let healthURL = baseURL.appendingPathComponent("health")

            var request = URLRequest(url: healthURL)
            request.httpMethod = "GET"
            request.timeoutInterval = timeout
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = timeout
            configuration.timeoutIntervalForResource = timeout

            let localSession = URLSession(configuration: configuration)
            let (data, response) = try await localSession.data(for: request)

            guard let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else {
                return nil
            }

            let health = try? JSONDecoder().decode(HealthResponse.self, from: data)

            guard health?.ok != false else {
                return nil
            }

            if let app = health?.app,
               app != "TetherCam.Windows" {
                return nil
            }

            return ReceiverEndpoint(
                host: host,
                machineName: health?.machine
            )
        } catch {
            return nil
        }
    }

    nonisolated
    private static func makeBaseURL(from host: String) throws -> URL {
        var value = host.trimmingCharacters(in: .whitespacesAndNewlines)

        if value.isEmpty {
            throw TransferError.invalidHost
        }

        if !value.contains("://") {
            value = "http://\(value)"
        }

        guard var components = URLComponents(string: value) else {
            throw TransferError.invalidHost
        }

        if components.port == nil {
            components.port = 8765
        }

        components.path = ""
        components.query = nil
        components.fragment = nil

        guard let url = components.url else {
            throw TransferError.invalidHost
        }

        return url
    }

    nonisolated
    private static func hostOnly(from value: String) -> String? {
        var trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !trimmed.isEmpty else {
            return nil
        }

        if !trimmed.contains("://") {
            trimmed = "http://\(trimmed)"
        }

        return URLComponents(string: trimmed)?.host
    }

    nonisolated
    private static func localPrivateIPv4Addresses() -> [String] {
        var pointer: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&pointer) == 0, let first = pointer else {
            return []
        }

        defer {
            freeifaddrs(pointer)
        }

        var result: [String] = []
        var current: UnsafeMutablePointer<ifaddrs>? = first

        while let interface = current {
            defer {
                current = interface.pointee.ifa_next
            }

            guard let addressPointer = interface.pointee.ifa_addr else {
                continue
            }

            let address = addressPointer.pointee

            guard address.sa_family == UInt8(AF_INET) else {
                continue
            }

            var hostname = [CChar](
                repeating: 0,
                count: Int(NI_MAXHOST)
            )

            let status = getnameinfo(
                addressPointer,
                socklen_t(address.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )

            guard status == 0 else {
                continue
            }

            let ip = String(cString: hostname)

            if isPrivateIPv4(ip) && ip != "127.0.0.1" {
                result.append(ip)
            }
        }

        return Array(Set(result))
    }

    nonisolated
    private static func isPrivateIPv4(_ value: String) -> Bool {
        let parts = value.split(separator: ".").compactMap { Int($0) }

        guard parts.count == 4 else {
            return false
        }

        if parts[0] == 10 {
            return true
        }

        if parts[0] == 172 && (16...31).contains(parts[1]) {
            return true
        }

        if parts[0] == 192 && parts[1] == 168 {
            return true
        }

        return false
    }

    nonisolated
    private static func makeFileName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd_HHmmss_SSS"
        return "IMG_\(formatter.string(from: Date())).jpg"
    }
}

private struct ModeResponse: Decodable { let mode: String }
struct PreflightItem: Codable {
    let id: String
    let name: String
    let kind: String
    let size: Int64?
}
private struct PreflightRequest: Encodable { let source: String; let items: [PreflightItem] }
private struct PreflightResponse: Decodable {
    let action: TransferClient.PreflightAction
    let requestId: String?
}

private struct HealthResponse: Decodable, Sendable {
    let ok: Bool
    let app: String?
    let machine: String?
}

private enum TransferError: LocalizedError {
    case invalidHost
    case serverRejected

    var errorDescription: String? {
        switch self {
        case .invalidHost:
            return "Invalid Windows receiver address."
        case .serverRejected:
            return "Windows receiver rejected the photo."
        }
    }
}
