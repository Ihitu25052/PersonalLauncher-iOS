import Foundation
import UniformTypeIdentifiers

struct TransferFile {
    let url: URL
    let fileName: String
    let size: Int64
    let isAppOwned: Bool

    init(url: URL, fileName: String? = nil, isAppOwned: Bool) throws {
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path) else {
            throw FileTransferClient.UploadError.invalidFile("Staged transfer file missing: \(url.lastPathComponent)")
        }
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey, .isReadableKey])
        let size = Int64(values.fileSize ?? 0)
        guard values.isRegularFile == true, values.isReadable == true, size > 0 else {
            throw FileTransferClient.UploadError.invalidFile("Transfer file is not readable or has zero bytes: \(url.lastPathComponent)")
        }
        self.url = url
        self.fileName = fileName ?? url.lastPathComponent
        self.size = size
        self.isAppOwned = isAppOwned
    }
}

final class FileTransferClient: NSObject, URLSessionTaskDelegate, URLSessionDataDelegate {
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var responseData: [Int: Data] = [:]
    private var sessionInvalidated = false

    enum UploadError: LocalizedError {
        case invalidFile(String)
        case server(status: Int, body: String)

        var errorDescription: String? {
            switch self {
            case .invalidFile(let message): return message
            case .server(let status, let body):
                return body.isEmpty ? "HTTP \(status)" : "HTTP \(status): \(body)"
            }
        }
    }

    func preflight(files: [URL], host: String) async -> Bool {
        guard let base = URL(string: host.contains("://") ? host : "http://\(host)") else { return false }
        var request = URLRequest(url: base.appendingPathComponent("api/transfer/preflight"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let items = files.map { url in
            ["id": UUID().uuidString, "name": url.lastPathComponent, "kind": "file"] as [String: String]
        }
        guard let body = try? JSONSerialization.data(withJSONObject: ["source": "files", "items": items]) else { return false }
        request.httpBody = body
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else { return false }
            let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            if payload?["action"] as? String == "TRANSFER_ALL" { return true }
            guard payload?["action"] as? String == "PENDING",
                  let id = payload?["requestId"] as? String else { return false }
            for _ in 0..<120 {
                try await Task.sleep(nanoseconds: 500_000_000)
                do {
                    let statusURL = base.appendingPathComponent("api/transfer/preflight/\(id)")
                    let (statusData, statusResponse) = try await URLSession.shared.data(from: statusURL)
                    guard let statusHTTP = statusResponse as? HTTPURLResponse,
                          (200...299).contains(statusHTTP.statusCode),
                          let status = try JSONSerialization.jsonObject(with: statusData) as? [String: Any],
                          let action = status["action"] as? String else { continue }
                    if action == "TRANSFER_ALL" { return true }
                    if action != "PENDING" { return false }
                } catch {
                    continue
                }
            }
            return false
        } catch {
            return false
        }
    }

    func upload(file: TransferFile, host: String, progress: @escaping (Int64, Int64) -> Void) async throws {
        if sessionInvalidated {
            session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
            sessionInvalidated = false
        }
        let fileURL = file.url
        let verifiedFile = try TransferFile(url: fileURL, fileName: file.fileName, isAppOwned: file.isAppOwned)
        let size = verifiedFile.size
        print("VIDEO_UPLOAD_PREPARED name=\(verifiedFile.fileName) size=\(size) exists=true owned=\(verifiedFile.isAppOwned)")
        let name = verifiedFile.fileName
        var components = URLComponents(string: host.contains("://") ? host : "http://\(host)")
        if components?.port == nil {
            components?.port = 8765
        }
        components?.path = "/api/transfer/files"
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "X-TetherTransfer-Version")
        request.setValue(name, forHTTPHeaderField: "X-File-Name")
        request.setValue(String(size), forHTTPHeaderField: "X-File-Size")
        request.setValue(UUID().uuidString, forHTTPHeaderField: "X-Transfer-Id")
        print("REQUEST_CREATED url=\(url.absoluteString)")

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            var task: URLSessionUploadTask!
            task = session.uploadTask(with: request, fromFile: fileURL) { [weak self] data, response, error in
                defer { self?.responseData.removeValue(forKey: task.taskIdentifier) }
                if let error {
                    let nsError = error as NSError
                    print("URLSESSION_ERROR domain=\(nsError.domain) code=\(nsError.code) description=\(nsError.localizedDescription)")
                    continuation.resume(throwing: error)
                    return
                }
                guard let http = response as? HTTPURLResponse else { continuation.resume(throwing: URLError(.badServerResponse)); return }
                print("HTTP_RESPONSE status=\(http.statusCode)")
                guard (200...299).contains(http.statusCode) else {
                    let body = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                    continuation.resume(throwing: UploadError.server(status: http.statusCode, body: body))
                    return
                }
                print("UPLOAD_SUCCESS name=\(verifiedFile.fileName)")
                continuation.resume()
            }
            print("UPLOAD_TASK_CREATED exists=\(FileManager.default.fileExists(atPath: fileURL.path))")
            task.resume()
            print("UPLOAD_TASK_RESUMED name=\(fileURL.lastPathComponent)")
        }
    }

    func cancelAll() {
        session.invalidateAndCancel()
        sessionInvalidated = true
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        NotificationCenter.default.post(name: .fileTransferProgress, object: nil, userInfo: ["sent": totalBytesSent, "total": totalBytesExpectedToSend])
    }
}

extension Notification.Name { static let fileTransferProgress = Notification.Name("TetherTransfer.fileProgress") }
