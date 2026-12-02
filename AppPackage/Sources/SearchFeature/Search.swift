import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models
import PostsFeature

/// Debounced search.
///
/// Patterns on display:
/// - the text field goes through `BindingReducer` and `case .binding(\.query)`,
///   no `queryChanged(String)` wrappers;
/// - `lastSearchedQuery` suppresses no-op repeats: the binding rewrites the same
///   value (losing focus, returning to the screen) — no repeated request. It's
///   reset after a failure, otherwise the same query could never be retried;
/// - debounce on `continuousClock` + `cancellable(cancelInFlight:)`: responses to
///   stale queries never reach the state;
/// - `State.phase`, not the view, decides what to show: screen logic is tested
///   without UI.
@Reducer
public struct Search: Sendable {
  @ObservableState
  public struct State: Equatable {
    public var error: TextState?
    public var isSearching = false
    public var lastSearchedQuery: String?
    public var query = ""
    public var results: IdentifiedArrayOf<Post> = []
    /// `nil` until the current query gets a response: "nothing found" is shown only
    /// after a real response, not while the user is typing.
    public var total: Int?

    public init(query: String = "") {
      self.query = query
    }

    /// The query exactly as it is sent to the server.
    public var trimmedQuery: String {
      query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public enum Phase: Equatable {
      case empty
      case failed(TextState)
      case loading
      case prompt
      case results
    }

    /// What the screen shows. Decided from the same trimmed query the search uses:
    /// otherwise a whitespace-only string ("no query" for the reducer) would leave
    /// the screen stuck on the loader forever.
    public var phase: Phase {
      if trimmedQuery.isEmpty { return .prompt }
      if let error { return .failed(error) }
      if !results.isEmpty { return .results }
      if isSearching || total == nil { return .loading }
      return .empty
    }

    /// A post was deleted elsewhere: drop it from the results in place.
    public mutating func removePost(id: Post.ID) {
      guard results.remove(id: id) != nil else { return }
      total = total.map { max(0, $0 - 1) }
    }
  }

  public enum Action: BindableAction {
    case binding(BindingAction<State>)
    case delegate(PostsDelegate)
    case postTapped(Post.ID)
    case retryButtonTapped
    case searchResponse(query: String, Result<PostsPage, APIError>)
    case tagTapped(String)
  }

  public static let debounce: Duration = .milliseconds(400)
  public static let resultsLimit = 50

  enum CancelID { case search }

  @Dependency(\.apiClient) var apiClient
  @Dependency(\.continuousClock) var clock

  public init() {}

  public var body: some Reducer<State, Action> {
    BindingReducer()
    Reduce { state, action in
      switch action {
      case .binding(\.query):
        let query = state.trimmedQuery
        guard query != (state.lastSearchedQuery ?? "") else { return .none }
        state.lastSearchedQuery = query
        state.error = nil
        guard !query.isEmpty else {
          state.isSearching = false
          state.results = []
          state.total = nil
          return .cancel(id: CancelID.search)
        }
        return search(query, state: &state, debounce: true)

      case .binding, .delegate:
        return .none

      case let .postTapped(id):
        guard let post = state.results[id: id] else { return .none }
        return .send(.delegate(.openPost(post)))

      case .retryButtonTapped:
        let query = state.trimmedQuery
        guard !query.isEmpty else { return .none }
        state.lastSearchedQuery = query
        state.error = nil
        return search(query, state: &state, debounce: false)

      case let .searchResponse(query, result):
        // Race guard: ignore responses to a query that is no longer current.
        guard query == state.lastSearchedQuery else { return .none }
        state.isSearching = false
        switch result {
        case let .success(page):
          state.results = IdentifiedArray(fromAPI: page.posts)
          state.total = page.total
        case let .failure(error):
          // Show the error as a screen with retry, not a toast over the previous
          // query's results. Reset `lastSearchedQuery`, otherwise typing the same
          // text (or the same deep link) hits the no-op repeat guard.
          state.error = TextState(error)
          state.lastSearchedQuery = nil
          state.results = []
          state.total = nil
        }
        return .none

      case let .tagTapped(tag):
        return .send(.delegate(.openTag(tag)))
      }
    }
  }

  private func search(_ query: String, state: inout State, debounce: Bool) -> Effect<Action> {
    state.isSearching = true
    return .run { send in
      if debounce {
        try await clock.sleep(for: Self.debounce)
      }
      let result = await Result {
        try await apiClient.searchPosts(query: query, skip: 0, limit: Self.resultsLimit)
      }
      await send(.searchResponse(query: query, result.mapError(APIError.init)))
    }
    .cancellable(id: CancelID.search, cancelInFlight: true)
  }
}
