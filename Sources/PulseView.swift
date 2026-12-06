//
//  PulseView.swift
//  The app screen: the widget's mosaic at full size, then the list a home-screen
//  tile has no room for. Deliberately the SAME views the widget draws - an app
//  that flatters the picture is worse than no app.
//
//  There is no history here any more (Alex, 2026-12-06): a square is a system as
//  it is RIGHT NOW, and the list below says what each one reported.
//

import SwiftUI

struct PulseView: View {
    @State private var report: PulseReport?
    @State private var loading = true
    @StateObject private var status = PulseStatus.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HeatmapHeader(report: report, size: 18)
                    // The card MEASURES itself rather than assuming a phone's
                    // width: a hard-coded 393 - 28 overflowed by one tile here
                    // and would be wrong on every other device anyway.
                    GeometryReader { geo in
                        HeatmapMosaic(report: report, width: geo.size.width,
                                      target: 34, gap: 4)
                    }
                    .frame(height: mosaicHeight(target: 34, gap: 4))
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(white: 0.13)))

                list
                footer
            }
            .padding(14)
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .refreshable { await load() }
        .task { await load() }
        .onReceive(status.$error) { _ in }
    }

    /// The mosaic is a GeometryReader (it sizes its tiles from the width it is
    /// given), so the container has to be told a height: the rows of square tiles
    /// plus their gaps. Measured from the same width the tiles will get, so the
    /// reservation cannot disagree with the drawing - the first attempt assumed a
    /// phone width and left one tile hanging outside the card.
    private func mosaicHeight(target: CGFloat, gap: CGFloat) -> CGFloat {
        let count = CGFloat(report?.entities.count ?? 0)
        let width = UIScreen.main.bounds.width - 56   // card margins + padding
        let cols = max(1, Int((width + gap) / (target + gap)))
        let rows = max(1, Int((count / CGFloat(cols)).rounded(.up)))
        return CGFloat(rows) * (target + gap)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(report?.entities ?? []) { e in
                HStack(spacing: 10) {
                    Circle().fill(PulsePalette.fill(e.level) ?? Color(white: 0.25))
                        .frame(width: 9, height: 9)
                    Text(e.name).font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
                        .frame(minWidth: 88, alignment: .leading)
                    Spacer(minLength: 8)
                    Text(e.detail)
                        .font(.caption).foregroundStyle(PulsePalette.ink)
                        .lineLimit(1).truncationMode(.tail)
                }
                .padding(.vertical, 9)
                Divider().overlay(Color.white.opacity(0.08))
            }
        }
        .padding(.horizontal, 4)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(report == nil ? "Not connected to \(PulseAPI.base)"
                               : "Updated \(stamp) · \(PulseAPI.base)")
            // The network's own words. Without this, "not connected" is the
            // same screen for a refused port, a DNS failure and iOS denying the
            // local-network permission, and there is nothing to act on.
            if !status.error.isEmpty {
                Text(status.error).foregroundStyle(.orange)
            }
        }
        .font(.caption2).foregroundStyle(PulsePalette.ink)
    }

    private var stamp: String {
        guard let t = report?.updated, t > 0 else { return "just now" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func load() async {
        loading = true
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            PulseAPI.fetch { r in
                // A fetch that fails keeps what is on screen: an empty mosaic
                // reads as "everything is broken", and it is not.
                if let r { report = r }
                loading = false
                c.resume()
            }
        }
    }
}