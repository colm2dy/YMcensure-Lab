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
