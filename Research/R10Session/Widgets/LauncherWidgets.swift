import SwiftUI
import WidgetKit

private struct LauncherEntry: TimelineEntry { let date: Date }
private struct LauncherProvider: TimelineProvider {
    func placeholder(in context: Context) -> LauncherEntry { LauncherEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (LauncherEntry) -> Void) {
        completion(LauncherEntry(date: .now))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LauncherEntry>) -> Void) {
        completion(Timeline(entries: [LauncherEntry(date: .now)], policy: .never))
    }
}

private enum Destination: String {
    case translate, tethercam
    var title: String { self == .translate ? "Translate" : "TetherCam" }
    var icon: String { self == .translate ? "TranslateIcon" : "TetherCamIcon" }
    var url: URL { URL(string: "pllauncher-session://open/" + rawValue)! }
}

private struct AppTile: View {
    let destination: Destination
    var body: some View {
        VStack(spacing: 8) {
            Image(destination.icon)
                .resizable().scaledToFit()
                .frame(maxWidth: 76, maxHeight: 76)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            Text(destination.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .accessibilityLabel(destination.title)
    }
}

private struct TranslateWidget: Widget {
    private let destination: Destination = .translate
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PLWidget." + destination.rawValue, provider: LauncherProvider()) { _ in
            AppTile(destination: destination)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(destination.url)
        }
        .configurationDisplayName(destination.title)
        .description("Open " + destination.title + " in PL Session Lab.")
        .supportedFamilies([.systemSmall])
    }
}

private struct TetherCamWidget: Widget {
    private let destination: Destination = .tethercam
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PLWidget." + destination.rawValue, provider: LauncherProvider()) { _ in
            AppTile(destination: destination)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(destination.url)
        }
        .configurationDisplayName(destination.title)
        .description("Open " + destination.title + " in PL Session Lab.")
        .supportedFamilies([.systemSmall])
    }
}

private struct BothAppsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PLWidget.both", provider: LauncherProvider()) { _ in
            HStack(spacing: 8) {
                Link(destination: Destination.translate.url) { AppTile(destination: .translate) }
                Divider().padding(.vertical, 16)
                Link(destination: Destination.tethercam.url) { AppTile(destination: .tethercam) }
            }
            .foregroundStyle(.primary)
            .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("PL Quick Apps")
        .description("Open Translate or TetherCam directly.")
        .supportedFamilies([.systemMedium])
    }
}

@main
struct PLWidgets: WidgetBundle {
    var body: some Widget {
        TranslateWidget()
        TetherCamWidget()
        BothAppsWidget()
    }
}
