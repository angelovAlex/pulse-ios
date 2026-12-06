//
//  PulseAPI.swift
//  The backend's shape, and the one place that talks to it.
//
//  The widget never sees the app's memory: the two targets share no container
//  (the Mac's wildcard provisioning profile has no application-group
//  entitlement, and asking Apple for one is a fight this project does not
//  need). So BOTH of them fetch http://<mac>:8461/pulse.json themselves, and
//  the widget keeps its own last-good copy in its own container. That also
//  means the widget is live on a day the app was never opened - which is the
//  whole point of putting it on the home screen.
//
//  endpoint:
//    GET /pulse.json -> {"status","counts","days":[date],"entities":[...]}
//    GET /health
//

import Foundation

/// One entity's day, from the widget's point of view: a share of good checks
/// (0...1), or nil when that entity was not watched that day at all.
typealias PulseSeries = [Double?]

struct PulseEntity: Identifiable, Decodable {
    let id: String
    let name: String
    /// ok | warn | down | skip | unknown - the entity's state on the LAST check.
    let level: String
    let detail: String
    let series: PulseSeries
}

struct PulseReport: Decodable {
    let status: String            // ok | warn | down | unknown, for the whole picture
    let days: [String]            // oldest first, "2026-12-06"
    let entities: [PulseEntity]
    var updated: Double = 0
    var counts: [String: Int] = [:]

    /// The entity's own share for the newest day it has a value for.
    /// -1 = not watched, 0 = a day that went bad (nothing good), 1...4 = good.
    /// The 0 case MUST stay reachable: without it a day that failed every check
    /// is drawn the same pale blue as one that barely answered, and the grey
    /// cross that says "this is broken" never appears at all.
    static func level(for share: Double?) -> Int {
        guard let s = share else { return -1 }
        if s >= 0.999 { return 4 }
        if s >= 0.75 { return 3 }
        if s >= 0.5 { return 2 }
        if s > 0 { return 1 }
        return 0
    }
}

enum PulseAPI {
    /// Where the backend is. A widget cannot reach UserDefaults shared with the
    /// app, so this is the widget's own configured address, falling back to the
    /// Mac's LAN address. Set in the widget's settings UI.
    static var base: String {
        // The environment wins so a test build can be aimed at a fake backend
        // with `simctl launch` (SIMCTL_CHILD_pulse_base=...), without touching
        // the real data or this phone's saved setting.
        if let env = ProcessInfo.processInfo.environment["pulse_base"], !env.isEmpty {
            return env
        }
        let stored = UserDefaults.standard.string(forKey: "pulse_base")
        return (stored?.isEmpty == false ? stored! : "http://192.168.2.12:8461")
    }

    static var snapshotURL: URL? { URL(string: base + "/pulse.json") }

    /// The last fetch failure, mirrored for the view. Read off the object, not
    /// fetched from it, so the view can stay a plain function of state.
    @MainActor static var reason: String { PulseStatus.shared.error }

    /// The last report that arrived, kept on disk so a widget refresh on a
    /// network that is down draws yesterday's picture instead of an empty box.
    private static var cacheFile: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("pulse_last.json")
    }

    static func report(_ data: Data) -> PulseReport? {
        try? JSONDecoder().decode(PulseReport.self, from: data)
    }

    /// The last failure, as the network reported it. A screen that says only
/// "not connected" hides the one fact that identifies the fault - refused,
/// timed out, or forbidden by the local-network permission all read the same
/// from the outside, and only the error text tells them apart.
@MainActor final class PulseStatus: ObservableObject {
    static let shared = PulseStatus()
    @Published var error = ""
    @Published var reached = false
}

    /// Fetch the live report; on any failure hand back the cached one, so the
    /// caller can tell "nothing is wrong" from "I do not know" only when there
    /// is no cache at all (nil).
    static func fetch(completion: @escaping (PulseReport?) -> Void) {
        guard let url = snapshotURL else { return completion(cached()) }
        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.cachePolicy = .reloadIgnoringLocalCacheData
        URLSession.shared.dataTask(with: req) { data, response, error in
            let failure = error?.localizedDescription
                ?? (response as? HTTPURLResponse).map { "HTTP \($0.statusCode)" }
            guard let data, let fresh = report(data) else {
                Task { @MainActor in
                    PulseStatus.shared.reached = false
                    PulseStatus.shared.error = failure ?? "unreadable reply"
                }
                return completion(cached())
            }
            Task { @MainActor in
                PulseStatus.shared.reached = true
                PulseStatus.shared.error = ""
            }
            try? data.write(to: cacheFile ?? URL(fileURLWithPath: "/dev/null"))
            completion(fresh)
        }.resume()
    }

    static func cached() -> PulseReport? {
        guard let f = cacheFile, let data = try? Data(contentsOf: f) else { return nil }
        return report(data)
    }

    /// "3 down, 2 warn" - the line the widget badge and the app header share.
    static func summary(_ r: PulseReport?) -> String {
        guard let r else { return "no data" }
        let counts = r.counts
        let down = counts["down"] ?? 0, warn = counts["warn"] ?? 0
        if down > 0 && warn > 0 { return "\(down) down · \(warn) warn" }
        if down > 0 { return "\(down) down" }
        if warn > 0 { return "\(warn) warn" }
        return "all ok"
    }
}