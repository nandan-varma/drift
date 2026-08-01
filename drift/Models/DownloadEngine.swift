import Foundation

enum DownloadState: Equatable {
    case idle
    case downloading
    case done(URL)
    case failed(String)
}

enum DownloadEngine {
    static func destinationDirectory() -> URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
    }

    static func start(videoId: String, formatId: String) async throws -> URL {
        try await YtDlpBridge.downloadVideo(
            videoId: videoId,
            formatId: formatId,
            destinationDirectory: destinationDirectory()
        )
    }
}
