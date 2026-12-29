import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    var date: Date; var name: String; var progress: Double; var remaining: String
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), name: "Sonha", progress: 0.4, remaining: "")
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .after(Date().addingTimeInterval(3600))))
    }
    private func read() -> Entry {
        let d = UserDefaults(suiteName: "group.com.kyoto.sonha")
        return Entry(date: Date(),
                     name: d?.string(forKey: "widget.name") ?? "Sonha",
                     progress: d?.double(forKey: "widget.progress") ?? 0,
                     remaining: d?.string(forKey: "widget.remaining") ?? "")
    }
}
struct SonhaWidgetView: View {
    var entry: Entry
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SONHO PRIORITÁRIO").font(.system(size: 9, weight: .semibold, design: .monospaced))
                .kerning(1.8).foregroundStyle(Color(red: 0.69, green: 0.49, blue: 0.17))
            Text(entry.name).font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Color(red: 0.11, green: 0.10, blue: 0.09)).lineLimit(2)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.black.opacity(0.15)).frame(height: 2)
                    Rectangle().fill(Color(red: 0.14, green: 0.28, blue: 0.23))
                        .frame(width: geo.size.width * CGFloat(entry.progress), height: 2)
                }
            }.frame(height: 4)
            Text(entry.remaining.isEmpty ? "\(Int(entry.progress * 100))%"
                 : "Faltam \(entry.remaining) · \(Int(entry.progress * 100))%")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(Color(red: 0.957, green: 0.937, blue: 0.890), for: .widget)
    }
}
@main struct SonhaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SonhaWidget", provider: Provider()) { SonhaWidgetView(entry: $0) }
            .configurationDisplayName("Sonho prioritário")
            .description("Progresso do teu sonho nº 1.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
