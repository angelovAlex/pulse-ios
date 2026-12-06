//
//  PulseWidget.swift
//  The home-screen heatmap.
//
//  It FETCHES ITSELF rather than being fed by the app: the two targets share no
//  container (no application-group entitlement on this Mac's wildcard profile),
//  so a widget-reading-app's-snapshot design was never available. Fetching has
//  the better failure modes anyway - the grid is current even if the app has
//  not been opened for days, and a refresh on a dead network falls back to the
//  last good copy on disk instead of blanking the square.
//
//  The backend's address is the widget's OWN configuration (pulse_base in its
//  UserDefaults, settable from the app's widget configuration UI). That is a
//  detail, not a nicety: a hard-coded address that the phone cannot reach is the
//  single most likely way for a widget to look broken while the backend is fine.
//

import SwiftUI
import WidgetKit

/// Neither the app nor the widget has to guess: the timeline asks the network
/// every REFRESH_MINUTES, and a failed fetch draws the cache.
private let REFRESH_MINUTES = 5

struct PulseEntry: TimelineEntry {
    let date: Date
    let report: PulseReport?
}

struct PulseProvider: TimelineProvider {
    func placeholder(in context: Context) -> PulseEntry {
        PulseEntry(date: Date(), report: PulsePreview.report)
    }

    func getSnapshot(in context: Context, completion: @escaping (PulseEntry) -> Void) {
        // A gallery preview must not wait on the LAN.
        completion(PulseEntry(date: Date(),
                              report: context.isPreview ? PulsePreview.report : PulseAPI.cached()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<PulseEntry>) -> Void) {
        PulseAPI.fetch { report in
            let now = Date()
            let next = now.addingTimeInterval(Double(REFRESH_MINUTES) * 60)
            completion(Timeline(entries: [PulseEntry(date: now, report: report)],
                                policy: .after(next)))
        }
    }
}

struct PulseWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    var entry: PulseEntry

    /// A widget cannot scroll, so it shows the entities that FIT its box: more,
    /// smaller tiles on a small square, fewer, larger ones on a large one.
    private var target: CGFloat {
        switch family {
        case .systemSmall: return 62
        case .systemMedium: return 62
        default: return 70
        }
    }

    private var maxRows: Int {
        switch family {
        case .systemSmall: return 4
        case .systemMedium: return 3
        default: return 6
        }
    }

    var body: some View {
        HeatmapView(report: entry.report, target: target, maxRows: maxRows)
            .containerBackground(for: .widget) { Color(white: 0.11) }
    }
}

struct PulseWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PulseHeatmap", provider: PulseProvider()) { entry in
            PulseWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Pulse")
        .description("Which of your systems is not right, by day.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct PulseWidgetBundle: WidgetBundle {
    var body: some Widget {
        PulseWidget()
    }
}

/// A fixed, plausible picture for the gallery and for SwiftUI previews - it
/// exists so the widget looks like itself before any network call, never so it
/// can be mistaken for real data (the app always passes a fetched report).
enum PulsePreview {
    static var report: PulseReport {
        let names = ["Bishop", "Ollama", "Disk", "GitHub", "node :3111", "Internet", "Pulse"]
        let entities = names.enumerated().map { i, name in
            PulseEntity(id: "\(i)", name: name,
                        level: i == 3 ? "down" : i == 2 ? "warn" : "ok",
                        detail: i == 3 ? "connection refused" : "ok")
        }
        return PulseReport(status: "down", entities: entities)
    }
}