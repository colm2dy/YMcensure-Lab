#import <UIKit/UIKit.h>
// Only an owned CALayer on a uniquely matching image layer in the scoped
// fullscreen native player. Never changes the host's image, controls or layout.
void YMCNativeCoverReconcile(UIView *root);
void YMCNativeCoverStop(void);
BOOL YMCNativeCoverEnabled(void);
void YMCSetNativeCoverEnabled(BOOL enabled);
NSString *YMCNativeCoverDiagnostics(void);
#ifdef YMC_GLASS_TESTING
void YMCNativeCoverTestMetadata(NSDictionary *info);
void YMCNativeCoverTestReduceMotion(BOOL reduced);
BOOL YMCNativeCoverTestMountedOn(CALayer *layer);
#endif
