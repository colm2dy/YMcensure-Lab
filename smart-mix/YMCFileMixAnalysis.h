#import <AVFoundation/AVFoundation.h>
#import "YMCSmartMixPlan.h"

NS_ASSUME_NONNULL_BEGIN
// Explicitly selected local, unprotected files only. Does not open network URLs.
typedef struct {
    double duration;
    YMCBeatGrid grid;
} YMCFileMixAnalysis;

// Analyze a bounded window of an already opened local file; never reopens a path.
BOOL YMCAnalyzeOpenMixFile(AVAudioFile *file, BOOL tail, BOOL (^ _Nullable cancelled)(void), YMCFileMixAnalysis *out, NSError **error);
BOOL YMCAnalyzeLocalMixFile(NSURL *url, BOOL tail, YMCFileMixAnalysis *out, NSError **error);
BOOL YMCPlanLocalMix(NSURL *outgoingURL, NSURL *incomingURL, YMCMixPlan *out, NSError **error);
NS_ASSUME_NONNULL_END
