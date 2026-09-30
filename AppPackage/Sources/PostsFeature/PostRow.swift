import DesignSystem
import Models
import SwiftUI

/// Post row. Shared by the feed, the tag screen and search.
public struct PostRow: View {
  let post: Post
  let onTagTap: ((String) -> Void)?

  public init(post: Post, onTagTap: ((String) -> Void)? = nil) {
    self.post = post
    self.onTagTap = onTagTap
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(post.title)
        .font(.headline)
      Text(post.body)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(2)
      HStack(spacing: 6) {
        ForEach(post.tags, id: \.self) { tag in
          TagChip(tag, action: onTagTap.map { onTagTap in { onTagTap(tag) } })
        }
        Spacer(minLength: 8)
        Label("\(post.reactions.likes)", systemImage: "hand.thumbsup")
          .font(.caption)
          .foregroundStyle(.secondary)
          .labelStyle(.titleAndIcon)
      }
    }
    .padding(.vertical, 6)
    .contentShape(.rect)
  }
}

/// A tappable post row for lists: tapping the row opens the post, tapping a chip
/// opens the tag.
///
/// Deliberately NOT `Button { … } label: { PostRow(…) }`: buttons inside a button's
/// label are unreachable for VoiceOver (the row becomes one element) and their taps
/// hinge on `.borderless`. Here the chips are real buttons and win the tap over the
/// row's gesture; VoiceOver gets one "button" element with a custom action per tag.
public struct PostListRow: View {
  let post: Post
  let onTap: () -> Void
  let onTagTap: (String) -> Void

  public init(post: Post, onTap: @escaping () -> Void, onTagTap: @escaping (String) -> Void) {
    self.post = post
    self.onTap = onTap
    self.onTagTap = onTagTap
  }

  public var body: some View {
    PostRow(post: post, onTagTap: onTagTap)
      .onTapGesture(perform: onTap)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction(.default, onTap)
      .accessibilityActions {
        ForEach(post.tags, id: \.self) { tag in
          Button("Open #\(tag)") { onTagTap(tag) }
        }
      }
  }
}

#Preview {
  List {
    PostListRow(post: Post(id: 1, body: "Body", tags: ["swift", "tca"], title: "Title")) {
    } onTagTap: { _ in
    }
  }
}
