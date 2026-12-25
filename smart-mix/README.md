# Smart Mix feasibility prototype
Independent experiment, not Sonolys code or model. The first stage is a dependency-free transition planner operating on an already-extracted onset-strength envelope; there is no Yandex network, account, audio extraction, or playback integration.

- Estimate periodic beat grid and confidence, reject flat/non-periodic/invalid input.
- Choose an overlap aligned to four beats when both grids are confident and tempo adjustment is within ±8%; otherwise safe crossfade parameters. No actual downbeat, vocal, key or genre analysis yet.
- Peak-safe overlap gain curve. No sound is rendered or exported by this prototype.
- Linux/macOS test: `cc -std=c11 -O2 -Wall -Wextra -Werror smart-mix/test_smart_mix.c -lm -o /tmp/ymc-smart-mix && /tmp/ymc-smart-mix`. Tests use synthetic numerical onset envelopes, not songs. Passed locally on 25 Dec 2026.

Next: add onset-envelope extraction for user-owned/imported unprotected file audio using AVAudioFile, AVAudioEngine/AVAudioPlayerNode offline testing, validate tempo drift and gain on generated test impulses, then check whether the actual host exposes an authorized two-track playback path. Do not fetch, extract or defeat protected streams; ordinary playback stays unchanged if the path is unavailable. No standalone player screen; only a native toggle after a real integration is verified. Sources: https://developer.apple.com/documentation/avfaudio/avaudioengine and https://developer.apple.com/documentation/avfaudio/avaudioplayernode. Apple documents limitations on AVPlayerItem.audioMix for HLS: https://developer.apple.com/documentation/avfoundation/avplayeritem/audiomix?changes=__6_2&language=objc.
