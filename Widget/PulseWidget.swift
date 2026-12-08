import SwiftUI
import WidgetKit

struct PulseEntry: TimelineEntry {
    let date: Date
    let report: PulseReport?
}

struct PulseProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: Date(), report: PulseSample.mixed)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        completion(PulseEntry(date: Date(), report: PulseAPI.cached()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        PulseAPI.fetch { report in
            let now = Date()
            // One minute, not five: a deadline turns red on its own minute and
            // a widget that takes five of them to show it is a widget Alex
            // will not trust. The backend is a LAN server and a fetch is a few
            // milliseconds, so the cost is the phone's radio, not the Mac.
            completion(Timeline(entries: [PulseEntry(date: now, report: report)],
                                policy: .after(now.addingTimeInterval(60))))
        }
    }
}

struct PulseWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PulseEntry

    var body: some View {
        face
            .containerBackground(for: .widget) { Color(white: 0.11) }
    }

    @ViewBuilder
    private var face: some View {
        switch family {
        case .systemSmall:
            HeatmapView(report: entry.report, rows: 9, columns: 9, tile: 10)
        case .systemMedium:
            HeatmapView(report: entry.report, rows: 9, columns: 22, tile: 10)
        default:
            HeatmapView(report: entry.report, rows: 27, columns: 22, tile: 10)
        }
    }
}

struct PulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulseHeatmap", provider: PulseProvider()) { entry in
            PulseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Pulse")
        .description("Which of your systems is not right.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct PulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        PulseWidget()
    }
}

#Preview("small", as: .systemSmall) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.mixed)
}

#Preview("medium", as: .systemMedium) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.mixed)
}

#Preview("large", as: .systemLarge) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.mixed)
}

#Preview("medium - quiet") {
    HeatmapView(report: PulseSample.allOK, rows: 9, columns: 22, tile: 10)
        .frame(width: 329, height: 155)
        .padding(16)
        .background(Color(white: 0.11))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .padding()
        .background(Color.black)
}