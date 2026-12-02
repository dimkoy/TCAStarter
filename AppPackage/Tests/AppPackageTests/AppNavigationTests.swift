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
      let post = Post.fixture(1)
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      }

      await store.send(.feed(.delegate(.openPost(post)))) {
        $0.feedPath[id: 0] = .postDetail(PostDetail.State(post: post))
      }
    }

    /// A delegate pushes the screen onto the ACTIVE tab's stack.
    @Test
    func pushGoesToActiveTab() async {
      let tag = "tca"
      var state = AppFeature.State()
      state.selectedTab = .search
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.search(.delegate(.openTag(tag)))) {
        $0.searchPath[id: 0] = .tagPosts(PostsList.State(source: .tag(tag)))
      }
    }

    /// A stack screen's delegate is handled by one block for all tabs.
    @Test
    func pathDelegateOpensTagOnSameStack() async {
      let tag = "swift"
      var state = AppFeature.State()
      state.feedPath.append(.postDetail(PostDetail.State(post: .fixture(1))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.openTag(tag)))))) {
        $0.feedPath[id: 1] = .tagPosts(PostsList.State(source: .tag(tag)))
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
      let removedID = 2
      let otherID = 3
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: [.fixture(otherID), .fixture(removedID)])
      state.feed.nextSkip = 2
      state.search.results = [.fixture(removedID)]
      state.search.total = 1
      state.feedPath.append(
        .tagPosts(PostsList.State(source: .tag("swift"), posts: [.fixture(removedID), .fixture(otherID)]))
      )
      var deleting = PostDetail.State(post: .fixture(removedID))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      state.searchPath.append(.postDetail(PostDetail.State(post: .fixture(removedID))))
      state.searchPath.append(.postDetail(PostDetail.State(post: .fixture(otherID))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 1, action: .postDetail(.delegate(.didRemove(removedID)))))) {
        $0.feed.posts.remove(id: removedID)
        $0.feed.nextSkip = 1
        $0.search.results.remove(id: removedID)
        $0.search.total = 0
        $0.feedPath[id: 0, case: \.tagPosts]?.posts.remove(id: removedID)
        $0.searchPath[id: 2, case: \.postDetail]?.isRemoved = true
        $0.searchPath[id: 2, case: \.postDetail]?.post = nil
      }
    }

    /// Regression: a post was deleted while the feed's next page was in flight. The
    /// response is based on the old offset — the next offset must account for the
    /// deletion, otherwise the post on the page boundary is lost.
    @Test
    func removalDuringNextPageLoadKeepsOffset() async {
      let removedID = 3
      let firstPage = 1...20
      let nextPage = 21...40
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: IdentifiedArray(uniqueElements: firstPage.map { Post.fixture($0) }))
      state.feed.loadState = .loaded
      state.feed.nextSkip = 20
      state.feed.hasMore = true
      var deleting = PostDetail.State(post: .fixture(removedID))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      // The response "hangs" on the clock until the test deletes the post.
      let network = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.apiClient.posts = { _, _ in
          try await network.sleep(for: .seconds(1))
          return .fixture(nextPage, skip: 20, total: 60)
        }
      }

      await store.send(.feed(.nextPageLoaderAppeared)) {
        $0.feed.isLoadingNextPage = true
      }
      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.didRemove(removedID)))))) {
        $0.feed.posts.remove(id: removedID)
        $0.feed.nextSkip = 19
        $0.feed.removedDuringLoad = [removedID]
      }
      await network.advance(by: .seconds(1))
      await store.receive(\.feed.pageResponse) {
        $0.feed.isLoadingNextPage = false
        $0.feed.posts.append(contentsOf: nextPage.map { Post.fixture($0) })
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
      let removedID = 2
      let page = 1...3
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: IdentifiedArray(uniqueElements: page.map { Post.fixture($0) }))
      state.feed.loadState = .loaded
      state.feed.nextSkip = 3
      state.feed.hasMore = true
      var deleting = PostDetail.State(post: .fixture(removedID))
      deleting.isDeleting = true
      state.feedPath.append(.postDetail(deleting))
      let network = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.apiClient.posts = { _, _ in
          try await network.sleep(for: .seconds(1))
          return .fixture(page, skip: 0, total: 10)
        }
      }

      await store.send(.feed(.refreshPulled)) {
        $0.feed.isRefreshing = true
      }
      await store.send(.feedPath(.element(id: 0, action: .postDetail(.delegate(.didRemove(removedID)))))) {
        $0.feed.posts.remove(id: removedID)
        $0.feed.nextSkip = 2
        $0.feed.removedDuringLoad = [removedID]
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
      let tag = "swift"
      let postID = 5
      let postURL = try #require(URL(string: "tcastarter://posts/\(postID)"))
      var state = AppFeature.State()
      state.feedPath.append(.tagPosts(PostsList.State(source: .tag(tag))))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.feedPath(.element(id: 0, action: .tagPosts(.tagTapped(tag)))))
      await store.receive(\.feedPath)
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://tags/\(tag)"))))
      await store.send(.deeplinkOpened(postURL)) {
        $0.feedPath[id: 1] = .postDetail(PostDetail.State(id: postID))
      }
      await store.send(.deeplinkOpened(postURL))
      // A different tag is a different screen.
      let otherTag = "tca"
      await store.send(.feedPath(.element(id: 1, action: .postDetail(.delegate(.openTag(otherTag)))))) {
        $0.feedPath[id: 2] = .tagPosts(PostsList.State(source: .tag(otherTag)))
      }
    }

    /// Regression: popping a stack cancels its screens' effects. While a detail
    /// screen is deleting its post the stack must stay — for a tab re-tap and for a
    /// tab deep link — otherwise the request is cancelled mid-flight and the lists
    /// never learn about the deletion. The screen closes itself when it's done.
    @Test
    func deletionInFlightSurvivesPopToRoot() async throws {
      let postID = 7
      var detail = PostDetail.State(post: .fixture(postID))
      detail.alert = .deleteConfirmation
      var state = AppFeature.State()
      state.feed = PostsList.State(source: .all, posts: [.fixture(postID)])
      state.feed.nextSkip = 1
      state.feedPath.append(.postDetail(detail))
      let network = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.apiClient.deletePost = { _ in try await network.sleep(for: .seconds(1)) }
        // The toast's auto-hide timer never fires: the test dismisses the toast itself.
        $0.continuousClock = TestClock()
      }

      await store.send(.feedPath(.element(id: 0, action: .postDetail(.alert(.presented(.confirmDeletion)))))) {
        $0.feedPath[id: 0, case: \.postDetail]?.alert = nil
        $0.feedPath[id: 0, case: \.postDetail]?.isDeleting = true
      }
      // The stack stays while the deletion is in flight.
      await store.send(.tabSelected(.feed))
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://feed"))))
      await network.advance(by: .seconds(1))
      await store.receive(\.feedPath[id: 0].postDetail.deleteResponse)
      await store.receive(\.feedPath[id: 0].postDetail.delegate.didRemove) {
        $0.feed.posts.remove(id: postID)
        $0.feed.nextSkip = 0
      }
      await store.receive(\.feedPath[id: 0].postDetail.delegate.showToast) {
        $0.toast = .success(TextState("Post deleted"))
      }
      await store.receive(\.feedPath.popFrom) {
        $0.feedPath = StackState()
      }
      await store.send(.toastDismissed) {
        $0.toast = nil
      }
    }
  }
}
