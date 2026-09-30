import ComposableArchitecture
import Foundation

/// A message for the app's single toast channel.
///
/// Rule: no feature draws its own toast/popup. A feature sends
/// `.delegate(.showToast(...))`, intermediate features forward the delegate up
/// as is, and `AppFeature` shows the overlay (with haptics on success and auto-hide).
/// `TextState` is `Sendable` and `Equatable`, so unlike `LocalizedStringKey` it
/// travels through `.run` effects and `TestStore` without trouble.
public struct ToastMessage: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    case error
    case info
    case success
  }

  public var kind: Kind
  public var text: TextState

  public init(_ kind: Kind, _ text: TextState) {
    self.kind = kind
    self.text = text
  }

  public static func error(_ text: TextState) -> Self { Self(.error, text) }
  public static func info(_ text: TextState) -> Self { Self(.info, text) }
  public static func success(_ text: TextState) -> Self { Self(.success, text) }

  /// The one and only "something went wrong". Don't add variations.
  public static let genericError = Self.error(.genericError)
}

extension TextState {
  /// The canonical generic error text — one for the whole app.
  public static let genericError = TextState("Something went wrong. Please try again.")
  public static let noInternet = TextState("No internet connection.")
}
