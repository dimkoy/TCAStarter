import ComposableArchitecture
import Foundation

/// Analytics behind a dependency: features send events, and `liveValue` decides
/// where they go (Firebase, Amplitude, console). Send error events through
/// `@Dependency` at the call site, not `liveValue` directly — otherwise tests can't override it.
@DependencyClient
public struct AnalyticsClient: Sendable {
  public var track: @Sendable (_ event: AnalyticsEvent) -> Void
}

public struct AnalyticsEvent: Equatable, Sendable {
  public var name: String
  public var parameters: [String: String]

  public init(_ name: String, _ parameters: [String: String] = [:]) {
    self.name = name
    self.parameters = parameters
  }

  public static func screen(_ name: String) -> Self {
    Self("screen_view", ["screen_name": name])
  }
}

extension AnalyticsClient: DependencyKey {
  /// Logging stub. Plug the real SDK in here.
  public static var liveValue: Self {
    Self(
      track: { event in
        #if DEBUG
          print("📊 \(event.name) \(event.parameters)")
        #endif
      }
    )
  }
  public static var testValue: Self { Self() }
  public static var noop: Self { Self(track: { _ in }) }
  public static var previewValue: Self { noop }
}

extension DependencyValues {
  public var analytics: AnalyticsClient {
    get { self[AnalyticsClient.self] }
    set { self[AnalyticsClient.self] = newValue }
  }
}
