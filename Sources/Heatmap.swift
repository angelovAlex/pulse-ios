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
    /// SAMPLED FROM ALEX'S REFERENCE IMAGE, not chosen by eye (2026-12-06).
    /// The exact fills in that picture are #85bdf6, #66a9f0, #4172b3 and
    /// #366fbc - a light, a mid, a deeper and a darkest blue. They keep their
    /// order here so the four GOOD steps still run light -> dark; with no
    /// history the mosaic uses `ok`, and a warn is the picture's deepest blue
    /// rather than an invented amber, because the reference has no amber in it.
    static let good: [Color] = [
        Color(red: 0x85 / 255.0, green: 0xbd / 255.0, blue: 0xf6 / 255.0),
        Color(red: 0x66 / 255.0, green: 0xa9 / 255.0, blue: 0xf0 / 255.0),
        Color(red: 0x41 / 255.0, green: 0x72 / 255.0, blue: 0xb3 / 255.0),
        Color(red: 0x36 / 255.0, green: 0x6f / 255.0, blue: 0xbc / 255.0),
    ]
    /// "not right" is the reference's DARKEST blue: the picture says a bad day
    /// by going deep, not by changing hue, so the alarm stays inside its scale.
    static let warn = Color(red: 0x36 / 255.0, green: 0x6f / 255.0, blue: 0xbc / 255.0)
    /// A day with no data in the reference is a dark SLATE square, #38414a. That
    /// is also the empty square of a partly filled grid, so a system that was
    /// not watched looks like - and is - a blank cell.
    static let empty = Color(red: 0x38 / 255.0, green: 0x41 / 255.0, blue: 0x4a / 255.0)
    static let down = empty
    static let ink = Color.white.opacity(0.55)

    static let ok = good[1]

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
        case "down": return down
        default: return empty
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
                .layoutPriority(1)
            Text("Pulse")
                .font(.system(size: size * 1.15, weight: .semibold))
                .foregroundStyle(.white)
                // Without this the title broke mid-word ("Pul / se") as soon as
                // the badge was wide: SwiftUI will wrap a Text to keep a HStack
                // from overflowing, and a home-screen widget has ~155 pt.
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(2)
            if let r = report {
                Text(PulseAPI.summary(r))
                    .font(.system(size: max(9, size * 0.75), weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, size * 0.6)
                    .padding(.vertical, size * 0.22)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
                    // Truncated rather than allowed to push the title out: the
                    // count is repeated nowhere, but a half word is worse.
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(0)
            }
            Spacer(minLength: 4)
            Circle()
                .fill(PulsePalette.status(report?.status ?? "unknown"))
                .frame(width: size, height: size)
                .layoutPriority(1)
        }
    }
}

/// One square per entity, row by row from the top left, on a SQUARE GRID.
///
/// Alex, 2026-12-06: "Make them 2 times smaller. Make a square grid, unused
/// squares makes grey." So the grid always has the same number of columns as
/// rows (ceil(sqrt(n))), every cell is drawn, and the cells no entity claims are
/// the reference's slate #38414a - the same grey the picture uses for a day with
/// no data. A half-filled last row therefore reads as "places left", not as a
/// layout accident, and the whole thing is a square rather than a strip that
/// grows sideways as entities are added.
struct HeatmapMosaic: View {
    let report: PulseReport?
    /// The width the grid must fit inside (the widget box, or the app's card).
    var width: CGFloat = 300
    /// Preferred tile size; tiles shrink to fit `width` but never grow past it.
    var target: CGFloat = 17
    /// Cap the cells so the widget cannot overflow its box: the grid keeps the
    /// first n*n entities.
    var maxCells: Int? = nil
    var gap: CGFloat = 3

    private var entities: [PulseEntity] { report?.entities ?? [] }

    /// A square grid: as many columns as rows, so `columns * columns` cells.
    /// Capped by maxCells when the widget's box is smaller than the list.
    private var columns: Int {
        var n = max(1, Int(Double(entities.count).squareRoot().rounded(.up)))
        if let maxCells { n = min(n, max(1, Int(Double(maxCells).squareRoot().rounded(.down)))) }
        // Also shrink if target-sized tiles would not fit the width.
        let fits = max(1, Int((width + gap) / (target + gap)))
        return min(n, fits)
    }

    /// The tile size: `target`, unless that would overflow the width - never the
    /// other way round. The previous version divided the whole width by the
    /// column count, so three columns in a 330 pt card became 110 pt squares:
    /// `target` has to be a CEILING, or asking for smaller tiles does nothing.
    private var side: CGFloat {
        let n = CGFloat(columns)
        let fitting = (width - gap * (n - 1)) / n
        return max(6, min(target, fitting))
    }

    /// Every cell of the square, entity or not. nil = an unused square.
    private var cells: [PulseEntity?] {
        let count = columns * columns
        var out: [PulseEntity?] = Array(entities.prefix(count)).map { $0 }
        out.append(contentsOf: Array(repeating: nil, count: max(0, count - out.count)))
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(Array(rows().enumerated()), id: \.offset) { _, row in
                HStack(spacing: gap) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, e in
                        tile(e)
                    }
                }
            }
        }
        .frame(width: side * CGFloat(columns) + gap * CGFloat(columns - 1),
               alignment: .leading)
    }

    private func rows() -> [[PulseEntity?]] {
        stride(from: 0, to: cells.count, by: columns).map {
            Array(cells[$0..<min($0 + columns, cells.count)])
        }
    }

    /// A tile. Its FILL is the whole message: mid-blue fine, deepest blue not
    /// well, slate crossed out broken, plain slate when nothing was watched.
    ///
    /// NO LABEL, on Alex's instruction (2026-12-06): "no need for names in
    /// squares, it is just a heatmap overview". The squares are read as a
    /// PATTERN - the eye finds the odd colour, and the app's list underneath
    /// names what it found.
    @ViewBuilder
    private func tile(_ e: PulseEntity?) -> some View {
        let level = e?.level ?? "unknown"
        let fill = PulsePalette.fill(level) ?? PulsePalette.empty
        RoundedRectangle(cornerRadius: side * 0.22, style: .continuous)
            .fill(fill)
            .frame(width: side, height: side)
            .overlay {
                if level == "down" {
                    Image(systemName: "xmark")
                        .font(.system(size: side * 0.55, weight: .bold))
                        .foregroundStyle(Color(white: 0.24))
                }
            }
    }
}

/// The widget's whole face: header above the mosaic, fitted to the widget box.
struct HeatmapView: View {
    let report: PulseReport?
    var target: CGFloat = 17
    var maxCells: Int? = nil

    var body: some View {
        GeometryReader { geo in
            VStack(alignment: .leading, spacing: 8) {
                // The header keeps a fixed, readable size: it is text and a disc,
                // not part of the grid's scale, so it must not shrink with a
                // small tile.
                HeatmapHeader(report: report, size: 15)
                HeatmapMosaic(report: report, width: geo.size.width,
                              target: target, maxCells: maxCells)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}