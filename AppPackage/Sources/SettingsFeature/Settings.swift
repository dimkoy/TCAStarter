import ComposableArchitecture
import Core
import Foundation

/// Settings: an example of `@Shared(.appStorage)` using keys from `Core/SharedKeys`.
/// Values survive relaunches and are instantly visible to everyone holding the
/// same key (e.g. `AppView` applies the color scheme).
@Reducer
public struct Settings: Sendable {
  @ObservableState
  public struct State: Equatable {
    @Shared(.colorScheme) public var colorScheme
    @Shared(.hapticsEnabled) public var hapticsEnabled

    public init() {}
  }

  public enum Action {
    case colorSchemeSelected(ColorSchemePreference)
    case delegate(Delegate)
    case hapticsToggled(Bool)
    case testToastButtonTapped

    @CasePathable
    public enum Delegate {
      case showToast(ToastMessage)
    }
  }

  @Dependency(\.haptic) var haptic

  public init() {}

  public var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case let .colorSchemeSelected(scheme):
        state.$colorScheme.withLock { $0 = scheme }
        return .none

      case .delegate:
        return .none

      case let .hapticsToggled(isOn):
        state.$hapticsEnabled.withLock { $0 = isOn }
        guard isOn else { return .none }
        return .run { _ in await haptic.selection() }

      case .testToastButtonTapped:
        return .send(.delegate(.showToast(.success(TextState("Toasts work from any depth of the app")))))
      }
    }
  }
}
