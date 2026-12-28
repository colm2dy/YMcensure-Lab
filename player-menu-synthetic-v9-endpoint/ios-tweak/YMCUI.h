// Интерфейс мода поверх приложения: плашка статуса, значок «оригинал», панель настроек.
#import <Foundation/Foundation.h>
#import "YMCPlayerAppearance.h"

@class UIWindowScene;

// Open our existing full settings sheet for an explicitly cooperating host.
// UI thread only; the sheet must already be attached to this exact, active
// scene. Reject detached/other scenes, OUR modal conflicts, transitions and
// reentrant requests. No overlay creation, scene selection or startup.
// YES means accepted (or already open), not animation completion.
BOOL YMCOpenSettingsInScene(UIWindowScene *scene);

void YMCUIStart(BOOL safeMode);
BOOL YMCEnabled(void);
BOOL YMCMarksEnabled(void);   // метка ✓ в названиях подменяемых треков
void YMCNoteList(NSInteger count, NSString *error);   // count < 0 — ошибка загрузки
void YMCNoteSubstitution(NSString *tid);
void YMCSetRefreshHandler(void (^handler)(void));
void YMCLogExt(NSString *text);                        // реализовано в Tweak.m
