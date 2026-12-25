#import <UIKit/UIKit.h>

// Full-screen native player for files imported by the user. No network media.
void YMCShowLocalPlayer(UIViewController *presenter);


// One shared local session, embedded directly in verified host controllers.
// Production calls these instead of presenting the standalone preview.
typedef NS_ENUM(NSInteger, YMCLocalPage) { YMCLocalPagePlayer=0, YMCLocalPageLibrary=1, YMCLocalPageQueue=2 };
UIViewController *YMCNativeLocalController(void);
void YMCNativeLocalConfigure(YMCLocalPage page, void (^returnToHost)(void));
void YMCNativeLocalPause(void);
UIMenu *YMCNativeLocalSettingsMenu(UIViewController *presenter);
