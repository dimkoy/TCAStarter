import APIClient
import ComposableArchitecture
import Foundation
import SwiftUI

extension AppFeature {
  /// The app's single store. Static so that a `UIApplicationDelegate` (push
  /// notifications, background tasks) and App Intents can reach it.
  ///
  /// The `-UseMockAPI` launch argument swaps the network for the offline mock:
  /// handy for UI tests, screenshots and working without a backend.
  @MainActor
  public static let liveStore = Store(initialState: AppFeature.State()) {
    AppFeature()
      #if DEBUG
        ._printChanges()
      #endif
  } withDependencies: {
    if ProcessInfo.processInfo.arguments.contains("-UseMockAPI") {
      $0.apiClient = .mock()
    }
  }
}

/// Root view for the `WindowGroup`. The app target imports only `AppFeature`.
public struct AppRootView: View {
  public init() {}

  public var body: some View {
    // Under XCTest the host app doesn't render the live UI: otherwise the real store
    // with live dependencies starts alongside the tests and adds noise (network, timers).
    if isTesting {
      Color.clear
    } else {
      AppView(store: AppFeature.liveStore)
    }
  }
}
