//
//  PulseView.swift
//  The app screen: the widget's heatmap at full size, then the per-entity list
//  that a home-screen square has no room for. Deliberately the SAME HeatmapView
//  the widget draws - an app that flatters the picture is worse than no app.
//

import SwiftUI

struct PulseView: View {
    @State private var report: PulseReport?
    @State private var loading = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // All 35 days at a readable size, scrolled sideways rather than
                // shrunk: a 6 pt square tells nobody anything.
                VStack(alignment: .leading, spacing: 8) {
                    HeatmapHeader(report: report, size: 17)
                    // The names stay put and only the days scroll: a name that
                    // slides away leaves anonymous bands of squares, and "which
                    // system is this" is the question the grid exists to answer.
                    HStack(alignment: .top, spacing: 6) {
                        HeatmapLabels(report: report, cell: 15, gap: 3)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HeatmapGrid(report: report, showsLabels: false, cell: 15, gap: 3)
                        }
                        .defaultScrollAnchor(.trailing)
                    }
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
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(report?.entities ?? []) { e in
                HStack(spacing: 10) {
                    Circle().fill(PulsePalette.status(e.level))
                        .frame(width: 9, height: 9)
                    Text(e.name).font(.subheadline.weight(.medium))
                        .foregroundStyle(.white)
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
            if !PulseAPI.reason.isEmpty {
                Text(PulseAPI.reason).foregroundStyle(.orange)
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
                // A fetch that fails keeps what is on screen: an empty grid
                // reads as "everything is broken", and it is not.
                if let r { report = r }
                loading = false
                c.resume()
            }
        }
    }
}