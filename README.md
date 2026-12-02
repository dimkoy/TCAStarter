# TCAStarter — a starter template for TCA apps

**English** · [Русский](README.ru.md)

A foundation for a new iOS app built with [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture).
It collects solutions worked out on a large production app: tab navigation,
delegates, toasts, networking, deep links, tests and toolchain pitfalls.

The demo content is posts from [dummyjson.com](https://dummyjson.com): a paginated
feed, search, a tag screen, a post detail with delete, and settings. It's an
example — replace it with your own features and keep the infrastructure.

**Open `TCAStarter.xcworkspace`**, not the `.xcodeproj`.

| | |
|---|---|
| iOS | 18.0+ (native Observation: `@Bindable`, no `WithPerceptionTracking`). Going down to iOS 16 — [see below](#supporting-ios-16-and-17) |
| Xcode | 27 (Swift 6, strict concurrency) |
| TCA | 1.26.2 + the `ComposableArchitecture2Deprecations` trait |
| Tests | Swift Testing + `TestStore`, 60 tests (76 runs) |

## Structure

```
TCAStarter.xcworkspace          ← open this
TCAStarter.xcodeproj            ← thin app target: entry point, assets, Info.plist
TCAStarter/TCAStarterApp.swift  ← WindowGroup { AppRootView() } and nothing else
Info.plist                      ← the `tcastarter` URL scheme (merged with the generated plist)
AppPackage/                     ← all of the app's code
  Sources/
    Models/          domain models (Codable, Equatable, Sendable)
    APIClient/       HTTP core, Endpoint, APIError, DataContainer, live/mock client
    Core/            shared infrastructure: toasts, haptics, analytics, @Shared keys
    DesignSystem/    SwiftUI components without TCA (toast, loaders, empty states, chips)
    PostsFeature/    example: paginated feed + detail with delete
    SearchFeature/   example: debounced search
    SettingsFeature/ example: settings on @Shared(.appStorage)
    AppFeature/      root: tabs, stacks, AppPath, toast channel, deep links
  Tests/AppPackageTests/
TestCases/                      ← manual/agent UI test cases
```

Module graph: `Models ← APIClient ← Core ← {features} ← AppFeature ← app`.
`DesignSystem` depends on nothing. New files are picked up automatically — no
need to touch the pbxproj.

## How it works

### Navigation (AppFeature)
- Every tab has its own `StackState<AppPath.State>`. There is one `AppPath` for
  all tabs: a screen opens the same way wherever it's opened from.
- Features **don't navigate themselves**. They send a delegate
  (`.delegate(.openPost(post))`), and `AppFeature` pushes the screen
  (`state.push`) onto the **active** tab's stack. The same screen is never pushed
  on top of itself.
- The parent changes children's state directly (`state.push`,
  `State.removePost(id:)`) instead of sending them actions. A child action is
  needed only when the child must run an effect of its own.
- Delegates of stack screens are handled by **one** "Features Delegates" block via
  `action.pathElementAction`, with no per-tab copies. A per-tab case is needed
  only when behavior depends on the stack.
- A screen closes itself via `@Dependency(\.dismiss)`.
- Tapping the active tab again pops its stack to the root.
- `state[path: tab]` is the only place that lists all stacks.

### Toasts
No feature draws its own popup. A feature sends
`.delegate(.showToast(ToastMessage))`, intermediate features forward it up, and
`AppFeature` shows the overlay. Success toasts trigger haptics (unless disabled in
settings), toasts hide themselves, and a new toast restarts the timer. The generic
error is expressed only via `ToastMessage.genericError` or `ToastMessage(apiError)`.

### Networking (APIClient)
- `@DependencyClient struct APIClient`: one method per endpoint, signatures in
  domain types. Errors are always `APIError`.
- Endpoints whose response body isn't needed (`DELETE` → `204`) go through
  `Transport.send(_:)` without decoding: an empty body isn't an error.
- Endpoints are `static func`s in `extension Endpoint` — no giant `enum Api`.
- Tokens, headers, retries and timeouts live in `Transport` (live), not in
  features or reducers.
- `decodeResponse` is a pure function, tested against fixtures.
- `APIClient.mock()` is an offline client for previews. The `-UseMockAPI` launch
  argument enables it in the app (it's in the scheme, disabled).
- For `{"data": T}` responses use `DataContainer<T>`, not a custom envelope.
- Put network data into `IdentifiedArray(fromAPI:)` and `appendPage`: duplicates
  don't crash the app.

### Deep links
`DeeplinkRoute` is a pure parser with three outcomes: a route / `.unsupported` /
`nil`. It understands `tcastarter://…`, `https://example.com/…` (host allowlist)
and the relative path `/posts/5`. A tab route switches the tab and pops its stack
to the root; a content route pushes the screen onto the current tab. To try it on
the simulator: `xcrun simctl openurl booted "tcastarter://posts/5"`.

### State shared between features
All `@Shared` keys live in `Core/SharedKeys.swift`. `.appStorage` is for small
persistent values, `.inMemory` for the session (as a state enum, not an optional).

## Starting a new app from the template

1. Copy the repository and rename the project/target in Xcode (or keep
   `TCAStarter` as the target name). Change `PRODUCT_BUNDLE_IDENTIFIER` and
   `DEVELOPMENT_TEAM`.
2. Replace the deep link scheme: `Info.plist` → `CFBundleURLSchemes` and
   `DeeplinkRoute.scheme` / `DeeplinkRoute.hosts`.
3. Point it at your backend: `APIConfiguration.production` and `ErrorBody` in
   `HTTP.swift`.
4. Remove the demo features (`PostsFeature`, `SearchFeature`, the `Post` model)
   once you have your own. The infrastructure (`AppFeature`, `Core`, `APIClient`,
   `DesignSystem`, `BaseSuite`) stays.
5. The app version is set **once** at the project level (`MARKETING_VERSION`,
   `CURRENT_PROJECT_VERSION`); targets inherit it.

### New feature checklist
1. A `Sources/XxxFeature/` module and a `.target` entry in `Package.swift` (plus a
   dependency from `AppFeature`).
2. `@Reducer public struct Xxx: Sendable` with an `@ObservableState State: Equatable`,
   an `Action` with a `@CasePathable enum Delegate`, and `public init() {}`.
3. The feature hands navigation and toasts out via delegates and closes itself via
   `dismiss`.
4. If the screen is pushed onto a stack, add a case to `AppPath`, a branch to
   `AppPathView` and delegate handling to the "Features Delegates" block.
5. Tests: `extension BaseSuite { @MainActor @Suite struct XxxTests { … } }`.
6. UI test cases: `TestCases/xxx.md`.

## Supporting iOS 16 and 17

The template targets iOS 18+. To lower the minimum version:

1. Change `.iOS(.v18)` in `AppPackage/Package.swift` and
   `IPHONEOS_DEPLOYMENT_TARGET` at the project level.
2. **iOS 16 only:** there's no Observation there, so TCA runs on the Perception
   back-port. Therefore:
   - wrap the `body` of **every** view that reads the store in
     `WithPerceptionTracking { … }`;
   - also wrap the contents of escaping closures that read the store: `ForEach`
     rows inside `List`/`LazyVStack`, a `NavigationStack`'s `destination`,
     `sheet`/`popover` content, `GeometryReader`, `ScrollViewReader`. The outer
     `WithPerceptionTracking` doesn't reach inside them, and the UI stops updating
     even though the state is correct;
   - replace `@Bindable var store` with `@Perception.Bindable var store`.

   A forgotten `WithPerceptionTracking` produces a Perception runtime warning in
   DEBUG: "Perceptible state was accessed but is not being tracked". Watch the
   console.
3. Replace APIs that don't exist on older versions (the compiler will point out
   the rest):
   - `Tab(...)` / `Tab(role: .search)` in `AppView` (iOS 18) →
     `.tabItem { … }` + `.tag(AppTab.x)`;
   - `ContentUnavailableView` in `DesignSystem` and `SearchView` (iOS 17) → your
     own `VStack` with an icon and text;
   - `.containerRelativeFrame` in `PostsListView` (iOS 17) → `GeometryReader` or
     `.frame(minHeight:)`.

4. The unit tests run on the newest iOS only, so they can't catch crashes that
   depend on the runtime version. Run the app on a simulator with your new
   minimum iOS. A known one: `await send(...)` directly inside the body of
   `withTaskGroup` in a `.run` aborts the process before iOS 18 (`send` sets
   task-local values, which the older runtime forbids inside a task group). The
   template has no such code; if you add a task group, hand its results out
   through an `AsyncStream` and call `send` outside the group.

## Tests

In Xcode: ⌘U on the `TCAStarter` scheme (`AppPackageTests` is attached to it).
From the terminal:

```bash
xcodebuild test -workspace TCAStarter.xcworkspace -scheme TCAStarter \
  -destination 'platform=iOS Simulator,name=iPhone 17' -skipMacroValidation
```

- The base suite `BaseSuite` has a `.dependencies` trait with no-op haptics and
  analytics. `apiClient` is deliberately not stubbed — every test spells out the
  network calls it expects.
- `@MainActor` goes on every suite with a `TestStore`; it isn't inherited from
  the base.
- Mutable flags in mocks use `LockIsolated`.
- Set `@Shared` values before creating the `TestStore`. Don't override
  `defaultAppStorage`: it's already isolated per test.
- Debounce/timers: `TestClock` + `advance`.
- One suite: add `-only-testing:AppPackageTests/BaseSuite/SearchTests`. Every suite
  is nested in `BaseSuite`, so the `BaseSuite/` prefix is required; without it
  xcodebuild matches no tests and still prints `** TEST SUCCEEDED **`. Add
  `-resultBundlePath out.xcresult` and check that `totalTestCount` is above zero:
  `xcrun xcresulttool get test-results summary --path out.xcresult`.
- `IssueReportingTestSupport` is linked to the tests. Without it
  `TestContext.current` does a `dlsym` under TCA's lock and tests get flaky.

## Toolchain pitfalls (Xcode 27)
- TCA < 1.26 doesn't compile (key path to a main-actor subscript), Sharing < 2.8.1
  doesn't link, IssueReporting < 2.1.1 makes tests flaky. The lower bounds are set
  in `Package.swift`.
- When updating packages Xcode may roll transitive pins back to its cache. If
  versions don't go up, set `version` + `revision` in
  `TCAStarter.xcworkspace/xcshareddata/swiftpm/Package.resolved` by hand.
- After bumping TCA, click "Trust & Enable" on the macros in Xcode once. xcodebuild
  needs `-skipMacroValidation`.
- `store.send(_:animation:)` from views is deprecated. Use
  `withAnimation { _ = store.send(...) }`. `await send(_:animation:)` inside `.run`
  is fine.
- `scope(state:action:)` → `scope(_:action:)`. For `@Presents`:
  `$store.scope(\.$alert, action: \.alert)`.

## License

[MIT](LICENSE)
