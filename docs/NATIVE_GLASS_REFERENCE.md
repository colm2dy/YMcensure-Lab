# Native glass, independent implementation

Reference supplied by the owner: Night 2.0 v8.21, release Ymn (binary only).
Static inspection of UI-related names indicated separate material treatment of the
large player, Wave, settings button row and mini-player, using UIKit's public
UIGlassEffect / UIGlassContainerEffect. No reference binary, source, network logic,
private methods, account logic, embedded assets or other features are incorporated.
The reference is inspiration only; the implementation here is authored independently.

Our base Maple 8.23 (build 244876) exposes class and accessibility names for
the native fullscreen player, wave screen, header, playback, like/share/lyrics and
mini-player buttons. The style changes only exact identifiers and the observed
host navigation control class in a scoped container. A configured UIButton
retains its native configuration apart from the material; an existing full-size
blur is replaced rather than stacked; an unconfigured control gets a passive glass
background only when a separate UIKit foreground is demonstrably present. Unknown
custom-drawn content, oversized surfaces and already-glass elements are skipped.
No app navigation, native target/action, touch bounds, icons, playback pipeline
or data store is changed. The previous experimental local player is kept in Git
history but its separate screen is no longer linked or compiled into the tweak.
A toggle in existing tweak settings restores changed materials. iOS 15–25 is
unchanged. Safe mode does not install these hooks.

The preview uses actual UIKit buttons with the same verified identifiers on
a test screen and checks preservation of actions, frame, text and configuration.
This is not a screenshot of the closed-source host app; a real-device test is
needed to determine which SwiftUI controls expose UIKit views at runtime.

Additional exact UI identifiers verified in the owner-supplied Maple 8.23 executable: `setting_buttons_component_repeat_button`, `setting_buttons_component_shuffle_button`, and `setting_buttons_component_lyrics_button`. These three are recognized **only** beneath a root already observed by the existing exact native player-controller hook; the other existing targets keep their previous scope. No speed, timer, download, audio settings or timeline control is targeted. Disabled controls keep their original material, existing native ancestor lenses/custom backplates are skipped, and configured restoration validates ownership of all applied material fields so a host configuration replacement is not overwritten. The synthetic fixture exercises scoped identities, selected/disabled state, untouched timeline/unknown shape/custom image, ancestor lens and replacement-material restoration. Runtime discovery in the closed source host still requires device observation.

## Temporary player/row diagnostics

An explicitly opted-in diagnostic IPA can add the Boolean `YMCGlassDiagnostics=YES` to its own plist; ordinary builds have no extra settings button and the exported begin function rejects calls unless the plist value is the actual Boolean true (isolated test fixture only can bypass the gate). In that IPA only, the existing panel shows «Диагностика плеера». Start the 15-second local collection, open the original fullscreen player, then return to the panel to read/copy the aggregate report. It observes only already-scoped scans, exact verified IDs and literal scope names, fixed result enums, scan/depth/budget counters, and bounded explicit accessibility arrays (100 visits including arrays and leaves, depth-14 arrays never enumerated, one nonempty traversal per observed player root, with one retry only if the first explicit property read was nil/empty, no accessibilityElementCount/atIndex or forced layout). It never reads labels, values, tracks, account data or unknown identifiers into a report/log, stores no view hierarchy and sends nothing. No new hooks or production diagnostics timer is installed.

The report distinguishes missing/duplicate/wrapped/non-stack/vertical/reordered/small-row cases for the exact Repeat / Lyrics / Shuffle UIViews and a direct horizontal three-control UIStackView with nominal 44pt space. A candidate is not proof that insertion is safe; no fourth button is inserted and the capsule remains available until a real-device hierarchy/constraint check establishes an eligible row. AX-only evidence is limited to the explicit non-UIView elements matching the three exact IDs that lacked a UIView match in that pass; a missing array or match does not prove absence. Synthetic fixtures test direct-stack vs missing UIKit views and unknown AX labels/IDs without altering the row.

