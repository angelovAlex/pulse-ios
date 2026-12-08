import Foundation

struct PulseEntity: Identifiable, Decodable {
    let id: String
    let name: String
    let level: String
    let detail: String
    // Set only on the tiles Alex added by hand; nil for a real check. Decoding
    // must stay tolerant, because the OLD backend does not send them at all.
    var kind: String?
    var deadline: Double?
    var note: String?

    var isDeadline: Bool { kind == "deadline" }
    var deadlineDate: Date? { deadline.map { Date(timeIntervalSince1970: $0) } }
    var noteText: String { note ?? "" }
}

struct PulseReport: Decodable {
    let status: String
    let entities: [PulseEntity]
    var updated: Double = 0
    var counts: [String: Int] = [:]
}

enum PulseAPI {
    static var base: String {
        if let env = ProcessInfo.processInfo.environment["pulse_base"], !env.isEmpty { return env }
        let stored = UserDefaults.standard.string(forKey: "pulse_base")
        return (stored?.isEmpty == false ? stored! : "http://192.168.2.12:8461")
    }

    static var snapshotURL: URL? { URL(string: base + "/pulse.json") }

    private static var cacheFile: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("pulse_last.json")
    }

    static func report(_ data: Data) -> PulseReport? {
        try? JSONDecoder().decode(PulseReport.self, from: data)
    }

    static func fetch(completion: @escaping (PulseReport?) -> Void) {
        guard let url = snapshotURL else { return completion(cached()) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { data, response, error in
            let failure = error?.localizedDescription
                ?? (response as? HTTPURLResponse).map { "HTTP \($0.statusCode)" }
            guard let data, let fresh = report(data) else {
                Task { @MainActor in PulseStatus.shared.error = failure ?? "unreadable reply" }
                return completion(cached())
            }
            Task { @MainActor in PulseStatus.shared.error = "" }
            if let f = cacheFile { try? data.write(to: f) }
            completion(fresh)
        }.resume()
    }

    static func cached() -> PulseReport? {
        guard let f = cacheFile, let data = try? Data(contentsOf: f) else { return nil }
        return report(data)
    }

    static func summary(_ r: PulseReport?) -> String {
        guard let r else { return "no data" }
        let down = r.counts["down"] ?? 0, warn = r.counts["warn"] ?? 0
        let red = r.counts["red"] ?? 0
        if red > 0 { return "\(red) missed" }
        if down > 0 && warn > 0 { return "\(down) down · \(warn) warn" }
        if down > 0 { return "\(down) down" }
        if warn > 0 { return "\(warn) warn" }
        return "all ok"
    }
}

/// Add, edit and remove the manual timed tests. Each is one HTTP call to the
/// backend, and each reports a sentence rather than an error code, because the
/// app has to be able to say WHY nothing happened.
enum PulseDeadlines {
    static func add(name: String, deadline: Date, note: String,
                    done: @escaping (String?) -> Void) {
        send("POST", "/deadlines", body(name, deadline, note), done)
    }

    /// Editing reuses the same body and keeps the id, so the tile does not move
    /// or change colour just because its name was corrected.
    static func update(id: String, name: String, deadline: Date, note: String,
                       done: @escaping (String?) -> Void) {
        send("PUT", "/deadlines/" + id, body(name, deadline, note), done)
    }

    static func remove(id: String, done: @escaping (String?) -> Void) {
        send("DELETE", "/deadlines/" + id, nil, done)
    }

    private static func body(_ name: String, _ deadline: Date,
                             _ note: String) -> [String: Any] {
        ["name": name, "deadline": deadline.timeIntervalSince1970, "note": note]
    }

    private static func send(_ method: String, _ path: String,
                             _ body: [String: Any]?,
                             _ done: @escaping (String?) -> Void) {
        guard let url = URL(string: PulseAPI.base + path) else { return done("bad address") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 8
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        }
        URLSession.shared.dataTask(with: req) { data, response, error in
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            var problem: String?
            if let error { problem = error.localizedDescription }
            else if code != 200 { problem = self.reason(data) ?? "HTTP \(code)" }
            DispatchQueue.main.async { done(problem) }
        }.resume()
    }

    private static func reason(_ data: Data?) -> String? {
        guard let data, let o = try? JSONSerialization.jsonObject(with: data),
              let d = o as? [String: Any] else { return nil }
        return d["error"] as? String
    }
}

@MainActor final class PulseStatus: ObservableObject {
    static let shared = PulseStatus()
    @Published var error = ""
}

enum PulseSample {
    static func report(_ levels: [String]) -> PulseReport {
        let entities = levels.enumerated().map { i, level in
            PulseEntity(id: "\(i)", name: "sys\(i)", level: level, detail: "sample")
        }
        let counts = Dictionary(grouping: levels, by: { $0 }).mapValues(\.count)
        let status = levels.contains("down") ? "down"
                   : levels.contains("warn") ? "warn" : "ok"
        return PulseReport(status: status, entities: entities, updated: 0, counts: counts)
    }

    static var allOK: PulseReport { report(Array(repeating: "ok", count: 198)) }
    static var mixed: PulseReport {
        var l = Array(repeating: "ok", count: 198)
        l[3] = "warn"
        l[40] = "down"
        l[77] = "warn"
        l[120] = "down"
        return report(l)
    }
    static var empty: PulseReport {
        PulseReport(status: "unknown", entities: [], updated: 0, counts: [:])
    }
}