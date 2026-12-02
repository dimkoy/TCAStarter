# CLAUDE.md — правила работы в этом репозитории

Шаблон приложения на TCA. Архитектура описана в `README.md`, здесь собраны
**правила**. Каждое правило появилось из реального бага.

## Перед любой работой с кодом
- Сначала загрузить скиллы Point-Free (The Point-Free Way): мета-скилл `pfw-pfw`,
  затем профильные — `pfw-composable-architecture`, `pfw-testing`,
  `pfw-dependencies`, `pfw-custom-dump`, `pfw-sharing` и другие по задаче. Это
  касается и чтения, и правок, и тестов, и ревью: без скиллов получается
  устаревший TCA (`WithViewStore`, `.concatenate`, ручные моки). Скиллы доступны
  по подписке Point-Free; если их нет, ориентироваться на правила ниже и на
  существующий код.

## Сборка и тесты
- Открывать и собирать `TCAStarter.xcworkspace`, схема `TCAStarter`. Код лежит в
  `AppPackage/` (локальный SPM). Файлы добавляются без правки pbxproj.
- Тесты: `xcodebuild test -workspace TCAStarter.xcworkspace -scheme TCAStarter -destination 'platform=iOS Simulator,name=iPhone 17' -skipMacroValidation -resultBundlePath <out>.xcresult`.
- Один сьют: добавить `-only-testing:AppPackageTests/BaseSuite/SearchTests`. Все
  сьюты вложены в `BaseSuite`, поэтому префикс `BaseSuite/` обязателен. Один тест:
  `'-only-testing:AppPackageTests/BaseSuite/SearchTests/debouncedSearch()'` — со
  скобками.
- Без префикса или без скобок xcodebuild не находит ни одного теста и всё равно
  печатает `** TEST SUCCEEDED **`. Поэтому после **каждого** прогона смотреть
  `xcrun xcresulttool get test-results summary --path <out>.xcresult` и проверять,
  что `totalTestCount` больше нуля.
- Ошибки SourceKit «No such module» — это шум. Верить только сборке.
- Не запускать xcodebuild параллельно с другим xcodebuild или билдом Xcode на том
  же DerivedData.

## TCA: редьюсеры и эффекты
- Имена действий описывают то, что сделал пользователь или что вернулось:
  `deleteButtonTapped`, `pageResponse`. `Action` не делать `Equatable`. Ответ
  эффекта — `xxxResponse(Result<_, APIError>)` (`deleteResponse`, `postResponse`),
  не `TaskResult` и не отдельные `xxxFailed`.
- Публичный редьюсер: `@Reducer public struct X: Sendable`, у него
  `public init() {}` и `public var body: some Reducer<State, Action>`. У
  `Delegate` ставить `@CasePathable`, иначе не работает `receive(\.delegate.x)`.
- API TCA 2.0-ready: `Scope(\.child, action: \.child)`, `store.scope(\.child, action:)`,
  `$store.scope(\.$alert, action: \.alert)`. Из вью писать
  `withAnimation { _ = store.send(...) }` вместо `store.send(_:animation:)`.
- Если редьюсер поставил флаг (`isLoading`, `isDeleting`), **каждый** путь выхода
  из `.run` (успех, ошибка, ранний return) обязан отправить действие, которое
  этот флаг снимет.
- Отменённый эффект ничего отправить не может. `await store.send(...).finish()`
  во вью (`.refreshable`) при отмене задачи отменяет и эффект, поэтому вью сама
  сообщает об отмене (`refreshCancelled`), а редьюсер снимает флаг.
- Если порядок важен («делегат → тост → dismiss»), всё делается
  последовательно в **одном** `.run`. `.merge` порядок не гарантирует, а
  родитель, обнуливший стейт ребёнка, отменит его эффект. Делегат, после
  которого экран закроют, уходит только из ответа на запрос.
- Экран закрывает себя сам через `@Dependency(\.dismiss)`. Делегатов
  `dismissSelf` и per-stack `navPop` в родителе не заводить.
