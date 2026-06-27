import Foundation

enum NavDestination: Hashable {
    case video(String)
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
