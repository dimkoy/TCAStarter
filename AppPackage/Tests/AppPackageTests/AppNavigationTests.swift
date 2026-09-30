import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models
import SearchFeature
import Testing

@testable import AppFeature
@testable import PostsFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct AppNavigationTests {
    /// A tab root's delegate pushes the screen onto that (active) tab's stack.
    @Test
    func feedOpenPostPushesIntoFeedStack() async {
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      }

      await store.send(.feed(.delegate(.openPost(.fixture(1))))) {
        $0.feedPath[id: 0] = .postDetail(PostDetail.State(post: .fixture(1)))
      }
    }

    /// A delegate pushes the screen onto the ACTIVE tab's stack.
    @Test
    func pushGoesToActiveTab() async {
      var state = AppFeature.State()
      state.selectedTab = .search
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.search(.delegate(.openTag("tca")))) {
        $0.searchPath[id: 0] = .tagPosts(PostsList.State(source: .tag("tca")))
      }
    }

    /// A stack screen's delegate is handled by one block for all tabs.
    @Test
    func pathDelegateOpensTagOnSameStack() async {
      var state = AppFeature.State()
      state.feedPath.append(.postDetail(PostDetail.State(post: .fixture(1))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.openTag("swift")))))) {
        $0.feedPath[id: 1] = .tagPosts(PostsList.State(source: .tag("swift")))
      }
    }

    @Test
    func reselectingActiveTabPopsToRoot() async {
      var state = AppFeature.State()
      state.feedPath.append(.postDetail(PostDetail.State(post: .fixture(1))))
      state.feedPath.append(.tagPosts(PostsList.State(source: .tag("swift"))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.tabSelected(.feed)) {
        $0.feedPath = StackState()
      }
    }

    @Test
    func switchingTabsKeepsStacks() async {
      var state = AppFeature.State()
      state.feedPath.append(.postDetail(PostDetail.State(post: .fixture(1))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.tabSelected(.settings)) {
        $0.selectedTab = .settings
      }
      await store.send(.tabSelected(.feed)) {
        $0.selectedTab = .feed
      }
    }

    /// Deleting on the detail screen updates every live screen right away, by
    /// mutating its state: lists (feed root, search results, tag screens) drop the
    /// post, other detail screens for it show a placeholder, the deleting screen is
    /// left alone.
    @Test
    func removedPostDisappearsEverywhere() async {
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: [.fixture(1), .fixture(2)])
      state.feed.nextSkip = 2
      state.search.results = [.fixture(2)]
      state.search.total = 1
      state.feedPath.append(.tagPosts(PostsList.State(source: .tag("swift"), posts: [.fixture(2), .fixture(3)])))
      var deleting = PostDetail.State(post: .fixture(2))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      state.searchPath.append(.postDetail(PostDetail.State(post: .fixture(2))))
      state.searchPath.append(.postDetail(PostDetail.State(post: .fixture(3))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 1, action: .postDetail(.delegate(.didRemove(2)))))) {
        $0.feed.posts.remove(id: 2)
        $0.feed.nextSkip = 1
        $0.search.results.remove(id: 2)
        $0.search.total = 0
        $0.feedPath[id: 0, case: \.tagPosts]?.posts.remove(id: 2)
        $0.searchPath[id: 2, case: \.postDetail]?.isRemoved = true
        $0.searchPath[id: 2, case: \.postDetail]?.post = nil
      }
    }

    /// Regression: a post was deleted while the feed's next page was in flight. The
    /// response is based on the old offset — the next offset must account for the
    /// deletion, otherwise the post on the page boundary is lost.
    @Test
    func removalDuringNextPageLoadKeepsOffset() async {
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: IdentifiedArray(uniqueElements: (1...20).map { Post.fixture($0) }))
      state.feed.loadState = .loaded
      state.feed.nextSkip = 20
      state.feed.hasMore = true
      var deleting = PostDetail.State(post: .fixture(3))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      // The response "hangs" on the clock until the test deletes the post.
      let network = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.apiClient.posts = { _, _ in
          try await network.sleep(for: .seconds(1))
          return .fixture(21...40, skip: 20, total: 60)
        }
      }

      await store.send(.feed(.nextPageLoaderAppeared)) {
        $0.feed.isLoadingNextPage = true
      }
      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.didRemove(3)))))) {
        $0.feed.posts.remove(id: 3)
        $0.feed.nextSkip = 19
        $0.feed.removedDuringLoad = [3]
      }
      await network.advance(by: .seconds(1))
      await store.receive(\.feed.pageResponse) {
        $0.feed.isLoadingNextPage = false
        $0.feed.posts.append(contentsOf: (21...40).map { Post.fixture($0) })
        $0.feed.nextSkip = 39
        $0.feed.removedDuringLoad = []
        $0.feed.hasMore = true
      }
    }

    /// Regression: a post deleted while a refresh is in flight doesn't come back with
    /// the refresh response (built before the deletion), and the next offset
    /// accounts for it.
    @Test
    func removalDuringRefreshIsNotResurrected() async {
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: [.fixture(1), .fixture(2), .fixture(3)])
      state.feed.loadState = .loaded
      state.feed.nextSkip = 3
      state.feed.hasMore = true
      var deleting = PostDetail.State(post: .fixture(2))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      let network = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.apiClient.posts = { _, _ in
          try await network.sleep(for: .seconds(1))
          return .fixture(1...3, skip: 0, total: 10)
        }
      }

      await store.send(.feed(.refreshPulled)) {
        $0.feed.isRefreshing = true
      }
      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.didRemove(2)))))) {
        $0.feed.posts.remove(id: 2)
        $0.feed.nextSkip = 2
        $0.feed.removedDuringLoad = [2]
      }
      await network.advance(by: .seconds(1))
      await store.receive(\.feed.pageResponse) {
        $0.feed.isRefreshing = false
        $0.feed.removedDuringLoad = []
      }
    }

    /// Regression: the same screen isn't pushed twice on top of itself, whichever
    /// entry point asks — a tag chip on its own tag screen, a detail's tag, a deep link.
    @Test
    func sameScreenIsNotPushedTwice() async throws {
      var state = AppFeature.State()
      state.feedPath.append(.tagPosts(PostsList.State(source: .tag("swift"))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 0, action: .tagPosts(.tagTapped("swift")))))
      await store.receive(\.feedPath)
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://tags/swift"))))
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://posts/5")))) {
        $0.feedPath[id: 1] = .postDetail(PostDetail.State(id: 5))
      }
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://posts/5"))))
      // A different tag is a different screen.
      await store.send(.feedPath(.element(id: 1, action: .postDetail(.delegate(.openTag("tca")))))) {
        $0.feedPath[id: 2] = .tagPosts(PostsList.State(source: .tag("tca")))
      }
    }
  }
}
