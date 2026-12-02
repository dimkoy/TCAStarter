import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models

/// Paginated post list. Reused in two places: as the root of the "Feed" tab and
/// as the tag screen in a navigation stack (`AppPath.tagPosts`).
///
/// Patterns on display:
/// - the first load is idempotent (`.task` fires every time the tab is shown);
/// - loading flags are reset on EVERY exit path of the effect (success, failure);
/// - a failed next-page load isn't retried in a loop: the user taps "Retry";
/// - pages are merged without duplicates (`IdentifiedArray.appendPage`);
/// - navigation goes only through the delegate; the list doesn't know who pushes it where.
@Reducer
public struct PostsList: Sendable {
  @ObservableState
  public struct State: Equatable {
    public enum LoadState: Equatable {
      case failed(TextState)
      case idle
      case loaded
      case loading
    }

    public enum Source: Equatable, Sendable {
      case all
      case tag(String)
    }

    public var hasMore = false
    public var isLoadingNextPage = false
    /// A pull-to-refresh is in flight. The next page isn't loaded meanwhile: its
    /// offset belongs to the list the refresh is about to replace.
    public var isRefreshing = false
    public var loadState: LoadState = .idle
    /// The next-page load failed — a retry button replaces the loader at the end of
    /// the list. Without it the loader either spins forever or (if it restarts
    /// itself) hammers the server.
    public var nextPageFailed = false
    /// Offset of the next page. Not `posts.count`: after a post is deleted the server
    /// shifts its results, and counting the array would skip an element.
    public var nextSkip = 0
    public var posts: IdentifiedArrayOf<Post> = []
    /// Posts deleted while a load was in flight: the response was built before the
    /// deletion, so it may still contain them and its offset is too big (see `pageResponse`).
    var removedDuringLoad: Set<Post.ID> = []
    public let source: Source

    public init(source: Source, posts: IdentifiedArrayOf<Post> = []) {
      self.source = source
      self.posts = posts
    }

    /// Any page load is in flight. The view restarts the loader row's `task(id:)` on
    /// it: whenever a load ends — with a response, or cancelled by a refresh
    /// (`refreshPulled`) or by SwiftUI (`refreshCancelled`) — a still visible loader
    /// row asks for the next page again instead of spinning forever. A cancelled
    /// effect can't send its response, so every cancellation resets its flag itself.
    public var isLoadingPage: Bool {
      isLoadingNextPage || isRefreshing || loadState == .loading
    }

    public var title: String {
      switch source {
      case .all: "Feed"
      case let .tag(tag): "#\(tag)"
      }
    }

    /// A post was deleted elsewhere: drop the row in place, without refetching.
    /// Called by the parent directly (a state mutation, not an action): there is no
    /// effect to run, and a round trip through `.send` only adds actions.
    public mutating func removePost(id: Post.ID) {
      guard posts.remove(id: id) != nil else { return }
      // The server shifts its results after a deletion.
      nextSkip = max(0, nextSkip - 1)
      if isLoadingPage {
        removedDuringLoad.insert(id)
      }
    }
  }

  public enum Action {
    case delegate(PostsDelegate)
    case nextPageLoaderAppeared
    case nextPageRetryButtonTapped
    case pageResponse(skip: Int, Result<PostsPage, APIError>)
    case postTapped(Post.ID)
    case refreshCancelled
    case refreshPulled
    case retryButtonTapped
    case tagTapped(String)
    case task
  }

  public static let pageSize = 20

  /// A refresh and a next-page load are different processes: one must not silently
  /// cancel the other.
  enum CancelID {
    case firstPage
    case nextPage
  }

  @Dependency(\.apiClient) var apiClient

  public init() {}

  public var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .delegate:
        return .none

      case .nextPageLoaderAppeared:
        guard state.hasMore, !state.isLoadingPage, !state.nextPageFailed, state.loadState == .loaded
        else { return .none }
        return loadNextPage(&state)

      case .nextPageRetryButtonTapped:
        guard state.nextPageFailed, !state.isLoadingPage else { return .none }
        return loadNextPage(&state)

      case let .pageResponse(skip, .success(page)):
        finishLoading(skip: skip, state: &state)
        state.loadState = .loaded
        // The request went out before the deletions → the page may still contain the
        // deleted posts, and the next offset in the server's new results is smaller by
        // their number. If the server already applied a deletion we get one
        // duplicate, which `appendPage` collapses: a duplicate is harmless, a
        // skipped post is not.
        let posts = page.posts.filter { !state.removedDuringLoad.contains($0.id) }
        if skip == 0 {
          state.posts = IdentifiedArray(fromAPI: posts)
        } else {
          state.posts.appendPage(posts)
        }
        state.nextSkip = max(0, page.skip + page.posts.count - state.removedDuringLoad.count)
        state.removedDuringLoad = []
        state.hasMore = page.hasMore
        return .none

      case let .pageResponse(skip, .failure(error)):
        finishLoading(skip: skip, state: &state)
        state.removedDuringLoad = []
        if state.posts.isEmpty {
          state.loadState = .failed(TextState(error))
          return .none
        }
        // Data is already on screen — don't hide it behind an error; show a toast.
        // Only a failed NEXT page gets the retry button: a failed refresh leaves
        // pagination as it was.
        state.loadState = .loaded
        if skip > 0 {
          state.nextPageFailed = true
        }
        return .send(.delegate(.showToast(ToastMessage(error))))

      case let .postTapped(id):
        guard let post = state.posts[id: id] else { return .none }
        return .send(.delegate(.openPost(post)))

      case .refreshCancelled:
        // The view's `refreshable` task was cancelled, and the effect with it: its
        // response will never arrive, so the flag is reset here.
        guard state.isRefreshing else { return .none }
        state.isRefreshing = false
        state.removedDuringLoad = []
        return .none

      case .refreshPulled:
        // The refresh replaces the list, so an in-flight next page (built on the old
        // offset) is stale: cancel it explicitly rather than via a shared cancel id.
        state.isLoadingNextPage = false
        state.isRefreshing = true
        state.nextPageFailed = false
        return .merge(
          .cancel(id: CancelID.nextPage),
          loadPage(source: state.source, skip: 0)
        )

      case .retryButtonTapped:
        state.loadState = .loading
        return loadPage(source: state.source, skip: 0)

      case let .tagTapped(tag):
        return .send(.delegate(.openTag(tag)))

      case .task:
        guard state.loadState == .idle else { return .none }
        state.loadState = .loading
        return loadPage(source: state.source, skip: 0)
      }
    }
  }

  private func finishLoading(skip: Int, state: inout State) {
    if skip == 0 {
      state.isRefreshing = false
    } else {
      state.isLoadingNextPage = false
    }
  }

  private func loadNextPage(_ state: inout State) -> Effect<Action> {
    state.isLoadingNextPage = true
    state.nextPageFailed = false
    return loadPage(source: state.source, skip: state.nextSkip)
  }

  private func loadPage(source: State.Source, skip: Int) -> Effect<Action> {
    .run { send in
      let result = await Result { () async throws -> PostsPage in
        switch source {
        case .all:
          try await apiClient.posts(skip: skip, limit: Self.pageSize)
        case let .tag(tag):
          try await apiClient.postsByTag(tag: tag, skip: skip, limit: Self.pageSize)
        }
      }
      await send(.pageResponse(skip: skip, result.mapError(APIError.init)))
    }
    .cancellable(id: skip == 0 ? CancelID.firstPage : CancelID.nextPage, cancelInFlight: true)
  }
}
