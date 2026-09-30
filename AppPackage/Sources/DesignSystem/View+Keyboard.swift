import SwiftUI
import UIKit

extension View {
  /// Hides the keyboard when tapping empty space. On screens with input fields use
  /// it together with `.scrollDismissesKeyboard(.interactively)` on the scroll view.
  public func dismissKeyboardOnTap() -> some View {
    simultaneousGesture(
      TapGesture().onEnded {
        UIApplication.shared.sendAction(
          #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
        )
      }
    )
  }
}
