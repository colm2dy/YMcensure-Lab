# Actual settings-panel fixture

Run `bash glass-preview/run-panel.sh` on a Mac with Xcode 26 and an iPhone simulator. This is separate from the existing component-only `glass-preview/run.sh`, and creates screenshots and corresponding assertion markers in `glass-preview/build/panel-screens/`.

The executable directly includes the production `YMCUI.m` and links the same theme and native-glass sources, so it uses the actual settings sheet and capsule instead of redrawing their contents. A compile-time simulator guard prevents it from being built for a device. No main app, service backend, authentication, media playback or production hook installation runs; backend action stubs fail if called. Synthetic safe-mode state and version DEMO are intentional; the fixture is not a report of live service functionality. User taps are disabled; the automated checks invoke only explicit local actions programmatically.

Scenarios: portrait capsule, standard portrait sheet, largest accessibility Dynamic Type (actual controller trait override), failed import feedback, and actual landscape geometry. Each checks safe-area layout, modal escape and reopen, glass clipping/shadow, reachable final action, and real button bindings. Import transitions and feedback use the same production presentation state and rendering, with artificial events rather than a real document picker or any database/network operation. The landscape scenario verifies the root viewport, rather than simply labeling a portrait screenshot.

The fixture is not part of IPA creation or the existing workflow. Add it to an approved simulator validation run after review. No Visual test can substitute for manually checking integration with Yandex Music on an authorized device.
