# TCAStarter — стартовый шаблон приложения на TCA

[English](README.md) · **Русский**

Основа для нового iOS-приложения на [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture).
В нём собраны решения, до которых дошли на большом боевом проекте: навигация по
табам, делегаты, тосты, сеть, диплинки, тесты и грабли тулчейна.

Демо-контент — посты с [dummyjson.com](https://dummyjson.com): лента с пагинацией,
поиск, экран тега, деталка с удалением, настройки. Это пример, его нужно заменить
своими фичами, а инфраструктуру оставить.

**Открывать `TCAStarter.xcworkspace`**, не `.xcodeproj`.

| | |
|---|---|
| iOS | 18.0+ (нативный Observation: `@Bindable`, без `WithPerceptionTracking`). Как опуститься до iOS 16 — [ниже](#поддержка-ios-16-и-17) |
| Xcode | 27 (Swift 6, strict concurrency) |
| TCA | 1.26.2 + трейт `ComposableArchitecture2Deprecations` |
| Тесты | Swift Testing + `TestStore`, 60 тестов (76 прогонов) |

## Структура

```
TCAStarter.xcworkspace          ← открывать это
TCAStarter.xcodeproj            ← тонкий app-таргет: точка входа, ассеты, Info.plist
TCAStarter/TCAStarterApp.swift  ← WindowGroup { AppRootView() } и больше ничего
Info.plist                      ← URL-схема `tcastarter` (мёрджится с генерируемым plist)
AppPackage/                     ← весь код приложения
  Sources/
    Models/          доменные модели (Codable, Equatable, Sendable)
    APIClient/       HTTP-ядро, Endpoint, APIError, DataContainer, live/mock-клиент
    Core/            общая инфраструктура: тосты, хаптика, аналитика, ключи @Shared
    DesignSystem/    SwiftUI-компоненты без TCA (тост, лоадеры, пустые состояния, чипы)
    PostsFeature/    пример: лента с пагинацией + деталка с удалением
    SearchFeature/   пример: поиск с debounce
    SettingsFeature/ пример: настройки на @Shared(.appStorage)
    AppFeature/      корень: табы, стеки, AppPath, тост-канал, диплинки
  Tests/AppPackageTests/
TestCases/                      ← ручные/агентные UI-кейсы
```

Граф модулей: `Models ← APIClient ← Core ← {фичи} ← AppFeature ← app`.
`DesignSystem` ни от чего не зависит. Новые файлы подхватываются сами: pbxproj
трогать не нужно.

## Как устроено

### Навигация (AppFeature)
- У каждого таба свой `StackState<AppPath.State>`. `AppPath` один на все табы:
  экран открывается одинаково, откуда бы его ни позвали.
- Фичи **не навигируют сами**. Они шлют делегат (`.delegate(.openPost(post))`), а
  `AppFeature` сам пушит экран (`state.push`) в стек **активного** таба. Тот же
  экран поверх самого себя не пушится.
- Родитель меняет стейт детей напрямую (`state.push`, `State.removePost(id:)`), а
  не шлёт им действия. Действие ребёнку нужно, только если тот должен запустить
  свой эффект.
- Делегаты экранов из стеков обрабатываются **одним** блоком «Features Delegates»
  через `action.pathElementAction`, без копий под каждый таб. Отдельный кейс под
  конкретный таб нужен, только если поведение зависит от стека.
- Экран закрывает себя сам через `@Dependency(\.dismiss)`.
- Повторный тап по активному табу возвращает его стек к корню.
- `state[path: tab]` — единственное место, где перечислены все стеки.

### Тосты
Ни одна фича не рисует свой попап. Фича шлёт `.delegate(.showToast(ToastMessage))`,
промежуточные фичи проксируют его вверх, `AppFeature` показывает оверлей. На
success срабатывает хаптика (если не выключена в настройках), тост скрывается сам,
а новый тост перезапускает таймер. Общая ошибка задаётся только через
`ToastMessage.genericError` или `ToastMessage(apiError)`.

### Сеть (APIClient)
- `@DependencyClient struct APIClient`: один метод на эндпоинт, сигнатуры в доменных
  типах. Ошибка всегда `APIError`.
- Эндпоинты без нужного тела ответа (`DELETE` → `204`) идут через
  `Transport.send(_:)` без декодирования: пустое тело — не ошибка.
- Эндпоинты — `static func` в `extension Endpoint`. Гигантского `enum Api` нет.
- Токены, заголовки, ретраи и таймауты живут в `Transport` (live), а не в фичах
  и не в редьюсерах.
- `decodeResponse` — чистая функция, её тестируют на фикстурах.
- `APIClient.mock()` — офлайн-клиент для превью. Launch-аргумент `-UseMockAPI`
  включает его в приложении (он есть в схеме, выключен).
- Для ответов вида `{"data": T}` используйте `DataContainer<T>`, а не свой envelope.
- Данные из сети кладите в `IdentifiedArray(fromAPI:)` и `appendPage`: дубликаты
  не роняют приложение.

### Диплинки
`DeeplinkRoute` — чистый парсер с тремя исходами: маршрут / `.unsupported` / `nil`.
Он понимает `tcastarter://…`, `https://example.com/…` (allowlist хостов) и
относительный путь `/posts/5`. Маршрут-таб переключает таб и сбрасывает его стек,
контентный маршрут пушит экран в текущий таб. Для проверки на симуляторе:
`xcrun simctl openurl booted "tcastarter://posts/5"`.

### Состояние между фичами
Все ключи `@Shared` лежат в `Core/SharedKeys.swift`. `.appStorage` — для маленьких
персистентных значений, `.inMemory` — для сессии (как enum состояния, а не опционал).

## Начать новое приложение из шаблона

1. Скопируйте репозиторий и переименуйте проект/таргет в Xcode (или оставьте
   `TCAStarter` как имя таргета). Поменяйте `PRODUCT_BUNDLE_IDENTIFIER` и
   `DEVELOPMENT_TEAM`.
2. Замените схему диплинков: `Info.plist` → `CFBundleURLSchemes` и
   `DeeplinkRoute.scheme` / `DeeplinkRoute.hosts`.
3. Укажите свой бэкенд: `APIConfiguration.production` и `ErrorBody` в `HTTP.swift`.
4. Удалите демо-фичи (`PostsFeature`, `SearchFeature`, модель `Post`), когда
   появятся свои. Инфраструктура (`AppFeature`, `Core`, `APIClient`,
   `DesignSystem`, `BaseSuite`) остаётся.
5. Версия приложения задаётся **один раз** на уровне проекта
   (`MARKETING_VERSION`, `CURRENT_PROJECT_VERSION`), таргеты её наследуют.

### Новая фича: чек-лист
1. Модуль `Sources/XxxFeature/` и запись `.target` в `Package.swift` (плюс
   зависимость у `AppFeature`).
2. `@Reducer public struct Xxx: Sendable` с `@ObservableState State: Equatable`,
   `Action` с `@CasePathable enum Delegate`, `public init() {}`.
3. Навигацию и тосты фича отдаёт наружу делегатами. Закрывается сама через `dismiss`.
4. Если экран пушится в стек, добавьте кейс в `AppPath`, ветку в `AppPathView` и
   обработку делегатов в блоке «Features Delegates».
5. Тесты: `extension BaseSuite { @MainActor @Suite struct XxxTests { … } }`.
6. UI-кейсы: `TestCases/xxx.md`.

## Поддержка iOS 16 и 17

Шаблон рассчитан на iOS 18+. Чтобы опустить минимальную версию:

1. Поменяйте `.iOS(.v18)` в `AppPackage/Package.swift` и `IPHONEOS_DEPLOYMENT_TARGET`
   на уровне проекта.
2. **Только для iOS 16:** Observation там нет, TCA работает через бэкпорт
   Perception. Поэтому:
   - оберните `body` **каждого** вью, который читает стор, в
     `WithPerceptionTracking { … }`;
   - оберните так же содержимое escaping-замыканий, которые читают стор: строки
     `ForEach` внутри `List`/`LazyVStack`, `destination` у `NavigationStack`,
     контент `sheet`/`popover`, `GeometryReader`, `ScrollViewReader`. Внешний
     `WithPerceptionTracking` туда не доходит, и UI перестаёт обновляться, хотя
     state верный;
   - замените `@Bindable var store` на `@Perception.Bindable var store`.

   Забытый `WithPerceptionTracking` в DEBUG даёт runtime-предупреждение Perception
   «Perceptible state was accessed but is not being tracked». Следите за консолью.
3. Замените API, которых нет на старых версиях (остальное подскажет компилятор):
   - `Tab(...)` / `Tab(role: .search)` в `AppView` (iOS 18) →
     `.tabItem { … }` + `.tag(AppTab.x)`;
   - `ContentUnavailableView` в `DesignSystem` и `SearchView` (iOS 17) → свой
     `VStack` с иконкой и текстом;
   - `.containerRelativeFrame` в `PostsListView` (iOS 17) → `GeometryReader` или
     `.frame(minHeight:)`.

4. Юнит-тесты гоняются только на свежей iOS и не ловят краши, которые зависят от
   версии рантайма. Запустите приложение на симуляторе с новой минимальной iOS.
   Известный случай: `await send(...)` прямо в теле `withTaskGroup` внутри `.run`
   завершает процесс на iOS младше 18 (`send` выставляет task-local значения, а
   старый рантайм запрещает это внутри группы задач). В шаблоне такого кода нет;
   если добавляете группу задач, отдавайте результаты через `AsyncStream` и
   вызывайте `send` снаружи группы.

## Тесты

В Xcode: ⌘U на схеме `TCAStarter` (в неё подключён `AppPackageTests`).
Из терминала:

```bash
xcodebuild test -workspace TCAStarter.xcworkspace -scheme TCAStarter \
  -destination 'platform=iOS Simulator,name=iPhone 17' -skipMacroValidation
```

- Базовый сьют `BaseSuite` с trait `.dependencies`: no-op хаптика и аналитика.
  `apiClient` намеренно не заглушён — каждый тест явно описывает свою сеть.
- `@MainActor` ставится на каждый сьют с `TestStore`, от базы он не наследуется.
- Мутируемые флаги в моках — `LockIsolated`.
- `@Shared` выставляйте до создания `TestStore`. `defaultAppStorage` не
  переопределяйте: он уже изолирован для каждого теста.
- Debounce/таймеры: `TestClock` + `advance`.
- Один сьют: добавьте `-only-testing:AppPackageTests/BaseSuite/SearchTests`. Все
  сьюты вложены в `BaseSuite`, поэтому префикс `BaseSuite/` обязателен: без него
  xcodebuild не находит ни одного теста и всё равно печатает
  `** TEST SUCCEEDED **`. Добавьте `-resultBundlePath out.xcresult` и проверяйте,
  что `totalTestCount` больше нуля:
  `xcrun xcresulttool get test-results summary --path out.xcresult`.
- `IssueReportingTestSupport` прилинкован к тестам. Без него `TestContext.current`
  делает `dlsym` под локом TCA, и тесты флакают.

## Грабли тулчейна (Xcode 27)
- TCA < 1.26 не собирается (keypath к main-actor сабскрипту), Sharing < 2.8.1 не
  линкуется, IssueReporting < 2.1.1 даёт флаки в тестах. Нижние границы стоят в
  `Package.swift`.
- При апдейте пакетов Xcode может откатить транзитивные пины к своему кешу. Если
  версии не поднимаются, пропишите `version` + `revision` в
  `TCAStarter.xcworkspace/xcshareddata/swiftpm/Package.resolved` руками.
- После бампа TCA один раз нажмите в Xcode «Trust & Enable» на макросах. Для
  xcodebuild нужен `-skipMacroValidation`.
- `store.send(_:animation:)` из вью депрекейтнут. Используйте
  `withAnimation { _ = store.send(...) }`. `await send(_:animation:)` внутри `.run`
  можно.
- `scope(state:action:)` → `scope(_:action:)`. Для `@Presents`:
  `$store.scope(\.$alert, action: \.alert)`.

## Лицензия

[MIT](LICENSE)
