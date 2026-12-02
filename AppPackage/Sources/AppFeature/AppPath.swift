import ComposableArchitecture
import Foundation
import Models
import PostsFeature
import SwiftUI

/// Every screen that can be pushed onto ANY tab's stack. One `AppPath` for all
/// tabs: a screen opens the same way no matter where it's opened from.
///
/// A new stack screen = a new case here + a branch in `AppPathView` + handling
/// its delegate actions in `AppFeature` (the "Features Delegates" block).
@Reducer
public enum AppPath {
  case postDetail(PostDetail)
  case tagPosts(PostsList)
}

extension AppPath.State: Equatable {}

extension AppPath.State {
  /// Stack screen factories: how to open a screen is described once, for both
  /// delegates and deep links.
  public static func post(_ post: Post) -> Self {
    .postDetail(PostDetail.State(post: post))
  }

  public static func post(id: Post.ID) -> Self {
    .postDetail(PostDetail.State(id: id))
  }

  public static func tag(_ tag: String) -> Self {
    .tagPosts(PostsList.State(source: .tag(tag)))
  }

  /// What the screen shows, regardless of its loaded state: two screens with the same
  /// destination are the same screen.
  enum Destination: Equatable {
    case post(Post.ID)
    case posts(PostsList.State.Source)
  }

  var destination: Destination {
    switch self {
    case let .postDetail(detail): .post(detail.id)
    case let .tagPosts(list): .posts(list.source)
    }
  }

  /// The screen is running a request that must not be cancelled: removing the
  /// screen from the stack cancels its effects (see `AppFeature.State.popToRoot`).
  var isDeleting: Bool {
    switch self {
    case let .postDetail(detail): detail.isDeleting
    case .tagPosts: false
    }
  }

  /// A post was deleted elsewhere: whatever this screen is, it updates itself in place.
  mutating func removePost(id: Post.ID) {
    switch self {
    case var .postDetail(detail):
      detail.removePost(id: id)
      self = .postDetail(detail)
    case var .tagPosts(list):
      list.removePost(id: id)
      self = .tagPosts(list)
    }
  }
}

struct AppPathView: View {
  let store: StoreOf<AppPath>

  var body: some View {
    switch store.case {
    case let .postDetail(store):
      PostDetailView(store: store)
    case let .tagPosts(store):
      PostsListView(store: store)
    }
  }
}
