#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>
#import "../ios-tweak/YMCNativeIntegration.h"
#import "../ios-tweak/YMCLocalPlayerVC.h"
#import "../ios-tweak/YMCTheme.h"

@protocol DemoControls <UITableViewDelegate>
@property(nonatomic,readonly) UITableView *table;
@property(nonatomic,readonly) AVAudioPlayer *audio;
@property(nonatomic,readonly) UIScrollView *playerView;
- (void)updatePlaybackUI;
- (void)reloadLyrics;
@end

@interface PreviewHost : UIViewController
@property(nonatomic) YMCNativeRoute route;
@property(nonatomic,copy) NSString *screen;
@property(nonatomic) BOOL populated;
@end
@implementation PreviewHost
- (void)viewDidLoad{
    [super viewDidLoad];self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    self.view.backgroundColor=UIColor.blackColor;
    NSArray *titles=@[@"Коллекция",@"Плеер",@"Очередь",@"Настройки"];
    self.title=titles[self.route];
    UILabel *label=[UILabel new];label.numberOfLines=0;label.textAlignment=NSTextAlignmentCenter;
    label.text=@"Симулятор: имитация навигации хоста\nНе интерфейс оригинальной Яндекс Музыки";
    label.textColor=UIColor.secondaryLabelColor;label.translatesAutoresizingMaskIntoConstraints=NO;[self.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[[label.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],[label.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor],[label.widthAnchor constraintLessThanOrEqualToAnchor:self.view.widthAnchor constant:-32]]];
}
- (void)viewDidAppear:(BOOL)animated{
    [super viewDidAppear:animated];YMCNativeAttach(self,self.route);
    if(self.populated)return;self.populated=YES;
    if(self.route==YMCNativeRouteSettings){
        // Settings is a real UIMenu in the host navigation bar. Show the
        // navigation item itself; menu actions are tested via shared state.
        return;
    }
    YMCNativeSelectLocal(self);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1000*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        UIViewController<DemoControls> *player=(id)YMCNativeLocalController();
        // Seed the shared session using the same actual row-selection handler.
        if([player.table numberOfRowsInSection:0]>0){
            [player tableView:player.table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:0 inSection:0]];
            [player.audio pause];player.audio.currentTime=73;[player updatePlaybackUI];
        }
        if([self.screen isEqualToString:@"lyrics"]){
            [player reloadLyrics];[player.view layoutIfNeeded];
            UIScrollView *scroll=player.playerView;[scroll setContentOffset:CGPointMake(0,MAX(0,scroll.contentSize.height-scroll.bounds.size.height+scroll.adjustedContentInset.bottom)) animated:NO];
        }
    });
}
- (void)viewDidDisappear:(BOOL)animated{[super viewDidDisappear:animated];if(!self.presentedViewController)YMCNativeDetach(self);}
@end
@interface LabPreviewScene : UIResponder <UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation LabPreviewScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if(![scene isKindOfClass:UIWindowScene.class])return;
    NSArray *args=NSProcessInfo.processInfo.arguments;NSUInteger index=[args indexOfObject:@"--demo-screen"];
    NSString *screen=index!=NSNotFound&&index+1<args.count?args[index+1]:@"library";
    NSArray *titles=@[@"Коллекция",@"Плеер",@"Очередь",@"Настройки"];
    NSArray *icons=@[@"music.note.list",@"play.circle",@"list.bullet",@"gearshape"];
    NSMutableArray *tabs=[NSMutableArray array];
    for(NSInteger i=0;i<4;i++){PreviewHost *host=[PreviewHost new];host.route=i;host.screen=screen;UINavigationController *na=[[UINavigationController alloc]initWithRootViewController:host];na.tabBarItem=[[UITabBarItem alloc]initWithTitle:titles[i] image:[UIImage systemImageNamed:icons[i]] tag:i];[tabs addObject:na];}
    UITabBarController *tab=[UITabBarController new];tab.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;tab.viewControllers=tabs;
    tab.selectedIndex=[screen isEqualToString:@"library"]?0:[screen isEqualToString:@"queue"]?2:[screen isEqualToString:@"settings"]?3:1;
    self.window=[[UIWindow alloc]initWithWindowScene:(UIWindowScene *)scene];self.window.rootViewController=tab;[self.window makeKeyAndVisible];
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
