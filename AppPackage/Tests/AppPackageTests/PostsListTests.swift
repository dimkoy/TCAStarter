import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models
import Testing

@testable import PostsFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct PostsListTests {
    @Test
    func firstLoad() async {
      let store = TestStore(initialState: PostsList.State(source: .all)) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, limit in
          #expect(skip == 0)
          #expect(limit == PostsList.pageSize)
          return .fixture(1...20, skip: 0, total: 45)
        }
      }

      await store.send(.task) {
        $0.loadState = .loading
      }
      await store.receive(\.pageResponse) {
        $0.loadState = .loaded
        $0.posts = IdentifiedArray(uniqueElements: (1...20).map { Post.fixture($0) })
        $0.nextSkip = 20
        $0.hasMore = true
      }
    }

    /// `.task` fires every time the tab is shown — no need to load again.
    @Test
    func taskIsIdempotent() async {
      var state = PostsList.State(source: .all)
      state.loadState = .loaded
      let store = TestStore(initialState: state) {
        PostsList()
      }

      await store.send(.task)
    }

    /// Regression: an element on the boundary of two pages must not be duplicated
    /// (or crash `IdentifiedArray`).
    @Test
    func nextPageDeduplicatesOverlap() async {
      var state = PostsList.State(source: .all, posts: IdentifiedArray(uniqueElements: (1...20).map { Post.fixture($0) }))
      state.loadState = .loaded
      state.nextSkip = 20
      state.hasMore = true
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, _ in
          #expect(skip == 20)
          return .fixture(20...39, skip: 20, total: 40)
        }
      }

      await store.send(.nextPageLoaderAppeared) {
        $0.isLoadingNextPage = true
      }
      await store.receive(\.pageResponse) {
        $0.isLoadingNextPage = false
        // Post 20 came with both pages and is not duplicated.
        $0.posts.append(contentsOf: (21...39).map { Post.fixture($0) })
        $0.nextSkip = 40
        $0.hasMore = false
      }
    }

    /// Regression: a failed next-page load must neither stall pagination forever
    /// nor retry itself in a loop. The loading flag is reset, a retry button appears
    /// at the end of the list, the loader no longer starts loads, retry is by button.
    @Test
    func nextPageFailureOffersRetry() async {
      var state = PostsList.State(source: .all, posts: [.fixture(1)])
      state.loadState = .loaded
      state.nextSkip = 1
      state.hasMore = true
      let isOnline = LockIsolated(false)
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, _ in
          guard isOnline.value else { throw URLError(.notConnectedToInternet) }
          return .fixture(2...2, skip: skip, total: 2)
        }
      }

      await store.send(.nextPageLoaderAppeared) {
        $0.isLoadingNextPage = true
      }
      await store.receive(\.pageResponse) {
        $0.isLoadingNextPage = false
        $0.nextPageFailed = true
      }
      await store.receive(\.delegate.showToast, .error(.noInternet))

      // The loader row is already replaced by the button — even if the event arrives, no request.
      await store.send(.nextPageLoaderAppeared)

      isOnline.setValue(true)
      await store.send(.nextPageRetryButtonTapped) {
        $0.isLoadingNextPage = true
        $0.nextPageFailed = false
      }
      await store.receive(\.pageResponse) {
        $0.isLoadingNextPage = false
        $0.posts = [.fixture(1), .fixture(2)]
        $0.nextSkip = 2
        $0.hasMore = false
      }
    }

    /// Refresh resets a failed next-page load; when it ends, a visible loader row asks
    /// for the next page again (the view keys it on `isLoadingPage`).
    @Test
    func refreshResetsNextPageFailure() async {
      var state = PostsList.State(source: .all, posts: [.fixture(1)])
      state.loadState = .loaded
      state.hasMore = true
      state.nextSkip = 1
      state.nextPageFailed = true
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { _, _ in .fixture(1...1, skip: 0, total: 2) }
      }

      await store.send(.refreshPulled) {
        $0.isRefreshing = true
        $0.nextPageFailed = false
      }
      await store.receive(\.pageResponse) {
        $0.isRefreshing = false
      }
    }

    /// Regression: a failed pull-to-refresh with posts on screen is only a toast. It
    /// must not show "Couldn't load more" and block pagination: the next page never
    /// failed, and the loader loads it as soon as the refresh is over.
    @Test
    func refreshFailureKeepsPaginationEnabled() async {
      var state = PostsList.State(source: .all, posts: [.fixture(1)])
      state.loadState = .loaded
      state.hasMore = true
      state.nextSkip = 1
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, _ in
          guard skip > 0 else { throw URLError(.notConnectedToInternet) }
          return .fixture(2...2, skip: skip, total: 2)
        }
      }

      await store.send(.refreshPulled) {
        $0.isRefreshing = true
      }
      await store.receive(\.pageResponse) {
        $0.isRefreshing = false
      }
      await store.receive(\.delegate.showToast, .error(.noInternet))
      #expect(!store.state.isLoadingPage)

      await store.send(.nextPageLoaderAppeared) {
        $0.isLoadingNextPage = true
      }
      await store.receive(\.pageResponse) {
        $0.isLoadingNextPage = false
        $0.posts.append(.fixture(2))
        $0.nextSkip = 2
        $0.hasMore = false
      }
    }

    /// Regression: a refresh and the next page are separate processes. A refresh
    /// cancels the in-flight next page (its offset belongs to the old list), and the
    /// loader can't start a next page — and so cancel the refresh — until it's over.
    @Test
    func refreshCancelsAndBlocksNextPage() async {
      var state = PostsList.State(source: .all, posts: [.fixture(1)])
      state.loadState = .loaded
      state.hasMore = true
      state.nextSkip = 1
      let network = TestClock()
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, _ in
          try await network.sleep(for: .seconds(skip == 0 ? 1 : 10))
          return .fixture(1...2, skip: 0, total: 3)
        }
      }

      await store.send(.nextPageLoaderAppeared) {
        $0.isLoadingNextPage = true
      }
      await store.send(.refreshPulled) {
        $0.isLoadingNextPage = false
        $0.isRefreshing = true
      }
      // The loader row fires again while the refresh runs — no request.
      await store.send(.nextPageLoaderAppeared)
      await network.advance(by: .seconds(1))
      await store.receive(\.pageResponse) {
        $0.isRefreshing = false
        $0.posts.append(.fixture(2))
        $0.nextSkip = 2
      }
      // The cancelled next page never answers.
      await network.run()
    }

    @Test
    func firstLoadFailureShowsErrorState() async {
      let store = TestStore(initialState: PostsList.State(source: .tag("swift"))) {
        PostsList()
      } withDependencies: {
        $0.apiClient.postsByTag = { tag, _, _ in
          #expect(tag == "swift")
          throw APIError.server(status: 500, message: nil)
        }
      }

      await store.send(.task) {
        $0.loadState = .loading
      }
      await store.receive(\.pageResponse) {
        $0.loadState = .failed(.genericError)
      }
    }

    /// A deleted post shifts the server's results — the next page offset decreases,
    /// otherwise one post would be lost.
    @Test
    func removePostShiftsOffset() {
      let removedID = 1
      var state = PostsList.State(source: .all, posts: [.fixture(removedID), .fixture(2)])
      state.nextSkip = 2

      expectDifference(state) {
        state.removePost(id: removedID)
      } changes: {
        $0.posts.remove(id: removedID)
        $0.nextSkip = 1
      }
      // Unknown id — no-op.
      let unchanged = state
      state.removePost(id: 42)
      expectNoDifference(state, unchanged)
    }

    /// Regression: SwiftUI can cancel the `refreshable` task, which cancels the
    /// effect before it answers, so the view reports the cancellation. The refresh
    /// flag must not stay set, otherwise the loader row can never start the next page.
    @Test
    func cancelledRefreshKeepsPaginationEnabled() async {
      var state = PostsList.State(source: .all, posts: [.fixture(1)])
      state.loadState = .loaded
      state.hasMore = true
      state.nextSkip = 1
      let store = TestStore(initialState: state) {
        PostsList()
      } withDependencies: {
        $0.apiClient.posts = { skip, _ in
          if skip == 0 { try await Task.never() }
          return .fixture(2...2, skip: skip, total: 2)
        }
      }

      let refresh = await store.send(.refreshPulled) {
        $0.isRefreshing = true
      }
      await refresh.cancel()
      await store.send(.refreshCancelled) {
        $0.isRefreshing = false
      }
      // Reported twice, or after the response already arrived — no-op.
      await store.send(.refreshCancelled)

      await store.send(.nextPageLoaderAppeared) {
        $0.isLoadingNextPage = true
      }
      await store.receive(\.pageResponse) {
        $0.isLoadingNextPage = false
        $0.posts.append(.fixture(2))
        $0.nextSkip = 2
        $0.hasMore = false
      }
    }
  }
}
