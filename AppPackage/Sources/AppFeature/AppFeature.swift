import ComposableArchitecture
import Core
import Foundation
import Models
import PostsFeature
import SearchFeature
import SettingsFeature
import SwiftUI

public enum AppTab: String, CaseIterable, Hashable, Sendable {
  case feed
  case search
  case settings
}

/// App root: tabs, each with its own navigation stack, a single toast channel and
/// deep links.
///
/// How navigation works:
/// - every tab has its own `StackState<AppPath.State>`; a screen is pushed onto
///   the ACTIVE tab's stack — features don't need to know which tab they live in;
/// - features don't navigate themselves: they send a delegate action and
///   `AppFeature` decides what to push (the "Features Delegates" block — one for
///   all stacks, no per-tab copies);
/// - the parent talks to children by mutating their state directly (`push`,
///   `State.removePost(id:)`), not by sending them actions: an action round trip
///   only adds work. A child action is sent only when the child must run an
///   effect of its own;
/// - a screen closes itself via `@Dependency(\.dismiss)` inside the feature;
/// - tapping the active tab again pops its stack to the root.
@Reducer
public struct AppFeature: Sendable {
  @ObservableState
  public struct State: Equatable {
    public var feed = PostsList.State(source: .all)
    public var feedPath = StackState<AppPath.State>()
    @Shared(.hapticsEnabled) public var hapticsEnabled
    public var search = Search.State()
    public var searchPath = StackState<AppPath.State>()
    public var selectedTab: AppTab = .feed
    public var settings = Settings.State()
    public var settingsPath = StackState<AppPath.State>()
    public var toast: ToastMessage?

    public init() {}
  }

  public enum Action {
    case deeplinkOpened(URL)
    case feed(PostsList.Action)
    case feedPath(StackActionOf<AppPath>)
    case search(Search.Action)
    case searchPath(StackActionOf<AppPath>)
    case settings(Settings.Action)
    case settingsPath(StackActionOf<AppPath>)
    case tabSelected(AppTab)
    case toastDismissed
  }

  public static let toastDuration: Duration = .seconds(3)

  enum CancelID { case toastAutoHide }

  @Dependency(\.continuousClock) var clock
  @Dependency(\.haptic) var haptic

  public init() {}

  public var body: some Reducer<State, Action> {
    Scope(\.feed, action: \.feed) {
      PostsList()
    }
    Scope(\.search, action: \.search) {
      Search()
    }
    Scope(\.settings, action: \.settings) {
      Settings()
    }
    Reduce { state, action in
      switch action {
      case let .deeplinkOpened(url):
        guard let route = DeeplinkRoute(url: url) else { return .none }
        return handle(route, state: &state)

      case let .tabSelected(tab):
        guard tab != state.selectedTab else {
          state.popToRoot(tab)
          return .none
        }
        state.selectedTab = tab
        return .none

      case .toastDismissed:
        state.toast = nil
        return .cancel(id: CancelID.toastAutoHide)

      // MARK: - Features Delegates (tab roots)

      case let .feed(.delegate(delegate)), let .search(.delegate(delegate)):
        return handle(delegate, state: &state)

      case let .settings(.delegate(.showToast(toast))):
        return showToast(toast, state: &state)

      case .feed, .search, .settings:
        return .none

      // MARK: - Features Delegates (stack screens, from any tab)
      // One block for all stacks: a delegate is handled the same way whichever tab
      // the screen lives in. Add a per-tab case only if behavior depends on the stack.

      case let action:
        guard let pathAction = action.pathElementAction else { return .none }
        switch pathAction {
        case let .postDetail(.delegate(.didRemove(id))):
          removePost(id: id, state: &state)
          return .none
        case let .postDetail(.delegate(.openTag(tag))):
          return handle(.openTag(tag), state: &state)
        case let .postDetail(.delegate(.showToast(toast))):
          return showToast(toast, state: &state)
        case let .tagPosts(.delegate(delegate)):
          return handle(delegate, state: &state)
        case .postDetail, .tagPosts:
          return .none
        }
      }
    }
    .forEach(\.feedPath, action: \.feedPath)
    .forEach(\.searchPath, action: \.searchPath)
    .forEach(\.settingsPath, action: \.settingsPath)
  }

