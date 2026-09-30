import ComposableArchitecture
import Core
import Foundation
import Models

/// Shared delegate for every post list screen (feed, tag screen, search).
/// One type means one place in `AppFeature` maps it to navigation: to change how a
/// post or tag opens, you edit one place instead of every list.
@CasePathable
public enum PostsDelegate: Sendable {
  case openPost(Post)
  case openTag(String)
  case showToast(ToastMessage)
}
