import SwiftUI

/// Toast visuals. Knows nothing about TCA: state and auto-hide live in
/// `AppFeature`; this is rendering only.
public struct ToastView: View {
  public enum Style: Sendable {
    case error
    case info
    case success
  }

  let style: Style
  let text: Text

  public init(style: Style, text: Text) {
    self.style = style
    self.text = text
  }

  public var body: some View {
    HStack(spacing: 10) {
      Image(systemName: icon)
        .font(.body.weight(.semibold))
      text
        .font(.subheadline.weight(.medium))
        .multilineTextAlignment(.leading)
      Spacer(minLength: 0)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(tint.gradient, in: .rect(cornerRadius: 14))
    .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
    .padding(.horizontal, 16)
    .accessibilityElement(children: .combine)
  }

  private var icon: String {
    switch style {
    case .error: "exclamationmark.triangle.fill"
    case .info: "info.circle.fill"
    case .success: "checkmark.circle.fill"
    }
  }

  private var tint: Color {
    switch style {
    case .error: .red
    case .info: .blue
    case .success: .green
    }
  }
}

#Preview {
  VStack(spacing: 12) {
    ToastView(style: .success, text: Text("Post deleted"))
    ToastView(style: .error, text: Text("Something went wrong. Please try again."))
    ToastView(style: .info, text: Text("Pull to refresh"))
  }
}
