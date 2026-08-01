import Foundation
import Testing

@testable import drift

struct VideoDetailYtDlpTests {

    private func baseJSON() -> [String: Any] {
        [
            "id": "abc123",
            "title": "yt-dlp Title",
            "channel": "Some Channel",
            "channel_id": "UCsomechannel",
            "channel_is_verified": true,
            "description": "A description",
            "upload_date": "20240401",
            "duration": 300,
            "view_count": 12345,
            "like_count": 678,
            "channel_follower_count": 999,
            "availability": "public",
            "is_live": false,
            "tags": ["tag1", "tag2"],
            "formats": [
                ["format_id": "18", "ext": "mp4", "vcodec": "avc1", "acodec": "mp4a", "width": 640, "height": 360, "format_note": "360p"],
                ["format_id": "137", "ext": "mp4", "vcodec": "avc1", "acodec": "none", "width": 1920, "height": 1080, "format_note": "1080p"],
                ["format_id": "140", "ext": "m4a", "vcodec": "none", "acodec": "mp4a", "asr": 44100, "format_note": "medium"]
            ],
            "subtitles": [
                "en": [["name": "English", "ext": "vtt", "url": "https://example.com/en.vtt"]]
            ]
        ]
    }

    @Test func parsesBasicMetadata() {
        let detail = VideoDetail(from: baseJSON(), videoId: "abc123")
        #expect(detail.videoId == "abc123")
        #expect(detail.title == "yt-dlp Title")
        #expect(detail.author == "Some Channel")
        #expect(detail.authorId == "UCsomechannel")
        #expect(detail.authorVerified == true)
        #expect(detail.lengthSeconds == 300)
        #expect(detail.viewCount == 12345)
        #expect(detail.likeCount == 678)
        #expect(detail.subCountText == "999 subscribers")
        #expect(detail.description == "A description")
        #expect(detail.keywords == ["tag1", "tag2"])
        #expect(detail.isListed)
    }

    @Test func fallsBackToUploaderFields() {
        var json = baseJSON()
        json["channel"] = nil
        json["channel_id"] = nil
        json["uploader"] = "Fallback Author"
        json["uploader_id"] = "UCfallback"
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.author == "Fallback Author")
        #expect(detail.authorId == "UCfallback")
    }

    @Test func publishedFromTimestamp() {
        var json = baseJSON()
        json["timestamp"] = 1_700_000_000
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.published == 1_700_000_000)
    }

    @Test func publishedTextFromUploadDate() {
        let detail = VideoDetail(from: baseJSON(), videoId: "abc123")
        #expect(detail.publishedText == "2024-04-01")
    }

    @Test func liveStatusParsed() {
        var json = baseJSON()
        json["is_live"] = true
        json["availability"] = "public"
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.liveNow)
    }

    @Test func splitsCombinedAndAdaptiveFormats() {
        let detail = VideoDetail(from: baseJSON(), videoId: "abc123")
        #expect(detail.formatStreams.count == 1)
        #expect(detail.formatStreams[0].itag == "18")
        #expect(detail.formatStreams[0].qualityLabel == "360p")
        #expect(detail.adaptiveFormats.count == 2)
        let videoFormat = detail.adaptiveFormats.first { $0.itag == "137" }
        #expect(videoFormat?.type.hasPrefix("video/mp4") == true)
        let audioFormat = detail.adaptiveFormats.first { $0.itag == "140" }
        #expect(audioFormat?.type.hasPrefix("audio/m4a") == true)
        #expect(audioFormat?.audioSampleRate == "44100")
    }

    @Test func parsesCaptionsFromSubtitles() {
        let detail = VideoDetail(from: baseJSON(), videoId: "abc123")
        #expect(detail.captions.count == 1)
        #expect(detail.captions[0].languageCode == "en")
        #expect(detail.captions[0].label == "English")
        #expect(detail.captions[0].url == "https://example.com/en.vtt")
    }

    @Test func parsesAutomaticCaptionsWithoutDuplicate() {
        var json = baseJSON()
        json["automatic_captions"] = [
            "en": [["name": "English (auto)", "ext": "vtt", "url": "https://example.com/auto-en.vtt"]],
            "fr": [["name": "French (auto)", "ext": "vtt", "url": "https://example.com/auto-fr.vtt"]]
        ]
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.captions.count == 2)
        #expect(detail.captions.contains { $0.languageCode == "en" && $0.label == "English" })
        #expect(detail.captions.contains { $0.languageCode == "fr" })
    }

    @Test func thumbnailFallbackUsesSingleThumb() {
        var json = baseJSON()
        json["thumbnails"] = nil
        json["thumbnail"] = "https://example.com/thumb.jpg"
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.videoThumbnails.first?.url == "https://example.com/thumb.jpg")
    }

    @Test func parsesManifestURLAsHls() {
        var json = baseJSON()
        json["manifest_url"] = "https://example.com/manifest.m3u8"
        let detail = VideoDetail(from: json, videoId: "abc123")
        #expect(detail.hlsUrl == "https://example.com/manifest.m3u8")
    }

    @Test func missingFieldsDefaultGracefully() {
        let detail = VideoDetail(from: [:], videoId: "empty")
        #expect(detail.title.isEmpty)
        #expect(detail.author.isEmpty)
        #expect(detail.formatStreams.isEmpty)
        #expect(detail.adaptiveFormats.isEmpty)
        #expect(detail.captions.isEmpty)
        #expect(detail.published == 0)
    }
}
