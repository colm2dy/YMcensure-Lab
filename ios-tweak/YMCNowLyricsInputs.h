#pragma once
#import <Foundation/Foundation.h>
// Existing source pipeline. Keep this boundary independent from UIKit.
NSString *YMCSeenIdForMetadata(NSString *title, NSString *artist, NSInteger durationMs);
NSDictionary *YMCSeenInfo(NSString *tid);
NSDictionary *YMCUserLyrics(NSString *tid);
NSDictionary *YMCSourceLyricsCached(NSString *tid);
NSDictionary *YMCSourceLyrics(NSString *tid);
NSDictionary *YMCSourceLyricsIfCurrent(NSString *tid, BOOL (^current)(void));
NSString *YMCLyricsSource(void);
