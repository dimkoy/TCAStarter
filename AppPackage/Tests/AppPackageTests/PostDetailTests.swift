import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models
import Testing

@testable import PostsFeature

extension BaseSuite {
  @MainActor
  @Suite
  struct PostDetailTests {
    let postID = 7

    /// Deletion: request → response → `didRemove` delegate → toast → dismiss,
    /// strictly in order.
    @Test
    func deleteFlow() async {
      let deletedIDs = LockIsolated<[Post.ID]>([])
      let events = LockIsolated<[AnalyticsEvent]>([])
      let isDismissed = LockIsolated(false)
      let store = TestStore(initialState: PostDetail.State(post: .fixture(postID))) {
        PostDetail()
      } withDependencies: {
        $0.analytics.track = { event in events.withValue { $0.append(event) } }
        $0.apiClient.deletePost = { id in deletedIDs.withValue { $0.append(id) } }
        $0.dismiss = DismissEffect { isDismissed.setValue(true) }
      }

      await store.send(.deleteButtonTapped) {
        $0.alert = AlertState {
          TextState("Delete this post?")
        } actions: {
          ButtonState(role: .destructive, action: .confirmDeletion) { TextState("Delete") }
          ButtonState(role: .cancel) { TextState("Cancel") }
        } message: {
          TextState("This action cannot be undone.")
        }
      }
      await store.send(.alert(.presented(.confirmDeletion))) {
        $0.alert = nil
        $0.isDeleting = true
      }
      await store.receive(\.deleteResponse)
      await store.receive(\.delegate.didRemove, postID)
      await store.receive(\.delegate.showToast, .success(TextState("Post deleted")))
      await store.finish()

      expectNoDifference(deletedIDs.value, [postID])
      expectNoDifference(events.value, [.postDeleted(id: postID)])
      #expect(isDismissed.value)
    }

    /// Regression guard: when deletion fails the screen doesn't close, and
    /// `isDeleting` is reset (otherwise the spinner stays forever).
    @Test
    func deleteFailureResetsFlag() async {
      var state = PostDetail.State(post: .fixture(postID))
      state.alert = .deleteConfirmation
      let store = TestStore(initialState: state) {
        PostDetail()
      } withDependencies: {
        $0.apiClient.deletePost = { _ in throw APIError.server(status: 500, message: nil) }
        $0.dismiss = DismissEffect { Issue.record("The screen must not close on failure") }
      }

      await store.send(.alert(.presented(.confirmDeletion))) {
        $0.alert = nil
        $0.isDeleting = true
      }
      await store.receive(\.deleteResponse) {
        $0.isDeleting = false
      }
      await store.receive(\.delegate.showToast, .genericError)
    }

    @Test
    func openByIDLoadsPost() async {
      let store = TestStore(initialState: PostDetail.State(id: postID)) {
        PostDetail()
      } withDependencies: {
        $0.apiClient.post = { .fixture($0) }
      }

      await store.send(.task)
      await store.receive(\.postResponse) {
        $0.post = .fixture(postID)
      }
    }

    @Test
    func openByIDNotFound() async {
      let store = TestStore(initialState: PostDetail.State(id: postID)) {
        PostDetail()
      } withDependencies: {
        $0.apiClient.post = { _ in throw APIError.server(status: 404, message: "not found") }
      }

      await store.send(.task)
      await store.receive(\.postResponse) {
        $0.loadError = TextState("This post no longer exists.")
      }
    }

    /// Regression: the same post was deleted in another stack — the detail screen
    /// shows a placeholder, hides the delete button and stops loading the post.
    @Test
    func removedElsewhereShowsPlaceholder() async {
      var state = PostDetail.State(post: .fixture(postID))
      await expectDifference(state) {
        state.removePost(id: postID)
      } changes: {
        $0.isRemoved = true
        $0.post = nil
      }
      // A different post — no-op.
      let unchanged = state
      state.removePost(id: postID + 1)
      expectNoDifference(state, unchanged)

      let store = TestStore(initialState: state) {
        PostDetail()
      }
      await store.send(.task)
      await store.send(.retryButtonTapped)
    }

    /// The deleting screen closes itself — it ignores the removal of its own post,
    /// otherwise it would flash the placeholder during the pop animation.
    @Test
    func deletingScreenIgnoresRemoval() {
      var state = PostDetail.State(post: .fixture(postID))
      state.isDeleting = true
      let unchanged = state
      state.removePost(id: postID)
      expectNoDifference(state, unchanged)
    }

    /// Regression: "Try again" during loading cancels the previous request instead of
    /// racing a second one. Without `cancelInFlight` the first effect would keep
    /// hanging and `TestStore` would fail on an unfinished effect.
    @Test
    func retryCancelsInFlightFetch() async {
      let calls = LockIsolated(0)
      let store = TestStore(initialState: PostDetail.State(id: postID)) {
        PostDetail()
      } withDependencies: {
        $0.apiClient.post = { id in
          let call = calls.withValue { $0 += 1; return $0 }
          if call == 1 { try await Task.never() }
          return .fixture(id)
        }
      }

      await store.send(.task)
      await store.send(.retryButtonTapped)
      await store.receive(\.postResponse) {
        $0.post = .fixture(postID)
      }
      #expect(calls.value == 2)
    }

    /// The post is already on screen (it came from a list) — a failed refresh doesn't hide it.
    @Test
    func refreshFailureKeepsShownPost() async {
      let store = TestStore(initialState: PostDetail.State(post: .fixture(postID))) {
        PostDetail()
      } withDependencies: {
        $0.apiClient.post = { _ in throw URLError(.timedOut) }
      }

      await store.send(.task)
      await store.receive(\.postResponse)
    }
  }
}
