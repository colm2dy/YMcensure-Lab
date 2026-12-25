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
- Xcode compile, simulator regression checks and candidate IPA packaging passed (run 51796999324, commit 162dbf8); device validation still pending.
## Iteration 3 — accessibility materials and color
- Mod glass surfaces observe Reduce Transparency and use opaque semantic colors without a blur, gradient shine or animation. Restore the original material when toggled off.
- Host-button glass automatically restores the underlying native state when Reduce Transparency is active. The user's own glass preference is unchanged; known weakly tracked roots are rescanned when re-enabled.
- Adaptive light/dark borders and high-contrast fallback; fixed the light-theme green badge text contrast. Status tint changes avoid duplicate animations and respect Reduce Motion.
- Simulator checks cover contrast ratios, opaque and glass restoration and unchanged native preference.
## Iteration 4 — settings Dynamic Type
- Settings-only font metrics; the overlay capsule, existing dialogs, history controls and original host buttons are deliberately not resized globally.
- Real settings buttons use width-aware multiline text and adaptive height (at least 44pt). Two-button rows become single-column when titles cannot fit or an accessibility text category is selected; switch labels gain full width at accessibility sizes.
- Status chip text wraps and expands when large or narrow, preserving the status data and normal layout when room allows.
- Runtime font-change notification requests a fresh sheet layout; regression fixture covers actual shared settings typography, button actions, bounds, pair layout, switch reflow and chips.
## Iteration 5 — local lyrics import feedback
- The real settings sheet keeps an inline status through choosing, reading and completion. Indeterminate activity instead of an invented percentage; the import button is disabled while active, and Reduce Motion suppresses the spinner.
- Generation-based state rejects duplicate and stale picker/completion callbacks. Cancellation restores the host key window, the picker releases focus before long file work, and completion never replaces an unrelated dialog or unexpectedly reopens the sheet.
- Distinguish invalid local file, file too large, unreadable/empty file and validation/storage failure. Existing atomic import continues to preserve manual texts and the previous base on failure. No new external lyrics sources or changes to playback.
- Portable state-machine tests plus actual shared UIKit status view/button assertions in the simulator fixture.
## Next
- Check CI; production panel visual preview, and real-device validation.
