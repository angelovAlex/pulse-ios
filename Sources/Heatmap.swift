import SwiftUI

enum PulsePalette {
    static let good: [Color] = [
        Color(red: 0x85 / 255.0, green: 0xbd / 255.0, blue: 0xf6 / 255.0),
        Color(red: 0x66 / 255.0, green: 0xa9 / 255.0, blue: 0xf0 / 255.0),
        Color(red: 0x41 / 255.0, green: 0x72 / 255.0, blue: 0xb3 / 255.0),
        Color(red: 0x36 / 255.0, green: 0x6f / 255.0, blue: 0xbc / 255.0),
    ]
    static let warn = Color(red: 0x36 / 255.0, green: 0x6f / 255.0, blue: 0xbc / 255.0)
    static let empty = Color(red: 0x38 / 255.0, green: 0x41 / 255.0, blue: 0x4a / 255.0)
    static let down = empty
    static let ok = good[1]
    // A missed deadline (2026-12-07): the one state that is a decision rather
    // than a measurement, so it gets the colour that cannot be mistaken for a
    // quiet blue or the grey cross of something that failed to answer.
    static let red = Color(red: 0xf0 / 255.0, green: 0x4c / 255.0, blue: 0x44 / 255.0)

    static func fill(_ level: String) -> Color {
        switch level {
        case "ok": return ok
        case "warn": return warn
        case "down": return down
        case "red": return red
        default: return empty
        }
    }
}

struct HeatmapHeader: View {
    let report: PulseReport?
    var size: CGFloat = 15

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "bolt.fill")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
            Text("Pulse")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .fixedSize()
            Text(PulseAPI.summary(report))
                .font(.system(size: size * 0.75, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.14)))
                .lineLimit(1)
            Spacer(minLength: 2)
            Circle()
                .fill(PulsePalette.fill(report?.status ?? "unknown"))
                .frame(width: size, height: size)
        }
        .frame(height: size + 4)
    }
}

struct HeatmapGrid: View {
    let report: PulseReport?
    var rows: Int
    var columns: Int
    var tile: CGFloat
    var gap: CGFloat = 1

    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            ForEach(0..<rows, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(0..<columns, id: \.self) { c in
                        cell(r * columns + c)
                    }
                }
            }
        }
        .frame(width: CGFloat(columns) * tile + CGFloat(columns - 1) * gap,
               height: CGFloat(rows) * tile + CGFloat(rows - 1) * gap,
               alignment: .topLeading)
    }

    @ViewBuilder
    private func cell(_ i: Int) -> some View {
        let e = report.flatMap { i < $0.entities.count ? $0.entities[i] : nil }
        let level = e?.level ?? "unknown"
        RoundedRectangle(cornerRadius: 2, style: .continuous)
            .fill(PulsePalette.fill(level))
            .frame(width: tile, height: tile)
            .overlay {
                if level == "down" {
                    Image(systemName: "xmark")
                        .font(.system(size: tile * 0.6, weight: .bold))
                        .foregroundStyle(Color(white: 0.24))
                }
            }
    }
}

struct HeatmapView: View {
    let report: PulseReport?
    var rows: Int
    var columns: Int
    var tile: CGFloat
    var header: CGFloat = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HeatmapHeader(report: report, size: header)
            HeatmapGrid(report: report, rows: rows, columns: columns, tile: tile)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}