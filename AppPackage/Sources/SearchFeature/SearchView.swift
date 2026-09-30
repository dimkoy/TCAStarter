import ComposableArchitecture
import DesignSystem
import Foundation
import Models
import PostsFeature
import SwiftUI

public struct SearchView: View {
  @Bindable var store: StoreOf<Search>

  public init(store: StoreOf<Search>) {
    self.store = store
  }

  public var body: some View {
    content
      .navigationTitle("Search")
      .searchable(text: $store.query, prompt: "Search posts")
      .dismissKeyboardOnTap()
  }

  @ViewBuilder
  private var content: some View {
    switch store.phase {
    case .prompt:
      EmptyStateView(
        systemImage: "magnifyingglass",
        title: Text("Search posts"),
        message: Text("Try “love”, “history” or “magic”.")
      )
    case let .failed(message):
      ErrorStateView(message: Text(message)) { store.send(.retryButtonTapped) }
    case .loading:
      LoadingView()
    case .empty:
      ContentUnavailableView.search(text: store.trimmedQuery)
    case .results:
      List {
        ForEach(store.results) { post in
          PostListRow(post: post) {
            store.send(.postTapped(post.id))
          } onTagTap: {
            store.send(.tagTapped($0))
          }
        }
      }
      .listStyle(.plain)
      .scrollDismissesKeyboard(.interactively)
      .overlay(alignment: .top) {
        if store.isSearching {
          ProgressView().padding(.top, 8)
        }
      }
    }
  }
}

#Preview {
  NavigationStack {
    SearchView(
      store: Store(initialState: Search.State()) {
        Search()
      }
    )
  }
}
