#pragma once
#import <Foundation/Foundation.h>
NSDictionary *YMCLRCLIBCached(NSString *title,NSString *artist,NSString *album,NSInteger durationMs);
NSDictionary *YMCLRCLIBLookup(NSString *title,NSString *artist,NSString *album,NSInteger durationMs);
NSDictionary *YMCLRCLIBLookupIfCurrent(NSString *title,NSString *artist,NSString *album,NSInteger durationMs,BOOL (^stillCurrent)(void));
void YMCLRCLIBClear(void);
BOOL YMCLRCLIBEnabled(void); // explicit preset consent, supplied by YMCExtras
#ifdef YMC_LRCLIB_TESTING
void YMCLRCLIBTestUseTransport(NSData *(^transport)(NSURL *));
#endif
