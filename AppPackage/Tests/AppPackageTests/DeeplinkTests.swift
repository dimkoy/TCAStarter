import APIClient
import ComposableArchitecture
import Foundation
import Models
import PostsFeature
import SearchFeature
import Testing

@testable import AppFeature

extension BaseSuite {
  /// URL parsing is pure code, tested with a table and no `Store`.
  @Suite
  struct DeeplinkRouteTests {
    @Test(arguments: [
      // custom scheme
      ("tcastarter://posts/5", DeeplinkRoute.post(id: 5)),
      ("tcastarter://posts/12-some-title-slug", .post(id: 12)),
      ("tcastarter://tags/SwiftUI", .tag("swiftui")),
      ("tcastarter://search?q=love", .search(query: "love")),
      ("tcastarter://search", .tab(.search)),
      ("tcastarter://settings", .tab(.settings)),
      ("tcastarter://feed", .tab(.feed)),
      ("tcastarter://", .tab(.feed)),
      // universal links
      ("https://example.com/posts/7", .post(id: 7)),
      ("https://www.example.com/tags/tca", .tag("tca")),
      // relative path (how links arrive from the backend / in pushes)
      ("/posts/3", .post(id: 3)),
      // ours, but there is no screen
      ("tcastarter://profile/1", .unsupported),
      ("tcastarter://posts/abc", .unsupported),
      ("tcastarter://posts/2026-grow-awards/extra", .unsupported),
      ("https://example.com/about", .unsupported),
    ])
    func parses(url: String, expected: DeeplinkRoute) throws {
      let url = try #require(URL(string: url))
      expectNoDifference(DeeplinkRoute(url: url), expected)
    }

    @Test(arguments: [
      "https://evil.com/posts/5",
      "mailto:someone@example.com",
      "otherapp://posts/5",
    ])
    func rejectsForeign(url: String) throws {
      let url = try #require(URL(string: url))
      #expect(DeeplinkRoute(url: url) == nil)
    }
  }

  @MainActor
  @Suite
  struct DeeplinkHandlingTests {
    /// A content deep link opens on the CURRENT tab's stack.
    @Test
    func postOpensOnCurrentTab() async throws {
      let postID = 5
      var state = AppFeature.State()
      state.selectedTab = .settings
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://posts/\(postID)")))) {
        $0.settingsPath[id: 0] = .postDetail(PostDetail.State(id: postID))
      }
    }

    /// A tab deep link switches the tab and pops its stack to the root.
    @Test
    func tabRouteSelectsTabAndPopsToRoot() async throws {
      var state = AppFeature.State()
      state.settingsPath.append(.postDetail(PostDetail.State(id: 1)))
      let store = TestStore(initialState: state) {
        AppFeature()
      }

      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://settings")))) {
        $0.selectedTab = .settings
        $0.settingsPath = StackState()
      }
    }

    /// A search deep link reaches the search reducer the same way keyboard input
    /// does (debounce → request → results).
    @Test
    func searchRouteRunsSearch() async throws {
      let query = "love"
      let clock = TestClock()
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      } withDependencies: {
        $0.continuousClock = clock
        $0.apiClient.searchPosts = { searched, _, _ in
          #expect(searched == query)
          return .fixture(1...1, skip: 0, total: 1)
        }
      }

      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://search?q=\(query)")))) {
        $0.selectedTab = .search
      }
      await store.receive(\.search.binding) {
        $0.search.query = query
        $0.search.lastSearchedQuery = query
        $0.search.isSearching = true
      }
      await clock.advance(by: Search.debounce)
      await store.receive(\.search.searchResponse) {
        $0.search.isSearching = false
        $0.search.results = [.fixture(1)]
        $0.search.total = 1
      }
    }

    @Test
    func foreignAndUnsupportedAreNoops() async throws {
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      }

      await store.send(.deeplinkOpened(try #require(URL(string: "https://evil.com/posts/1"))))
      await store.send(.deeplinkOpened(try #require(URL(string: "tcastarter://profile/1"))))
    }
  }
}
