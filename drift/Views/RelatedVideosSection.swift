import SwiftUI

struct RelatedVideosSection: View {
    let videos: [VideoObject]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Related").font(.subheadline.weight(.semibold))
                .padding(.horizontal).padding(.top, 4).padding(.bottom, 8)
            ForEach(videos.prefix(15)) { video in
                NavigationLink(value: NavDestination.video(
                    id: video.videoId,
                    preview: VideoPreview(title: video.title, author: video.author, authorId: video.authorId)
                )) {
                    VideoListRow(video: video)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
