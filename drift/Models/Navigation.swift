import Foundation

struct VideoPreview: Hashable {
    let title: String
    let author: String
    let authorId: String
}

enum NavDestination: Hashable {
    case video(id: String, preview: VideoPreview? = nil)
    case channel(String)
}

enum FeedMode: Equatable {
    case trending
    case popular
    case search(String)
    case subscriptions([String])
    case history
    case watchLater
}

/// Extracts an 11-char video ID from a pasted YouTube URL (watch/shorts/embed/live/youtu.be),
/// or nil if the text isn't a recognizable YouTube video link.
func youTubeVideoId(from text: String) -> String? {
    var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if !trimmed.lowercased().hasPrefix("http://") && !trimmed.lowercased().hasPrefix("https://") {
        trimmed = "https://" + trimmed
    }
    guard let comps = URLComponents(string: trimmed), let host = comps.host?.lowercased() else { return nil }
    let pathParts = comps.path.split(separator: "/").map(String.init)

    func validId(_ s: String?) -> String? {
        guard let s, s.count == 11, s.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else {
            return nil
        }
        return s
    }

    if host == "youtu.be" {
        return validId(pathParts.first)
    }
    guard host.hasSuffix("youtube.com") else { return nil }
    if pathParts.first == "watch", let v = comps.queryItems?.first(where: { $0.name == "v" })?.value {
        return validId(v)
    }
    if let kind = pathParts.first, ["shorts", "embed", "live", "v"].contains(kind), pathParts.count > 1 {
        return validId(pathParts[1])
    }
    return nil
}
