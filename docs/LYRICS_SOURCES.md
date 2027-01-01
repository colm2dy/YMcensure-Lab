# Sources for lyrics (8.23 native-glass)

## Recommended catalogues
- Musixmatch official developer service: https://github.com/musixmatch/musixmatch-sdk and https://developer.musixmatch.com/. Licensed lyric and subtitle catalogues; obtain authorization for full display and synchronization. Do not put an API secret into a distributed IPA. Use an authorized HTTPS backend adapter that handles provider attribution, usage and license constraints.
- LyricFind: https://lyricfind.rockpaperscissors.biz/ . Commercially licensed plain and synced lyrics; obtain appropriate access.
- LRCLIB: https://lrclib.net/docs . Community catalogue, prior user feedback indicates incomplete coverage. No hardcoded automatic provider is enabled.
- Genius: website/search metadata is useful for discovering songs, not a licensed raw-text delivery API for this app.

No copyrighted corpus, lyrics, credentials, scraped services or protected audio are bundled. Actual provider coverage and contract access must be checked with provider credentials and user's catalogue. The import format supports user-owned/authorized files.

## Import
In existing tweak settings -> Трек и тексты -> Импорт базы текстов, select a JSON file (maximum 25 MiB, 10,000 rows, 128 Ki characters per field). Only the previously imported database is replaced, and only after validation. Manual entries are kept. Sample with fictional text:
```json
{"version":1,"tracks":[
  {"id":"123456789","plain":"Первая тестовая строка."},
  {"title":"Пример названия","artist":"Демо исполнитель","durationMs":180000,"synced":"[00:01.00] Тестовая строка"}
]}
```
ID records match only that exact track ID; records without an ID require normalized exact title and artist and duration within 2000 ms. Two candidates are ambiguous and rejected for playback. Version suffixes are not stripped. Import requires all entries to be valid and rejects duplicate IDs. Each explicitly supplied text field (`plain`, `plainLyrics`, `synced`, `syncedLyrics`, `lrc`) must be a string within the field-size limit, and a nonempty synced field must contain a recognized LRC timestamp. Empty/whitespace-only optional strings are allowed if the row has another usable text. A malformed field or alias rejects the entire new import, leaving the preceding imported database and manual entries unchanged. Databases already saved by older releases remain readable with the original tolerant field handling, so an upgrade does not hide their usable text; strict validation applies to newly selected imports.

## Configurable authorized service
Settings -> Источник текстов: existing `https://my-authorized-host.example/lyrics/{id}.json` continues to work. A metadata template may be: `https://my-authorized-host.example/lyrics?title={title}&artist={artist}&duration_ms={duration_ms}`. The user chooses the origin, no embedded credential or default network source. Response for the exact ID can be `{"plain":"Example user-owned text","synced":"[00:00.00] Example user-owned text"}`. For metadata-based requests response must echo matched `title`, `artist`, and integer `durationMs`, within the same matching tolerance, along with text or synced fields. Aliases plainLyrics/syncedLyrics/lrc supported. No credential forwarding or cross-origin redirect. Use an appropriately authorized provider adapter with provider-required licensing, display/attribution, and limited caching; never publish unauthorized lyric data.

Precedence: manually saved text, imported text, the original app (including pre-existing revive behavior), then configured source only on missing original lyrics. Positive manual searches are cached for ten minutes and can make the original lyrics button available on a refreshed track response. No bulk network prefetch of the user's collection. If the original button is hidden, use the existing "Найти текст" action. Actual host behavior needs iPhone verification.


## Automatic preset (experimental)
A new user toggling lock-screen lyrics sees disclosure and activates the
preconfigured LRCLIB fallback without entering a URL. An existing explicit
custom/Off choice is preserved; a legacy absent/empty setting stays local-only
until the user chooses the Auto preset. Source settings offer Auto, Off and
Advanced custom URL. The first-party list already has its existing default;
the advanced list URL remains optional.

LRCLIB metadata-only v2 search is used with the current title, artist and
album (if known). A unique exact normalized match with duration in seconds
within ±2s is required; only that existing record ID is retrieved, and the
returned metadata/ID is checked again. The provider receives only track
metadata and request IP, never account credentials or audio. A bounded JSON
response, in-memory hit/miss cache, no redirects/auth/cookies, rate spacing and
429 backoff are enforced. No catalog scraping, no lyric files distributed,
no audio download, and no fabricated timestamps. Source documentation:
https://lrclib.net/docs . Respect rights and provider requirements.
