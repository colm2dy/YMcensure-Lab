#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "../ios-tweak/YMCLocalPlayerVC.h"
#import "../ios-tweak/YMCLocalMedia.h"
#import "../ios-tweak/YMCTheme.h"
#import <string.h>

// The preview is a separate app/sandbox for UI smoke testing; no Yandex services, tweak hooks or streamed media.
// Only the separate simulator harness drives these UI actions for screenshots.
// The production dylib is not changed.
@protocol LabDemoControls <UITableViewDelegate>
@property(nonatomic,readonly) UITableView *table;
@property(nonatomic,readonly) UISegmentedControl *tabs;
@property(nonatomic,readonly) UIScrollView *playerView;
@property(nonatomic,readonly) AVAudioPlayer *audio;
- (void)changeTab;
- (void)updatePlaybackUI;
- (void)showLabMenu;
- (void)showCollections;
- (void)showStats;
- (void)reloadLyrics;
@end

@interface LabPreviewRoot : UIViewController
@property(nonatomic) BOOL openedPreview;
@end

@implementation LabPreviewRoot
- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.view.backgroundColor=M3(@"surface");
    UILabel *title=[UILabel new];title.text=@"YMcensure Lab";title.font=[UIFont systemFontOfSize:30 weight:UIFontWeightBold];title.textColor=M3(@"onSurface");title.textAlignment=NSTextAlignmentCenter;
    UILabel *description=[UILabel new];description.text=@"Самостоятельный тестовый экран без приложения Яндекса. Импортируй свои аудиофайлы.";description.numberOfLines=0;description.textAlignment=NSTextAlignmentCenter;description.textColor=M3(@"onSurfaceVariant");
    M3Button *open=[M3Button button:@"Открыть локальный плеер" style:M3ButtonFilled symbol:@"music.note.list"];
    [open.heightAnchor constraintEqualToConstant:48].active=YES;[open addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *stack=[[UIStackView alloc]initWithArrangedSubviews:@[title,description,open]];stack.axis=UILayoutConstraintAxisVertical;stack.spacing=22;stack.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[[stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:24],[stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-24],[stack.centerYAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.centerYAnchor]]];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if([NSProcessInfo.processInfo.arguments containsObject:@"--auto-open"] && !_openedPreview){_openedPreview=YES;[self open];}
}
- (void)open {
    YMCShowLocalPlayer(self);
    NSArray *args=NSProcessInfo.processInfo.arguments;
    NSUInteger index=[args indexOfObject:@"--demo-screen"];
    if(index==NSNotFound || index+1>=args.count)return;
    NSString *screen=args[index+1];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1200*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        UIViewController<LabDemoControls> *player=(id)self.presentedViewController;
        if(!player || [player.table numberOfRowsInSection:0]==0)return;
        [player tableView:player.table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
        [player.audio pause]; player.audio.currentTime=73; [player updatePlaybackUI];
        if([screen isEqualToString:@"library"] || [screen isEqualToString:@"collections"]){
            player.tabs.selectedSegmentIndex=1; [player changeTab];
            if([screen isEqualToString:@"collections"])[player showCollections];
        } else if([screen isEqualToString:@"queue"]){
            player.tabs.selectedSegmentIndex=2; [player changeTab];
        } else if([screen isEqualToString:@"settings"]){
            [player showLabMenu];
        } else if([screen isEqualToString:@"stats"]){
            [player showStats];
        } else if([screen isEqualToString:@"lyrics"]){
            [player reloadLyrics]; [player.view layoutIfNeeded];
            UIScrollView *scroll=player.playerView;
            [scroll setContentOffset:CGPointMake(0,MAX(0,scroll.contentSize.height-scroll.bounds.size.height+scroll.adjustedContentInset.bottom)) animated:NO];
        }
    });
}
@end

@interface LabPreviewScene : UIResponder <UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation LabPreviewScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)connectionOptions {
    if(![scene isKindOfClass:UIWindowScene.class])return;
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController=[LabPreviewRoot new];[self.window makeKeyAndVisible];
}
@end
@interface LabPreviewApp : UIResponder <UIApplicationDelegate>
@end
@implementation LabPreviewApp
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];config.delegateClass=LabPreviewScene.class;return config;
}
@end

int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(LabPreviewApp.class));}}
