import Foundation
import Testing

@testable import drift

struct VideoModelDecodingTests {

    @Test func decodeVideoDetail() throws {
        let url = try #require(Bundle.allBundles.first { $0.bundlePath.hasSuffix(".xctest") }?.url(forResource: "video-detail", withExtension: "json"))
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        let detail = try decoder.decode(VideoDetail.self, from: data)

        #expect(detail.videoId == "dQw4w9WgXcQ")
        #expect(detail.title == "Rick Astley - Never Gonna Give You Up")
        #expect(detail.authorId == "UCuAXFkgsw1L7xaCfnd5JJOw")
        #expect(detail.authorVerified == true)
        #expect(detail.lengthSeconds == 212)
        #expect(detail.viewCount == 1_500_000_000)
        #expect(detail.likeCount == 15_000_000)
        #expect(detail.liveNow == false)
        #expect(detail.isUpcoming == false)
        #expect(detail.adaptiveFormats.count == 1)
        #expect(detail.formatStreams.count == 1)
        #expect(detail.recommendedVideos.isEmpty)
    }

    @Test func decodeAdaptiveFormat() throws {
        let json = Data("""
        {
            "index": "0",
            "bitrate": "100000",
            "init": "init-data",
            "url": "https://example.com/video.m3u8",
            "itag": "18",
            "type": "video/mp4",
            "clen": "1000",
            "lmt": "0",
            "projectionType": "1:1",
            "container": "mp4",
            "encoding": "h264",
            "qualityLabel": "360p",
            "resolution": "640x360",
            "fps": 30,
            "audioQuality": "AUDIO_QUALITY_MEDIUM",
            "audioSampleRate": "44100",
            "audioChannels": 2
        }
        """.utf8)
        let format = try JSONDecoder().decode(AdaptiveFormat.self, from: json)
        #expect(format.url == "https://example.com/video.m3u8")
        #expect(format.itag == "18")
        #expect(format.type == "video/mp4")
        #expect(format.initial == "init-data")
        #expect(format.fps == 30)
        #expect(format.audioChannels == 2)
    }

    @Test func decodeAdaptiveFormatMissingOptionalFields() throws {
        let json = Data("""
        {
            "url": "https://example.com/video.m3u8",
            "itag": "18",
            "type": "video/mp4"
        }
        """.utf8)
        let format = try JSONDecoder().decode(AdaptiveFormat.self, from: json)
        #expect(format.url == "https://example.com/video.m3u8")
        #expect(format.itag == "18")
        #expect(format.type == "video/mp4")
        #expect(format.initial == nil)
        #expect(format.fps == nil)
        #expect(format.bitrate == nil)
    }

    @Test func decodeVideoObject() throws {
        let json = Data("""
        {
            "videoId": "test123",
            "title": "Test Video",
            "author": "Test Author",
            "authorId": "UCtest",
            "authorUrl": "/channel/UCtest",
            "authorVerified": true,
            "videoThumbnails": [],
            "authorThumbnails": [],
            "description": "A test video",
            "descriptionHtml": "",
            "viewCount": 1000,
            "viewCountText": "1K views",
            "lengthSeconds": 60,
            "published": 1000000,
            "publishedText": "1 year ago",
            "liveNow": false,
            "premium": false,
            "paid": false,
            "isUpcoming": false,
            "hasCaptions": false,
            "isNew": false
        }
        """.utf8)
        let video = try JSONDecoder().decode(VideoObject.self, from: json)
        #expect(video.videoId == "test123")
        #expect(video.title == "Test Video")
        #expect(video.authorVerified == true)
        #expect(video.viewCountText == "1K views")
        #expect(video.formattedDuration() == "1:00")
    }

    @Test func decodeFormatStream() throws {
        let json = Data("""
        {
            "url": "https://example.com/video.mp4",
            "itag": "18",
            "type": "video/mp4",
            "quality": "medium",
            "bitrate": "100000",
            "container": "mp4",
            "encoding": "h264",
            "qualityLabel": "360p",
            "resolution": "640x360",
            "size": "640x360"
        }
        """.utf8)
        let stream = try JSONDecoder().decode(FormatStream.self, from: json)
        #expect(stream.url == "https://example.com/video.mp4")
        #expect(stream.itag == "18")
        #expect(stream.container == "mp4")
        #expect(stream.encoding == "h264")
    }

    @Test func decodeFormatStreamMissingOptionals() throws {
        let json = Data("""
        {
            "url": "https://example.com/video.mp4",
            "itag": "18",
            "type": "video/mp4",
            "quality": "medium",
            "container": "mp4",
            "encoding": "h264",
            "qualityLabel": "360p",
            "resolution": "640x360",
            "size": "640x360"
        }
        """.utf8)
        let stream = try JSONDecoder().decode(FormatStream.self, from: json)
        #expect(stream.bitrate == nil)
    }

    @Test func decodeSearchResultVideo() throws {
        let json = Data("""
        {
            "type": "video",
            "videoId": "abc123",
            "title": "Result Video",
            "author": "Author",
            "authorId": "UCauthor",
            "authorUrl": "/channel/UCauthor",
            "authorVerified": false,
            "videoThumbnails": [],
            "authorThumbnails": [],
            "description": "",
            "descriptionHtml": "",
            "viewCount": 500,
            "viewCountText": "500 views",
            "lengthSeconds": 120,
            "published": 2000000,
            "publishedText": "2 years ago",
            "liveNow": false,
            "premium": false,
            "paid": false,
            "isUpcoming": false,
            "hasCaptions": false,
            "isNew": false
        }
        """.utf8)
        let result = try JSONDecoder().decode(SearchResult.self, from: json)
        if case .video(let v) = result {
            #expect(v.videoId == "abc123")
            #expect(v.title == "Result Video")
        } else {
            Issue.record("Expected .video case")
        }
    }

    @Test func decodeSearchResultUnknownType() throws {
        let json = Data("""
        {
            "type": "new_thing",
            "id": "x",
            "title": "Something New"
        }
        """.utf8)
        let result = try JSONDecoder().decode(SearchResult.self, from: json)
        if case .unknown = result {
            #expect(true)
        } else {
            Issue.record("Expected .unknown case")
        }
    }

    @Test func decodeSearchResultShortFallsBackToVideo() throws {
        let json = Data("""
        {
            "type": "short",
            "videoId": "short1",
            "title": "A Short",
            "author": "Author",
            "authorId": "UCauthor",
            "authorUrl": "/channel/UCauthor",
            "videoThumbnails": [],
            "authorThumbnails": [],
            "lengthSeconds": 30,
            "viewCount": 10,
            "published": 2000000
        }
        """.utf8)
        let result = try JSONDecoder().decode(SearchResult.self, from: json)
        if case .video(let v) = result {
            #expect(v.videoId == "short1")
        } else {
            Issue.record("Expected .video fallback for short")
        }
    }

    @Test func decodeChannelObject() throws {
        let json = Data("""
        {
            "type": "channel",
            "author": "Test Channel",
            "authorId": "UCchannel",
            "authorUrl": "/channel/UCchannel",
            "authorVerified": true,
            "authorThumbnails": [],
            "autoGenerated": false,
            "subCount": 100000,
            "videoCount": 500,
            "description": "A test channel",
            "descriptionHtml": ""
        }
        """.utf8)
        let channel = try JSONDecoder().decode(ChannelObject.self, from: json)
        #expect(channel.author == "Test Channel")
        #expect(channel.authorId == "UCchannel")
        #expect(channel.subCount == 100000)
    }
}
