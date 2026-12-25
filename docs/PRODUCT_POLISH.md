# Product polish (iOS)
## Iteration 1 — status capsule
- Preserve two-tap dock behavior; the collapsed control is a fully visible 44-point target, not a partially off-screen glass layer.
- Clamp to horizontal and vertical safe areas; keep drag on-screen, use edge distances for docking, ignore status redraws while dragging, restore placement when a pan is cancelled.
- Hide the badge when it cannot fit, keep the text and dot legible, and suppress the capsule pulse/spring when Reduce Motion is on.
- Portable geometry tests cover portrait, landscape insets, small screens and invalid saved positions. Xcode compile and on-device interaction still require verification.
## Next
- Check CI and package only after success; verify actual iPhone overlay, if possible.
- Add VoiceOver activation/hints and modal dismissal; avoid auto-collapse while VoiceOver uses the control.
- Review sheet header safe area, dynamic type, contrast and Reduce Transparency; no host layout replacement.