- Для полей формы использовать `BindingReducer` и `case .binding(\.field)`,
  обёртки `fieldChanged(String)` не нужны. Холостые перезаписи биндинга гасить
  shadow-полем (`lastSearchedQuery`). При ошибке shadow-поле **сбрасывать**,
  иначе тот же запрос уже не повторить.
- Что показывает экран (лоадер / пусто / ошибка / данные), решает computed-поле
  стейта (`State.phase`), а не цепочка `if` во вью. Решение принимается по тем
  же данным, что и в редьюсере (например, по обрезанному запросу): иначе вью и
  редьюсер разойдутся.
- Ошибку повторяемой операции (догрузка страницы, поиск) показывать с кнопкой
  повтора. Автоповтор при стабильной ошибке превращается в карусель запросов.
- Эффект, который могут запустить повторно (`.task` на каждый показ, «Try
  again»), делать `.cancellable(id:, cancelInFlight: true)`, иначе ответы придут
  в произвольном порядке.
- Повторный старт эффекта защищать флагом стейта. Для разных процессов (polling,
  refresh, пагинация) заводить разные `CancelID`.
- Polling: перед записью в `@ObservableState` сравнить новые данные со старыми.
  Если ничего не поменялось, не писать: каждая запись перерисовывает экран.
- Долгий эффект, привязанный к экрану (polling):
  `.task { await store.send(.task).finish() }`. `onDisappear` при pop ненадёжен.
- Таймауты держать в клиенте, а не в редьюсере: тестовый `ImmediateClock`
  мгновенно выигрывает гонку.
- В редьюсере не использовать `@MainActor`-API (Swift 6). Всё, что требует main
  actor, прятать за `@DependencyClient`.
- Вызывая метод `@DependencyClient`, указывать метки аргументов
  (`apiClient.post(id:)`), даже если в типе стоит `_`.

## Навигация и делегаты
- Фича наружу только шлёт делегаты: открыть экран, показать тост, сообщить об
  удалении. Что с ними делать, решает `AppFeature`.
- Новый экран в стеке: кейс в `AppPath`, ветка в `AppPathView`, обработка делегатов
  в блоке «Features Delegates» `AppFeature` (через `pathElementAction`). Копии
  одного обработчика под каждый таб недопустимы.
- `state.push(_:)` всегда кладёт экран в стек **активного** таба. Цепочку «сменить
  таб → запушить» делать синхронной мутацией стейта в одном кейсе.
- Родитель общается с детьми прямой мутацией их стейта (`state.push`,
  `State.removePost(id:)`), а не через `.send(.child(...))`: лишний круг действий
  не нужен. Дочернее действие шлётся, только если ребёнку нужно запустить свой
  эффект.
- Снятие экрана со стека отменяет его эффекты. Стек сбрасывать только через
  `state.popToRoot(_:)`: он не трогает стек, пока экран в нём выполняет запрос,
  который нельзя терять (`AppPath.State.isDeleting`).
- Если экран уже закрыл себя через `dismiss()`, родитель не должен ещё раз нилить
  его стейт, и наоборот. Источник закрытия один.
- Удаление или изменение сущности на деталке: делегат `didRemove(id)`, после
  которого `AppFeature` правит все живые экраны во всех стеках на месте, без
  перезапроса: у каждого экрана свой `State.removePost(id:)`, для стека —
  `AppPath.State.removePost(id:)`. Списки убирают строку, другие деталки той же
  сущности показывают заглушку. Экраны в фоновых табах не выдёргиваются из стека.
- Маппинг «делегат → навигация» живёт в одном месте (`AppFeature.handle`) и
  описан через фабрики `AppPath.State.post(_:)`/`.tag(_:)`. Экраны с одинаковым
  набором делегатов используют общий тип (`PostsDelegate`).

## Тосты и ошибки
- Показывать только через единый канал: `.delegate(.showToast(...))` → `AppFeature`.
  Локальных попапов и оверлеев не делать.
- Общая ошибка задаётся только через `ToastMessage.genericError`,
  `ToastMessage(apiError)` или `TextState(apiError)`. Свои тексты для
  «что-то пошло не так» не придумывать.
- Хаптику дёргать только через `@Dependency(\.haptic)`. `UIFeedbackGenerator` в
  коде не вызывать.

