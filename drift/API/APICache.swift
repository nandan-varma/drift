import Foundation

actor APICache {
    private struct Entry: Codable {
        let data: Data
        let expiry: Date
        let createdAt: Date
    }

    private var memory: [String: Entry] = [:]
    private let maxMemory: Int
    private let diskURL: URL?
    private var saveTask: Task<Void, Never>?

    init(maxMemory: Int = 200) {
        self.maxMemory = maxMemory
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
        self.diskURL = caches?.appendingPathComponent("com.nandanvarma.drift.apicache.json")
        if diskURL != nil { Task { await loadFromDisk() } }
    }

    private func loadFromDisk() {
        guard let url = diskURL,
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: Entry].self, from: data)
        else { return }
        // Only load entries that haven't expired
        let now = Date()
        memory = entries.filter { $0.value.expiry > now }
    }

    private func saveToDisk() {
        guard let url = diskURL, let data = try? JSONEncoder().encode(memory) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func get(_ key: String) -> Data? {
        guard let entry = memory[key], entry.expiry > Date() else {
            memory.removeValue(forKey: key)
            return nil
        }
        return entry.data
    }

    func set(_ key: String, data: Data, ttl: TimeInterval) {
        evictIfNeeded()
        let entry = Entry(data: data, expiry: Date().addingTimeInterval(ttl), createdAt: Date())
        memory[key] = entry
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
        // Remove expired entries
        memory = memory.filter { $0.value.expiry > now }
        // If still over limit, remove oldest entries
        if memory.count >= maxMemory {
            let sorted = memory.sorted { $0.value.createdAt < $1.value.createdAt }
            for key in sorted.prefix(memory.count - maxMemory + 10).map(\.key) {
                memory.removeValue(forKey: key)
            }
        }
    }
}
