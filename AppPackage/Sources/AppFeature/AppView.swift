import ComposableArchitecture
import Core
import DesignSystem
import Foundation
import PostsFeature
import SearchFeature
import SettingsFeature
import SwiftUI

public struct AppView: View {
  @Bindable var store: StoreOf<AppFeature>
  @Shared(.colorScheme) var colorScheme

  public init(store: StoreOf<AppFeature>) {
    self.store = store
  }

  public var body: some View {
    // The binding also fires when the active tab is tapped again — the reducer
    // turns that into "pop the stack to the root".
    TabView(selection: $store.selectedTab.sending(\.tabSelected)) {
      Tab("Feed", systemImage: "newspaper", value: AppTab.feed) {
        NavigationStack(path: $store.scope(\.feedPath, action: \.feedPath)) {
          PostsListView(store: store.scope(\.feed, action: \.feed))
        } destination: { store in
          AppPathView(store: store)
        }
      }

      Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
        NavigationStack(path: $store.scope(\.settingsPath, action: \.settingsPath)) {
          SettingsView(store: store.scope(\.settings, action: \.settings))
        } destination: { store in
          AppPathView(store: store)
        }
      }

      Tab(value: AppTab.search, role: .search) {
        NavigationStack(path: $store.scope(\.searchPath, action: \.searchPath)) {
          SearchView(store: store.scope(\.search, action: \.search))
        } destination: { store in
          AppPathView(store: store)
        }
      }
    }
    .overlay(alignment: .top) {
      if let toast = store.toast {
        Button {
          store.send(.toastDismissed)
        } label: {
          ToastView(style: toast.kind.style, text: Text(toast.text))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Double-tap to dismiss")
        .transition(.move(edge: .top).combined(with: .opacity))
      }
    }
    .animation(.spring, value: store.toast)
    .preferredColorScheme(colorScheme.colorScheme)
    .onOpenURL { store.send(.deeplinkOpened($0)) }
    .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
      if let url = activity.webpageURL { store.send(.deeplinkOpened(url)) }
    }
  }
}

extension ToastMessage.Kind {
  fileprivate var style: ToastView.Style {
    switch self {
    case .error: .error
    case .info: .info
    case .success: .success
    }
  }
}

extension ColorSchemePreference {
  fileprivate var colorScheme: ColorScheme? {
    switch self {
    case .dark: .dark
    case .light: .light
    case .system: nil
    }
  }
}

#Preview {
  AppView(
    store: Store(initialState: AppFeature.State()) {
      AppFeature()
    }
  )
}
