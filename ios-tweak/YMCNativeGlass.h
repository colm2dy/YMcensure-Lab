#import <UIKit/UIKit.h>
// Additive styling and optional owned menu button; no playback interception.
void YMCNativeGlassInstall(void (^logger)(NSString *message));
BOOL YMCNativeGlassEnabled(void);
// An optional native menu button, reported only after verified layout. The
// existing overlay supplies the scoped action and remains a fallback.
void YMCNativeGlassSetPlayerMenuHandlers(BOOL (^ready)(UIWindowScene *),void (^open)(UIWindowScene *),void (^changed)(void));
UIView *YMCNativeGlassPlayerMenuButton(UIWindowScene *scene);
void YMCNativeGlassRefreshPlayerMenu(void);
// Only the active appearance-owned fullscreen root. Nil on exit or scene loss.
void YMCNativeGlassSetPlayerSubtitleHandler(void (^handler)(UIView *root));
void YMCSetNativeGlassEnabled(BOOL enabled);
// Same implementation used by isolated simulator fixtures.
void YMCNativeGlassStyleTree(UIView *root);
// Explicit bounded opt-in, local-memory aggregate diagnostic only.
BOOL YMCNativeGlassDiagnosticsAvailable(void);
BOOL YMCNativeGlassDiagnosticsBegin(void);
BOOL YMCNativeGlassDiagnosticsRunning(void);
NSString *YMCNativeGlassDiagnosticsReport(void);
// Bounded diagnostic-only bottom-layer visual feasibility experiment.
BOOL YMCNativeGlassBackgroundProbeBegin(UIWindowScene *scene);
BOOL YMCNativeGlassBackgroundProbeRunning(void);
void YMCNativeGlassBackgroundProbeStop(void);
NSString *YMCNativeGlassBackgroundProbeReport(void);

#ifdef YMC_GLASS_TESTING
void YMCNativeGlassTestSetReduceTransparency(BOOL reduced);
void YMCNativeGlassTestMarkPlayerScope(UIView *root);
void YMCNativeGlassTestFinishDiagnostics(void);
NSUInteger YMCNativeGlassTestCountExplicitAX(id root);
void YMCNativeGlassTestBackgroundProbeEnable(BOOL enable);
void YMCNativeGlassTestBackgroundProbeReconcile(UIView *root);
void YMCNativeGlassTestBackgroundProbeAppear(UIViewController *owner);
void YMCNativeGlassTestBackgroundProbeDisappear(UIViewController *owner);
void YMCNativeGlassTestBackgroundProbeWindowResigned(UIWindow *window);
void YMCNativeGlassTestBackgroundProbeSceneDeactivated(UIScene *scene);
void YMCNativeGlassTestBackgroundProbeReduceMotion(BOOL reduced);
uint64_t YMCNativeGlassTestBackgroundProbeGeneration(void);
void YMCNativeGlassTestBackgroundProbeExpire(uint64_t generation);
void YMCNativeGlassTestBackgroundProbeContrast(BOOL contrast);
#endif
