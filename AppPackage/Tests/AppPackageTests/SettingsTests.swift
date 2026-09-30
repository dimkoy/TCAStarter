import ComposableArchitecture
import Core
import Foundation
import Testing

@testable import SettingsFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct SettingsTests {
    @Test
    func colorSchemePersistsInSharedStorage() async {
      let store = TestStore(initialState: Settings.State()) {
        Settings()
      }

      await store.send(.colorSchemeSelected(.dark)) {
        $0.$colorScheme.withLock { $0 = .dark }
      }
      // Any other holder of the key sees the new value.
      @Shared(.colorScheme) var colorScheme
      #expect(colorScheme == .dark)
    }

    @Test
    func enablingHapticsGivesFeedback() async {
      let selectionCount = LockIsolated(0)
      let state = Settings.State()
      state.$hapticsEnabled.withLock { $0 = false }
      let store = TestStore(initialState: state) {
        Settings()
      } withDependencies: {
        $0.haptic.selection = { selectionCount.withValue { $0 += 1 } }
      }

      await store.send(.hapticsToggled(true)) {
        $0.$hapticsEnabled.withLock { $0 = true }
      }
      await store.send(.hapticsToggled(false)) {
        $0.$hapticsEnabled.withLock { $0 = false }
      }
      #expect(selectionCount.value == 1)
    }
  }
}
