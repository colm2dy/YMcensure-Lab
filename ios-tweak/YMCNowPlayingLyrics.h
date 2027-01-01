#import <Foundation/Foundation.h>

// Install only after a normal startup, never during the crash-safe startup.
void YMCNowLyricsInstall(void);
BOOL YMCNowLyricsAvailable(void);
BOOL YMCNowLyricsEnabled(void);
void YMCSetNowLyricsEnabled(BOOL enabled);
void YMCNowLyricsInvalidate(void);
// Unmodified metadata for the mod's own matching and share actions.
NSDictionary *YMCNowLyricsOriginalInfo(void);
NSString *YMCNowLyricsDiagnostics(void);
// Main queue only. Returns nil on a gap, invalid clock or pending track change.
// Never requests a source or writes to the Now Playing center.
NSString *YMCNowLyricsPlayerLine(void);
// Passive only: observe the host's own successful LRC requests, never initiate a download.
void YMCNowLyricsObserveAPI(NSURL *url, NSInteger status, NSData *data);
BOOL YMCNowLyricsKnownDownload(NSURL *url);
void YMCNowLyricsObserveDownload(NSURL *url, NSURL *finalURL, NSInteger status, NSData *data);
