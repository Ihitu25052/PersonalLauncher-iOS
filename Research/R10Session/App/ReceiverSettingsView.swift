import SwiftUI

struct ReceiverSettingsView: View {
    @Binding var receiverHost: String
    @ObservedObject var transfer: TransferClient
    @ObservedObject var camera: CameraService

    @AppStorage("autoDiscoverReceiver")
    private var autoDiscoverReceiver = true

    @AppStorage("showCameraGrid")
    private var showCameraGrid = true

    @AppStorage("continuousAutoFocus")
    private var continuousAutoFocus = true

    @AppStorage("lockTelephotoAt3x")
    private var lockTelephotoAt3x = false

    @Environment(\.dismiss)
    private var dismiss

    @State private var draftHost = ""
    @State private var showTransferFiles = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Connection") {
                    Toggle(
                        "Auto-discover receiver",
                        isOn: $autoDiscoverReceiver
                    )

                    Button {
                        Task {
                            let receivers = await transfer.discoverReceivers(
                                lastKnownHost: draftHost
                            )

                            if let first = receivers.first {
                                draftHost = first.host
                                _ = await transfer.checkConnection(
                                    host: first.host,
                                    showProgress: false
                                )
                            }
                        }
                    } label: {
                        HStack {
                            if transfer.isDiscovering {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: "dot.radiowaves.left.and.right")
                            }

                            Text(
                                transfer.isDiscovering
                                    ? "Searching…"
                                    : "Find receivers now"
                            )
                        }
                    }
                    .disabled(transfer.isDiscovering)

                    if !transfer.discoveredReceivers.isEmpty {
                        ForEach(transfer.discoveredReceivers) { receiver in
                            Button {
                                draftHost = receiver.host

                                Task {
                                    _ = await transfer.checkConnection(
                                        host: receiver.host
                                    )
                                }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(receiver.displayName)
                                            .foregroundStyle(.primary)

                                        Text(receiver.host)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }

                                    Spacer()

                                    if draftHost == receiver.host {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.green)
                                    }
                                }
                            }
                        }
                    }

                    TextField("Receiver address", text: $draftHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.numbersAndPunctuation)

                    HStack {
                        Circle()
                            .fill(
                                transfer.state.isConnected
                                    ? Color.green
                                    : Color.orange
                            )
                            .frame(width: 9, height: 9)

                        Text(transfer.state.title)

                        Spacer()

                        Text("LAN / Hotspot")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Button("Test connection") {
                        Task {
                            _ = await transfer.checkConnection(host: draftHost)
                        }
                    }

                    Button("Save receiver") {
                        receiverHost = draftHost
                    }
                    .disabled(
                        draftHost
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .isEmpty
                    )
                }

                Section("TetherTransfer") {
                    Button("Send Files to PC") { showTransferFiles = true }
                }

                Section("Camera") {
                    Toggle("Lock Telephoto at 3x", isOn: $lockTelephotoAt3x)
                        .disabled(!camera.isPhysicalTelephotoAvailable)
                        .onChange(of: lockTelephotoAt3x) { enabled in
                            camera.setTelephotoLock(enabled)
                        }

                    Text(camera.isPhysicalTelephotoAvailable
                         ? "Always use the physical telephoto camera at 3x and above."
                         : "Telephoto camera not available on this device.")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle("Continuous auto focus", isOn: $continuousAutoFocus)
                        .onChange(of: continuousAutoFocus) { enabled in
                            camera.setContinuousAutoFocus(enabled)
                        }

                    Toggle("Grid", isOn: $showCameraGrid)

                    LabeledContent("JPEG quality", value: "High")
                }

                Section {
                    Text(
                        "TetherCam connects directly to the Windows receiver on the same Wi-Fi LAN or through iPhone Personal Hotspot. Automatic discovery searches the local private network."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        if !draftHost
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                            .isEmpty {
                            receiverHost = draftHost
                        }

                        dismiss()
                    }
                }
            }
            .onAppear {
                draftHost = receiverHost
                camera.setContinuousAutoFocus(continuousAutoFocus)
                camera.setTelephotoLock(lockTelephotoAt3x)
            }
            .sheet(isPresented: $showTransferFiles) {
                TransferScreen()
            }
        }
    }
}
