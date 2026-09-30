import ComposableArchitecture
import Foundation
import PostsFeature
import SearchFeature

extension AppFeature {
  /// Route → navigation.
  ///
  /// Rules:
  /// - only tab routes switch tabs; their stack is reset to the root;
  /// - content screens are pushed onto the CURRENT tab's stack — we don't pull
  ///   the user out of the context they were in;
  /// - `.unsupported` is a deliberate no-op (our link, but no screen for it).
  /// If you add modals (sheet/fullScreenCover) at the root, dismiss them here,
  /// otherwise the screen ends up in the stack UNDER the sheet.
  func handle(_ route: DeeplinkRoute, state: inout State) -> Effect<Action> {
    switch route {
    case let .post(id):
      state.push(.post(id: id))
      return .none

    case let .search(query):
      state.selectedTab = .search
      state[path: .search].removeAll()
      // Feed the query to the search reducer the same way keyboard input does —
      // debounce, cancellation and races are handled in one place.
      return .send(.search(.binding(.set(\.query, query))))

    case let .tab(tab):
      state.selectedTab = tab
      state[path: tab].removeAll()
      return .none

    case let .tag(tag):
      state.push(.tag(tag))
      return .none

    case .unsupported:
      return .none
    }
  }
}
