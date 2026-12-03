# CLAUDE.md — rules for working in this repository

A TCA app template. The architecture is described in `README.md`; this file holds
the **rules**. Every rule comes from a real bug.

## Before any work with the code
- Load the Point-Free skills first (The Point-Free Way): the meta-skill `pfw-pfw`,
  then the relevant ones — `pfw-composable-architecture`, `pfw-testing`,
  `pfw-dependencies`, `pfw-custom-dump`, `pfw-sharing` and others as the task
  needs. This applies to reading, editing, testing and reviewing: without the
  skills you get outdated TCA (`WithViewStore`, `.concatenate`, hand-written
  mocks). The skills come with a Point-Free subscription; if you don't have them,
  follow the rules below and the existing code.

## Build and tests
- Open and build `TCAStarter.xcworkspace`, scheme `TCAStarter`. The code lives in
  `AppPackage/` (a local SPM package). Files are added without editing pbxproj.
- Tests: `xcodebuild test -workspace TCAStarter.xcworkspace -scheme TCAStarter -destination 'platform=iOS Simulator,name=iPhone 17' -skipMacroValidation -resultBundlePath <out>.xcresult`.
- One suite: add `-only-testing:AppPackageTests/BaseSuite/SearchTests`. All suites
  are nested in `BaseSuite`, so the `BaseSuite/` prefix is required. One test:
  `'-only-testing:AppPackageTests/BaseSuite/SearchTests/debouncedSearch()'` — with
  the parentheses.
- Without the prefix or the parentheses xcodebuild finds no tests and still prints
  `** TEST SUCCEEDED **`. So after **every** run, check
  `xcrun xcresulttool get test-results summary --path <out>.xcresult` and make
  sure `totalTestCount` is greater than zero.
- SourceKit "No such module" errors are noise. Trust only the build.
- Don't run xcodebuild in parallel with another xcodebuild or an Xcode build on the
  same DerivedData.

## TCA: reducers and effects
- Action names describe what the user did or what came back:
  `deleteButtonTapped`, `pageResponse`. Don't make `Action` `Equatable`. An effect
  response is `xxxResponse(Result<_, APIError>)` (`deleteResponse`, `postResponse`),
  not `TaskResult` and not separate `xxxFailed` cases.
- A public reducer: `@Reducer public struct X: Sendable` with
  `public init() {}` and `public var body: some Reducer<State, Action>`. Mark
  `Delegate` with `@CasePathable`, otherwise `receive(\.delegate.x)` doesn't work.
- Use the TCA 2.0-ready API: `Scope(\.child, action: \.child)`, `store.scope(\.child, action:)`,
  `$store.scope(\.$alert, action: \.alert)`. In views write
  `withAnimation { _ = store.send(...) }` instead of `store.send(_:animation:)`.
- If a reducer sets a flag (`isLoading`, `isDeleting`), **every** exit path of the
  `.run` (success, error, early return) must send an action that clears it.
- A cancelled effect can't send anything. `await store.send(...).finish()` in a
  view (`.refreshable`) cancels the effect when the task is cancelled, so the view
  reports the cancellation itself (`refreshCancelled`) and the reducer clears the
  flag.
- If order matters ("delegate → toast → dismiss"), do everything sequentially in
  **one** `.run`. `.merge` doesn't guarantee order, and a parent that nils out a
  child's state cancels the child's effect. A delegate that leads to the screen
  being closed is sent only from the response to the request.
- A screen closes itself through `@Dependency(\.dismiss)`. Don't add `dismissSelf`
  delegates or per-stack `navPop` actions to the parent.
- For form fields use `BindingReducer` and `case .binding(\.field)`; wrappers like
  `fieldChanged(String)` aren't needed. Suppress no-op binding writes with a
  shadow field (`lastSearchedQuery`). On error **reset** the shadow field,
  otherwise the same query can never be retried.
- What the screen shows (loader / empty / error / data) is decided by a computed
  state property (`State.phase`), not by an `if` chain in the view. The decision
  uses the same data as the reducer (for example, the trimmed query), otherwise
  the view and the reducer drift apart.
- Show the error of a repeatable operation (loading the next page, search) with a
  retry button. Auto-retry on a persistent error turns into a request carousel.
- An effect that can be started again (`.task` on every appearance, "Try again")
  must be `.cancellable(id:, cancelInFlight: true)`, otherwise responses arrive in
  arbitrary order.
- Guard a repeated start of an effect with a state flag. Use separate `CancelID`s
  for separate processes (polling, refresh, pagination).
- Polling: compare the new data with the old before writing to
  `@ObservableState`. If nothing changed, don't write: every write re-renders the
  screen.
- A long-running effect tied to a screen (polling):
  `.task { await store.send(.task).finish() }`. `onDisappear` is unreliable on pop.
- Keep timeouts in the client, not in the reducer: the test `ImmediateClock` wins
  the race instantly.
- Don't use `@MainActor` APIs in a reducer (Swift 6). Hide everything that needs
  the main actor behind a `@DependencyClient`.
- When calling a `@DependencyClient` method, write the argument labels
  (`apiClient.post(id:)`), even if the type declares `_`.

## Navigation and delegates
- A feature only sends delegates outward: open a screen, show a toast, report a
  deletion. `AppFeature` decides what to do with them.
- A new screen in a stack: a case in `AppPath`, a branch in `AppPathView`, delegate
  handling in the "Features Delegates" block of `AppFeature` (through
  `pathElementAction`). Copies of one handler per tab are not allowed.
