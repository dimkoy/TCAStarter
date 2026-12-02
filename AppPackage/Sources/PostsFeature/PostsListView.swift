import APIClient
import ComposableArchitecture
import DesignSystem
import Foundation
import Models
import SwiftUI

public struct PostsListView: View {
  let store: StoreOf<PostsList>

  public init(store: StoreOf<PostsList>) {
    self.store = store
  }

  public var body: some View {
    content
      .navigationTitle(store.title)
      // No `.finish()`: loading isn't tied to the view's lifetime, otherwise leaving
      // the tab would cancel it mid-request.
      .task { store.send(.task) }
  }

  @ViewBuilder
  private var content: some View {
    switch store.loadState {
    case .idle, .loading:
      LoadingView()
    case let .failed(message):
      ErrorStateView(message: Text(message)) { store.send(.retryButtonTapped) }
    case .loaded:
      // Empty only when there's nothing left to load: if local deletions emptied the
      // loaded page, the list with its loader row fetches the rest.
      if store.posts.isEmpty, !store.hasMore {
        // `refreshable` only works on a scrollable container: on a bare
        // `ContentUnavailableView` the pull-to-refresh gesture never starts.
        ScrollView {
          EmptyStateView(systemImage: "tray", title: Text("No posts yet"))
            .containerRelativeFrame(.vertical)
        }
        .refreshable { await refreshPulled() }
      } else {
        list
      }
    }
  }

  private var list: some View {
    List {
      ForEach(store.posts) { post in
        PostListRow(post: post) {
          store.send(.postTapped(post.id))
        } onTagTap: {
          store.send(.tagTapped($0))
        }
      }
      if store.hasMore {
        if store.nextPageFailed {
          // The user retries a failed next-page load: auto-retrying on a persistent
          // error would turn into an endless loop of requests and toasts.
          Button("Couldn't load more. Retry") { store.send(.nextPageRetryButtonTapped) }
            .frame(maxWidth: .infinity)
            .listRowSeparator(.hidden)
        } else {
          PageLoaderRow()
            // `task(id:)`, not `onAppear`: if the loader row stays visible after a
            // load, `onAppear` never fires again and pagination stalls. The key flips
            // whenever any load ends, so a visible loader asks again.
            .task(id: store.isLoadingPage) { store.send(.nextPageLoaderAppeared) }
        }
      }
    }
    .listStyle(.plain)
    .refreshable { await refreshPulled() }
  }

  private func refreshPulled() async {
    // The view awaits the effect — the system spinner shows exactly while the request runs.
    await store.send(.refreshPulled).finish()
    // SwiftUI cancelled the refresh (e.g. the list was replaced mid-request): `finish()`
    // cancelled the effect with it, and a cancelled effect can't report back.
    if Task.isCancelled {
      store.send(.refreshCancelled)
    }
  }
}

#Preview {
  NavigationStack {
    PostsListView(
      store: Store(initialState: PostsList.State(source: .all)) {
        PostsList()
      }
    )
  }
}
