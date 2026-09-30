import ComposableArchitecture
import Foundation
import UIKit

/// Haptics go only through this dependency — no `UIFeedbackGenerator` directly in
/// reducers/effects. In tests it's a no-op (set in `BaseSuite`); a haptics suite
/// overrides the methods with a counter. The simulator doesn't play haptics.
@DependencyClient
public struct HapticClient: Sendable {
  public var error: @Sendable () async -> Void
  public var selection: @Sendable () async -> Void
  public var success: @Sendable () async -> Void
}

extension HapticClient: DependencyKey {
  public static var liveValue: Self {
    Self(
      error: { await MainActor.run { UINotificationFeedbackGenerator().notificationOccurred(.error) } },
      selection: { await MainActor.run { UISelectionFeedbackGenerator().selectionChanged() } },
      success: { await MainActor.run { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    )
  }
  public static var testValue: Self { Self() }
  public static var noop: Self { Self(error: {}, selection: {}, success: {}) }
  public static var previewValue: Self { noop }
}

extension DependencyValues {
  public var haptic: HapticClient {
    get { self[HapticClient.self] }
    set { self[HapticClient.self] = newValue }
  }
}
