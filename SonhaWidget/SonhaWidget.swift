import WidgetKit
import SwiftUI

struct Entry: TimelineEntry {
    var date: Date; var name: String; var progress: Double; var remaining: String
}
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), name: "[Dream]", progress: 0.4, remaining: "")
    }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(read()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [read()], policy: .after(Date().addingTimeInterval(3600))))
    }
    private func read() -> Entry {
        let d = UserDefaults(suiteName: "group.com.kyoto.sonha")
        return Entry(date: Date(),
                     name: d?.string(forKey: "widget.name") ?? "[Dream]",
                     progress: d?.double(forKey: "widget.progress") ?? 0,
                     remaining: d?.string(forKey: "widget.remaining") ?? "")
    }
}
struct SonhaWidgetView: View {
    var entry: Entry
    private var leftWord: String {
        switch Locale.preferredLanguages.first?.prefix(2).lowercased() {
        case "pt": return "Faltam"
        case "de": return "Fehlen"
        case "it": return "Mancano"
        case "es": return "Faltan"
        case "fr": return "Reste"
        default: return "Left"
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("MY [DREAM]").font(.system(size: 9, weight: .semibold, design: .monospaced))
                .kerning(1.8).foregroundStyle(Color(red: 0.16, green: 0.47, blue: 1.0))
            Text(entry.name).font(.system(size: 20, weight: .semibold, design: .serif))
                .foregroundStyle(Color.white).lineLimit(2)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.18)).frame(height: 2)
                    Rectangle().fill(Color(red: 0.16, green: 0.47, blue: 1.0))
                        .frame(width: geo.size.width * CGFloat(entry.progress), height: 2)
                }
            }.frame(height: 4)
            Text(entry.remaining.isEmpty ? "\(Int(entry.progress * 100))%"
                 : "\(leftWord) \(entry.remaining) · \(Int(entry.progress * 100))%")
                .font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.white.opacity(0.62))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(Color.black, for: .widget)
    }
}
@main struct SonhaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SonhaWidget", provider: Provider()) { SonhaWidgetView(entry: $0) }
            .configurationDisplayName("[Dream]")
            .description("[Dream]")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
