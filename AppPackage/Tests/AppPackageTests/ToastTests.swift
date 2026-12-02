import ComposableArchitecture
import Core
import Foundation
import SettingsFeature
import Testing

@testable import AppFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct ToastTests {
    let toast = ToastMessage.success(TextState("Saved"))

    @Test
    func successToastHapticAndAutoHide() async {
      let clock = TestClock()
      let successCount = LockIsolated(0)
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      } withDependencies: {
        $0.continuousClock = clock
        $0.haptic.success = { successCount.withValue { $0 += 1 } }
      }

      await store.send(.feed(.delegate(.showToast(toast)))) {
        $0.toast = toast
      }
      await clock.advance(by: AppFeature.toastDuration)
      await store.receive(\.toastDismissed) {
        $0.toast = nil
      }
      #expect(successCount.value == 1)
    }

    /// A new toast restarts the timer: the old one doesn't hide the new one early.
    @Test
    func newToastRestartsTimer() async {
      let clock = TestClock()
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      } withDependencies: {
        $0.continuousClock = clock
      }

      await store.send(.feed(.delegate(.showToast(.info(TextState("First")))))) {
        $0.toast = .info(TextState("First"))
      }
      let almostDuration = AppFeature.toastDuration - .seconds(1)
      await clock.advance(by: almostDuration)
      await store.send(.feed(.delegate(.showToast(.error(.genericError))))) {
        $0.toast = .genericError
      }
      await clock.advance(by: almostDuration)
      // The first timer was cancelled — its duration has long passed, and the toast
      // is still on screen.
      expectNoDifference(store.state.toast, .genericError)
      await clock.advance(by: .seconds(1))
      await store.receive(\.toastDismissed) {
        $0.toast = nil
      }
    }

    @Test
    func hapticsDisabledInSettings() async {
      let state = AppFeature.State()
      // `@Shared` is set BEFORE `TestStore`; `defaultAppStorage` is left alone.
      state.$hapticsEnabled.withLock { $0 = false }
      let clock = TestClock()
      let store = TestStore(initialState: state) {
        AppFeature()
      } withDependencies: {
        $0.continuousClock = clock
        $0.haptic.success = { Issue.record("Haptics are disabled in settings") }
      }

      await store.send(.feed(.delegate(.showToast(toast)))) {
        $0.toast = toast
      }
      // Let the effect run to the end: cancelling it early (by dismissing the toast)
      // could skip the haptics branch and the test would pass even without the gate.
      await clock.advance(by: AppFeature.toastDuration)
      await store.receive(\.toastDismissed) {
        $0.toast = nil
      }
    }

    /// A toast from deep in the stack reaches the root through the delegate chain.
    @Test
    func toastFromSettingsDelegate() async {
      let clock = TestClock()
      let store = TestStore(initialState: AppFeature.State()) {
        AppFeature()
      } withDependencies: {
        $0.continuousClock = clock
      }

      await store.send(.settings(.testToastButtonTapped))
      await store.receive(\.settings.delegate.showToast) {
        $0.toast = .success(TextState("Toasts work from any depth of the app"))
      }
      await store.send(.toastDismissed) {
        $0.toast = nil
      }
    }
  }
}
