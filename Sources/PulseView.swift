import SwiftUI
import WidgetKit

struct PulseView: View {
    @State private var report: PulseReport?
    @State private var editing: PulseEntity?      // nil = the sheet is closed
    @State private var adding = false
    @State private var named = ""
    @State private var noted = ""
    @State private var when = Date().addingTimeInterval(3600)
    @State private var problem = ""
    @StateObject private var status = PulseStatus.shared

    private var sheetOpen: Binding<Bool> {
        Binding(get: { editing != nil || adding },
                set: { if !$0 { editing = nil; adding = false; problem = "" } })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HeatmapView(report: report, rows: 30, columns: 40, tile: 10)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color(white: 0.13)))

                ForEach(report?.entities ?? []) { e in
                    Button { edit(e) } label: { row(e) }
                        .buttonStyle(.plain)
                        .disabled(!e.isDeadline)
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
        // checks runs, so the app re-reads the clock often enough that sitting
        // on this screen is never stale.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 15_000_000_000)
                await load()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { add() } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: sheetOpen) { editor }
    }

    private func row(_ e: PulseEntity) -> some View {
        HStack(spacing: 8) {
            Circle().fill(PulsePalette.fill(e.level)).frame(width: 8, height: 8)
                .frame(width: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(e.name).font(.subheadline)
                if !e.noteText.isEmpty {
                    Text(e.noteText).font(.caption2)
                        .foregroundStyle(.white.opacity(0.45))
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            Text(e.detail).font(.caption2).foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
            if e.isDeadline {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.25))
            }
        }
        .contentShape(Rectangle())
        .contextMenu {
            if e.isDeadline {
                Button(role: .destructive) { remove(e.id) } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
        }
    }

    /// One form for both jobs: filled from the tile when editing, from the
    /// clock when adding. The tile is only editable at all if it is a deadline.
    private var editor: some View {
        NavigationStack {
            Form {
                Section("Name") {
                    TextField("e.g. Backup disk", text: $named)
                }
                Section("Note") {
                    TextField("optional", text: $noted, axis: .vertical)
                        .lineLimit(1...4)
                }
                Section("Deadline") {
                    DatePicker("Passes at", selection: $when,
                               displayedComponents: [.date, .hourAndMinute])
                }
                if !problem.isEmpty {
                    Text(problem).font(.caption).foregroundStyle(.red)
                }
            }
            .navigationTitle(editing == nil ? "Timed test" : "Edit test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { sheetOpen.wrappedValue = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save") { commit() }
                        .disabled(named.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var stamp: String {
        guard let t = report?.updated, t > 0 else { return "just now" }
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: Date(timeIntervalSince1970: t))
    }

    private func add() {
        named = ""; noted = ""
        when = Date().addingTimeInterval(3600)
        problem = ""
        adding = true
    }

    private func edit(_ e: PulseEntity) {
        guard e.isDeadline else { return }
        named = e.name
        noted = e.noteText
        when = e.deadlineDate ?? Date()
        problem = ""
        editing = e
    }

    private func commit() {
        let name = named.trimmingCharacters(in: .whitespaces)
        let note = noted.trimmingCharacters(in: .whitespaces)
        let done: (String?) -> Void = { err in
            if let err { problem = err; return }
            sheetOpen.wrappedValue = false
            Task { await load(); WidgetCenter.shared.reloadAllTimelines() }
        }
        if let e = editing {
            PulseDeadlines.update(id: e.id, name: name, deadline: when, note: note, done: done)
        } else {
            PulseDeadlines.add(name: name, deadline: when, note: note, done: done)
        }
    }

    private func remove(_ id: String) {
        PulseDeadlines.remove(id: id) { err in
            if let err { status.error = err; return }
            Task { await load(); WidgetCenter.shared.reloadAllTimelines() }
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