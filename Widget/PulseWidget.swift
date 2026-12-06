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

    private var columns: Int {
        switch family {
        case .systemSmall: return 7
        case .systemMedium: return 14
        default: return 30
        }
    }

    /// Rows: the number of entities that fit the height left after the header,
    /// so a small widget shows the first few rather than clipping them.
    private var rows: Int? {
        switch family {
        case .systemSmall: return 4
        case .systemMedium: return 4
        default: return nil
        }
    }

    private var cell: CGFloat {
        switch family {
        case .systemSmall: return 11
        case .systemMedium: return 12
        default: return 13
        }
    }

    var body: some View {
        HeatmapView(report: entry.report, columns: columns, rows: rows,
                    showsLabels: family != .systemSmall, cell: cell)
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
        let days = (0..<35).map { _ in "2026-12-06" }
        let names = ["Bishop", "Ollama", "Disk", "GitHub"]
        let entities = names.enumerated().map { i, name in
            PulseEntity(id: "\(i)", name: name,
                        level: i == 0 ? "down" : "ok",
                        detail: i == 0 ? "connection refused" : "ok",
                        series: (0..<35).map { d in
                            d % 11 == 3 ? 0.0 : Double(4 + (d + i) % 3) / 4.0
                        })
        }
        return PulseReport(status: "down", days: days, entities: entities)
    }
}