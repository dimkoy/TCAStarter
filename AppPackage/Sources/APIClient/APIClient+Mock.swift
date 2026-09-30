import Foundation
import Models

extension APIClient {
  /// Offline client over an array of posts: pagination, search, tags, deletion.
  /// Used by previews (`previewValue`) and handy in tests that don't care about
  /// the exact network calls.
  public static func mock(
    posts: [Post] = .mocks,
    latency: Duration = .milliseconds(300)
  ) -> Self {
    let storage = MockStorage(posts: posts)
    @Sendable func page(_ items: [Post], skip: Int, limit: Int) -> PostsPage {
      PostsPage(posts: Array(items.dropFirst(skip).prefix(limit)), skip: skip, total: items.count)
    }
    return Self(
      deletePost: { id in
        try await Task.sleep(for: latency)
        await storage.remove(id: id)
      },
      post: { id in
        try await Task.sleep(for: latency)
        guard let post = await storage.posts.first(where: { $0.id == id }) else {
          throw APIError.server(status: 404, message: "Post with id '\(id)' not found")
        }
        return post
      },
      posts: { skip, limit in
        try await Task.sleep(for: latency)
        return await page(storage.posts, skip: skip, limit: limit)
      },
      postsByTag: { tag, skip, limit in
        try await Task.sleep(for: latency)
        return await page(storage.posts.filter { $0.tags.contains(tag) }, skip: skip, limit: limit)
      },
      searchPosts: { query, skip, limit in
        try await Task.sleep(for: latency)
        let found = await storage.posts.filter {
          $0.title.localizedCaseInsensitiveContains(query) || $0.body.localizedCaseInsensitiveContains(query)
        }
        return page(found, skip: skip, limit: limit)
      }
    )
  }
}

private actor MockStorage {
  var posts: [Post]
  init(posts: [Post]) { self.posts = posts }
  func remove(id: Int) { posts.removeAll { $0.id == id } }
}

extension [Post] {
  public static let mocks: Self = (1...45).map { index in
    let tags = [["swift", "tca"], ["ios", "swiftui"], ["testing", "tca"], ["design"]][index % 4]
    return Post(
      id: index,
      body: "Body of post #\(index). Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua.",
      reactions: .init(dislikes: index % 7, likes: index * 13 % 200),
      tags: tags,
      title: "Post #\(index): \(["Composable", "Architecture", "Navigation", "Effects"][index % 4])",
      userID: index % 5 + 1,
      views: index * 37 % 1_000
    )
  }
}
