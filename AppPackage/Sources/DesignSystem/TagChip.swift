import SwiftUI

/// The single tag chip style. One component for the whole app — don't draw inline
/// `Capsule`s in features, or the styles will drift apart.
public struct TagChip: View {
  let title: String
  let action: (() -> Void)?

  public init(_ title: String, action: (() -> Void)? = nil) {
    self.title = title
    self.action = action
  }

  public var body: some View {
    if let action {
      Button(action: action) { label }
        // Inside a `List` row, without `.borderless` tapping any button triggers the whole row.
        .buttonStyle(.borderless)
    } else {
      label
    }
  }

  private var label: some View {
    Text("#\(title)")
      .font(.caption.weight(.medium))
      .padding(.horizontal, 10)
      .padding(.vertical, 5)
      .foregroundStyle(.tint)
      .background(.tint.opacity(0.12), in: .capsule)
      // `strokeBorder`, not `stroke`: half of a `stroke` outline gets clipped.
      .overlay(Capsule().strokeBorder(.tint.opacity(0.3), lineWidth: 1))
  }
}

#Preview {
  HStack {
    TagChip("swift")
    TagChip("tca") {}
  }
}
