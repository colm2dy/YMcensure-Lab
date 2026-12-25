#import <UIKit/UIKit.h>
// Additive styling only: no navigation, playback or touch interception.
void YMCNativeGlassInstall(void (^logger)(NSString *message));
BOOL YMCNativeGlassEnabled(void);
void YMCSetNativeGlassEnabled(BOOL enabled);
// Same implementation used by isolated simulator fixtures.
void YMCNativeGlassStyleTree(UIView *root);

#ifdef YMC_GLASS_TESTING
void YMCNativeGlassTestSetReduceTransparency(BOOL reduced);
void YMCNativeGlassTestMarkPlayerScope(UIView *root);
#endif
