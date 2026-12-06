//
//  Heatmap.swift
//  The grid. ONE drawing, used by the app screen and by the widget, so the app
//  cannot drift into a prettier version of what actually sits on the phone.
//
//  Layout follows the reference (Anki's habit heatmap): a header row with a
//  glyph, a title and a capsule badge, a status disc at the trailing edge, then
//  a grid whose LAST cell is today. The reference's rows are weekdays and its
//  columns are weeks; here a row is an ENTITY and a column is a DAY, newest at
//  the right, because "which thing is not right" is a row question and "since
//  when" is a column one.
//
//  Colour carries the meaning: four blues for a good day (deeper = cleaner),
//  grey with a cross for a day that went bad, a near-empty square for a day with
//  no data - and those two must stay distinguishable, because "not watched" is
//  not the same as "watched and broken".
//
//  WIDTH IS A PARAMETER, NOT A MEASUREMENT. The widget is given a fit-to-width
//  grid (it cannot scroll, so a small cell is the only option there); the app
//  scrolls a grid of readable cells instead of shrinking them to 7 pt. Both draw
//  through HeatmapGrid, so the app still previews the widget honestly.
//

import SwiftUI

enum PulsePalette {
    /// Four steps of good, from "barely answered" to "clean all day".
    static let good: [Color] = [
        Color(red: 0.42, green: 0.62, blue: 0.95),
        Color(red: 0.30, green: 0.52, blue: 0.92),
        Color(red: 0.22, green: 0.42, blue: 0.86),
        Color(red: 0.17, green: 0.33, blue: 0.78),
    ]
    static let bad = Color(white: 0.44)
    static let none = Color.white.opacity(0.07)
    static let ink = Color.white.opacity(0.55)

    /// A row's name is dim when it is fine and bright when it is not: on a home
    /// screen at arm's length the eye finds the words faster than the squares,
    /// and a name as grey as the healthy ones hides the one row that matters.
    static func label(_ level: String) -> Color {
        switch level {
        case "down": return .white
        case "warn": return Color(red: 0.98, green: 0.78, blue: 0.45)
        case "skip", "unknown": return Color.white.opacity(0.3)
        default: return ink
        }
    }

    static func status(_ s: String) -> Color {
        switch s {
        case "ok": return Color(red: 0.34, green: 0.68, blue: 0.95)
        case "warn": return Color(red: 0.98, green: 0.72, blue: 0.25)
        case "down": return Color(red: 0.95, green: 0.32, blue: 0.32)
        default: return Color(white: 0.35)
        }
    }
}

/// glyph + "Pulse" + the summary capsule + the status disc. The disc is the
/// "something is not right" glance the whole widget exists for.
struct HeatmapHeader: View {
    let report: PulseReport?
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
            Text("Pulse")
                .font(.system(size: size * 1.15, weight: .semibold))
                .foregroundStyle(.white)
            if let r = report {
                Text(PulseAPI.summary(r))
                    .font(.system(size: max(9, size * 0.75), weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, size * 0.6)
                    .padding(.vertical, size * 0.22)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Circle()
                .fill(PulsePalette.status(report?.status ?? "unknown"))
                .frame(width: size, height: size)
        }
    }
}

/// The rows to draw, shared by the names column and the squares so the two
/// columns cannot disagree about which entity is on which line.
func pulseEntities(_ report: PulseReport?, _ rows: Int?) -> [PulseEntity] {
    let all = report?.entities ?? []
    return rows.map { Array(all.prefix($0)) } ?? all
}

/// The names, in their OWN column. In the app the days scroll sideways while
/// these stay put: a name that scrolls away turns every row into an anonymous
/// band of squares, which is precisely the question the grid cannot answer.
struct HeatmapLabels: View {
    let report: PulseReport?
    var rows: Int? = nil
    var cell: CGFloat = 13
    var gap: CGFloat = 3

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(pulseEntities(report, rows)) { e in
                Text(e.name)
                    .font(.system(size: max(8, cell * 0.78),
                                  weight: e.level == "down" ? .bold : .medium))
                    .foregroundStyle(PulsePalette.label(e.level))
                    .frame(width: max(32, cell * 4.6), height: cell, alignment: .leading)
                    .lineLimit(1)
            }
        }
    }
}

