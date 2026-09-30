//
//  TCAStarterApp.swift
//  TCAStarter
//
//  Created by Dima on 23/10/25.
//

import AppFeature
import SwiftUI

/// The app target is a thin shell: all the code lives in `AppPackage`.
/// Only what must be in the app target goes here (assets, entitlements,
/// `UIApplicationDelegateAdaptor` for push notifications).
@main
struct TCAStarterApp: App {
  var body: some Scene {
    WindowGroup {
      AppRootView()
    }
  }
}
