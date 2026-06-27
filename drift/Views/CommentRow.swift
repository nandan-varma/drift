import SwiftUI

struct CommentRow: View {
    let comment: Comment

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AsyncImage(url: comment.avatarURL) { phase in
                if case .success(let img) = phase {
                    img.resizable().scaledToFill()
                } else {
                    Image(systemName: "person.circle.fill")
                        .font(.title2).foregroundStyle(.quaternary)
                }
            }
            .frame(width: 32, height: 32).clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(comment.author).font(.caption.weight(.semibold))
                    Text(comment.publishedText).font(.caption).foregroundStyle(.tertiary)
                }
                Text(comment.content)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if comment.likeCount > 0 {
                    Label(formatCount(comment.likeCount), systemImage: "hand.thumbsup")
                        .font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 8)
    }
}