/// The rows of squares. `columns` nil means every day in the report.
struct HeatmapGrid: View {
    let report: PulseReport?
    var columns: Int? = nil
    /// nil = draw at `cell`; a number = shrink the cell to fit that width.
    var width: CGFloat? = nil
    var rows: Int? = nil
    var showsLabels = true
    var cell: CGFloat = 13
    var gap: CGFloat = 3

    private var entities: [PulseEntity] { pulseEntities(report, rows) }

    /// The columns as INDEXES into the report's days, not dates: each entity's
    /// series is aligned with `report.days`, so the tail has to be taken as an
    /// offset or every row shifts a column when a day drops off the front.
    private var dayRange: Range<Int> {
        let n = report?.days.count ?? 0
        return max(0, n - (columns ?? n))..<n
    }

    private var labelWidth: CGFloat {
        // Always reserved, even when the names are drawn elsewhere: the app puts
        // them in a fixed column and scrolls only the squares.
        max(32, cell * 4.6)
    }

    /// A small cell is a compromise for the widget, which cannot scroll. It never
    /// grows past `cell`: an overflowing grid spills off BOTH edges and hides the
    /// newest day, which is the one anybody looks at.
    private var side: CGFloat {
        guard let width, columns != nil else { return cell }
        let n = CGFloat(max(1, columns ?? 1))
        let spare = labelWidth + gap * n
        return max(2.5, min(cell, (width - spare) / n))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(entities) { e in
                HStack(spacing: gap) {
                    if showsLabels {
                        Text(e.name)
                            .font(.system(size: max(8, side * 0.78),
                                          weight: e.level == "down" ? .bold : .medium))
                            .foregroundStyle(PulsePalette.label(e.level))
                            .frame(width: labelWidth, alignment: .leading)
                            .lineLimit(1)
                    } else {
                        // Same box, no ink: the rows must stay lined up with the
                        // separate names column the app draws beside them.
                        Color.clear.frame(width: labelWidth, height: side)
                    }
                    ForEach(dayRange, id: \.self) { i in
                        cellView(e.series.count > i ? e.series[i] : nil,
                                 isToday: i == dayRange.upperBound - 1)
                    }
                }
            }
        }
    }

    /// Level -1 is a hole (not watched that day), 0 a bad day, 1...4 the steps of
    /// good. Today wears the white ring from the reference.
    @ViewBuilder
    private func cellView(_ share: Double?, isToday: Bool) -> some View {
        let level = PulseReport.level(for: share)
        RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
            .fill(level < 0 ? PulsePalette.none
                  : level == 0 ? PulsePalette.bad
                  : PulsePalette.good[min(level, 4) - 1])
            .frame(width: side, height: side)
            .overlay {
                if level == 0 {
                    Image(systemName: "xmark")
                        .font(.system(size: side * 0.6, weight: .bold))
                        .foregroundStyle(Color(white: 0.22))
                } else if isToday {
                    RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
                        .strokeBorder(.white.opacity(0.9), lineWidth: max(1, side * 0.1))
                }
            }
    }
}

/// The widget's whole face: header above a fitted grid. The app composes the
/// same two views itself, with a scroll.
struct HeatmapView: View {
    let report: PulseReport?
    var columns: Int = 30
    var rows: Int? = nil
    var showsLabels = true
    var cell: CGFloat = 12

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 6) {
                HeatmapHeader(report: report, size: cell * 1.3)
                HeatmapGrid(report: report, columns: columns, width: geo.size.width,
                            rows: rows, showsLabels: showsLabels, cell: cell)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}