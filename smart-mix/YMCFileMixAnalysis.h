#import <Foundation/Foundation.h>
#import "YMCSmartMixPlan.h"

NS_ASSUME_NONNULL_BEGIN
// Explicitly selected local, unprotected files only. Does not open network URLs.
typedef struct {
    double duration;
    YMCBeatGrid grid;
} YMCFileMixAnalysis;

BOOL YMCAnalyzeLocalMixFile(NSURL *url, BOOL tail, YMCFileMixAnalysis *out, NSError **error);
BOOL YMCPlanLocalMix(NSURL *outgoingURL, NSURL *incomingURL, YMCMixPlan *out, NSError **error);
NS_ASSUME_NONNULL_END
