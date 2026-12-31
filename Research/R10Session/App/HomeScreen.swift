import SwiftUI

struct HomeScreen: View {
    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                VStack(spacing: 18) {
                    Spacer()
                    Text("TetherCam").font(.largeTitle.weight(.semibold))
                    Text("Choose a workspace").foregroundStyle(.secondary)
                    VStack(spacing: 14) {
                        NavigationLink { CameraScreen() } label: {
                            ModuleCard(title: "TetherCam", subtitle: "Camera · Scan · OCR · PDF", description: "Capture and scan from iPhone")
                        }.buttonStyle(.plain)
                        NavigationLink { TransferScreen() } label: {
                            ModuleCard(title: "TetherTransfer", subtitle: "Photos · Videos · Files", description: "Transfer files from iPhone to PC")
                        }.buttonStyle(.plain)
                    }.frame(maxWidth: 430)
                    Spacer()
                }.padding(24).foregroundStyle(.white)
            }.toolbar(.hidden, for: .navigationBar)
        }.preferredColorScheme(.dark)
    }
}

private struct ModuleCard: View {
    let title: String
    let subtitle: String
    let description: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.title2.weight(.semibold))
            Text(subtitle).foregroundStyle(.blue)
            Text(description).font(.subheadline).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.14)))
    }
}
