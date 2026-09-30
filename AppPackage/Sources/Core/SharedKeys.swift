import Foundation
import Sharing

/// All of the app's `@Shared` keys in one place, so `appStorage` string keys don't
/// spread across features.
///
/// A split worth keeping from day one:
/// - `.appStorage` — small PERSISTENT values (settings, the user id);
/// - `.inMemory` — ephemeral session state (the current user's full profile, etc.),
///   modeled as a state enum (`.none / .loading / .loaded(User)`) rather than an
///   optional, and always checked with `guard case .loaded`.
///
/// In tests `defaultAppStorage` is already isolated per test — do NOT override it;
/// set the values you need via `$value.withLock` BEFORE creating the `TestStore`.
extension SharedKey where Self == AppStorageKey<ColorSchemePreference>.Default {
  public static var colorScheme: Self {
    Self[.appStorage("colorScheme"), default: .system]
  }
}

extension SharedKey where Self == AppStorageKey<Bool>.Default {
  public static var hapticsEnabled: Self {
    Self[.appStorage("hapticsEnabled"), default: true]
  }
}

public enum ColorSchemePreference: String, CaseIterable, Codable, Sendable {
  case dark
  case light
  case system
}
