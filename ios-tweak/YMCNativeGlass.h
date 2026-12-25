#import <UIKit/UIKit.h>
// Additive styling only: no navigation, playback or touch interception.
void YMCNativeGlassInstall(void (^logger)(NSString *message));
BOOL YMCNativeGlassEnabled(void);
void YMCSetNativeGlassEnabled(BOOL enabled);
// Same implementation used by isolated simulator fixtures.
void YMCNativeGlassStyleTree(UIView *root);
// Explicit bounded opt-in, local-memory aggregate diagnostic only.
BOOL YMCNativeGlassDiagnosticsAvailable(void);
BOOL YMCNativeGlassDiagnosticsBegin(void);
BOOL YMCNativeGlassDiagnosticsRunning(void);
NSString *YMCNativeGlassDiagnosticsReport(void);

#ifdef YMC_GLASS_TESTING
void YMCNativeGlassTestSetReduceTransparency(BOOL reduced);
void YMCNativeGlassTestMarkPlayerScope(UIView *root);
void YMCNativeGlassTestFinishDiagnostics(void);
NSUInteger YMCNativeGlassTestCountExplicitAX(id root);
#endif
