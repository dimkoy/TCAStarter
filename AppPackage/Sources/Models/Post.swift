import Foundation

/// Post domain model (demo backend: dummyjson.com).
///
/// Conventions for API models:
/// - `Codable, Equatable, Identifiable, Sendable` — so the model works as is in
///   `@ObservableState`, `TestStore` (requires `Equatable`) and `IdentifiedArray`.
/// - Swift property names are camelCase; backend keys are hidden in `CodingKeys`
///   (e.g. an image field is always `imageURL`, whatever the backend calls it).
/// - `Equatable` is synthesized over ALL fields. An `==` that compares only `id` on
///   an element of an observed array suppresses row redraws when fields change.
public struct Post: Codable, Equatable, Identifiable, Sendable {
  public var id: Int
  public var body: String
  public var reactions: Reactions
  public var tags: [String]
  public var title: String
  public var userID: Int
  public var views: Int

  public init(
    id: Int,
    body: String,
    reactions: Reactions = Reactions(),
    tags: [String] = [],
    title: String,
    userID: Int = 1,
    views: Int = 0
  ) {
    self.id = id
    self.body = body
    self.reactions = reactions
    self.tags = tags
    self.title = title
    self.userID = userID
    self.views = views
  }

  enum CodingKeys: String, CodingKey {
    case id, body, reactions, tags, title, views
    case userID = "userId"
  }

  public struct Reactions: Codable, Equatable, Sendable {
    public var dislikes: Int
    public var likes: Int

    public init(dislikes: Int = 0, likes: Int = 0) {
      self.dislikes = dislikes
      self.likes = likes
    }
  }
}

/// A list page with offset pagination.
public struct PostsPage: Codable, Equatable, Sendable {
  public var posts: [Post]
  public var skip: Int
  public var total: Int

  public init(posts: [Post], skip: Int, total: Int) {
    self.posts = posts
    self.skip = skip
    self.total = total
  }

  /// Whether there is more to load after this page.
  public var hasMore: Bool { skip + posts.count < total }
}
