import SwiftUI
import UniformTypeIdentifiers

struct TransferScreen: View {
    @AppStorage("receiverHost") private var receiverHost = ""
    @State private var pickerPresented = false
    @State private var files: [URL] = []
    @State private var currentIndex: Int?
    @State private var sentBytes: Int64 = 0
    @State private var totalBytes: Int64 = 0
    @State private var statuses: [String: String] = [:]
    @State private var client = FileTransferClient()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 22) {
                Text("TetherTransfer")
                    .font(.largeTitle.weight(.semibold))
                Text("Send photos, videos and files to your PC")
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    Circle()
                        .fill(.orange)
                        .frame(width: 9, height: 9)
                    Text("Not connected · Waiting for iPhone")
                        .foregroundStyle(.secondary)
                }
                Button("Choose Files") {
                    pickerPresented = true
                }
                .buttonStyle(.borderedProminent)

                VStack(spacing: 10) {
                    ForEach(files, id: \.self) { file in
                        HStack {
                            Text(file.lastPathComponent)
                                .lineLimit(1)
                            Spacer()
                            Text(statuses[file.lastPathComponent] ?? "Waiting")
                                .foregroundStyle(.secondary)
                            if statuses[file.lastPathComponent] == "Failed" || statuses[file.lastPathComponent] == "Cancelled" {
                                Button("Retry") {
                                    Task {
                                        await uploadOne(index: files.firstIndex(of: file) ?? 0)
                                    }
                                }
                            }
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    }
                }
                .frame(maxWidth: 430)

                if !files.isEmpty {
                    Text("Selected: \(files.count) files · \(totalBytes / 1024 / 1024) MB")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                if let currentIndex, files.indices.contains(currentIndex) {
                    ProgressView(value: totalBytes > 0 ? Double(sentBytes) / Double(totalBytes) : 0)
                    Button("Cancel") {
                        client.cancelAll()
                        statuses[files[currentIndex].lastPathComponent] = "Cancelled"
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(24)
            .foregroundStyle(.white)
        }
        .navigationTitle("TetherTransfer")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
        .fileImporter(
            isPresented: $pickerPresented,
            allowedContentTypes: [.data],
            allowsMultipleSelection: true
        ) { result in
            guard case .success(let urls) = result else { return }
            files = urls
            totalBytes = urls.reduce(0) { total, url in
                total + Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
            Task {
                await uploadQueue()
            }
        }
    }

    @MainActor
    private func uploadQueue() async {
        guard !receiverHost.isEmpty else { return }
        guard await client.preflight(files: files, host: receiverHost) else {
            for file in files {
                statuses[file.lastPathComponent] = "Cancelled"
            }
            return
        }
        for index in files.indices {
            await uploadOne(index: index)
        }
        currentIndex = nil
    }

    @MainActor
    private func uploadOne(index: Int) async {
        guard !receiverHost.isEmpty, files.indices.contains(index) else { return }
        let file = files[index]
        guard file.startAccessingSecurityScopedResource() else {
            statuses[file.lastPathComponent] = "Failed"
            return
        }
        defer { file.stopAccessingSecurityScopedResource() }

        currentIndex = index
        sentBytes = 0
        statuses[file.lastPathComponent] = "Receiving"

        do {
            let transferFile = try TransferFile(url: file, isAppOwned: false)
            try await client.upload(file: transferFile, host: receiverHost) { sent, total in
                Task { @MainActor in
                    sentBytes = sent
                    _ = total
                }
            }
            statuses[file.lastPathComponent] = "Completed"
        } catch {
            statuses[file.lastPathComponent] = "Failed"
        }
    }

    private func placeholderRow(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.headline)
            Spacer()
            Text("Coming next")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
}
