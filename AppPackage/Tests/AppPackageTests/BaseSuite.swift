import APIClient
import ComposableArchitecture
import Core
import DependenciesTestSupport
import Foundation
import Models
import Testing

/// Base suite: its traits are inherited by all nested suites.
///
/// Convention: EVERY suite is declared as
/// `extension BaseSuite { @MainActor @Suite struct XxxTests { … } }`.
/// `@MainActor` is NOT inherited from the base — put it on every suite with a `TestStore`.
///
/// This sets no-ops for infrastructure dependencies that almost every screen touches.
/// A suite that tests one of them overrides it on top.
/// `apiClient` is NOT stubbed: every test must spell out the network calls it expects.
@Suite(
  .serialized,
  .dependencies {
    $0.analytics = .noop
    $0.haptic = .noop
  }
)
struct BaseSuite {}

// MARK: - Fixtures

extension Post {
  static func fixture(_ id: Int, tags: [String] = ["swift"]) -> Self {
    Post(id: id, body: "Body \(id)", tags: tags, title: "Post \(id)")
  }
}

extension PostsPage {
  /// A page of `ids` with the given `total`.
  static func fixture(_ ids: ClosedRange<Int>, skip: Int, total: Int) -> Self {
    PostsPage(posts: ids.map { Post.fixture($0) }, skip: skip, total: total)
  }
}

/// A clock whose `sleep` returns immediately. `ImmediateClock.sleep` calls
/// `Task.megaYield()` (20 detached `.background`-priority tasks), which starve for
/// seconds on a loaded simulator. Use this clock with a plain `Store` waiting on a
/// debounce; with `TestStore` use `TestClock` and an explicit `advance`.
struct NoWaitClock: Clock {
  var now: ContinuousClock.Instant { ContinuousClock.now }
  var minimumResolution: Duration { .zero }

  func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
    try Task.checkCancellation()
    await Task.yield()
  }
}
