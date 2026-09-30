import SwiftUI

/// Full-screen loader for the first load. For loading more pages use
/// `PageLoaderRow` inside the list, not this view.
public struct LoadingView: View {
  public init() {}

  public var body: some View {
    ProgressView()
      .controlSize(.large)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// Loader row at the end of a paginated list.
public struct PageLoaderRow: View {
  public init() {}

  public var body: some View {
    ProgressView()
      .frame(maxWidth: .infinity)
      .listRowSeparator(.hidden)
  }
}

/// Load error with a retry button.
public struct ErrorStateView: View {
  let message: Text
  let retry: () -> Void

  public init(message: Text, retry: @escaping () -> Void) {
    self.message = message
    self.retry = retry
  }

  public var body: some View {
    ContentUnavailableView {
      Label("Couldn't load", systemImage: "wifi.exclamationmark")
    } description: {
      message
    } actions: {
      Button("Try again", action: retry)
        .buttonStyle(.borderedProminent)
    }
  }
}

/// Empty state for a list / search.
public struct EmptyStateView: View {
  let systemImage: String
  let title: Text
  let message: Text?

  public init(systemImage: String, title: Text, message: Text? = nil) {
    self.systemImage = systemImage
    self.title = title
    self.message = message
  }

  public var body: some View {
    ContentUnavailableView {
      Label { title } icon: { Image(systemName: systemImage) }
    } description: {
      if let message { message }
    }
  }
}

#Preview("Loading") { LoadingView() }
#Preview("Error") { ErrorStateView(message: Text("No internet connection."), retry: {}) }
#Preview("Empty") { EmptyStateView(systemImage: "tray", title: Text("Nothing here yet")) }
