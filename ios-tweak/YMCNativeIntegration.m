#import "YMCNativeIntegration.h"
#import "YMCLocalPlayerVC.h"
#import "YMCTheme.h"
#import <objc/runtime.h>

// An additive view-controller child of the host screen, not a second window,
// modal player, or replacement navigation controller. Online content stays intact.
@interface YMCNativeBinding : NSObject
@property(nonatomic,weak) UIViewController *host;
@property(nonatomic) YMCNativeRoute route;
@property(nonatomic,strong) UIBarButtonItem *barItem;
@property(nonatomic,strong) UIVisualEffectView *accessory;
@property(nonatomic,strong) UIButton *button;
@property(nonatomic,strong) UIView *container;
@property(nonatomic) BOOL active;
- (void)toggle;
- (void)removeLocal;
- (void)refreshAccessory;
@end

static const char kYMCNativeBinding;
static __weak YMCNativeBinding *activeBinding;
static YMCNativeBinding *Binding(UIViewController *host) {
    return objc_getAssociatedObject(host,&kYMCNativeBinding);
}
static NSString *const kNativeGlassPreference=@"ymc_lab_native_glass";
static BOOL NativeGlassEnabled(void){
    id value=[NSUserDefaults.standardUserDefaults objectForKey:kNativeGlassPreference];
    return value?[value boolValue]:YES;
}
static UIMenu *Settings(UIViewController *host) {
    UIMenu *local=YMCNativeLocalSettingsMenu(host);
    UIAction *toggle=[UIAction actionWithTitle:@"Liquid Glass в приложении" image:[UIImage systemImageNamed:@"sparkles"] identifier:nil handler:^(__unused UIAction *action){
        [NSUserDefaults.standardUserDefaults setBool:!NativeGlassEnabled() forKey:kNativeGlassPreference];
        action.state=NativeGlassEnabled()?UIMenuElementStateOn:UIMenuElementStateOff;
        for(UIScene *scene in UIApplication.sharedApplication.connectedScenes)if([scene isKindOfClass:UIWindowScene.class])
            for(UIWindow *window in ((UIWindowScene *)scene).windows)[window setNeedsLayout];
    }];
    toggle.state=NativeGlassEnabled()?UIMenuElementStateOn:UIMenuElementStateOff;
    NSMutableArray *actions=[local.children mutableCopy];[actions insertObject:toggle atIndex:0];
    return [UIMenu menuWithTitle:@"Lab · оформление" children:actions];
}
static NSString *Title(YMCNativeRoute route) {
    switch(route){
        case YMCNativeRouteDownloads:return @"Мои файлы";
        case YMCNativeRoutePlayer:return @"Локальный";
        case YMCNativeRouteQueue:return @"Файлы";
        case YMCNativeRouteSettings:return @"Lab";
    }
    return @"Lab";
}
static NSString *Symbol(YMCNativeRoute route) {
    return route==YMCNativeRouteSettings?@"slider.horizontal.3":route==YMCNativeRouteQueue?@"list.bullet":@"music.note.list";
}
@implementation YMCNativeBinding
- (void)refreshAccessory {
    UIViewController *host=self.host;if(!host||!host.isViewLoaded)return;
    NSString *title=self.active?@"Яндекс":Title(self.route);
    if(self.barItem){self.barItem.title=title;}
    if(self.button){[self.button setTitle:title forState:UIControlStateNormal];}
    if(self.route==YMCNativeRouteSettings){
        UIMenu *menu=Settings(host);
        self.barItem.menu=menu;self.button.menu=menu;self.button.showsMenuAsPrimaryAction=YES;
    }
}
- (void)removeLocal {
    if(!self.active)return;
    UIViewController *child=YMCNativeLocalController();
    if(child.parentViewController==self.host){
        // Never detach a child while its document picker is presenting.
        if(child.presentedViewController)return;
        YMCNativeLocalPause();
        [child willMoveToParentViewController:nil];
        [child beginAppearanceTransition:NO animated:NO];
        [child.view removeFromSuperview]; [child endAppearanceTransition];
        [child removeFromParentViewController];
    }
    [self.container removeFromSuperview];self.container=nil;self.active=NO;
    if(activeBinding==self)activeBinding=nil;
    [self refreshAccessory];
}
- (void)toggle {
    if(self.route==YMCNativeRouteSettings)return;
    if(self.active){[self removeLocal];return;}
    UIViewController *host=self.host;
    if(!host||!host.isViewLoaded||!host.view.window||host.presentedViewController)return;
    if(activeBinding&&activeBinding!=self)[activeBinding removeLocal];
    UIViewController *child=YMCNativeLocalController();if(child.parentViewController||child.presentedViewController)return;
    YMCLocalPage page=self.route==YMCNativeRouteDownloads?YMCLocalPageLibrary:self.route==YMCNativeRoutePlayer?YMCLocalPagePlayer:YMCLocalPageQueue;
    __weak typeof(self) weakSelf=self;
    YMCNativeLocalConfigure(page,^{[weakSelf removeLocal];});
    UIView *container=[UIView new];container.translatesAutoresizingMaskIntoConstraints=NO;container.backgroundColor=UIColor.blackColor;
    [host.view addSubview:container];self.container=container;
    UILayoutGuide *safe=host.view.safeAreaLayoutGuide;
    // Keep host navigation and the return affordance visible. Do not remove/reorder any host content.
    NSLayoutYAxisAnchor *top=self.accessory?self.accessory.bottomAnchor:safe.topAnchor;
    [NSLayoutConstraint activateConstraints:@[
        [container.topAnchor constraintEqualToAnchor:top constant:self.accessory?4:0],
        [container.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [container.leadingAnchor constraintEqualToAnchor:host.view.leadingAnchor],
        [container.trailingAnchor constraintEqualToAnchor:host.view.trailingAnchor]
    ]];
    [host addChildViewController:child];[child beginAppearanceTransition:YES animated:NO];
    child.view.translatesAutoresizingMaskIntoConstraints=NO;[container addSubview:child.view];
    [NSLayoutConstraint activateConstraints:@[
        [child.view.topAnchor constraintEqualToAnchor:container.topAnchor],[child.view.bottomAnchor constraintEqualToAnchor:container.bottomAnchor],
        [child.view.leadingAnchor constraintEqualToAnchor:container.leadingAnchor],[child.view.trailingAnchor constraintEqualToAnchor:container.trailingAnchor]
    ]];
    [child didMoveToParentViewController:host];[child endAppearanceTransition];
    self.active=YES;activeBinding=self;
    if(self.accessory)[host.view bringSubviewToFront:self.accessory];
    [self refreshAccessory];
}
@end

void YMCNativeAttach(UIViewController *host,YMCNativeRoute route) {
    if(!host||!host.isViewLoaded||!host.view.window||![NSThread isMainThread])return;
    YMCNativeBinding *binding=Binding(host);
    if(binding){
        if(binding.barItem && ![host.navigationItem.rightBarButtonItems containsObject:binding.barItem]){
            NSMutableArray *items=[host.navigationItem.rightBarButtonItems mutableCopy]?:[NSMutableArray array];
            [items addObject:binding.barItem];host.navigationItem.rightBarButtonItems=items;
        }
        [binding refreshAccessory];return;
    }
    binding=[YMCNativeBinding new];binding.host=host;binding.route=route;
    objc_setAssociatedObject(host,&kYMCNativeBinding,binding,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UINavigationController *nav=host.navigationController;
    if(nav&&nav.topViewController==host&&!nav.navigationBarHidden){
        UIBarButtonItem *item=route==YMCNativeRouteSettings
            ? [[UIBarButtonItem alloc]initWithTitle:Title(route) menu:Settings(host)]
            : [[UIBarButtonItem alloc]initWithTitle:Title(route) style:UIBarButtonItemStylePlain target:binding action:@selector(toggle)];
        item.accessibilityLabel=Title(route);binding.barItem=item;
        NSMutableArray *items=[host.navigationItem.rightBarButtonItems mutableCopy]?:[NSMutableArray array];
        [items addObject:item];host.navigationItem.rightBarButtonItems=items;
    }else{
        // Full-screen Swift controllers have no UIKit bar. Add a single native
        // glass control, constrained to the safe area of that controller only.
        UIVisualEffectView *glass=M3GlassCapsule();glass.translatesAutoresizingMaskIntoConstraints=NO;
        UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem];
        button.translatesAutoresizingMaskIntoConstraints=NO;[button setTitle:Title(route) forState:UIControlStateNormal];
        [button setImage:[UIImage systemImageNamed:Symbol(route)] forState:UIControlStateNormal];
        button.tintColor=UIColor.whiteColor;button.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
        [button addTarget:binding action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
        [glass.contentView addSubview:button];[host.view addSubview:glass];
        UILayoutGuide *safe=host.view.safeAreaLayoutGuide;
        [NSLayoutConstraint activateConstraints:@[
            [glass.topAnchor constraintEqualToAnchor:safe.topAnchor constant:4],[glass.centerXAnchor constraintEqualToAnchor:safe.centerXAnchor],
            [glass.heightAnchor constraintEqualToConstant:36],[glass.widthAnchor constraintLessThanOrEqualToAnchor:safe.widthAnchor constant:-24],
            [button.leadingAnchor constraintEqualToAnchor:glass.contentView.leadingAnchor constant:12],[button.trailingAnchor constraintEqualToAnchor:glass.contentView.trailingAnchor constant:-12],
            [button.topAnchor constraintEqualToAnchor:glass.contentView.topAnchor],[button.bottomAnchor constraintEqualToAnchor:glass.contentView.bottomAnchor]
        ]];
        binding.accessory=glass;binding.button=button;
    }
    [binding refreshAccessory];
}
void YMCNativeSelectLocal(UIViewController *host){YMCNativeBinding *binding=Binding(host);if(binding&&!binding.active)[binding toggle];}
void YMCNativeDetach(UIViewController *host){[Binding(host) removeLocal];}

static void HookRoute(NSString *name,YMCNativeRoute route) {
    Class cls=NSClassFromString(name);if(!cls||![cls isSubclassOfClass:UIViewController.class])return;
    // Use the original implementation for that exact class; never swizzle UIKit globally.
    SEL appear=@selector(viewDidAppear:);Method am=class_getInstanceMethod(cls,appear);
    SEL disappear=@selector(viewDidDisappear:);Method dm=class_getInstanceMethod(cls,disappear);
    if(!am||!dm)return;
    IMP original=method_getImplementation(am);
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *host,BOOL animated){
        ((void(*)(id,SEL,BOOL))original)(host,appear,animated);
        if([host isMemberOfClass:cls])YMCNativeAttach(host,route);
    });
    if(!class_addMethod(cls,appear,hook,method_getTypeEncoding(am)))class_replaceMethod(cls,appear,hook,method_getTypeEncoding(am));
    IMP old=method_getImplementation(dm);
    IMP gone=imp_implementationWithBlock(^(__unsafe_unretained UIViewController *host,BOOL animated){
        ((void(*)(id,SEL,BOOL))old)(host,disappear,animated);
        if([host isMemberOfClass:cls]&&!host.presentedViewController)YMCNativeDetach(host);
    });
    if(!class_addMethod(cls,disappear,gone,method_getTypeEncoding(dm)))class_replaceMethod(cls,disappear,gone,method_getTypeEncoding(dm));
}
// Only shape-compatible, explicitly observed player chrome. Never wrap or
// alter already-glass host content; no generic UIView hook or hit-test change.
@interface YMCNativeChrome : NSObject
@property(nonatomic,strong) UIVisualEffectView *glass;
@property(nonatomic,strong) UIColor *previousBackground;
@end
@implementation YMCNativeChrome
@end
static const char kYMCNativeChrome;
static BOOL HasHostEffect(UIView *view,UIView *ourGlass,NSUInteger depth) {
    if(depth>4)return NO;
    for(UIView *child in view.subviews){
        if(child==ourGlass)continue;
        NSString *name=NSStringFromClass(child.class);
        if([child isKindOfClass:UIVisualEffectView.class] || [name containsString:@"LiquidGlass"] || [name containsString:@"GlassBackground"])return YES;
        if(HasHostEffect(child,ourGlass,depth+1))return YES;
    }
    return NO;
}
static void StyleChrome(UIView *view){
    if(@available(iOS 26.0,*)){
        YMCNativeChrome *state=objc_getAssociatedObject(view,&kYMCNativeChrome);
        CGFloat w=view.bounds.size.width,h=view.bounds.size.height;
        BOOL suitable=view.window && w>=120 && h>=32 && h<=128 && w/h>=2.1;
        if(!NativeGlassEnabled()||!suitable||HasHostEffect(view,state.glass,0)){
            if(state.glass){[state.glass removeFromSuperview];if([view.backgroundColor isEqual:UIColor.clearColor])view.backgroundColor=state.previousBackground;objc_setAssociatedObject(view,&kYMCNativeChrome,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);}
            return;
        }
        if(!state){
            state=[YMCNativeChrome new];state.previousBackground=view.backgroundColor;
            state.glass=M3GlassCapsule();state.glass.userInteractionEnabled=NO;state.glass.accessibilityElementsHidden=YES;
            state.glass.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
            state.glass.frame=view.bounds;
            objc_setAssociatedObject(view,&kYMCNativeChrome,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [view insertSubview:state.glass atIndex:0];view.backgroundColor=UIColor.clearColor;
        }
        state.glass.frame=view.bounds;
    }
}
static void HookChrome(NSString *name){
    Class cls=NSClassFromString(name);if(!cls||![cls isSubclassOfClass:UIView.class])return;
    SEL layout=@selector(layoutSubviews);Method m=class_getInstanceMethod(cls,layout);if(!m)return;
    IMP old=method_getImplementation(m);
    IMP hook=imp_implementationWithBlock(^(__unsafe_unretained UIView *view){
        ((void(*)(id,SEL))old)(view,layout);
        if([view isMemberOfClass:cls])StyleChrome(view);
    });
    if(!class_addMethod(cls,layout,hook,method_getTypeEncoding(m)))class_replaceMethod(cls,layout,hook,method_getTypeEncoding(m));
}

void YMCInstallNativeIntegration(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        // Class names observed in the supplied Maple binary. Unknown variants
        // intentionally get no speculative hook or private selector calls.
        HookRoute(@"MusicCollectionLanding.DownloadsViewController",YMCNativeRouteDownloads);
        HookRoute(@"MusicLegacyMaple.YPProfileScreenViewController",YMCNativeRouteDownloads);
        HookRoute(@"MusicPlayerLandingMaple.PlayerViewController",YMCNativeRoutePlayer);
        HookRoute(@"MusicLegacyMaple.YPPlayerDetailsViewController",YMCNativeRoutePlayer);
        HookRoute(@"MusicLegacyMaple.YPPlayerListViewController",YMCNativeRouteQueue);
        HookRoute(@"MusicLegacyMaple.YPSettingsViewController",YMCNativeRouteSettings);
        HookRoute(@"MusicLegacyMaple.AudioSettingsViewController",YMCNativeRouteSettings);
        HookChrome(@"MusicLegacyMaple.MiniPlayerCapsuleView");
        HookChrome(@"MusicLegacyMaple.YPGenerativePlayerControlsView");
    });
}
