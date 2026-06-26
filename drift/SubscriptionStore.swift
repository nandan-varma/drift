import Foundation

struct ChannelEntry: Codable, Identifiable {
    let channelId: String
    let name: String
    var id: String { channelId }
}

@Observable final class SubscriptionStore {
    var channels: [ChannelEntry] = []

    private let key = "drift.subscriptions"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode([ChannelEntry].self, from: data) {
            channels = saved
        }
    }

    func subscribe(id: String, name: String) {
        guard !isSubscribed(id) else { return }
        channels.append(ChannelEntry(channelId: id, name: name))
        save()
    }

    func unsubscribe(id: String) {
        channels.removeAll { $0.channelId == id }
        save()
    }

    func isSubscribed(_ id: String) -> Bool {
        channels.contains { $0.channelId == id }
    }

    func toggle(id: String, name: String) {
        isSubscribed(id) ? unsubscribe(id: id) : subscribe(id: id, name: name)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(channels) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