## Сеть и модели
- Один метод `APIClient` на эндпоинт, `Endpoint` задаётся как `static func`.
  Токены и заголовки живут только в `Transport`.
- Ответ `{"data": T}` разбирать через `DataContainer<T>`. Свой envelope оправдан,
  только если рядом с `data` лежат нужные поля (пагинация, meta).
- Данные из сети складывать через `IdentifiedArray(fromAPI:)` и `appendPage`.
  `init(uniqueElements:)` падает на дубликатах.
- Модели делать `Codable, Equatable, Identifiable, Sendable`. `Equatable`
  синтезированный, по всем полям: `==` только по `id` глушит перерисовку строк.
- Поле картинки называть `imageURL`, реальный ключ бэка указывать в `CodingKeys`.
- Offset пагинации брать из ответа (`nextSkip`), а не из `posts.count`.

## SwiftUI: если state верный, а UI нет
Когда отладчик показывает правильный стейт, а экран не тот, редьюсер и бэк не
трогать. Проблема почти всегда в render-слое:
- `ForEach` в соседних секциях с пересекающимися `Int`-id: дать id с
  префиксом-namespace (`"member-\(id)"`);
- identity строк брать по содержимому (`id: \.id`), а не по индексу;
- пагинируемый список держать только в `List`, чтобы он виртуализировался.
  Внутри `ScrollView`/`LazyVStack` он догрузит все страницы разом;
- строка списка не должна быть `Button` с кнопками внутри label (VoiceOver их не
  видит): используйте `PostListRow` (тап по строке + кнопки-чипы +
  accessibility-действия);
- догрузку запускать через `.task(id: store.isLoadingPage)` на строке-лоадере: не
  через `onAppear` (если лоадер остался видимым, он больше не придёт) и не по
  `posts.count` (после refresh число постов может не измениться);
- `.refreshable` работает только на прокручиваемом контейнере: пустое состояние
  оборачивать в `ScrollView` + `.containerRelativeFrame(.vertical)`;
- кнопки внутри строки `List` делать с `.buttonStyle(.borderless)`, иначе тап
  срабатывает на всю строку;
- в `onGeometryChange` отправлять `Bool`-порог, а не сырой offset, иначе
  `store.send` уйдёт на каждый layout-pass;
- стеки не вкладывать глубже 2–3 уровней в ленивых контейнерах, карусели не класть
  в `LazyVStack`: `sizeThatFits` взрывается;
- обводку скруглённой фигуры делать через `.strokeBorder`, а не `.stroke`: клип
  срезает половину обводки;
- размеры экрана брать через `onGeometryChange`/`GeometryReader`, а не из
  `UIScreen.main.bounds` (ломается Split View);
- на экранах с полями ставить `.scrollDismissesKeyboard(.interactively)` и
  `.dismissKeyboardOnTap()`.

## Тесты
- Каждый сьют пишется как `extension BaseSuite { @MainActor @Suite struct XxxTests { … } }`.
- Сеть мокать явно в каждом тесте (`$0.apiClient.x = { … }`). Незаданный метод
  упадёт как `unimplemented`, и это правильно.
- Для флагов в моках использовать `LockIsolated`. `@Shared` выставлять до создания
  `TestStore`, `defaultAppStorage` не трогать.
- Debounce и таймеры проверять через `TestClock` + `advance`.
- `TestStore` всегда исчерпывающий, `exhaustivity = .off` не использовать: если
  часть стейта «не про этот тест», задать её в начальном стейте.
- Повторяющиеся id в тесте выносить в константу (`let postID = 7`). Значения
  сравнивать через `expectNoDifference`, мутации вне `TestStore` — через
  `expectDifference`; «ничего не изменилось» — копия + `expectNoDifference`.
  `#expect` оставлять для скаляров и флагов.
- Для `Result<Void, _>` писать `receive(\.xxxResponse)`: `receive(\.xxxResponse.success)`
  роняет компилятор.
- На каждый исправленный баг писать регресс-тест, отдельно на корень и на симптом.
- После фичи: юнит-тесты, `TestCases/<feature>.md` и прогон на симуляторе.
