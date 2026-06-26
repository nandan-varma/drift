import Foundation

struct ChannelEntry: Codable, Identifiable {
    let channelId: String
    let name: String
    let thumbnailURLString: String
    var id: String { channelId }
    var thumbnailURL: URL? { thumbnailURLString.isEmpty ? nil : URL(string: thumbnailURLString) }

    init(channelId: String, name: String, thumbnailURLString: String = "") {
        self.channelId = channelId; self.name = name; self.thumbnailURLString = thumbnailURLString
    }

    // Custom decode for backward compat — old stored data lacks thumbnailURLString
    enum CodingKeys: String, CodingKey { case channelId, name, thumbnailURLString }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        channelId = try c.decode(String.self, forKey: .channelId)
        name = try c.decode(String.self, forKey: .name)
        thumbnailURLString = (try? c.decodeIfPresent(String.self, forKey: .thumbnailURLString)) ?? ""
    }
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

    func subscribe(id: String, name: String, thumbnailURL: String = "") {
        guard !isSubscribed(id) else { return }
        channels.append(ChannelEntry(channelId: id, name: name, thumbnailURLString: thumbnailURL))
        save()
    }

    func unsubscribe(id: String) {
        channels.removeAll { $0.channelId == id }
        save()
    }

    func isSubscribed(_ id: String) -> Bool {
        channels.contains { $0.channelId == id }
    }

    func toggle(id: String, name: String, thumbnailURL: String = "") {
        isSubscribed(id) ? unsubscribe(id: id) : subscribe(id: id, name: name, thumbnailURL: thumbnailURL)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(channels) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}
