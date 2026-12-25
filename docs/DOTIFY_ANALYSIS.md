# Dotify 1.4.2 → YMcensure Lab (clean-room feature review)

Source supplied by the owner: colm2dy/hdjdidid, Dotify-1.4.2.ipa, Git blob b434e8520504aa735d5ed7f53e31e727d556208a.
Static inspection only, no execution, no account connection, no music retrieval and no copied binary implementation.

- IPA ~16.3 MiB, 282 entries, 42 MB expanded. Independent Flutter app (Runner, Flutter.framework, App.framework AOT Dart), iOS 15 minimum, arm64, SDK 26.5. Not an injectible Yandex Music tweak.
- Native framework/plugin evidence: SQLite, secure storage, CarPlay, home widgets, notifications, file/photo pickers, recording, AVAudioSession/remote controls; audio background mode; Shazam is referenced in microphone permission and recognition UI.
- Player localization keys show adjustable cover geometry/background (aurora, blur, color, cover, dim, flow, spot, tint), play-button styling, mini-player shape/background, multiple theme groups and preset/workshop UI. Lyrics controls include sync offset, styles, sizing and translation. Queue includes played, current and next. Audio settings mention EQ presets, gapless, mix fade, normalization and audio focus. Native symbol DotifyEqualizer exists.
- Library strings mention playlist import, file import, folders, offline caching, track/playlist metadata; statistics and social strings indicate charts, recap, collaborative playlists, friends/queue suggestions. These are static indicators; actual behavior and server-side authorization were not verified.
- Highest value for our native mod: personalization, local search/playlists/favorites, independent queue, user-supplied synchronized lyrics, local listening stats. Defer native EQ, crossfade, platform audio control/CarPlay and social backend until separate lifecycle/integration testing. Reuse concepts, not third-party code/assets.
- The Lab uses its own locally imported files; it does not fetch/export streaming music, copy third-party audio, or reuse service credentials/endpoints.
