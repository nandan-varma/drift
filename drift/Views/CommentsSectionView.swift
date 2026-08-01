import SwiftUI

struct CommentsSectionView: View {
    let comments: [Comment]
    let continuation: String?
    let isLoadingComments: Bool
    let commentsLoaded: Bool
    let isLoadingMoreComments: Bool
    @Binding var commentSort: CommentSort
    let onReload: () -> Void
    let onLoadMore: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Comments").font(.subheadline.weight(.semibold))
                Spacer()
                if commentsLoaded {
                    Picker("Sort", selection: $commentSort) {
                        ForEach(CommentSort.allCases, id: \.self) { sort in Text(sort.label).tag(sort) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                    .frame(width: 130)
                    .disabled(isLoadingComments)
                    .opacity(comments.isEmpty && !isLoadingComments ? 0 : 1)
                }
            }
            .padding(.horizontal).padding(.vertical, 10)

            if isLoadingComments {
                ProgressView().frame(maxWidth: .infinity).padding()
            } else if !commentsLoaded {
                Button(action: onReload) {
                    Label("Show Comments", systemImage: "bubble.left.and.bubble.right")
                }
                .buttonStyle(.bordered).controlSize(.small)
                .padding(.horizontal).padding(.bottom, 12)
            } else if comments.isEmpty {
                Text("No comments.")
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding()
            } else {
                ForEach(comments) { comment in
                    CommentRow(comment: comment).padding(.horizontal)
                    Divider().padding(.leading, 52)
                }
                if let cont = continuation {
                    ProgressView()
                        .frame(maxWidth: .infinity).padding()
                        .id(cont)
                        .onAppear {
                            guard !isLoadingMoreComments else { return }
                            onLoadMore(cont)
                        }
                }
            }
        }
    }
}
