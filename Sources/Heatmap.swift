//
//  Heatmap.swift
//  A MOSAIC OF CURRENT STATES - not a history.
//
//  Alex, 2026-12-06: "There should be no history, the image was given only to
//  copy style, not idea. Each rectangle on widget should show a single system,
//  so the rectangles show current state. Starting from top left corner."
//
//  So the reference supplied the LOOK (rounded squares on black, a bolt and a
//  title in the header, a capsule badge, a status disc at the right, a grey
//  square crossed out when something is wrong) and nothing about the axes.
//  There is no timeline anywhere here: each square IS one entity, coloured by
//  its state AT THIS MOMENT, filled row by row from the top left.
//
//  The order is the config file's order and is deliberately STABLE. Sorting by
//  severity would put the broken thing first - and then move every tile the
//  moment that thing recovered, which is exactly what makes a mosaic useless
//  to learn. Colour and the cross carry the alarm; position carries identity.
//

import SwiftUI

enum PulsePalette {
    /// One blue, not four: with no history there is no "how good was the day",
    /// only "fine right now".
    static let ok = Color(red: 0.20, green: 0.39, blue: 0.84)
    static let warn = Color(red: 0.95, green: 0.70, blue: 0.22)
    static let down = Color(white: 0.42)
    static let none = Color.white.opacity(0.07)
    static let ink = Color.white.opacity(0.55)

    /// The fill for a state, or nil for "nothing to say" (not watched / no data).
    static func fill(_ level: String) -> Color? {
        switch level {
        case "ok": return ok
        case "warn": return warn
        case "down": return down
        default: return nil
        }
    }

    static func status(_ s: String) -> Color {
        switch s {
        case "ok": return ok
        case "warn": return warn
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

/// One square per entity, row by row from the top left.
struct HeatmapMosaic: View {
    let report: PulseReport?
    /// The width the tiles must fit inside (the widget box, or the app's card).
    var width: CGFloat = 300
    /// Preferred tile size; the tiles shrink to fit `width` and never grow past
    /// this, because a mosaic that overflows its card spills off the edge and
    /// the square it loses is the first one - top left, where the eye starts.
    var target: CGFloat = 34
    /// Cut the list to what fits a fixed number of rows (the widget, which
    /// cannot scroll).
    var maxRows: Int? = nil
    var gap: CGFloat = 4

    private var entities: [PulseEntity] { report?.entities ?? [] }

    /// The largest whole number of columns whose tiles still fit the width at
    /// `target`; then every tile GROWS into the leftover space so the grid ends
    /// flush instead of trailing a ragged gap.
    private var columns: Int {
        max(1, Int((width + gap) / (target + gap)))
    }

    private var side: CGFloat {
        let n = CGFloat(columns)
        return max(6, (width - gap * (n - 1)) / n)
    }

    private var shown: [PulseEntity] {
        guard let maxRows else { return entities }
        return Array(entities.prefix(columns * maxRows))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(rows().enumerated()), id: \.offset) { _, row in
                HStack(spacing: gap) {
                    ForEach(row) { e in tile(e) }
                    // Pad the last row so its tiles keep the grid's size instead
                    // of stretching across the leftover width.
                    if row.count < columns {
                        ForEach(0..<(columns - row.count), id: \.self) { _ in
                            Color.clear.frame(width: side, height: side)
                        }
                    }
                }
            }
        }
        .frame(width: width, alignment: .leading)
    }

    private func rows() -> [[PulseEntity]] {
        stride(from: 0, to: shown.count, by: columns).map {
            Array(shown[$0..<min($0 + columns, shown.count)])
        }
    }

    /// A tile. Its FILL is the whole message: blue fine, amber not well, grey
/// crossed out broken, near-nothing when it was not watched.
    ///
    /// NO LABEL, on Alex's instruction (2026-12-06): "no need for names in
    /// squares, it is just a heatmap overview". The squares are read as a
    /// PATTERN - the eye finds the odd colour, and the app's list underneath
    /// names what it found. A name inside the square would make every tile a
    /// button-sized label and the grid an unreadable table instead.
    private func tile(_ e: PulseEntity) -> some View {
        let fill = PulsePalette.fill(e.level)
        return RoundedRectangle(cornerRadius: side * 0.2, style: .continuous)
            .fill(fill ?? PulsePalette.none)
            .frame(width: side, height: side)
            .overlay {
                if e.level == "down" {
                    Image(systemName: "xmark")
                        .font(.system(size: side * 0.4, weight: .bold))
                        .foregroundStyle(Color(white: 0.2))
                }
            }
    }
}

/// The widget's whole face: header above the mosaic, fitted to the widget box.
struct HeatmapView: View {
    let report: PulseReport?
    var target: CGFloat = 34
    var maxRows: Int? = nil

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 8) {
                HeatmapHeader(report: report, size: target * 0.5)
                HeatmapMosaic(report: report, width: geo.size.width,
                              target: target, maxRows: maxRows)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}