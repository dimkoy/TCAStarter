import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models
import Testing

@testable import SearchFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct SearchTests {
    @Test
    func debouncedSearch() async {
      let clock = TestClock()
      let store = TestStore(initialState: Search.State()) {
        Search()
      } withDependencies: {
        $0.continuousClock = clock
        $0.apiClient.searchPosts = { query, _, limit in
          #expect(query == "love")
          #expect(limit == Search.resultsLimit)
          return .fixture(1...2, skip: 0, total: 2)
        }
      }

      await store.send(.binding(.set(\.query, " love "))) {
        $0.query = " love "
        $0.lastSearchedQuery = "love"
        $0.isSearching = true
      }
      await clock.advance(by: Search.debounce)
      await store.receive(\.searchResponse) {
        $0.isSearching = false
        $0.results = [.fixture(1), .fixture(2)]
        $0.total = 2
      }
    }

    /// Regression: the binding rewrites the same value (losing focus, returning to
    /// the screen) — there must be no repeated request.
    @Test
    func sameQueryDoesNotSearchAgain() async {
      var state = Search.State(query: "love")
      state.lastSearchedQuery = "love"
      let store = TestStore(initialState: state) {
        Search()
      }

      await store.send(.binding(.set(\.query, "love "))) {
        $0.query = "love "
      }
    }

    /// Clearing the field before the debounce fires cancels the request and resets the results.
    @Test
    func clearingCancelsInFlightSearch() async {
      let clock = TestClock()
      var state = Search.State()
      state.results = [.fixture(9)]
      state.total = 1
      let store = TestStore(initialState: state) {
        Search()
      } withDependencies: {
        $0.continuousClock = clock
      }

      await store.send(.binding(.set(\.query, "lo"))) {
        $0.query = "lo"
        $0.lastSearchedQuery = "lo"
        $0.isSearching = true
      }
      await store.send(.binding(.set(\.query, ""))) {
        $0.query = ""
        $0.lastSearchedQuery = ""
        $0.isSearching = false
        $0.results = []
        $0.total = nil
      }
      await clock.run()
    }

    /// A response to a stale query doesn't overwrite the current query's results.
    @Test
    func staleResponseIsIgnored() async {
      var state = Search.State(query: "new")
      state.lastSearchedQuery = "new"
      state.isSearching = true
      let store = TestStore(initialState: state) {
        Search()
      }

      await store.send(.searchResponse(query: "old", .success(.fixture(1...1, skip: 0, total: 1))))
    }

    /// Regression: an error is shown as a screen with retry (not a toast over the
    /// previous query's results), and the retry actually hits the network.
    @Test
    func failureShowsErrorAndRetryWorks() async {
      var state = Search.State(query: "x")
      state.lastSearchedQuery = "x"
      state.isSearching = true
      state.results = [.fixture(9)]
      state.total = 1
      let store = TestStore(initialState: state) {
        Search()
      } withDependencies: {
        $0.apiClient.searchPosts = { _, _, _ in .fixture(1...1, skip: 0, total: 1) }
      }

      await store.send(.searchResponse(query: "x", .failure(.timeout))) {
        $0.isSearching = false
        $0.error = .genericError
        $0.lastSearchedQuery = nil
        $0.results = []
        $0.total = nil
      }
      expectNoDifference(store.state.phase, .failed(.genericError))

      await store.send(.retryButtonTapped) {
        $0.error = nil
        $0.lastSearchedQuery = "x"
        $0.isSearching = true
      }
      await store.receive(\.searchResponse) {
        $0.isSearching = false
        $0.results = [.fixture(1)]
        $0.total = 1
      }
    }

    /// Regression: after a failure, typing the same text (or the same deep link)
    /// searches again instead of hitting the no-op repeat guard.
    @Test
    func sameQueryAfterFailureSearchesAgain() async {
      let clock = TestClock()
      var state = Search.State(query: "love")
      state.error = .noInternet
      let store = TestStore(initialState: state) {
        Search()
      } withDependencies: {
        $0.continuousClock = clock
        $0.apiClient.searchPosts = { _, _, _ in .fixture(1...1, skip: 0, total: 1) }
      }

      await store.send(.binding(.set(\.query, "love"))) {
        $0.error = nil
        $0.lastSearchedQuery = "love"
        $0.isSearching = true
      }
      await clock.advance(by: Search.debounce)
      await store.receive(\.searchResponse) {
        $0.isSearching = false
        $0.results = [.fixture(1)]
        $0.total = 1
      }
    }

    /// Regression: a whitespace-only string means "no query" — the screen shows the
    /// prompt, not an endless loader.
    @Test
    func whitespaceQueryShowsPrompt() async {
      let store = TestStore(initialState: Search.State()) {
        Search()
      }

      await store.send(.binding(.set(\.query, "   "))) {
        $0.query = "   "
      }
      expectNoDifference(store.state.phase, .prompt)
    }

    @Test
    func removePostUpdatesResultsAndTotal() {
      let removedID = 1
      var state = Search.State(query: "a")
      state.results = [.fixture(removedID), .fixture(2)]
      state.total = 2

      expectDifference(state) {
        state.removePost(id: removedID)
      } changes: {
        $0.results.remove(id: removedID)
        $0.total = 1
      }
      let unchanged = state
      state.removePost(id: 42)
      expectNoDifference(state, unchanged)
    }

    @Test
    func phases() {
      var state = Search.State(query: "a")
      state.isSearching = true
      expectNoDifference(state.phase, .loading)
      state.isSearching = false
      state.total = 0
      expectNoDifference(state.phase, .empty)
      state.results = [.fixture(1)]
      state.total = 1
      expectNoDifference(state.phase, .results)
      // The previous results stay on screen while a new request is running.
      state.isSearching = true
      expectNoDifference(state.phase, .results)
    }
  }
}
