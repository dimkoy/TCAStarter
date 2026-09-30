import ComposableArchitecture
import Core
import Foundation
import SwiftUI

public struct SettingsView: View {
  @Bindable var store: StoreOf<Settings>

  public init(store: StoreOf<Settings>) {
    self.store = store
  }

  public var body: some View {
    Form {
      Section("Appearance") {
        Picker("Theme", selection: $store.colorScheme.sending(\.colorSchemeSelected)) {
          ForEach(ColorSchemePreference.allCases, id: \.self) { scheme in
            Text(scheme.title).tag(scheme)
          }
        }
        .pickerStyle(.segmented)
        Toggle("Haptics", isOn: $store.hapticsEnabled.sending(\.hapticsToggled))
      }
      Section("Debug") {
        Button("Show test toast") { store.send(.testToastButtonTapped) }
      }
      Section {
        LabeledContent("Version", value: appVersion)
      }
    }
    .navigationTitle("Settings")
  }

  /// Pure presentation of the bundle's values — it doesn't belong in reducer state.
  private var appVersion: String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "–"
    let build = info?["CFBundleVersion"] as? String ?? "–"
    return "\(version) (\(build))"
  }
}

extension ColorSchemePreference {
  fileprivate var title: LocalizedStringKey {
    switch self {
    case .dark: "Dark"
    case .light: "Light"
    case .system: "System"
    }
  }
}

#Preview {
  NavigationStack {
    SettingsView(
      store: Store(initialState: Settings.State()) {
        Settings()
      }
    )
  }
}
