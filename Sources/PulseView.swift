import SwiftUI

struct PulseView: View {
    @State private var report: PulseReport?
    @StateObject private var status = PulseStatus.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HeatmapView(report: report, rows: 30, columns: 40, tile: 10)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(white: 0.13)))

                ForEach(report?.entities ?? []) { e in
                    HStack(spacing: 8) {
                        Circle().fill(PulsePalette.fill(e.level)).frame(width: 8, height: 8)
                        Text(e.name).font(.subheadline)
                        Spacer(minLength: 6)
                        Text(e.detail).font(.caption2).foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }

                Text(report == nil ? "Not connected to \(PulseAPI.base)"
                                   : "Updated \(stamp) · \(PulseAPI.base)")
                    .font(.caption2).foregroundStyle(.white.opacity(0.5))
                if !status.error.isEmpty {
                    Text(status.error).font(.caption2).foregroundStyle(.orange)
                }
            }
            .padding(12)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .refreshable { await load() }
        .task { await load() }
    }

    private var stamp: String {
        guard let t = report?.updated, t > 0 else { return "just now" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func load() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            PulseAPI.fetch { r in
                if let r { report = r }
                c.resume()
            }
        }
    }
}

#Preview("App") {
    PulseView()
}