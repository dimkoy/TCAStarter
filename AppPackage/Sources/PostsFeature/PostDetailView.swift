import ComposableArchitecture
import DesignSystem
import Foundation
import Models
import SwiftUI

public struct PostDetailView: View {
  @Bindable var store: StoreOf<PostDetail>

  public init(store: StoreOf<PostDetail>) {
    self.store = store
  }

  public var body: some View {
    content
      .navigationTitle("Post")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if store.post != nil {
          ToolbarItem(placement: .topBarTrailing) {
            if store.isDeleting {
              ProgressView()
            } else {
              Button("Delete", systemImage: "trash") { store.send(.deleteButtonTapped) }
            }
          }
        }
      }
      // Leaving the screen cancels its effects: a delete in flight would lose its
      // `didRemove` and the lists would keep the deleted post. Also blocks the swipe back.
      .navigationBarBackButtonHidden(store.isDeleting)
      .alert($store.scope(\.$alert, action: \.alert))
      .task { await store.send(.task).finish() }
  }

  @ViewBuilder
  private var content: some View {
    if store.isRemoved {
      EmptyStateView(systemImage: "trash", title: Text("This post was deleted"))
    } else if let post = store.post {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          Text(post.title)
            .font(.title2.bold())
          Text(post.body)
            .font(.body)
          ScrollView(.horizontal, showsIndicators: false) {
            HStack {
              ForEach(post.tags, id: \.self) { tag in
                TagChip(tag) { store.send(.tagTapped(tag)) }
              }
            }
          }
          HStack(spacing: 20) {
            Label("\(post.reactions.likes)", systemImage: "hand.thumbsup")
            Label("\(post.reactions.dislikes)", systemImage: "hand.thumbsdown")
            Label("\(post.views)", systemImage: "eye")
          }
          .font(.subheadline)
          .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    } else if let error = store.loadError {
      ErrorStateView(message: Text(error)) { store.send(.retryButtonTapped) }
    } else {
      LoadingView()
    }
  }
}

#Preview {
  NavigationStack {
    PostDetailView(
      store: Store(initialState: PostDetail.State(id: 1)) {
        PostDetail()
      }
    )
  }
}
