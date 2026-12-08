import SwiftUI

struct PulseView: View {
    @State private var report: PulseReport?
    @State private var adding = false
    @State private var named = ""
    @State private var when = Date().addingTimeInterval(3600)
    @State private var problem = ""
    @StateObject private var status = PulseStatus.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HeatmapView(report: report, rows: 30, columns: 40, tile: 10)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(white: 0.13)))

                ForEach(report?.entities ?? []) { e in
                    row(e)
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
        // A deadline turns red at its own moment, not when the next round of
        // checks runs, so the app re-reads the clock from the server often
        // enough that sitting on this screen is never stale.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                await load()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $adding) { addSheet }
    }

    private func row(_ e: PulseEntity) -> some View {
        HStack(spacing: 8) {
            Circle().fill(PulsePalette.fill(e.level)).frame(width: 8, height: 8)
            Text(e.name).font(.subheadline)
            Spacer(minLength: 6)
            Text(e.detail).font(.caption2).foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
        }
        .contentShape(Rectangle())
        .contextMenu {
            if e.isDeadline {
                Button(role: .destructive) { remove(e.id) } label: { Label("Delete", systemImage: "trash") }
            }
        }
    }

    private var addSheet: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Backup disk", text: $named)
                }
                Section("Deadline") {
                    DatePicker("Passes at", selection: $when,
                               displayedComponents: [.date, .hourAndMinute])
                }
                if !problem.isEmpty {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
            .navigationTitle("Timed test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { adding = false; problem = "" }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }.disabled(named.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var stamp: String {
        guard let t = report?.updated, t > 0 else { return "just now" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func add() {
        let name = named.trimmingCharacters(in: .whitespaces)
        PulseDeadlines.add(name: name, deadline: when) { err in
            if let err { problem = err; return }
            named = ""
            when = Date().addingTimeInterval(3600)
            problem = ""
            adding = false
            Task { await load() }
        }
    }

    private func remove(_ id: String) {
        PulseDeadlines.remove(id: id) { err in
            if let err { status.error = err; return }
            Task { await load() }
        }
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