- `state.push(_:)` always puts the screen on the **active** tab's stack. Do a
  "switch tab → push" chain as a synchronous state mutation in one case.
- A parent talks to its children by mutating their state directly (`state.push`,
  `State.removePost(id:)`), not through `.send(.child(...))`: the extra action
  round trip isn't needed. Send a child action only when the child has to start
  its own effect.
- Removing a screen from the stack cancels its effects. Reset a stack only through
  `state.popToRoot(_:)`: it leaves the stack alone while a screen in it is running
  a request that must not be lost (`AppPath.State.isDeleting`).
- If a screen has already closed itself through `dismiss()`, the parent must not
  nil out its state again, and vice versa. There is one source of closing.
- Deleting or changing an entity on a detail screen: a `didRemove(id)` delegate,
  after which `AppFeature` updates every live screen in every stack in place,
  without refetching: each screen has its own `State.removePost(id:)`, and the
  stack has `AppPath.State.removePost(id:)`. Lists drop the row; other detail
  screens of the same entity show a placeholder. Screens in background tabs are
  not pulled out of the stack.
- The "delegate → navigation" mapping lives in one place (`AppFeature.handle`) and
  is expressed through the factories `AppPath.State.post(_:)`/`.tag(_:)`. Screens
  with the same set of delegates share one type (`PostsDelegate`).

## Toasts and errors
- Show them only through the single channel: `.delegate(.showToast(...))` → `AppFeature`.
  No local popups or overlays.
- The generic error is set only through `ToastMessage.genericError`,
  `ToastMessage(apiError)` or `TextState(apiError)`. Don't invent your own
  "something went wrong" texts.
- Trigger haptics only through `@Dependency(\.haptic)`. Don't call
  `UIFeedbackGenerator` in the code.

## Networking and models
- One `APIClient` method per endpoint; an `Endpoint` is declared as a `static func`.
  Tokens and headers live only in `Transport`.
- Decode a `{"data": T}` response through `DataContainer<T>`. A custom envelope is
  justified only when needed fields sit next to `data` (pagination, meta).
- Store network data through `IdentifiedArray(fromAPI:)` and `appendPage`.
  `init(uniqueElements:)` crashes on duplicates.
- Models are `Codable, Equatable, Identifiable, Sendable`. `Equatable` is
  synthesized, over all fields: an `==` by `id` only suppresses row re-rendering.
- Name an image field `imageURL` and put the real backend key in `CodingKeys`.
- Take the pagination offset from the response (`nextSkip`), not from `posts.count`.

## SwiftUI: when the state is right but the UI is not
When the debugger shows the correct state but the screen is wrong, leave the
reducer and the backend alone. The problem is almost always in the render layer:
- `ForEach` in adjacent sections with overlapping `Int` ids: give the ids a
  namespace prefix (`"member-\(id)"`);
- take row identity from the content (`id: \.id`), not from the index;
- keep a paginated list only in a `List` so that it is virtualized. Inside a
  `ScrollView`/`LazyVStack` it loads all pages at once;
- a list row must not be a `Button` with buttons inside its label (VoiceOver can't
  see them): use `PostListRow` (row tap + chip buttons + accessibility actions);
- start loading the next page through `.task(id: store.isLoadingPage)` on the
  loader row: not through `onAppear` (if the loader stays visible, it never fires
  again) and not by `posts.count` (after a refresh the post count may not change);
- `.refreshable` works only on a scrollable container: wrap the empty state in a
  `ScrollView` + `.containerRelativeFrame(.vertical)`;
- give buttons inside a `List` row `.buttonStyle(.borderless)`, otherwise a tap
  fires for the whole row;
- in `onGeometryChange` send a `Bool` threshold, not the raw offset, otherwise
  `store.send` fires on every layout pass;
- don't nest stacks deeper than 2–3 levels in lazy containers, and don't put
  carousels in a `LazyVStack`: `sizeThatFits` explodes;
- stroke a rounded shape with `.strokeBorder`, not `.stroke`: the clip cuts off
  half of the stroke;
- take screen sizes from `onGeometryChange`/`GeometryReader`, not from
  `UIScreen.main.bounds` (it breaks in Split View);
- on screens with text fields add `.scrollDismissesKeyboard(.interactively)` and
  `.dismissKeyboardOnTap()`.

## Tests
- Every suite is written as `extension BaseSuite { @MainActor @Suite struct XxxTests { … } }`.
- Mock the network explicitly in every test (`$0.apiClient.x = { … }`). A method
  that isn't set fails as `unimplemented`, and that is correct.
- Use `LockIsolated` for flags in mocks. Set `@Shared` before creating the
  `TestStore`; don't touch `defaultAppStorage`.
- Test debounce and timers through `TestClock` + `advance`.
- `TestStore` is always exhaustive; don't use `exhaustivity = .off`: if part of
  the state "isn't about this test", set it in the initial state.
- Move repeated ids in a test into a constant (`let postID = 7`). Compare values
  with `expectNoDifference`, mutations outside `TestStore` with
  `expectDifference`; "nothing changed" is a copy + `expectNoDifference`.
  Keep `#expect` for scalars and flags.
- For `Result<Void, _>` write `receive(\.xxxResponse)`: `receive(\.xxxResponse.success)`
  crashes the compiler.
- Write a regression test for every fixed bug, separately for the root cause and
  for the symptom.
- After a feature: unit tests, `TestCases/<feature>.md` and a run on the simulator.
