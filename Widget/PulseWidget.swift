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

    /// Half the previous size (Alex, 2026-12-06: "make them 2 times smaller").
    /// The SAME size on every family: the grid is square, so a wider box does not
    /// need more columns, and a tile should not change size between the home
    /// screen and the app.
    private var target: CGFloat { 17 }

    /// How many cells this box can hold, so a long entity list is CUT rather
    /// than drawn outside the widget. The grid is square, so these are the
    /// largest n x n that fits each family.
    private var maxCells: Int {
        switch family {
        case .systemSmall: return 9     // 3 x 3
        case .systemMedium: return 16   // 4 x 4
        default: return 36              // 6 x 6
        }
    }

    var body: some View {
        HeatmapView(report: entry.report, target: target, maxCells: maxCells)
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

/// The gallery picture and the placeholder, so the widget looks like itself
/// before any network call. It is built from the SHARED samples in
/// PulseAPI.swift, never so it can be mistaken for real data.
enum PulsePreview {
    static var report: PulseReport { PulseSample.oneDown }
}

// MARK: - Previews
//
// What these are for: playing with the widget's style without a phone, a build,
// or a network. Both schemes are needed - a widget preview only shows the real
// face inside its own container when the family is set, and `#Preview(as:)` is
// the only way to get the home-screen padding and the container background.

#Preview("Widget - small", as: .systemSmall) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.oneWarn)
    PulseEntry(date: .now, report: PulseSample.allOK)
}

#Preview("Widget - medium", as: .systemMedium) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.sixteen)
}

#Preview("Widget - large", as: .systemLarge) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.sixteen)
}

#Preview("Widget - nothing watched", as: .systemSmall) {
    PulseWidget()
} timeline: {
    PulseEntry(date: .now, report: PulseSample.empty)
}

/// The FACE at a chosen size, free of widget-container rules: this is the one to
/// use while changing gaps and tile sizes, because it redraws immediately as the
/// numbers change.
#Preview("Face - style board") {
    VStack(alignment: .leading, spacing: 22) {
        HeatmapView(report: PulseSample.oneDown, target: 17, maxCells: 9)
            .frame(width: 155, height: 155)
            .padding(14)
            .background(Color(white: 0.11))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

        HeatmapView(report: PulseSample.sixteen, target: 17, maxCells: 16)
            .frame(width: 329, height: 155)
            .padding(14)
            .background(Color(white: 0.11))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

        HeatmapView(report: PulseSample.empty, target: 17, maxCells: 9)
            .frame(width: 155, height: 155)
            .padding(14)
            .background(Color(white: 0.11))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    .padding(20)
    .background(Color.black)
}

/// The whole palette on one screen - the colours are sampled constants, so when
/// one of them looks wrong the fastest way to judge a replacement is to see them
/// side by side at the size they will actually be drawn.
#Preview("Palette") {
    let rows: [(String, Color)] = [
        ("ok (mid blue)", PulsePalette.ok),
        ("warn (deep blue)", PulsePalette.warn),
        ("down / empty (slate)", PulsePalette.empty),
        ("good[0] lightest", PulsePalette.good[0]),
        ("good[3] darkest", PulsePalette.good[3]),
    ]
    return VStack(alignment: .leading, spacing: 12) {
        ForEach(rows, id: \.0) { name, c in
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(c).frame(width: 17, height: 17)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(c).frame(width: 74, height: 74)
                Text(name).font(.footnote).foregroundStyle(.white)
            }
        }
    }
    .padding(20)
    .background(Color.black)
}