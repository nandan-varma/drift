import Foundation
import os

actor InstanceHealthStore {
    static let shared = InstanceHealthStore()

    struct Stats: Codable {
        var successes: Int = 0
        var failures: Int = 0
        var consecutiveFailures: Int = 0
        var avgLatencyMs: Double = 0
        var lastAttemptAt: Date = .distantPast
        var circuitOpenUntil: Date = .distantPast
    }

    private var stats: [String: Stats] = [:]
    private let persistKey = "instanceHealthStatsV1"
    private var saveTask: Task<Void, Never>?

    private init() {
        if let data = UserDefaults.standard.data(forKey: persistKey),
           let decoded = try? JSONDecoder().decode([String: Stats].self, from: data) {
            stats = decoded
        }
    }

    init(seededStats: [String: Stats]) {
        stats = seededStats
    }

    func order(_ candidates: [String], group: String) -> [String] {
        let now = Date()
        return candidates.enumerated().sorted { lhs, rhs in
            let a = stats[key(candidates[lhs.offset], group)]
            let b = stats[key(candidates[rhs.offset], group)]
            let aOpen = (a?.circuitOpenUntil ?? .distantPast) > now
            let bOpen = (b?.circuitOpenUntil ?? .distantPast) > now
            if aOpen != bOpen { return !aOpen }
            switch (a, b) {
            case (nil, nil): return lhs.offset < rhs.offset
            case (nil, _): return true
            case (_, nil): return false
            case (.some(let statsA), .some(let statsB)): return statsA.avgLatencyMs < statsB.avgLatencyMs
            }
        }.map { candidates[$0.offset] }
    }

    func record(_ instance: String, group: String, success: Bool, latencyMs: Int) {
        let k = key(instance, group)
        var s = stats[k] ?? Stats()
        s.lastAttemptAt = Date()
        if success {
            s.successes += 1
            s.consecutiveFailures = 0
            s.avgLatencyMs = s.avgLatencyMs == 0 ? Double(latencyMs) : (s.avgLatencyMs * 0.7 + Double(latencyMs) * 0.3)
            s.circuitOpenUntil = .distantPast
        } else {
            s.failures += 1
            s.consecutiveFailures += 1
            if s.consecutiveFailures >= 3 {
                let backoffExponent = min(s.consecutiveFailures - 3, 5)
                let backoff = min(600.0, 30.0 * pow(2.0, Double(backoffExponent)))
                s.circuitOpenUntil = Date().addingTimeInterval(backoff)
                DriftLog.health.warning("circuit OPEN instance=\(instance) group=\(group) for \(Int(backoff))s (consecutiveFailures=\(s.consecutiveFailures))")
            }
        }
        stats[k] = s
        scheduleSave()
    }

    func report() -> String {
        let now = Date()
        return stats.sorted { $0.key < $1.key }.map { k, s in
            let open = s.circuitOpenUntil > now
            return "\(k): success=\(s.successes) fail=\(s.failures) avgMs=\(Int(s.avgLatencyMs)) circuitOpen=\(open)"
        }.joined(separator: "\n")
    }

    private func key(_ instance: String, _ group: String) -> String { "\(instance)|\(group)" }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            save()
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(stats) else { return }
        UserDefaults.standard.set(data, forKey: persistKey)
    }
}

final class InstanceDirectory: @unchecked Sendable {
    static let shared = InstanceDirectory()

    static let seed = [
        "https://invidious.flokinet.to",
        "https://yewtu.be",
        "https://invidious.tiekoetter.com",
        "https://inv.nadeko.net",
        "https://invidious.nerdvpn.de"
    ]

    private static let cacheKey = "instanceDirectoryCacheV1"
    private static let cacheTimestampKey = "instanceDirectoryCacheAtV1"
    private static let refreshInterval: TimeInterval = 6 * 3600
    private static let directoryURL = URL(string: "https://api.invidious.io/instances.json?sort_by=type,health")!

    private struct State {
        var current: [String]
        var refreshInFlight = false
    }
    private let state: OSAllocatedUnfairLock<State>

    var current: [String] { state.withLock { $0.current } }

    private init() {
        let cached = UserDefaults.standard.stringArray(forKey: Self.cacheKey)
        let initial = cached.flatMap { $0.isEmpty ? nil : $0 } ?? Self.seed
        state = OSAllocatedUnfairLock(initialState: State(current: initial))
    }

    func refreshIfNeeded() async {
        let last = UserDefaults.standard.double(forKey: Self.cacheTimestampKey)
        guard Date().timeIntervalSince1970 - last > Self.refreshInterval else { return }
        await refresh()
    }

    func refresh() async {
        let shouldRun = state.withLock { s -> Bool in
            if s.refreshInFlight { return false }
            s.refreshInFlight = true
            return true
        }
        guard shouldRun else { return }
        defer { state.withLock { $0.refreshInFlight = false } }

        let start = DispatchTime.now()
        do {
            var req = URLRequest(url: Self.directoryURL, timeoutInterval: 10)
            req.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: req)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw APIError.badStatus(-1) }
            let discovered = Self.parse(data)
            guard !discovered.isEmpty else { throw APIError.noData }
            let merged = discovered + Self.seed.filter { !discovered.contains($0) }

            state.withLock { $0.current = merged }
            UserDefaults.standard.set(merged, forKey: Self.cacheKey)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.cacheTimestampKey)
            let ms = Double(DispatchTime.now().uptimeNanoseconds - start.uptimeNanoseconds) / 1_000_000
            DriftLog.health.info("instance directory refreshed: \(merged.count) candidates (\(String(format: "%.0f", ms))ms)")
        } catch {
            DriftLog.health.warning("instance directory refresh failed, keeping cached list: \(error.localizedDescription)")
        }
    }

    private static let nonClearnetTLDs = ["ygg", "onion", "i2p", "loki"]

    static func isClearnetReachable(host: String) -> Bool {
        let components = host.lowercased().split(whereSeparator: { $0 == "." || $0 == "-" })
        return !components.contains { nonClearnetTLDs.contains(String($0)) }
    }

    static func parse(_ data: Data) -> [String] {
        guard let arr = try? JSONSerialization.jsonObject(with: data) as? [[Any]] else { return [] }
        var result: [String] = []
        for pair in arr {
            guard pair.count == 2, let info = pair[1] as? [String: Any] else { continue }
            guard (info["type"] as? String) == "https" else { continue }
            guard let uri = info["uri"] as? String,
                  let url = URL(string: uri), url.scheme == "https", let host = url.host else { continue }
            guard isClearnetReachable(host: host) else { continue }
            result.append(uri)
        }
        return result
    }
}
