import APIClient
import ComposableArchitecture
import Core
import Foundation
import Models

/// Post detail screen.
///
/// Patterns on display:
/// - the screen closes itself via `@Dependency(\.dismiss)` — the parent doesn't
///   need `dismissSelf` delegates or per-stack `navPop`;
/// - the delegate is sent from the delete RESPONSE, and "notify → toast → close"
///   runs sequentially in ONE `.run`: the request is guaranteed to finish before
///   the screen goes away;
/// - deletion is reported via the `didRemove` delegate; lists update themselves in
///   place without refetching;
/// - confirmation is an `AlertState` in `@Presents`, testable like any other state.
@Reducer
public struct PostDetail: Sendable {
  @ObservableState
  public struct State: Equatable {
    @Presents public var alert: AlertState<Action.Alert>?
    public let id: Post.ID
    public var isDeleting = false
    /// The post was deleted from another screen (e.g. the same detail screen in
    /// another tab's stack). The screen stays in the stack — we must not yank it out
    /// of a background tab — but shows a placeholder and ignores post responses.
    public var isRemoved = false
    public var loadError: TextState?
    public var post: Post?

    /// Opened from a list: the post is already here, show it right away and refresh quietly.
    public init(post: Post) {
      self.id = post.id
      self.post = post
    }

    /// Opened by id (deep link): show a loader first.
    public init(id: Post.ID) {
      self.id = id
    }

    /// The post was deleted elsewhere: show the placeholder in place. The deleting
    /// screen itself is left alone — it closes itself, and the placeholder would
    /// flash during the pop animation.
    public mutating func removePost(id: Post.ID) {
      guard id == self.id, !isDeleting, !isRemoved else { return }
      isRemoved = true
      alert = nil
      post = nil
      loadError = nil
    }
  }

  public enum Action {
    case alert(PresentationAction<Alert>)
    case deleteButtonTapped
    case deleteResponse(Result<Void, APIError>)
    case delegate(Delegate)
    case postResponse(Result<Post, APIError>)
    case retryButtonTapped
    case tagTapped(String)
    case task

    public enum Alert: Equatable {
      case confirmDeletion
    }

    @CasePathable
    public enum Delegate {
      case didRemove(Post.ID)
      case openTag(String)
      case showToast(ToastMessage)
    }
  }

  enum CancelID { case fetch }

  @Dependency(\.analytics) var analytics
  @Dependency(\.apiClient) var apiClient
  @Dependency(\.dismiss) var dismiss

  public init() {}

  public var body: some Reducer<State, Action> {
    Reduce { state, action in
      switch action {
      case .alert(.presented(.confirmDeletion)):
        state.isDeleting = true
        return .run { [id = state.id] send in
          await send(.deleteResponse(Result { try await apiClient.deletePost(id: id) }.mapError(APIError.init)))
        }

      case .alert:
        return .none

      case .deleteButtonTapped:
        state.alert = .deleteConfirmation
        return .none

      case .deleteResponse(.success):
        // `isDeleting` stays set: the screen is on its way out, and the flag keeps
        // the parent from popping it before the lists hear about the deletion.
        return .run { [id = state.id] send in
          analytics.track(.postDeleted(id: id))
          await send(.delegate(.didRemove(id)))
          await send(.delegate(.showToast(.success(TextState("Post deleted")))))
          await dismiss()
        }

      case let .deleteResponse(.failure(error)):
        // The flag is reset on this path too, otherwise the button gets stuck.
        state.isDeleting = false
        return .send(.delegate(.showToast(ToastMessage(error))))

      case .delegate:
        return .none

      case let .postResponse(.success(post)):
        guard !state.isRemoved else { return .none }
        state.loadError = nil
        state.post = post
        return .none

      case let .postResponse(.failure(error)):
        // The post is already on screen (it came from a list) — a failed refresh is
        // no reason to hide it.
        guard state.post == nil, !state.isRemoved else { return .none }
        state.loadError = error.isNotFound ? TextState("This post no longer exists.") : TextState(error)
        return .none

      case .retryButtonTapped:
        guard !state.isRemoved else { return .none }
        state.loadError = nil
        return fetch(id: state.id)

      case let .tagTapped(tag):
        return .send(.delegate(.openTag(tag)))

      case .task:
        guard !state.isRemoved else { return .none }
        return fetch(id: state.id)
      }
    }
    .ifLet(\.$alert, action: \.alert)
  }

  private func fetch(id: Post.ID) -> Effect<Action> {
    .run { send in
      await send(.postResponse(Result { try await apiClient.post(id: id) }.mapError(APIError.init)))
    }
    // Re-showing the screen and "Try again" must not race two requests: the
    // responses would arrive in arbitrary order.
    .cancellable(id: CancelID.fetch, cancelInFlight: true)
  }
}

extension AlertState<PostDetail.Action.Alert> {
  static var deleteConfirmation: Self {
    Self {
      TextState("Delete this post?")
    } actions: {
      ButtonState(role: .destructive, action: .confirmDeletion) {
        TextState("Delete")
      }
      ButtonState(role: .cancel) {
        TextState("Cancel")
      }
    } message: {
      TextState("This action cannot be undone.")
    }
  }
}

extension AnalyticsEvent {
  /// Feature events live next to the feature, not in a global list.
  static func postDeleted(id: Post.ID) -> Self {
    Self("post_deleted", ["post_id": "\(id)"])
  }
}
