#import <UIKit/UIKit.h>
typedef NS_ENUM(NSInteger,YMCNativeRoute) {
    YMCNativeRouteDownloads=0, YMCNativeRoutePlayer=1, YMCNativeRouteQueue=2, YMCNativeRouteSettings=3
};
// Hooks only statically identified host screens; unknown app versions are unchanged.
void YMCInstallNativeIntegration(void);
// Testable attachment boundary, also called by the exact host lifecycle hooks.
void YMCNativeAttach(UIViewController *host,YMCNativeRoute route);
void YMCNativeSelectLocal(UIViewController *host);
void YMCNativeDetach(UIViewController *host);
