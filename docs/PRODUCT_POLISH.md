# Product polish (iOS)
## Iteration 1 — status capsule
- Preserve two-tap dock behavior; the collapsed control is a fully visible 44-point target, not a partially off-screen glass layer.
- Clamp to horizontal and vertical safe areas; keep drag on-screen, use edge distances for docking, ignore status redraws while dragging, restore placement when a pan is cancelled.
- Hide the badge when it cannot fit, keep the text and dot legible, and suppress the capsule pulse/spring when Reduce Motion is on.
- Portable geometry tests cover portrait, landscape insets, small screens and invalid saved positions. Xcode compile and all portable tests passed (run 51792931803); real iPhone interaction still requires verification.
## Iteration 2 — controls and settings sheet
- VoiceOver capsule has an accessible name, status, hint and activation. Avoid timed collapse and pulsing while VoiceOver is active; sheet traps focus and returns it to the capsule upon dismissal.
- Switches preserve the same settings/actions, with 44-point touch target, tap on the label, accessible name/value and one interruptible animation; respect Reduce Motion.
- Sheet close control is 44 points with a spoken label; section headings and escape gesture are accessible. In landscape, content respects safe-area insets; wide screens use a readable column, status chips stack if needed, scroll indicator is visible.
- Simulator regression fixture asserts native button actions and geometry plus actual M3Switch initial state, hit target, accessibility activation, label activation, disabled behavior and rapid alternating taps.
## Next
- Check CI and package only after success; test actual iPhone overlay, if possible.
- Dynamic Type, contrast, light/dark palette and Reduce Transparency; verify status card and controls visually.
