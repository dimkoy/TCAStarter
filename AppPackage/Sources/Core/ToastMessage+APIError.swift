import APIClient
import ComposableArchitecture
import Foundation

extension ToastMessage {
  /// Toast for a network error. Features don't invent their own error texts — only this.
  public init(_ error: APIError) {
    switch error {
    case .noInternet:
      self = .error(.noInternet)
    case .decoding, .server, .timeout, .unknown:
      self = .genericError
    }
  }
}

extension TextState {
  /// Error text for a full-screen error state.
  public init(_ error: APIError) {
    self = error == .noInternet ? .noInternet : .genericError
  }
}
