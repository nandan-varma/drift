import Foundation

actor APICache {
    private struct Entry: Codable {
        let data: Data
        let expiry: Date
    }

    private var memory: [String: Entry] = [:]
    private let maxMemory: Int
    private let diskURL: URL?
    private var saveTask: Task<Void, Never>?

    init(maxMemory: Int = 200) {
        self.maxMemory = maxMemory
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        let diskURL = caches?.appendingPathComponent("com.nandanvarma.drift.apicache.json")
        self.diskURL = diskURL
        if let diskURL,
           let data = try? Data(contentsOf: diskURL),
           let entries = try? JSONDecoder().decode([String: Entry].self, from: data) {
            let now = Date()
            memory = entries.filter { $0.value.expiry > now }
        }
    }

    private func saveToDisk() {
        guard let url = diskURL, let data = try? JSONEncoder().encode(memory) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func get(_ key: String) -> Data? {
        guard let entry = memory[key], entry.expiry > Date() else { return nil }
        return entry.data
    }

    func set(_ key: String, data: Data, ttl: TimeInterval) {
        evictIfNeeded()
        memory[key] = Entry(data: data, expiry: Date().addingTimeInterval(ttl))
        scheduleSave()
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveToDisk()
        }
    }

    func remove(_ key: String) {
        memory.removeValue(forKey: key)
        saveToDisk()
    }

    func clear() {
        memory.removeAll()
        if let url = diskURL { try? FileManager.default.removeItem(at: url) }
    }

    private func evictIfNeeded() {
        guard memory.count >= maxMemory else { return }
        let now = Date()
        memory = memory.filter { $0.value.expiry > now }
        if memory.count >= maxMemory {
            let sorted = memory.sorted { $0.value.expiry < $1.value.expiry }
            for key in sorted.prefix(memory.count - maxMemory + 10).map(\.key) {
                memory.removeValue(forKey: key)
            }
        }
    }
}