  /// The ONLY place where screen delegates turn into navigation and toasts.
  /// The feed, search, tag screen and post detail all funnel here via `PostsDelegate`.
  private func handle(_ delegate: PostsDelegate, state: inout State) -> Effect<Action> {
    switch delegate {
    case let .openPost(post):
      state.push(.post(post))
      return .none
    case let .openTag(tag):
      state.push(.tag(tag))
      return .none
    case let .showToast(toast):
      return showToast(toast, state: &state)
    }
  }

  /// Shows the toast: haptics (unless disabled in settings) and auto-hide.
  private func showToast(_ toast: ToastMessage, state: inout State) -> Effect<Action> {
    state.toast = toast
    return .run { [hapticsEnabled = state.hapticsEnabled] send in
      if hapticsEnabled {
        switch toast.kind {
        case .error: await haptic.error()
        case .success: await haptic.success()
        case .info: break
        }
      }
      try await clock.sleep(for: Self.toastDuration)
      // The view animates `toast` changes itself (`.animation(_:value:)`).
      await send(.toastDismissed)
    }
    // A new toast restarts the hide timer, so the old one can't dismiss the new one.
    .cancellable(id: CancelID.toastAutoHide, cancelInFlight: true)
  }

  /// A post was deleted on its detail screen — every live screen in every stack
  /// updates itself in place, without refetching: lists drop the row (and fix their
  /// pagination offset), other detail screens for the same post show a placeholder.
  private func removePost(id: Post.ID, state: inout State) {
    state.feed.removePost(id: id)
    state.search.removePost(id: id)
    for tab in AppTab.allCases {
      for elementID in state[path: tab].ids {
        state[path: tab][id: elementID]?.removePost(id: id)
      }
    }
  }
}

// MARK: - Helpers

extension AppFeature.State {
  /// Pushes a screen onto the ACTIVE tab's stack.
  /// The one guard against stacking the same screen twice (a tag chip on its own tag
  /// screen, a deep link to the post that's already open) — for every entry point.
  mutating func push(_ screen: AppPath.State) {
    guard self[path: selectedTab].last?.destination != screen.destination else { return }
    self[path: selectedTab].append(screen)
  }

  /// Pops a tab's stack to the root (tapping the active tab again, tab deep links).
  /// Removing a screen cancels its effects, so the stack stays while a screen in it
  /// is deleting: the request would be cancelled mid-flight and the lists would
  /// never hear `didRemove`. That screen closes itself when it's done.
  mutating func popToRoot(_ tab: AppTab) {
    guard !self[path: tab].contains(where: \.isDeleting) else { return }
    self[path: tab].removeAll()
  }

  /// A given tab's stack. The only place that lists all stacks — when adding a
  /// tab, update it here rather than in every handler.
  public subscript(path tab: AppTab) -> StackState<AppPath.State> {
    get {
      switch tab {
      case .feed: feedPath
      case .search: searchPath
      case .settings: settingsPath
      }
    }
    set {
      switch tab {
      case .feed: feedPath = newValue
      case .search: searchPath = newValue
      case .settings: settingsPath = newValue
      }
    }
  }
}

extension AppFeature.Action {
  /// The action of a stack screen from any tab (for the "Features Delegates" block).
  var pathElementAction: AppPath.Action? {
    switch self {
    case let .feedPath(.element(id: _, action: action)),
      let .searchPath(.element(id: _, action: action)),
      let .settingsPath(.element(id: _, action: action)):
      action
    default:
      nil
    }
  }
}