The same opt-in session also reports only 11 verified content IDs (six lyric-content markers, artwork, large-player title/subtitle, and header title/subtitle) in already observed player scopes. Counters distinguish fixed public UIKit class buckets, UILabel Dynamic Type flag, and positive view/window-bounds intersection on the existing scan; the latter is not proof of actual visible pixels. Hidden and low-alpha subtrees remain skipped. No text, attributed text, image, raw class names, lyric timing/index or other values are read, and the content IDs are not styling targets. The same one-nonempty-traversal explicit AX array budget is shared with the three row IDs, not expanded; an initial nil/empty array may be read once more at the next existing pass, but if a lyric view appears after a nonempty sample or in an unobserved controller, AX evidence may be unavailable. The synthetic fixture uses inert placeholder content, verifies scoped UILabel/image/scroll buckets and exact AX-only content, and checks that out-of-scope/hidden content and placeholder strings are not reported. This is runtime evidence, not a claim that the closed-source player offers a styleable lyric view.

A subsequent diagnostic refinement reports fixed root/window categories (attached foreground scene, window level/key status, bounded visible-ancestor flag, near-full (at least 85% of window width and height)/partial/offscreen viewport intersection; ancestor flags clear is not visibility proof), visited public UIKit UIView type buckets and only whether an ID exists, not its value. These are counts of existing full-root scan passes, not unique roots or proof of actual visible pixels. The explicit AX array remains bounded to 100 visits/depth 14; weak-root state allows a single second property read **only if** the first was nil/empty, and at most one nonempty traversal. If the property getter outlasts the 15-second deadline, its result is not traversed. Aggregate AX class/ID-presence buckets retain neither raw names/IDs nor any label/value. Test fixtures verify partial/offscreen roots, a nil-to-available array, persistent empty array capped at two reads, unknown IDs never exported, and no new hooks/scans. If a full root contains only generic views or no matching IDs the result still does not establish SwiftUI specifically, and cannot prove an eligible native row.

### Отдельная временная проба фона A/B

Только в диагностической IPA с тем же Boolean-флагом: в «Диагностика плеера» → «Фон A/B». Она выключена по умолчанию, не запоминается и не является переделкой экрана или встроенным плеером. Перед включением посмотрите исходный фон; после включения закройте меню и заново откройте штатный полноэкранный плеер. Максимум 30 секунд, затем слой автоматически удаляется; закрытие плеера, смена активного окна/сцены, отключение стекла, уменьшение прозрачности/движения или усиленный контраст также останавливают пробу. Можно выключить вручную в том же диалоге.

Проба допускается только при новом показе точного ранее наблюдавшегося `MusicPlayerLandingMaple.PlayerViewController`, в обычном key-window активной сцены, с видимой по флагам и near-full геометрией (≥85% ширины/высоты окна). Не меняет существующие UIView, цвета, обложку, текст, кнопки, ограничения, очереди, источники или доступность. Допускает лишь плоский стандартный UIView/CALayer без пользовательских слоёв/отрисованного содержимого, со своим непрозрачным SDR RGB цветом. Добавляется один принадлежащий нам CAGradientLayer **снизу** среди обычных дочерних слоёв; исходный цвет остаётся как был. Две градиентные точки имеют теоретически одинаковую линейную sRGB яркость исходного цвета (не доказательство реального экранного контраста). При непрозрачном дочернем слое эффекта не видно; неизвестный/кастомный контейнер или цвет, изменённый порядок слоёв — причина остановки без попыток убрать родной фон. Статус сообщает только был ли добавлен слой, не видимые пиксели; никаких изображений, raw цветов, названий, текстов или данных трека не собирается.

Изолированный simulator fixture проверяет разрешение только тестовым шлюзом, обе позиции родных слоёв, covered/uncovered hit-test, сохранение исходных кнопок/действий/геометрии/цветов, отсутствие изменений в другом корне, resize, ручное выключение, срок/устаревшее поколение, отказ на кастомном/прозрачном/невидимом контейнере и accessibility. Это не доказательство допустимости реального закрытого контейнера: реальный iPhone может не показать никакого эффекта. Полноценная перестройка штатного плеера и кнопка ряда остаются непроверенными.
