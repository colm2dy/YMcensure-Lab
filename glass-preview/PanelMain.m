// Simulator-only fixture. Includes the actual settings implementation so private
// views can be exercised without adding a production API or installing hooks.
#import <TargetConditionals.h>
#if !TARGET_OS_SIMULATOR
#error Panel preview must never be built into a device IPA
#endif
#import "../ios-tweak/YMCUI.m"

// No live service, authentication, audio, history or database implementation is
// linked. Unexpected calls into an action/backend stub fail the test.
static void Forbidden(NSString *name) {
    NSLog(@"Unexpected backend operation: %@", name);
    abort();
}
#define FORBID() Forbidden([NSString stringWithUTF8String:__func__])
NSString *const YMCExtrasChanged = @"YMCPanelFixtureExtrasChanged";
void YMCLogExt(NSString *text) { NSLog(@"[panel fixture] %@",text); }
NSInteger YMCProvisionDaysLeft(void) { return 12; }
static NSString *FixtureHostVersion=@"DEMO";
static BOOL FixtureHostVerified;
NSString *YMCAppVersion(void) { return FixtureHostVersion; }
BOOL YMCAppVersionVerified(void) { return FixtureHostVerified; }
static BOOL MockAnalyticsEnabled=YES;
static NSInteger MockBlockedCount;
BOOL YMCBlockAnalytics(void) { return MockAnalyticsEnabled; }
NSInteger YMCBlockedCount(void) { return MockBlockedCount; }
NSInteger YMCImportedLyricsCount(void) { return 0; }
NSString *YMCNowPlayingShareText(void) { FORBID(); return nil; }
static BOOL FixtureLyricsSearchEnabled;
static NSUInteger FixtureLyricsSourceReads,FixtureLyricsHistoryIntents;
void YMCShowHistory(UIViewController *p) {
    if(FixtureLyricsSearchEnabled){FixtureLyricsHistoryIntents++;return;}
    FORBID();
}
void YMCSetBlockAnalytics(BOOL on) { FORBID(); }
void YMCExportLikes(BOOL json,UIViewController *p,void(^done)(NSString *)) { FORBID(); }
NSDictionary *YMCDiagnostics(void) { FORBID(); return nil; }
NSString *YMCAnyReplacementURL(void) { FORBID(); return nil; }
NSInteger YMCHeadStatus(NSString *url) { FORBID(); return 0; }
NSString *YMCCensorReportText(void) { FORBID(); return nil; }
static BOOL FixtureOwnSubsEnabled;
static NSMutableDictionary *FixtureOwnSubs;
static NSUInteger FixtureOwnSubsReads,FixtureOwnSubsWrites,FixtureOwnSubsClears;
// Reserved .invalid names are inert text; no service, storage or audio.
static NSString *const FixtureOwnSubA=@"https://example.invalid/test-a";
static NSString *const FixtureOwnSubB=@"https://example.invalid/test-b";
static NSString *const FixtureOwnSubC=@"https://example.invalid/test-c";
NSString *YMCSeenIdForNowPlaying(void) {
    if(FixtureOwnSubsEnabled)return @"42:7";
    if(FixtureLyricsSearchEnabled)return @"42";
    FORBID();return nil;
}
NSString *YMCReplacementURL(NSString *tid) { FORBID(); return nil; }
NSString *YMCLyricsSource(void) {
    if(FixtureLyricsSearchEnabled){FixtureLyricsSourceReads++;return nil;}
    FORBID();return nil;
}
BOOL YMCSetLyricsSource(NSString *s) { FORBID(); return NO; }
NSDictionary *YMCUserLyrics(NSString *tid) { FORBID(); return nil; }
NSDictionary *YMCSourceLyrics(NSString *tid) { FORBID(); return nil; }
static BOOL FixtureManualLyricsEnabled;
static NSUInteger FixtureManualLyricsWrites;
static NSString *FixtureManualLyricsID,*FixtureManualLyricsPayload;
BOOL YMCSetUserLyrics(NSString *tid,NSString *t) {
    if(!FixtureManualLyricsEnabled){FORBID();return NO;}
    // No backend or clipboard. Only the exact synthetic save/delete calls
    // expected in the explicitly enabled fixture may pass this stub.
    NSCAssert([tid isEqual:@"42"]&&(!t||[t isEqual:@"DEMO_KEEP"]),@"Unexpected synthetic manual-text write");
    FixtureManualLyricsWrites++;
    FixtureManualLyricsID=[tid copy];FixtureManualLyricsPayload=[t copy];
    return YES;
}
NSInteger YMCImportLyricsDatabaseData(NSData *data) { FORBID(); return -1; }
NSString *YMCListURL(void) { FORBID(); return nil; }
void YMCSetListURL(NSString *s) { FORBID(); }
NSString *YMCExtraListURL(void) { FORBID(); return nil; }
void YMCSetExtraListURL(NSString *s) { FORBID(); }
NSString *YMCUserSubURL(NSString *tid) {
    if(!FixtureOwnSubsEnabled){FORBID();return nil;}
    NSCAssert([tid isEqual:@"42"],@"Own-reference lookup did not use the canonical fixture ID");
    FixtureOwnSubsReads++;
    return FixtureOwnSubs[tid];
}
BOOL YMCUserSubSet(NSString *tid,NSString *url) {
    if(!FixtureOwnSubsEnabled){FORBID();return NO;}
    NSCAssert([tid isEqual:@"42"]&&([url isEqual:FixtureOwnSubA]||[url isEqual:FixtureOwnSubB]),
              @"Unexpected synthetic own-reference write");
    FixtureOwnSubsWrites++;
    FixtureOwnSubs[tid]=[url copy];
    return YES;
}
void YMCUserSubsClear(void) {
    if(!FixtureOwnSubsEnabled){FORBID();return;}
    FixtureOwnSubsClears++;
    [FixtureOwnSubs removeAllObjects];
}
NSInteger YMCUserSubsCount(void) {
    if(!FixtureOwnSubsEnabled){FORBID();return 0;}
    return (NSInteger)FixtureOwnSubs.count;
}

static BOOL Arg(NSString *s) { return [NSProcessInfo.processInfo.arguments containsObject:s]; }
static void FlushLayout(void) {
    [gRoot.view setNeedsLayout]; [gRoot.view layoutIfNeeded];
    Redraw(); [gSheet layoutIfNeeded]; [gScroll layoutIfNeeded];
    [gStack layoutIfNeeded];
}
static CGFloat MaxShadowEdgeError;
static void CheckCapsule(void) {
    NSCAssert(gPill.superview == gPillHost && !gPillHost.clipsToBounds,@"Shadow must be outside the clipped material");
    NSCAssert(gPillHost.layer.shadowPath && gPill.clipsToBounds,@"Capsule shape missing");
    NSCAssert(CGRectEqualToRect(gPill.frame,gPillHost.bounds),@"Material escapes its capsule host");
    NSCAssert(fabs(gPill.layer.cornerRadius-MIN(gPill.bounds.size.width,gPill.bounds.size.height)/2)<.5,@"Material radius differs from capsule");
    // CoreGraphics' control-point bounding box can be larger than the drawn
    // path; compare the actual curve extent within half a physical pixel,
    // not exact CGFloat equality between independent geometry calculations.
    CGPathRef path=gPillHost.layer.shadowPath;
    CGRect actual=CGPathGetPathBoundingBox(path), host=gPillHost.bounds;
    CGFloat scale=MAX(1,gPillHost.traitCollection.displayScale);
    CGFloat epsilon=.5/scale;
    CGFloat delta=MAX(MAX(fabs(CGRectGetMinX(actual)-CGRectGetMinX(host)),fabs(CGRectGetMaxX(actual)-CGRectGetMaxX(host))),
                      MAX(fabs(CGRectGetMinY(actual)-CGRectGetMinY(host)),fabs(CGRectGetMaxY(actual)-CGRectGetMaxY(host))));
    MaxShadowEdgeError=MAX(MaxShadowEdgeError,delta);
    NSLog(@"Capsule shadow geometry: path=%@ host=%@ maxEdgeError=%.9f tolerance=%.9f",NSStringFromCGRect(actual),NSStringFromCGRect(host),delta,epsilon);
    NSCAssert(!CGRectIsEmpty(actual) && isfinite(delta) && delta<=epsilon,
        @"Shadow path mismatch: path=%@ host=%@ edgeError=%.9f tolerance=%.9f",NSStringFromCGRect(actual),NSStringFromCGRect(host),delta,epsilon);
    CGFloat inset=MIN(host.size.width,host.size.height)*.05;
    NSCAssert(CGPathContainsPoint(path,NULL,CGPointMake(CGRectGetMidX(host),CGRectGetMidY(host)),false) &&
              !CGPathContainsPoint(path,NULL,CGPointMake(CGRectGetMinX(host)+inset,CGRectGetMinY(host)+inset),false),
              @"Shadow path is not a rounded capsule");
    CGRect safe=UIEdgeInsetsInsetRect(gRoot.view.bounds,gRoot.view.safeAreaInsets);
    NSCAssert(CGRectContainsRect(CGRectInset(safe,-epsilon,-epsilon),gPillHost.frame),@"Capsule outside safe viewport: %@ vs %@",NSStringFromCGRect(gPillHost.frame),NSStringFromCGRect(safe));
}
static void CheckAction(UIControl *control, UIControlEvents event, SEL action) {
    NSArray<NSString *> *names=[control actionsForTarget:[YMCActions shared] forControlEvent:event];
    NSCAssert([names containsObject:NSStringFromSelector(action)],@"Missing production action: %@",NSStringFromSelector(action));
}
static double SheetComponent(double x){return x<=.04045?x/12.92:pow((x+.055)/1.055,2.4);}
static double SheetLuminance(double r,double g,double b){
    return .2126*SheetComponent(r)+.7152*SheetComponent(g)+.0722*SheetComponent(b);
}
typedef struct { CGFloat r,g,b,a; } SheetRGBA;
static BOOL SheetUnitComponent(CGFloat value){return isfinite(value)&&value>=0&&value<=1;}
static BOOL SheetReadRGBA(UIColor *color,UITraitCollection *traits,SheetRGBA *out) {
    if(!color||!traits||!out)return NO;
    UIColor *resolved=[color resolvedColorWithTraitCollection:traits];
    if(!resolved)return NO;
    CGColorRef cg=resolved.CGColor;
    CGColorSpaceRef space=cg?CGColorGetColorSpace(cg):NULL;
    CGColorSpaceModel model=space?CGColorSpaceGetModel(space):kCGColorSpaceModelUnknown;
    if(model==kCGColorSpaceModelPattern)return NO;
    // The UIKit conversion methods report success; never extract components
    // only as a side effect of NSCAssert (which may be disabled).
    SheetRGBA result={NAN,NAN,NAN,NAN};
    if(![resolved getRed:&result.r green:&result.g blue:&result.b alpha:&result.a]){
        // A genuine monochrome color may instead expose its gray component.
        // Do not approximate an unsupported chromatic color with grayscale.
        CGFloat white=NAN,alpha=NAN;
        if(model!=kCGColorSpaceModelMonochrome||
           ![resolved getWhite:&white alpha:&alpha])return NO;
        result=(SheetRGBA){white,white,white,alpha};
    }
    // This WCAG-style SDR estimate needs finite in-gamut sRGB/gray and
    // opacity components; don't invent a contrast result for other colors.
    if(!SheetUnitComponent(result.r)||!SheetUnitComponent(result.g)||
       !SheetUnitComponent(result.b)||!SheetUnitComponent(result.a))return NO;
    *out=result;
    return YES;
}
static double SheetContrastForColors(UIColor *fill,UIColor *ink,UIColor *sheetTint,UITraitCollection *traits) {
    SheetRGBA f={0},t={0},s={0};
    if(!SheetReadRGBA(fill,traits,&f)||!SheetReadRGBA(ink,traits,&t)||
       !SheetReadRGBA(sheetTint,traits,&s))return NAN; // fails existing >=4.5 checks
    // Worst extreme output behind BOTH actual custom fills. The native
    // material's own adaptation is not assumed, and this is not a sampled
    // screen-pixel measurement. Read the real sheet tint, then its passive
    // group's fill, in their actual compositing order.
    double backdrop=traits.userInterfaceStyle==UIUserInterfaceStyleLight?0:1;
    double br=s.r*s.a+backdrop*(1-s.a),bg=s.g*s.a+backdrop*(1-s.a),bb=s.b*s.a+backdrop*(1-s.a);
    double l=SheetLuminance(f.r*f.a+br*(1-f.a),f.g*f.a+bg*(1-f.a),f.b*f.a+bb*(1-f.a));
    double text=SheetLuminance(t.r,t.g,t.b);
    return (MAX(l,text)+.05)/(MIN(l,text)+.05);
}
static double SheetFillContrast(UIColor *fill,UIColor *ink,UITraitCollection *traits) {
    return SheetContrastForColors(fill,ink,M3GlassTestContentTint(gSheet),traits);
}
static void CheckSheetContrastInputs(void) {
    UITraitCollection *light=[UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleLight];
    UITraitCollection *dark=[UITraitCollection traitCollectionWithUserInterfaceStyle:UIUserInterfaceStyleDark];
    UIColor *white=[UIColor colorWithRed:1 green:1 blue:1 alpha:1];
    UIColor *black=[UIColor colorWithRed:0 green:0 blue:0 alpha:1];
    UIColor *clear=[UIColor colorWithWhite:0 alpha:0];
    double colorRatio=SheetContrastForColors(white,black,clear,light);
    double grayRatio=SheetContrastForColors([UIColor colorWithWhite:1 alpha:1],[UIColor colorWithWhite:0 alpha:1],clear,light);
    NSCAssert(fabs(colorRatio-21)<1e-4&&fabs(grayRatio-colorRatio)<1e-4,@"RGB and monochrome contrast must agree");
    SheetRGBA middle={0};
    NSCAssert(SheetReadRGBA([UIColor colorWithWhite:.5 alpha:.75],light,&middle)&&
              fabs(middle.r-middle.g)<1e-4&&fabs(middle.g-middle.b)<1e-4&&fabs(middle.a-.75)<1e-6,
              @"Monochrome conversion lost its neutral channels or opacity");
    double redRatio=SheetContrastForColors(white,[UIColor colorWithRed:1 green:0 blue:0 alpha:1],clear,light);
    NSCAssert(fabs(redRatio-1.05/.2626)<1e-4&&redRatio<4.5,@"Chromatic contrast calculation changed");
    // White sheet tint at .5 over a black backdrop, then black group fill
    // at .5, produces .25 sRGB; verify the original compositing order.
    double twoFills=SheetContrastForColors([UIColor colorWithWhite:0 alpha:.5],white,[UIColor colorWithWhite:1 alpha:.5],light);
    NSCAssert(fabs(twoFills-1.05/(.0508760882+.05))<1e-4,@"Sheet/group compositing order changed");
    UIColor *dynamic=[UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traits){
        return traits.userInterfaceStyle==UIUserInterfaceStyleLight?white:black;
    }];
    NSCAssert(fabs(SheetContrastForColors(dynamic,black,clear,light)-21)<1e-4&&
              fabs(SheetContrastForColors(dynamic,black,clear,dark)-1)<1e-4,@"Contrast ignored explicit color traits");

    // A real synthetic two-color pattern is not a single RGB/gray fill.
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(2,2)];
    UIImage *tile=[renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        CGContextSetFillColorWithColor(ctx.CGContext,black.CGColor);
        CGContextFillRect(ctx.CGContext,CGRectMake(0,0,2,2));
        CGContextSetFillColorWithColor(ctx.CGContext,white.CGColor);
        CGContextFillRect(ctx.CGContext,CGRectMake(0,0,1,1));
    }];
    UIColor *pattern=[UIColor colorWithPatternImage:tile];
    double unsupported=SheetContrastForColors(pattern,black,clear,light);
    NSCAssert(isnan(unsupported)&&!(unsupported>=4.5)&&
              isnan(SheetContrastForColors(white,pattern,clear,light))&&
              isnan(SheetContrastForColors(white,black,pattern,light)),@"Unsupported color must not pass contrast");
    NSCAssert(isnan(SheetContrastForColors(nil,black,clear,light))&&
              isnan(SheetContrastForColors(white,nil,clear,light))&&
              isnan(SheetContrastForColors(white,black,nil,light)),@"Missing color must not pass contrast");
    NSCAssert(!SheetUnitComponent(NAN)&&!SheetUnitComponent(INFINITY)&&
              !SheetUnitComponent(-.1)&&!SheetUnitComponent(1.1),@"Invalid SDR components must be refused");
}
static void CheckSheetGlass(void) {
    NSMutableArray<UIVisualEffectView *> *groups=[NSMutableArray array];
    for(UIView *item in gStack.arrangedSubviews)if([item isKindOfClass:UIVisualEffectView.class])
        [groups addObject:(UIVisualEffectView *)item];
    NSCAssert(groups.count==4,@"Actual grouped content inventory changed");
    M3GlassTestSetReduceTransparency(gSheet,NO);
    for(UIVisualEffectView *group in groups)M3GlassTestSetReduceTransparency(group,NO);
    if(@available(iOS 26.0,*)){
        NSCAssert([gSheet.effect isKindOfClass:UIGlassEffect.class] && !((UIGlassEffect *)gSheet.effect).interactive,
                  @"Actual settings sheet must be one noninteractive native lens");
    } else NSCAssert([gSheet.effect isKindOfClass:UIBlurEffect.class],@"Legacy sheet material missing");
    NSCAssert(gSheet.alpha==1 && gSheet.clipsToBounds && gSheet.layer.shadowOpacity==0 &&
        gSheet.layer.maskedCorners==(kCALayerMinXMinYCorner|kCALayerMaxXMinYCorner) &&
        fabs(gSheet.layer.cornerRadius-28)<.5,@"Sheet clipping, corners or opacity changed");
    NSCAssert((gSheet.traitCollection.userInterfaceStyle==UIUserInterfaceStyleLight)==Arg(@"--light"),@"Sheet style did not match fixture");
    for(UIVisualEffectView *group in groups){
        NSCAssert(group.effect==nil && group.alpha==1 && group.clipsToBounds,@"Nested group became a second lens");
        UIColor *fill=group.contentView.backgroundColor;
        double contrast=SheetFillContrast(fill,group==gStatusCard?gStatusTitle.textColor:M3(@"onSurfaceVariant"),group.traitCollection);
        NSCAssert(contrast>=4.5,@"Group text contrast %.3f",contrast);
        if(group!=gStatusCard)NSCAssert(SheetFillContrast(fill,M3(@"primary"),group.traitCollection)>=4.5,@"Group accent contrast insufficient");
    }
    NSArray<UIVisualEffectView *> *all=[@[gSheet] arrayByAddingObjectsFromArray:groups];
    for(UIVisualEffectView *surface in all){
        M3GlassTestSetReduceTransparency(surface,YES);
        CGFloat r,g,b,a;
        NSCAssert(surface.effect==nil && surface.alpha==1 && [surface.contentView.backgroundColor getRed:&r green:&g blue:&b alpha:&a] && a>.999,
                  @"Reduce Transparency left a translucent material");
        M3GlassTestSetReduceTransparency(surface,NO);
    }
    if(@available(iOS 26.0,*))NSCAssert([gSheet.effect isKindOfClass:UIGlassEffect.class],@"Native sheet did not restore");
    else NSCAssert([gSheet.effect isKindOfClass:UIBlurEffect.class],@"Legacy sheet did not restore");
    for(UIVisualEffectView *group in groups)NSCAssert(group.effect==nil,@"Group gained a lens during restoration");
}
static CGFloat ColorAlpha(UIColor *color) {
    NSCAssert(color!=nil,@"Density material color missing");
    return CGColorGetAlpha(color.CGColor);
}
static void CheckSliderValue(CGFloat expected) {
    FlushLayout();
    NSCAssert([gPanelTransparencySlider isKindOfClass:UISlider.class]&&gPanelTransparencySlider.continuous&&
        gPanelTransparencySlider.minimumValue==0&&gPanelTransparencySlider.maximumValue==1,@"Material control is not a continuous native slider");
    NSCAssert(fabs(PanelTransparencyChoice()-expected)<1e-7&&fabs(gPanelTransparencySlider.value-expected)<1e-7,@"Saved material value and native thumb disagree");
    CheckAction(gPanelTransparencySlider,UIControlEventValueChanged,@selector(panelTransparencyChanged:));
    NSString *percent=[NSString stringWithFormat:@"%ld%%",(long)lround(expected*100)];
    NSCAssert(gPanelTransparencySlider.isAccessibilityElement,@"Slider accessibility element is disabled");
    NSCAssert([gPanelTransparencySlider.accessibilityLabel isEqualToString:@"Прозрачность панели"],@"Unexpected slider AX label: %@",gPanelTransparencySlider.accessibilityLabel);
    BOOL overridden=PanelTransparencySystemOverride();
    NSString *expectedAX=overridden?[percent stringByAppendingString:@", сохранённое значение. Сейчас прозрачность задают системные настройки."]:percent;
    NSCAssert(gPanelTransparencySlider.enabled&&gPanelTransparencySlider.systemMaterialOverride==overridden&&
        [gPanelTransparencySlider.accessibilityValue isEqualToString:expectedAX],
        @"Slider AX value=%@ expected=%@ native=%.9f",gPanelTransparencySlider.accessibilityValue,expectedAX,gPanelTransparencySlider.value);
    NSCAssert((gPanelTransparencySlider.accessibilityTraits&UIAccessibilityTraitAdjustable)!=0,@"Slider AX traits=%llu omitted adjustable",(unsigned long long)gPanelTransparencySlider.accessibilityTraits);
    NSCAssert([gPanelTransparencyValue.text isEqualToString:percent],@"Slider displayed value=%@ expected=%@",gPanelTransparencyValue.text,percent);
    NSCAssert(gPanelTransparencySlider.bounds.size.height>=43.5&&gPanelTransparencySlider.bounds.size.width>=44,@"Slider target is too small");
    if(Arg(@"--large"))NSCAssert(gPanelTransparencyHeader.axis==UILayoutConstraintAxisVertical,@"Transparency heading/value did not reflow");
}
static void MoveTransparency(CGFloat value) {
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    CGRect oldSheet=gSheet.frame;
    gPanelTransparencySlider.value=(float)value;
    CGFloat exact=gPanelTransparencySlider.value;
    [gPanelTransparencySlider sendActionsForControlEvents:UIControlEventValueChanged];
    NSCAssert([ud doubleForKey:kPanelTransparencyKey]==(double)exact,@"Continuous event rounded or lost the exact native value");
    NSCAssert(CGRectEqualToRect(oldSheet,gSheet.frame),@"Slider event caused synchronous sheet relayout");
    CheckSliderValue(exact);
}
static void CheckPanelTransparency(void) {
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    CGFloat fractional=(CGFloat)(float).37125;
    CheckSliderValue(Arg(@"--transparency-restore")?fractional:.5);
    // Exercise previous enum migration and invalid preference repair.
    for(NSNumber *old in @[@0,@1,@2]){
        [ud removeObjectForKey:kPanelTransparencyKey];[ud setObject:old forKey:kPanelDensityKey];
        CheckSliderValue(old.doubleValue/2);
        NSCAssert([ud doubleForKey:kPanelTransparencyKey]==old.doubleValue/2,@"Legacy material preference not migrated");
    }
    [ud setDouble:1.75 forKey:kPanelTransparencyKey];CheckSliderValue(1);
    [ud setDouble:-.25 forKey:kPanelTransparencyKey];CheckSliderValue(0);
    [ud setObject:@"invalid" forKey:kPanelTransparencyKey];CheckSliderValue(.5);
    NSCAssert(M3ClampPanelTransparency(NAN)==.5&&M3ClampPanelTransparency(INFINITY)==.5,@"Invalid nonfinite transparency not clamped");
    // Exercise the real native slider's explicit accessibility actions.
    MoveTransparency(.5);
    [gPanelTransparencySlider accessibilityIncrement];
    CGFloat incremented=gPanelTransparencySlider.value;
    NSCAssert(incremented>.5&&[ud doubleForKey:kPanelTransparencyKey]==(double)incremented,@"VoiceOver increment did not change/persist the native slider");
    [gPanelTransparencySlider accessibilityDecrement];
    CGFloat decremented=gPanelTransparencySlider.value;
    NSCAssert(decremented<incremented&&[ud doubleForKey:kPanelTransparencyKey]==(double)decremented,@"VoiceOver decrement did not change/persist the native slider");
    // Six 5% decrements from Float32 0.30 used to persist ~7.45e-9,
    // requiring another ValueChanged at the already announced 0% endpoint.
    MoveTransparency(.30f);
    __block NSUInteger axEvents=0;
    UIAction *observeAX=[UIAction actionWithHandler:^(UIAction *action){ axEvents++; }];
    [gPanelTransparencySlider addAction:observeAX forControlEvents:UIControlEventValueChanged];
    for(int i=0;i<6;i++)[gPanelTransparencySlider accessibilityDecrement];
    NSCAssert(gPanelTransparencySlider.value==0.f&&[ud doubleForKey:kPanelTransparencyKey]==0.0&&axEvents==6,@"VoiceOver did not reach exact minimum on its sixth step");
    [gPanelTransparencySlider accessibilityDecrement];
    NSCAssert(axEvents==6,@"VoiceOver emitted ValueChanged at its minimum");
    // Keep an ordinary finger-set fractional value; only the AX step snaps.
    float nearUpper=nextafterf(.95f,0.f);
    MoveTransparency(nearUpper);
    NSCAssert(gPanelTransparencySlider.value==nearUpper,@"Finger value snapped to a preset");
    axEvents=0;
    [gPanelTransparencySlider accessibilityIncrement];
    NSCAssert(gPanelTransparencySlider.value==1.f&&[ud doubleForKey:kPanelTransparencyKey]==1.0&&axEvents==1,@"VoiceOver failed to reach exact maximum");
    [gPanelTransparencySlider accessibilityIncrement];
    NSCAssert(axEvents==1,@"VoiceOver emitted ValueChanged at its maximum");
    [gPanelTransparencySlider removeAction:observeAX forControlEvents:UIControlEventValueChanged];
    BOOL light=Arg(@"--light");
    UIVisualEffectView *normalGroup=nil;
    for(UIView *item in gStack.arrangedSubviews)if([item isKindOfClass:UIVisualEffectView.class]&&item!=gStatusCard){normalGroup=(UIVisualEffectView *)item;break;}
    NSCAssert(normalGroup!=nil,@"Material content group missing");
    NSArray *surfaces=@[gSheet,gStatusCard,normalGroup];
    CGFloat lastSheet=2,lastGroup=2,lastScrim=2;
    for(NSNumber *v in @[@0,@.125,@.25,@.375,@.5,@.625,@.75,@.875,@1]){
        CGFloat value=v.doubleValue;MoveTransparency(value);
        CGFloat sheet=ColorAlpha(M3GlassTestContentTint(gSheet)),group=ColorAlpha(normalGroup.contentView.backgroundColor),scrim=ColorAlpha(gScrim.backgroundColor);
        NSCAssert(sheet<lastSheet&&group<lastGroup&&scrim<lastScrim,@"Fractional positions did not progressively reveal backdrop");
        lastSheet=sheet;lastGroup=group;lastScrim=scrim;
        CGFloat expectedSheet=light?M3InterpolatePanelTransparency(value,.29,.24,.20):M3InterpolatePanelTransparency(value,.40,.32,.25);
        CGFloat expectedGroup=light?M3InterpolatePanelTransparency(value,.94,.90,.86):M3InterpolatePanelTransparency(value,.84,.74,.68);
        NSCAssert(fabs(sheet-expectedSheet)<.005&&fabs(group-expectedGroup)<.005,@"Live interpolation differs from original anchors");
        NSCAssert(gSheet.alpha==1&&normalGroup.effect==nil&&normalGroup.alpha==1,@"Continuous slider changed lens/ancestor opacity");
        if(@available(iOS 26.0,*))NSCAssert([gSheet.effect isKindOfClass:UIGlassEffect.class],@"Slider replaced native glass");
        else NSCAssert([gSheet.effect isKindOfClass:UIBlurEffect.class],@"Slider replaced legacy blur");
        NSCAssert(SheetFillContrast(normalGroup.contentView.backgroundColor,M3(@"onSurfaceVariant"),normalGroup.traitCollection)>=4.5&&
            SheetFillContrast(normalGroup.contentView.backgroundColor,M3(@"primary"),normalGroup.traitCollection)>=4.5&&
            SheetFillContrast(gStatusCard.contentView.backgroundColor,gStatusTitle.textColor,gStatusCard.traitCollection)>=4.5,@"Fractional material contrast below 4.5");
    }
    // Local simulation of Reduce Transparency; system preferences unchanged.
    // Exercise both the actual panel policy and opaque material seams.
    gPanelTestReduceTransparencyPolicy=1;
    for(UIVisualEffectView *surface in surfaces)M3GlassTestSetReduceTransparency(surface,YES);
    MoveTransparency(.25);
    NSCAssert(!gPanelTransparencyHint.hidden&&gPanelTransparencySlider.systemMaterialOverride,
        @"Opaque policy did not expose saved-value explanation");
    [gPanelTransparencySlider accessibilityIncrement];
    CGFloat opaqueChoice=gPanelTransparencySlider.value;
    NSCAssert(opaqueChoice>.25&&[ud doubleForKey:kPanelTransparencyKey]==(double)opaqueChoice,
        @"Opaque policy prevented adjusting the saved native value");
    CheckSliderValue(opaqueChoice);
    for(UIVisualEffectView *surface in surfaces)NSCAssert(surface.effect==nil&&ColorAlpha(surface.contentView.backgroundColor)>.999,@"Slider weakened opaque override");
    MoveTransparency(fractional);
    for(UIVisualEffectView *surface in surfaces){
        NSCAssert(surface.effect==nil&&surface.alpha==1&&ColorAlpha(surface.contentView.backgroundColor)>.999,@"Fractional slider weakened opaque fallback");
        M3GlassTestSetReduceTransparency(surface,NO);
    }
    gPanelTestReduceTransparencyPolicy=-1;
    FlushLayout();CheckSliderValue(fractional);
    NSCAssert(PanelTransparencyChoice()==fractional&&!gPanelTransparencySlider.systemMaterialOverride&&gPanelTransparencyHint.hidden,
        @"Opaque policy removal did not restore exact normal slider semantics");
    if(@available(iOS 17.0,*)){
        gRoot.traitOverrides.accessibilityContrast=UIAccessibilityContrastHigh;
        FlushLayout();CheckSliderValue(fractional);
        NSCAssert(gSheet.traitCollection.accessibilityContrast==UIAccessibilityContrastHigh&&!gPanelTransparencyHint.hidden,@"Increase Contrast override not active");
        M3GlassTestSetReduceTransparency(gSheet,NO);M3GlassTestSetReduceTransparency(normalGroup,NO);
        NSCAssert(fabs(ColorAlpha(M3GlassTestContentTint(gSheet))-.68)<.005&&fabs(ColorAlpha(normalGroup.contentView.backgroundColor)-.98)<.005,@"Increase Contrast material too transparent");
        [gPanelTransparencySlider accessibilityIncrement];
        CGFloat contrastChoice=gPanelTransparencySlider.value;
        NSCAssert(contrastChoice>fractional&&[ud doubleForKey:kPanelTransparencyKey]==(double)contrastChoice,
            @"Increase Contrast prevented adjusting the saved native value");
        CheckSliderValue(contrastChoice);
        NSCAssert(fabs(ColorAlpha(M3GlassTestContentTint(gSheet))-.68)<.005&&fabs(ColorAlpha(normalGroup.contentView.backgroundColor)-.98)<.005,
            @"Adjusting saved level weakened Increase Contrast");
        gRoot.traitOverrides.accessibilityContrast=UIAccessibilityContrastNormal;
        FlushLayout();CheckSliderValue(contrastChoice);
        M3GlassTestSetReduceTransparency(gSheet,NO);M3GlassTestSetReduceTransparency(normalGroup,NO);
        CGFloat restored=light?M3InterpolatePanelTransparency(contrastChoice,.29,.24,.20):M3InterpolatePanelTransparency(contrastChoice,.40,.32,.25);
        NSCAssert(gPanelTransparencyHint.hidden&&!gPanelTransparencySlider.systemMaterialOverride&&fabs(ColorAlpha(M3GlassTestContentTint(gSheet))-restored)<.005,@"Exact material did not restore after Increase Contrast");
    }
    CGFloat requested=Arg(@"--transparency-dense")?0:Arg(@"--transparency-transparent")?1:
        (Arg(@"--transparency-fractional")||Arg(@"--transparency-restore"))?fractional:.5;
    MoveTransparency(requested);CheckSheetGlass();
    NSLog(@"DEMO transparency=%.9f sheetTint=%.3f groupFill=%.3f scrim=%.3f",PanelTransparencyChoice(),ColorAlpha(M3GlassTestContentTint(gSheet)),ColorAlpha(normalGroup.contentView.backgroundColor),ColorAlpha(gScrim.backgroundColor));
}
// Count only explicit close controls in our own test sheet. The backdrop
// and VoiceOver Escape remain valid alternatives, not duplicate buttons.
static void CollectSheetCloseControls(UIView *view, NSMutableArray<UIButton *> *found) {
    if([view isKindOfClass:UIButton.class]){
        UIButton *b=(UIButton *)view;
        if([[b actionsForTarget:[YMCActions shared] forControlEvent:UIControlEventTouchUpInside] containsObject:NSStringFromSelector(@selector(closePanel))])
            [found addObject:b];
    }
    for(UIView *child in view.subviews)CollectSheetCloseControls(child,found);
}
static CGRect CheckPinnedClose(UIButton *button) {
    // All supported phone fixtures have room for a pinned exit and body;
    // a tiny resizable viewport instead keeps the same control inline.
    NSCAssert(button==gSheetCloseButton&&gSheetChrome.superview==gSheet.contentView&&button.superview==gSheetChrome,@"Close is not pinned");
    NSCAssert(button.isAccessibilityElement&&[button.accessibilityLabel isEqual:@"Закрыть настройки"]&&
              button.enabled&&button.bounds.size.width>=44&&button.bounds.size.height>=44,@"Close AX/target changed");
    CGRect f=[button convertRect:button.bounds toView:gWindow];
    CGRect safe=[gRoot.view convertRect:gRoot.view.safeAreaLayoutGuide.layoutFrame toView:gWindow];
    CGRect viewport=[gScroll convertRect:gScroll.bounds toView:gWindow];
    NSCAssert(CGRectContainsRect(CGRectInset(safe,-.5,-.5),f)&&CGRectGetMaxY(f)<=CGRectGetMinY(viewport)+.5,
              @"Close outside safe area or masking scroll controls");
    // The preview disables root hit-testing for the rest of the fixture.
    // Enable it only for this synchronous query, without delivering a touch.
    BOOL interaction=gRoot.view.userInteractionEnabled;
    gRoot.view.userInteractionEnabled=YES;
    UIView *hit=[gWindow hitTest:CGPointMake(CGRectGetMidX(f),CGRectGetMidY(f)) withEvent:nil];
    gRoot.view.userInteractionEnabled=interaction;
    NSCAssert(hit==button||[hit isDescendantOfView:button],@"Close not reachable at visible center");
    return f;
}
static void SettleUnanimatedFixtureSheet(void);
static void CheckCloseFallbackAtBottom(UIButton *button) {
    // At the bottom, keep the initiating/visible scrolled action preferred.
    NSCAssert(VisibleSheetFocus(gSettingsChannel)&&VisibleSheetFocus(button),@"Both exits must be reachable");
    UIView *ordinary=UnderlyingFocusTarget();
    NSCAssert(ordinary&&ordinary!=button&&VisibleSheetFocus(ordinary),@"Pinned exit displaced a visible settings target");
    CGPoint bottom=gScroll.contentOffset;

    // Force no accessible gStack target, without changing its layout or
    // synthesizing a different close action. Only our actual close remains.
    BOOL hidden=gStack.accessibilityElementsHidden;
    gStack.accessibilityElementsHidden=YES;
    NSCAssert(!FirstVisibleSheetFocus(gStack,YES)&&!FirstVisibleSheetFocus(gStack,NO)&&
              UnderlyingFocusTarget()==button,@"No visible settings target must fall back to the pinned exit");
    button.enabled=NO;
    NSCAssert(!VisibleSheetFocus(button)&&!UnderlyingFocusTarget(),@"Disabled close accepted as focus");
    button.enabled=YES;
    gSheetChrome.hidden=YES;
    NSCAssert(!VisibleSheetFocus(button)&&!UnderlyingFocusTarget(),@"Hidden chrome accepted as focus");
    gSheetChrome.hidden=NO;

    // Exercise the visibility path used by a short window's inline strip.
    // Reparent only in the isolated fixture; production LayoutSheet restores
    // the real pinned arrangement below. This is not a resizable-window test.
    CGRect originalStrip=gSheetChrome.frame;
    [gScroll addSubview:gSheetChrome];
    gSheetChrome.frame=CGRectMake(0,0,gScroll.bounds.size.width,originalStrip.size.height);
    [gScroll setContentOffset:CGPointZero animated:NO];
    [gSheetChrome layoutIfNeeded];
    NSCAssert(VisibleSheetFocus(button)&&UnderlyingFocusTarget()==button,@"Inline visible close not eligible");
    [gScroll setContentOffset:bottom animated:NO];
    NSCAssert(!VisibleSheetFocus(button)&&!UnderlyingFocusTarget(),@"Offscreen inline close accepted as focus");
    [gSheet.contentView addSubview:gSheetChrome];
    gSheetChrome.frame=originalStrip;
    [gSheetChrome layoutIfNeeded];
    NSCAssert(UnderlyingFocusTarget()==button,@"Restored pinned exit lost focus eligibility");
    gStack.accessibilityElementsHidden=hidden;
    LayoutSheet();
    CheckPinnedClose(button);
    NSCAssert(gScroll.contentOffset.y>0,@"Fallback test lost the scroll position");
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gSheetOpen&&gSheet.hidden,@"Pinned close did not dismiss the real sheet");
    NSCAssert([gPillHost accessibilityActivate],@"Could not reopen the sheet after using the pinned close");
    SettleUnanimatedFixtureSheet();
    NSCAssert(gSheetOpen&&!gSheet.hidden&&VisibleSheetFocus(button),@"Pinned exit lost on reopening");
}
static void CheckGeometry(BOOL large, BOOL landscape) {
    SettleUnanimatedFixtureSheet();
    CGRect root=gRoot.view.bounds, sheet=gSheet.frame;
    UIEdgeInsets safe=gRoot.view.safeAreaInsets;
    NSCAssert(landscape ? root.size.width>root.size.height : root.size.height>root.size.width,@"Actual geometry does not match scenario");
    NSCAssert(gSheetOpen && gSheet.accessibilityViewIsModal && gPillHost.accessibilityElementsHidden,@"Modal state incorrect");
    NSCAssert(CGRectContainsRect(CGRectInset(root,-1,-1),sheet) && CGRectGetMinY(sheet)>=safe.top-1,@"Sheet escaped safe viewport");
    NSCAssert(gSheet.clipsToBounds && gStatusCard.clipsToBounds,@"Glass content is not clipped");
    CheckSheetGlass();
    NSCAssert(CGRectGetMinX(gScroll.frame)>=safe.left-1 && CGRectGetMaxX(gScroll.frame)<=root.size.width-safe.right+1,@"Scroll viewport overlaps horizontal safe area");
    NSCAssert(gScroll.contentSize.height>gScroll.bounds.size.height,@"Scenario did not exercise scrollable content");
    NSCAssert(gSettingsButtons.count>0 && gSettingsPairs.count==3 && gSettingsSwitchRows.count>=4,@"Missing real settings elements");
    NSCAssert(large==UIContentSizeCategoryIsAccessibilityCategory(gRoot.traitCollection.preferredContentSizeCategory),@"Actual preferred-content-size trait mismatch");
    if (large) {
        NSCAssert(gSheetTitle.font.pointSize>M3Font(@"headlineSmall").pointSize,@"Actual sheet title did not scale");
        NSCAssert(gInfoRow.axis==UILayoutConstraintAxisVertical,@"Status chips did not reflow");
        for (UIStackView *r in gSettingsSwitchRows) NSCAssert(r.axis==UILayoutConstraintAxisVertical,@"Settings switch row did not reflow");
        for (UIStackView *r in gSettingsPairs) NSCAssert(r.axis==UILayoutConstraintAxisVertical,@"Action pair did not reflow");
    }
    NSMutableArray<M3Button *> *buttons=[gSettingsButtons mutableCopy];
    [buttons addObjectsFromArray:@[gSettingsAuthor,gSettingsChannel]];
    for (UIStackView *pair in gSettingsPairs) [buttons addObjectsFromArray:(NSArray<M3Button *> *)pair.arrangedSubviews];
    for(M3Button *b in buttons) {
        NSCAssert(b.window==gWindow && b.allTargets.count>0,@"Real action missing");
        NSCAssert(b.bounds.size.height>=43.5,@"Undersized tap target");
        NSCAssert(CGRectContainsRect(CGRectInset(b.bounds,-1,-1),b.titleLabel.frame),@"Button text escapes the control");
    }
    NSArray<NSString *> *actions=@[@"copyTrack:",@"findLyrics:",@"ownLyrics:",@"lyricsSource:",@"importLyricsDatabase:",@"openHistory",@"shareLog"];
    NSCAssert(gSettingsButtons.count==actions.count,@"Action inventory changed");
    for(NSUInteger i=0;i<actions.count;i++)
        CheckAction(gSettingsButtons[i],UIControlEventTouchUpInside,NSSelectorFromString(actions[i]));
    NSCAssert([gSettingsButtons.lastObject.currentTitle isEqual:@"Отчёт по журналу"]&&
              [gSettingsButtons.lastObject.accessibilityHint containsString:@"без исходных строк"],
              @"Log action must clearly describe sanitized sharing");
    NSArray<NSArray<NSString *> *> *pairActions=@[@[@"selfTest:",@"refresh"],@[@"exportLikes:",@"reportCensor:"],@[@"listSource:",@"userSubs:"]];
    for(NSUInteger i=0;i<pairActions.count;i++) {
        NSArray *items=gSettingsPairs[i].arrangedSubviews;
        NSCAssert(items.count==pairActions[i].count,@"Paired action inventory changed");
        for(NSUInteger j=0;j<items.count;j++)
            CheckAction(items[j],UIControlEventTouchUpInside,NSSelectorFromString(pairActions[i][j]));
    }
    CheckAction(gSettingsAuthor,UIControlEventTouchUpInside,@selector(openChannel));
    CheckAction(gSettingsChannel,UIControlEventTouchUpInside,@selector(openChannel));
    CheckAction(gSwMain,UIControlEventValueChanged,@selector(mainChanged:));
    CheckAction(gSwRevive,UIControlEventValueChanged,@selector(reviveChanged:));
    CheckAction(gSwMarks,UIControlEventValueChanged,@selector(marksChanged:));
    CheckAction(gSwBlock,UIControlEventValueChanged,@selector(blockChanged:));
    if(@available(iOS 26.0,*))CheckAction(gSwGlass,UIControlEventValueChanged,@selector(nativeGlassChanged:));
    NSMutableArray<UIButton *> *exits=[NSMutableArray new];
    CollectSheetCloseControls(gSheet.contentView,exits);
    NSCAssert(exits.count==1,@"Sheet must expose exactly one close button");
    CGRect closeBefore=CheckPinnedClose(exits.firstObject);
    CGPoint bottom=CGPointMake(0,MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height+gScroll.adjustedContentInset.bottom));
    [gScroll setContentOffset:bottom animated:NO];
    CGRect channel=[gSettingsChannel convertRect:gSettingsChannel.bounds toView:gScroll];
    CGRect visible=gScroll.bounds;
    visible.size.height-=gScroll.adjustedContentInset.bottom;
    NSCAssert(CGRectContainsRect(CGRectInset(visible,-1,-1),channel),@"Last action is not reachable");
    NSCAssert(gScroll.contentOffset.y>0&&CGRectEqualToRect(closeBefore,CheckPinnedClose(exits.firstObject)),
              @"Scrolling moved the only exit");
    CheckCloseFallbackAtBottom(exits.firstObject);
    [gScroll setContentOffset:CGPointZero animated:NO];
    CheckCapsule();
    // Change the actual size and position, then restore it. A genuinely
    // stale path must fail even though normal subpixel rounding is allowed.
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    CGRect expanded=gPillHost.frame;
    [defaults setInteger:-1 forKey:kDockKey];
    LayoutPill(); CheckCapsule();
    NSCAssert(gPillLabel.hidden && gPillHost.frame.size.width<expanded.size.width,
              @"Docked capsule did not collapse");
    [defaults setInteger:0 forKey:kDockKey];
    LayoutPill(); CheckCapsule();
    NSCAssert(!gPillLabel.hidden && fabs(gPillHost.frame.size.width-expanded.size.width)<.5,
              @"Capsule did not restore its original width");
}
static NSString *DialogBody(void) {
    NSMutableString *body=[NSMutableString string];
    for(NSUInteger i=0;i<14;i++)
        [body appendFormat:@"Локальная проверка %lu. Длинное сообщение должно быть полностью доступно при прокрутке.\n",(unsigned long)i+1];
    return body;
}
static YMCDialogContentHost *CheckDialogLayout(BOOL expectOverflow) {
    [gRoot.view setNeedsLayout];[gRoot.view layoutIfNeeded];
    NSCAssert(gDlg!=nil && gDlg.accessibilityViewIsModal && gSheet.accessibilityElementsHidden && gPillHost.accessibilityElementsHidden,@"Dialog did not isolate its accessibility focus");
    YMCDialogContentHost *host=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    NSCAssert([host isKindOfClass:YMCDialogContentHost.class],@"Actual dialog content host missing");
    [host setNeedsLayout];[host layoutIfNeeded];
    CGRect safe=UIEdgeInsetsInsetRect(gRoot.view.bounds,gRoot.view.safeAreaInsets);
    CGRect actual=[host.card convertRect:host.card.bounds toView:gRoot.view];
    NSCAssert(!CGRectIsEmpty(actual)&&CGRectContainsRect(CGRectInset(safe,-1,-1),actual),@"Dialog outside physical safe area: %@ vs %@",NSStringFromCGRect(actual),NSStringFromCGRect(safe));
    NSCAssert(CGRectContainsRect(CGRectInset(host.bounds,-1,-1),host.card.frame),@"Card outside keyboard-constrained host");
    NSCAssert(host.scroll.contentSize.height>=host.scroll.bounds.size.height-1,@"Invalid scroll content size");
    if(expectOverflow)NSCAssert(host.scroll.contentSize.height>host.scroll.bounds.size.height+10,@"Long dialog is not scrollable");
    UILabel *title=(UILabel *)host.stack.arrangedSubviews.firstObject;
    NSCAssert((title.accessibilityTraits&UIAccessibilityTraitHeader)!=0,@"Dialog heading missing");
    if(Arg(@"--large")){
        NSCAssert(title.font.pointSize>M3Font(@"headlineSmall").pointSize,@"Dialog title did not scale");
        NSCAssert(host.buttonRow.axis==UILayoutConstraintAxisVertical,@"Dialog actions did not reflow");
    }
    for(UIView *item in host.stack.arrangedSubviews)if([item isKindOfClass:UILabel.class]){
        UILabel *label=(UILabel *)item;
        CGFloat height=[label sizeThatFits:CGSizeMake(label.bounds.size.width,CGFLOAT_MAX)].height;
        NSCAssert(label.bounds.size.height>=height-1,@"Dialog text is vertically clipped");
    }
    for(NSUInteger i=0;i<host.actions.count;i++){
        M3Button *b=host.actions[i];
        CheckAction(b,UIControlEventTouchUpInside,@selector(dialogButton:));
        NSCAssert(b.tag==(NSInteger)i,@"Dialog callback index changed");
        NSCAssert(b.bounds.size.height>=43.5 && CGRectContainsRect(CGRectInset(b.bounds,-1,-1),b.titleLabel.frame),@"Dialog button is clipped or undersized");
        CGRect button=[b convertRect:b.bounds toView:host.scroll];
        CGRect before=host.scroll.bounds;
        [host.scroll scrollRectToVisible:button animated:NO];
        CGRect after=host.scroll.bounds, buttonAfter=[b convertRect:b.bounds toView:host.scroll];
        NSCAssert(CGRectContainsRect(CGRectInset(after,-1,-1),buttonAfter),
            @"Dialog action is unreachable: %lu target=%@ actual=%@ viewportBefore=%@ viewportAfter=%@ content=%@ insets=%@ host=%@ keyboard=%@",
            (unsigned long)i,NSStringFromCGRect(button),NSStringFromCGRect(buttonAfter),NSStringFromCGRect(before),NSStringFromCGRect(after),
            NSStringFromCGSize(host.scroll.contentSize),NSStringFromUIEdgeInsets(host.scroll.adjustedContentInset),NSStringFromCGRect(host.frame),
            NSStringFromCGRect(gDlg.keyboardLayoutGuide.layoutFrame));
    }
    return host;
}
// The keyboard is provided by UIKit asynchronously (including its remote
// input service). A wall-clock sleep after ShowDialog can expire while the
// keyboard guide is still resizing the scroll viewport. Sample only readiness
// geometry; never retry or relax a failed action/field/overlap assertion.
static NSDictionary<NSString *, NSValue *> *KeyboardLayoutSnapshot(UIView *dialog,YMCDialogContentHost *host) {
    CALayer *hostPresentation=host.layer.presentationLayer?:host.layer;
    CALayer *cardPresentation=host.card.layer.presentationLayer?:host.card.layer;
    CALayer *scrollPresentation=host.scroll.layer.presentationLayer?:host.scroll.layer;
    return @{
        @"guide":[NSValue valueWithCGRect:dialog.keyboardLayoutGuide.layoutFrame],
        @"safe":[NSValue valueWithCGRect:dialog.safeAreaLayoutGuide.layoutFrame],
        @"host":[NSValue valueWithCGRect:host.frame],
        @"card":[NSValue valueWithCGRect:host.card.frame],
        @"scroll":[NSValue valueWithCGRect:host.scroll.bounds],
        @"stack":[NSValue valueWithCGRect:host.stack.frame],
        @"content":[NSValue valueWithCGSize:host.scroll.contentSize],
        @"insets":[NSValue valueWithUIEdgeInsets:host.scroll.adjustedContentInset],
        @"viewport":[NSValue valueWithCGSize:host.lastViewport],
        @"hostPresentation":[NSValue valueWithCGRect:hostPresentation.frame],
        @"cardPresentation":[NSValue valueWithCGRect:cardPresentation.frame],
        @"scrollPresentation":[NSValue valueWithCGRect:scrollPresentation.bounds],
    };
}
static void AwaitStableKeyboardLayout(UIView *dialog,UITextField *input,CFTimeInterval deadline,
    NSDictionary<NSString *,NSValue *> *previous,NSUInteger stable,NSUInteger probes,void (^ready)(void)) {
    NSCAssert(gDlg==dialog&&gDlgField==input,@"Keyboard fixture lost its dialog/field before the check");
    YMCDialogContentHost *host=(YMCDialogContentHost *)dialog.subviews.firstObject;
    NSCAssert([host isKindOfClass:YMCDialogContentHost.class],@"Keyboard fixture lost its actual content host");
    // Process pending UIKit layout without invalidating the geometry again.
    [gRoot.view layoutIfNeeded];[dialog layoutIfNeeded];[host layoutIfNeeded];
    [host.scroll layoutIfNeeded];[host.stack layoutIfNeeded];
    NSDictionary<NSString *,NSValue *> *snapshot=KeyboardLayoutSnapshot(dialog,host);
    CGRect guide=dialog.keyboardLayoutGuide.layoutFrame,safe=dialog.safeAreaLayoutGuide.layoutFrame;
    BOOL focused=input.isFirstResponder&&gWindow.isKeyWindow&&input.window==gWindow;
    // The hidden keyboard guide can include the bottom safe-area inset.
    // Require a genuine obstruction of the safe viewport, not that inset.
    BOOL visibleKeyboard=!CGRectIsEmpty(guide)&&CGRectGetMinY(guide)<CGRectGetMaxY(safe)-1;
    stable=(focused&&visibleKeyboard)?((stable&&[snapshot isEqualToDictionary:previous])?stable+1:1):0;
    probes++;
    if(CACurrentMediaTime()>=deadline){
        NSCAssert(NO,@"Keyboard fixture did not settle: focused=%d visibleKeyboard=%d stable=%lu probes=%lu geometry=%@",
            focused,visibleKeyboard,(unsigned long)stable,(unsigned long)probes,snapshot);
        return;
    }
    // Four consecutive samples across main-loop turns, spanning at least
    // 360ms unchanged. The deadline bounds the wait even on slow runners.
    if(stable>=4){
        NSLog(@"Keyboard fixture settled: probes=%lu geometry=%@",(unsigned long)probes,snapshot);
        ready();
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,120*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        AwaitStableKeyboardLayout(dialog,input,deadline,snapshot,stable,probes,ready);
    });
}
static void SettleUnanimatedFixtureSheet(void) {
    FlushLayout();
    // This synchronous fixture disables animations. UIKit can still defer
    // the completion to the next turn; settle the already-final model
    // state through the actual guarded completion before testing focus.
    // The separate rapid-transition scenario exercises real animations.
    if(gSheetTransitionPending){
        NSCAssert(![UIView areAnimationsEnabled],@"Focus fixture unexpectedly has animation enabled");
        NSCAssert(FinishSheetTransition(gSheetTransitionGeneration,gSheetOpen,YES),@"Could not settle current unanimated sheet");
    }
}
// Drive the installed sheet observer with explicit gesture samples. This
// simulator fixture checks UIKit ownership, input filtering and real dismissal;
// these samples do not claim to be synthesized touches or to test thumb feel.
static void CheckSheetFlick(void) {
    SettleUnanimatedFixtureSheet();
    YMCSheetFlick *pan=nil; NSUInteger count=0;
    for(UIGestureRecognizer *gr in gSheet.contentView.gestureRecognizers)
        if([gr isKindOfClass:YMCSheetFlick.class]){pan=(id)gr;count++;}
    NSCAssert(count==1 && pan.delegate==pan && pan.maximumNumberOfTouches==1 &&
              !pan.cancelsTouchesInView&&!pan.delaysTouchesBegan&&!pan.delaysTouchesEnded &&
              ![pan canPreventGestureRecognizer:gScroll.panGestureRecognizer]&&
              ![pan canBePreventedByGestureRecognizer:gScroll.panGestureRecognizer]&&
              [pan gestureRecognizer:pan shouldRecognizeSimultaneouslyWithGestureRecognizer:gScroll.panGestureRecognizer],
              @"Dismiss observer must not take over scrolling");
    CGPoint original=gScroll.contentOffset, top=CGPointMake(original.x,-gScroll.adjustedContentInset.top);
    [gScroll setContentOffset:top animated:NO];
    for(UIView *origin in @[gSheetCloseButton,gPanelTransparencySlider,gSettingsButtons.firstObject,gPillHost]){
        NSCAssert(![pan captureFromView:origin] && ![pan gestureRecognizerShouldBegin:pan],@"Ineligible gesture origin armed");
        [pan clearCapture]; // separate touch sequence
    }

    CGPoint travel=CGPointMake(2,70),speed=CGPointMake(20,1000);
    NSCAssert(![pan captureFromView:gSheetCloseButton]&&![pan captureFromView:gSheetChrome]&&
              ![pan gestureRecognizerShouldBegin:pan],@"A second finger armed a held excluded-button sequence");
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen,@"Button-first multi-touch sample dismissed");
    [pan clearCapture];
    uint64_t before=gSheetTransitionGeneration;
    [gScroll setContentOffset:CGPointMake(top.x,top.y+20) animated:NO];
    NSCAssert(![pan captureFromView:gScroll],@"A swipe starting below the list top armed");
    [gScroll setContentOffset:top animated:NO];
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen && before==gSheetTransitionGeneration,@"A single drag reaching the top dismissed");
    [pan clearCapture];

    NSCAssert([pan captureFromView:gSheetChrome],@"The real handle should be an eligible origin at rest");
    [pan observeState:UIGestureRecognizerStateCancelled translation:travel velocity:speed];
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen,@"Cancelled drag replayed");
    [pan clearCapture];
    NSCAssert([pan captureFromView:gScroll] && ![pan captureFromView:gSheetCloseButton] &&
              ![pan gestureRecognizerShouldBegin:pan],@"An excluded second finger did not disarm the sequence");
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen,@"A multi-touch sample dismissed");
    [pan clearCapture];
    NSCAssert([pan captureFromView:gScroll],@"Dialog precondition missing");
    ShowDialog(@"Проверка",@"Локальная проверка",nil,@[@"Закрыть"],nil);
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gDlg && gSheetOpen,@"Pan dismissed a covered sheet");
    [pan clearCapture];
    NSCAssert(![pan captureFromView:gScroll],@"Gesture armed under dialog");
    DismissDialog(); SettleUnanimatedFixtureSheet(); [pan clearCapture];
    for(NSValue *release in @[[NSValue valueWithCGPoint:CGPointMake(0,799)],[NSValue valueWithCGPoint:CGPointMake(1000,900)]]){
        NSCAssert([pan captureFromView:gScroll],@"Missing origin for a near-miss release");
        [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:release.CGPointValue];
        NSCAssert(gSheetOpen,@"Slow or sideways release dismissed"); [pan clearCapture];
    }
    NSCAssert([pan captureFromView:gScroll],@"Positive owned scroll origin missing");
    [pan observeState:UIGestureRecognizerStateBegan translation:CGPointMake(1,12) velocity:speed];
    [pan observeState:UIGestureRecognizerStateChanged translation:CGPointMake(2,44) velocity:speed];
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(!gSheetOpen && gSheetTransitionGeneration==before+1,@"Flick must dispatch one existing close");
    SettleUnanimatedFixtureSheet();
    NSCAssert([gPillHost accessibilityActivate],@"Unable to reopen after flick");
    SettleUnanimatedFixtureSheet();
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen && gSheetTransitionGeneration==before+2,@"Stale release closed the reopened sheet");
    [pan clearCapture];
    NSCAssert([pan captureFromView:gScroll],@"Could not prime stale generation check");
    [gSheetCloseButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    SettleUnanimatedFixtureSheet(); [gPillHost accessibilityActivate]; SettleUnanimatedFixtureSheet();
    [pan observeState:UIGestureRecognizerStateEnded translation:travel velocity:speed];
    NSCAssert(gSheetOpen,@"A gesture from an older sheet generation closed the reopened sheet");
    [pan clearCapture]; [gScroll setContentOffset:original animated:NO];
}

static void CheckDialogFocusWhileScrolled(void) {
    SettleUnanimatedFixtureSheet();
    M3Button *origin=gSettingsButtons.lastObject;
    CGRect target=[origin convertRect:origin.bounds toView:gScroll];
    UIEdgeInsets inset=gScroll.adjustedContentInset;
    CGFloat usableHeight=gScroll.bounds.size.height-inset.top-inset.bottom;
    CGFloat range=MAX(-inset.top,gScroll.contentSize.height-gScroll.bounds.size.height+inset.bottom);
    CGFloat centered=CGRectGetMidY(target)-inset.top-usableHeight/2;
    [gScroll setContentOffset:CGPointMake(0,MIN(range,MAX(-inset.top,centered))) animated:NO];
    CGRect viewport=UIEdgeInsetsInsetRect(gScroll.bounds,gScroll.adjustedContentInset);
    NSMutableArray *flags=[NSMutableArray new];
    for(UIView *v=origin;v;v=v.superview){
        [flags addObject:[NSString stringWithFormat:@"%@: hidden=%d alpha=%.2f axHidden=%d",NSStringFromClass(v.class),v.hidden,(double)v.alpha,v.accessibilityElementsHidden]];
        if(v==gSheet)break;
    }
    NSCAssert(VisibleSheetFocus(origin)&&!VisibleSheetFocus(gSheetTitle),
        @"Fixture needs visible lower button/offscreen title: originAX=%d enabled=%d attached=%d titleVisible=%d rect=%@ viewport=%@ pending=%d flags=%@",
        origin.isAccessibilityElement,origin.enabled,origin.window==gWindow,VisibleSheetFocus(gSheetTitle),
        NSStringFromCGRect([origin convertRect:origin.bounds toView:gScroll]),NSStringFromCGRect(viewport),gSheetTransitionPending,flags);
    CGFloat offset=gScroll.contentOffset.y;
    RememberDialogReturnFocus(origin);
    ShowDialog(@"DEMO",@"Локальная проверка возврата фокуса",nil,@[@"OK"],nil);
    UIWindow *dismissalWindow=gWindow;
    uint64_t dismissalGeneration=gSheetTransitionGeneration,dismissalSerial=gDialogPresentationSerial;
    NSCAssert(UnderlyingFocusTarget()==nil,@"Dialog must own accessibility focus");
    YMCDialogContentHost *host=CheckDialogLayout(NO);
    [host.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(DismissedDialogFocusTarget(dismissalWindow,dismissalGeneration,dismissalSerial)==origin&&fabs(gScroll.contentOffset.y-offset)<1,
        @"Dialog return must retain initiating control and scroll location");
    ShowDialog(@"DEMO",@"Следующий локальный диалог",nil,@[@"OK"],nil);
    [((YMCDialogContentHost *)gDlg.subviews.firstObject).actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!DismissedDialogFocusTarget(dismissalWindow,dismissalGeneration,dismissalSerial),
        @"Old fade may not retarget a replacement that already closed");
    uint64_t latestSerial=gDialogPresentationSerial;
    // The same anchor is no longer valid when it scrolls out of view.
    [gScroll setContentOffset:CGPointZero animated:NO];
    UIView *fallback=UnderlyingFocusTarget();
    NSCAssert(fallback&&fallback!=origin&&VisibleSheetFocus(fallback),@"Offscreen return target must use reachable fallback");
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
    NSCAssert(!DismissedDialogFocusTarget(dismissalWindow,dismissalGeneration,latestSerial),
        @"Old fade may not post focus after sheet reopens");
    RememberDialogReturnFocus(nil);
}
static YMCDialogContentHost *ManualLyricsFixtureDialog(NSString *title) {
    YMCDialogContentHost *host=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    NSCAssert([host isKindOfClass:YMCDialogContentHost.class]&&
              [((UILabel *)host.stack.arrangedSubviews.firstObject).text isEqual:title],
              @"Expected manual-text confirmation/refusal");
    return host;
}
static NSString *ManualLyricsFixtureBody(YMCDialogContentHost *host) {
    NSCAssert(host.stack.arrangedSubviews.count>=3&&[host.stack.arrangedSubviews[1] isKindOfClass:UILabel.class],
              @"Expected manual-text explanation");
    return ((UILabel *)host.stack.arrangedSubviews[1]).text;
}
static void ManualLyricsFixtureCloseMessage(NSString *title) {
    YMCDialogContentHost *host=ManualLyricsFixtureDialog(title);
    NSCAssert(host.actions.count==1,@"Message is not a write confirmation");
    [host.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg,@"Manual-text message did not close");
}
static void CheckManualLyricsConfirmations(void) {
    // Exercise the real local UI helper and its existing dialog target/action.
    // Never invoke ownLyrics or read UIPasteboard; the writer stub is synthetic.
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gDlg&&gSheetOpen&&!FixtureManualLyricsEnabled,@"Expected fresh panel for manual text fixture");
    FixtureManualLyricsEnabled=YES;FixtureManualLyricsWrites=0;

    ConfirmOwnLyricsSave(@"42",@"DEMO_CANCEL");
    YMCDialogContentHost *pending=ManualLyricsFixtureDialog(@"Сохранить текст?");
    NSCAssert(FixtureManualLyricsWrites==0&&pending.actions.count==2&&
              [pending.actions.lastObject.currentTitle isEqual:@"Сохранить"],@"Paste wrote before explicit save");
    M3Button *cancelledSave=pending.actions.lastObject;
    void (^cancelledHandler)(NSInteger)=[gDlgHandler copy];
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg&&FixtureManualLyricsWrites==0,@"Cancel overwrote a local text");
    cancelledHandler(1); // same serial, no intervening dialog
    NSCAssert(!gDlg&&FixtureManualLyricsWrites==0,@"Cancelled decision replayed before another dialog");
    ConfirmOwnLyricsSave(@"42",@"DEMO_ESCAPE");
    ManualLyricsFixtureDialog(@"Сохранить текст?");
    void (^escapedHandler)(NSInteger)=[gDlgHandler copy];
    NSCAssert([gRoot accessibilityPerformEscape]&&!gDlg,@"Escape did not dismiss manual-text confirmation");
    escapedHandler(1); // no button action dispatched; serial is still current
    NSCAssert(!gDlg&&FixtureManualLyricsWrites==0,@"Escape-dismissed decision was replayed");

    NSMutableString *track=[@" 42 " mutableCopy],*text=[@"  DEMO_KEEP  " mutableCopy];
    ConfirmOwnLyricsSave(track,text);
    pending=ManualLyricsFixtureDialog(@"Сохранить текст?");
    NSString *body=ManualLyricsFixtureBody(pending);
    NSCAssert([body containsString:@"ID трека: 42"]&&[body containsString:@"Длина текста: 9"]&&
              [body containsString:@"заменит"]&&[body containsString:@"локально на устройстве"]&&
              ![body containsString:@"DEMO_KEEP"]&&
              FixtureManualLyricsWrites==0,@"Confirmation must show captured ID/length, not payload");
    [cancelledSave sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureManualLyricsWrites==0&&gDlg.subviews.firstObject==pending,@"Cancelled button reached replacement confirmation");
    [track setString:@"77"];[text setString:@"DEMO_CHANGED"];
    M3Button *retiredSave=pending.actions.lastObject;
    void (^completedHandler)(NSInteger)=[gDlgHandler copy];
    [retiredSave sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureManualLyricsWrites==1&&[FixtureManualLyricsID isEqual:@"42"]&&
              [FixtureManualLyricsPayload isEqual:@"DEMO_KEEP"]&&!gDialogActionDispatching,
              @"Save lost its captured immutable input or left an action token active");
    [retiredSave sendActionsForControlEvents:UIControlEventTouchUpInside];
    completedHandler(1);
    NSCAssert(FixtureManualLyricsWrites==1,@"Retired save wrote again");
    ManualLyricsFixtureCloseMessage(@"Текст сохранён");
    cancelledHandler(1); // simulate a retained late decision, after its dialog was replaced
    NSCAssert(FixtureManualLyricsWrites==1&&!gDlg,@"Retired confirmation serial wrote again");

    ConfirmOwnLyricsSave(@"12/3",@"DEMO_INVALID");
    ManualLyricsFixtureCloseMessage(@"Неверный ID");
    ConfirmOwnLyricsSave(@"42",@" \n ");
    ManualLyricsFixtureCloseMessage(@"Буфер пуст");
    NSString *limit=[@"" stringByPaddingToLength:128*1024 withString:@"X" startingAtIndex:0];
    ConfirmOwnLyricsSave(@"42",[limit stringByAppendingString:@"X"]);
    ManualLyricsFixtureCloseMessage(@"Текст слишком большой");
    ConfirmOwnLyricsSave(@"42",limit);
    pending=ManualLyricsFixtureDialog(@"Сохранить текст?");
    NSCAssert([ManualLyricsFixtureBody(pending) containsString:@"131072"],@"Exact size limit did not reach confirmation");
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureManualLyricsWrites==1&&!gDlg,@"Refused or cancelled input modified text");

    ConfirmOwnLyricsDelete(@"12/3");
    ManualLyricsFixtureCloseMessage(@"Неверный ID");
    ConfirmOwnLyricsDelete(@" 42 ");
    pending=ManualLyricsFixtureDialog(@"Удалить свой текст?");
    body=ManualLyricsFixtureBody(pending);
    NSCAssert([body containsString:@"ID трека: 42"]&&[body containsString:@"ручной текст"]&&
              [body containsString:@"на этом устройстве"]&&[body containsString:@"Импортированные"],@"Deletion scope is ambiguous");
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureManualLyricsWrites==1&&!gDlg,@"Cancel deleted a local text");
    ConfirmOwnLyricsDelete(@"42");
    pending=ManualLyricsFixtureDialog(@"Удалить свой текст?");
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureManualLyricsWrites==2&&[FixtureManualLyricsID isEqual:@"42"]&&
              !FixtureManualLyricsPayload,@"Only explicit delete may pass nil");
    ManualLyricsFixtureCloseMessage(@"Готово");
    FixtureManualLyricsEnabled=NO;FixtureManualLyricsID=nil;FixtureManualLyricsPayload=nil;
    NSLog(@"PASS: manual-text paste/save confirmation, immutable capture, invalid/empty/size refusal, explicit deletion and stale action");
}

static YMCDialogContentHost *OwnSubFixtureOpen(NSString *track,NSString *reference) {
    [[YMCActions shared] userSubs:nil];
    YMCDialogContentHost *host=ManualLyricsFixtureDialog(@"Свои подмены");
    NSCAssert(host.actions.count==3&&[host.actions[0].currentTitle isEqual:@"Закрыть"]&&
              [host.actions[1].currentTitle isEqual:@"Очистить"]&&[host.actions[2].currentTitle isEqual:@"Добавить"],
              @"Own-reference form actions changed");
    NSCAssert(host.stack.arrangedSubviews.count==4&&[host.stack.arrangedSubviews[2] isKindOfClass:UIStackView.class],
              @"Own-reference form missing");
    UIStackView *fields=(UIStackView *)host.stack.arrangedSubviews[2];
    NSCAssert(fields.arrangedSubviews.count==2,@"Expected ID and reference fields");
    UITextField *idField=FindField(fields.arrangedSubviews[0]),*refField=FindField(fields.arrangedSubviews[1]);
    NSCAssert(idField&&refField&&[idField.text isEqual:@"42:7"],@"Missing synthetic prefilled composite ID");
    idField.text=track;
    refField.text=reference;
    return host;
}
static void CheckOwnSubConfirmations(void) {
    // Real settings form and dialog action path. Only an in-memory local-map
    // stub is enabled; references are reserved-domain inert strings.
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gDlg&&gSheetOpen&&!FixtureOwnSubsEnabled,@"Expected fresh own-reference fixture");
    FixtureOwnSubsEnabled=YES;FixtureOwnSubs=[NSMutableDictionary new];
    FixtureOwnSubsReads=0;FixtureOwnSubsWrites=0;FixtureOwnSubsClears=0;
    NSCAssert([OwnSubEffectiveID(@" 0042:7 ") isEqual:@"0042"]&&
              [OwnSubEffectiveID(@" ４２:7 ") isEqual:@"４２"]&&
              !OwnSubEffectiveID(@"42 :7")&&!OwnSubEffectiveID(@" :7")&&
              !OwnSubEffectiveID(@"4/2"),@"Own-reference normalization diverged from local setter");

    YMCDialogContentHost *form=OwnSubFixtureOpen(@" 42:7 ",FixtureOwnSubA);
    void (^cancelledForm)(NSInteger)=[gDlgHandler copy];
    [form.actions[0] sendActionsForControlEvents:UIControlEventTouchUpInside];
    cancelledForm(2);
    NSCAssert(!gDlg&&FixtureOwnSubsReads==0&&FixtureOwnSubsWrites==0,@"Cancelled form read or wrote a reference");

    form=OwnSubFixtureOpen(@" 42:7 ",FixtureOwnSubA);
    void (^addedForm)(NSInteger)=[gDlgHandler copy];
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureOwnSubsReads==1&&FixtureOwnSubsWrites==1&&
              [FixtureOwnSubs[@"42"] isEqual:FixtureOwnSubA]&&!FixtureOwnSubs[@"42:7"],
              @"First add was not one canonical write");
    ManualLyricsFixtureCloseMessage(@"Добавлено");
    addedForm(2);
    NSCAssert(!gDlg&&FixtureOwnSubsWrites==1,@"Retired first add replayed");

    form=OwnSubFixtureOpen(@"42:8",FixtureOwnSubB);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    YMCDialogContentHost *pending=ManualLyricsFixtureDialog(@"Заменить свою подмену?");
    NSString *body=ManualLyricsFixtureBody(pending);
    NSCAssert(FixtureOwnSubsWrites==1&&[body containsString:@"ID трека: 42"]&&
              [body containsString:@"прежнюю локальную ссылку"]&&
              ![body containsString:FixtureOwnSubA]&&![body containsString:FixtureOwnSubB]&&
              [pending.actions.lastObject.currentTitle isEqual:@"Заменить"],
              @"Existing reference did not require a private, explicit confirmation");
    void (^cancelledOverwrite)(NSInteger)=[gDlgHandler copy];
    M3Button *cancelledButton=pending.actions.lastObject;
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    cancelledOverwrite(1);
    NSCAssert(!gDlg&&FixtureOwnSubsWrites==1&&[FixtureOwnSubs[@"42"] isEqual:FixtureOwnSubA],
              @"Cancelled overwrite changed saved reference");

    form=OwnSubFixtureOpen(@"42",[NSString stringWithFormat:@" %@ ",FixtureOwnSubA]);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Уже сохранено");
    NSCAssert(FixtureOwnSubsWrites==1,@"Same normalized reference was rewritten");
    NSUInteger reads=FixtureOwnSubsReads;
    form=OwnSubFixtureOpen(@"4/2",FixtureOwnSubB);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Неверный ID");
    form=OwnSubFixtureOpen(@"42",@"DEMO_NOT_A_REFERENCE");
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Неверная ссылка");
    NSCAssert(FixtureOwnSubsReads==reads&&FixtureOwnSubsWrites==1,@"Invalid input accessed or modified saved references");

    FixtureOwnSubs[@"77"]=FixtureOwnSubC;
    form=OwnSubFixtureOpen(@"42:9",FixtureOwnSubB);
    UITextField *originalReference=FindField(((UIStackView *)form.stack.arrangedSubviews[2]).arrangedSubviews[1]);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Заменить свою подмену?");
    [cancelledButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(gDlg.subviews.firstObject==pending&&FixtureOwnSubsWrites==1,@"Retired button reached new confirmation");
    originalReference.text=FixtureOwnSubC; // the captured input must not change
    void (^completedOverwrite)(NSInteger)=[gDlgHandler copy];
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(FixtureOwnSubsWrites==2&&[FixtureOwnSubs[@"42"] isEqual:FixtureOwnSubB]&&
              [FixtureOwnSubs[@"77"] isEqual:FixtureOwnSubC]&&!gDialogActionDispatching,
              @"Overwrite did not save captured reference exactly once or changed another record");
    ManualLyricsFixtureCloseMessage(@"Заменено");
    completedOverwrite(1);
    NSCAssert(!gDlg&&FixtureOwnSubsWrites==2,@"Completed overwrite replayed");

    form=OwnSubFixtureOpen(@"42",FixtureOwnSubA);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Заменить свою подмену?");
    FixtureOwnSubs[@"42"]=FixtureOwnSubC; // simulate a different local value
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Подмена изменилась");
    NSCAssert(FixtureOwnSubsWrites==2&&[FixtureOwnSubs[@"42"] isEqual:FixtureOwnSubC],
              @"Stale confirmation overwrote a newer record");

    form=OwnSubFixtureOpen(@"42",FixtureOwnSubA);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureDialog(@"Заменить свою подмену?");
    void (^escapedOverwrite)(NSInteger)=[gDlgHandler copy];
    NSCAssert([gRoot accessibilityPerformEscape]&&!gDlg,@"Escape did not dismiss overwrite");
    escapedOverwrite(1);
    NSCAssert(!gDlg&&FixtureOwnSubsWrites==2,@"Escaped overwrite replayed");

    form=OwnSubFixtureOpen(@"42",FixtureOwnSubA);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Заменить свою подмену?");
    [FixtureOwnSubs removeObjectForKey:@"42"]; // local deletion during confirmation
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Подмена изменилась");
    NSCAssert(FixtureOwnSubsWrites==2&&!FixtureOwnSubs[@"42"]&&FixtureOwnSubs[@"77"],
              @"Stale confirmation resurrected a deleted record");

    FixtureOwnSubs[@"42"]=@7; // invalid old preference type: refuse instead of losing it
    form=OwnSubFixtureOpen(@"42",FixtureOwnSubA);
    [form.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    ManualLyricsFixtureCloseMessage(@"Подмена недоступна");
    NSCAssert(FixtureOwnSubsWrites==2&&[FixtureOwnSubs[@"42"] isEqual:@7],
              @"Unknown local reference type was overwritten");

    FixtureOwnSubs[@"42"]=FixtureOwnSubC;
    FixtureOwnSubs[@"77"]=FixtureOwnSubB;
    form=OwnSubFixtureOpen(@"42",@"");
    [form.actions[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Очистить свои подмены?");
    void (^cancelledClear)(NSInteger)=[gDlgHandler copy];
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    cancelledClear(1);
    NSCAssert(!gDlg&&FixtureOwnSubsClears==0&&FixtureOwnSubs.count==2,@"Cancelled clear erased records");
    form=OwnSubFixtureOpen(@"42",@"");
    [form.actions[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Очистить свои подмены?");
    void (^completedClear)(NSInteger)=[gDlgHandler copy];
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    completedClear(1);
    NSCAssert(!gDlg&&FixtureOwnSubsClears==1&&FixtureOwnSubs.count==0&&FixtureOwnSubsWrites==2&&
              !gDialogActionDispatching,@"Explicit clear did not retain existing single-action scope");
    FixtureOwnSubsEnabled=NO;FixtureOwnSubs=nil;
    NSLog(@"PASS: own-reference first add, canonical duplicate, cancel/no-op, invalid input, immutable confirmed replacement, stale/retired refusal and clear");
}

static void CheckBackgroundProbeReportCopy(void) {
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gDlg&&gSheetOpen&&!YMCNativeGlassDiagnosticsAvailable(),@"Expected ordinary fixture with diagnostics unavailable");
    // Ordinary production gate still denies the dialog. For the actual
    // dialog/action fixture only, use a local capture sink, never pasteboard.
    ShowBackgroundProbeDialog();
    NSCAssert(!gDlg,@"Ordinary gate exposed A/B dialog");
    __block NSUInteger copies=0;
    __block NSString *copied=nil;
    gBackgroundProbeDialogTestCopy=^(NSString *report){copies++;copied=[report copy];};
    gBackgroundProbeDialogTestGate=YES;
    ShowBackgroundProbeDialog();
    YMCDialogContentHost *pending=CheckDialogLayout(NO);
    NSCAssert([((UILabel *)pending.stack.arrangedSubviews.firstObject).text isEqual:@"Проба фона A/B"]&&
              pending.actions.count==3&&[pending.actions.lastObject.currentTitle isEqual:@"Копировать отчёт A/B"]&&copies==0,
              @"A/B dialog did not expose a distinct explicit copy action");
    M3Button *retiredCopy=pending.actions.lastObject;
    void (^cancelledHandler)(NSInteger)=[gDlgHandler copy];
    [pending.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    cancelledHandler(2);
    NSCAssert(!gDlg&&copies==0,@"Cancelled A/B report copied or replayed");
    ShowBackgroundProbeDialog();
    void (^escapedHandler)(NSInteger)=[gDlgHandler copy];
    NSCAssert([gRoot accessibilityPerformEscape]&&!gDlg,@"Escape did not dismiss A/B dialog");
    escapedHandler(2);
    NSCAssert(copies==0,@"Escape-dismissed A/B report copied");
    ShowBackgroundProbeDialog();
    pending=ManualLyricsFixtureDialog(@"Проба фона A/B");
    gBackgroundProbeDialogTestGate=NO;
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg&&copies==0,@"Revoked diagnostic gate copied report");
    gBackgroundProbeDialogTestGate=YES;
    ShowBackgroundProbeDialog();
    pending=ManualLyricsFixtureDialog(@"Проба фона A/B");
    [retiredCopy sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(gDlg.subviews.firstObject==pending&&copies==0,@"Retired A/B copy button reached replacement dialog");
    void (^completedHandler)(NSInteger)=[gDlgHandler copy];
    NSString *expected=YMCNativeGlassBackgroundProbeReport();
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    completedHandler(2);
    NSCAssert(!gDlg&&copies==1&&[copied isEqual:expected]&&!gDialogActionDispatching&&
              [copied hasPrefix:@"Проба фона:"]&&[copied containsString:@"Слой добавлялся:"]&&
              ![copied containsString:@"Проверка стекла"],@"Copy must emit the exact coarse A/B report once, not the general diagnostic");
    // This fixture only enables the dialog gate; the real probe gate stays
    // closed, so its Enable action reaches the normal refusal-result dialog
    // without arming a timer or installing hooks. That result must copy too.
    ShowBackgroundProbeDialog();
    pending=ManualLyricsFixtureDialog(@"Проба фона A/B");
    NSCAssert([pending.actions[1].currentTitle isEqual:@"Включить"],@"Unexpected running A/B probe in ordinary fixture");
    [pending.actions[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    pending=ManualLyricsFixtureDialog(@"Проба фона A/B");
    NSCAssert(pending.actions.count==2&&[pending.actions.lastObject.currentTitle isEqual:@"Копировать отчёт A/B"]&&copies==1&&
              !YMCNativeGlassBackgroundProbeRunning(),@"Probe refusal result lacks explicit copy or armed a probe");
    expected=YMCNativeGlassBackgroundProbeReport();
    [pending.actions.lastObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg&&copies==2&&[copied isEqual:expected],@"Refusal result did not copy exact coarse report");
    gBackgroundProbeDialogTestGate=NO;gBackgroundProbeDialogTestCopy=nil;
    ShowBackgroundProbeDialog();
    NSCAssert(!gDlg&&!YMCNativeGlassDiagnosticsAvailable(),@"Synthetic dialog gate survived cleanup");
    NSLog(@"PASS: diagnostic-only explicit A/B report copy, real action/ordinary gate, cancel/escape/revocation/replay, coarse result copy");
}

static void CheckSyntheticDialogs(BOOL keepOpen) {
    __block NSInteger received=-1;
    NSArray *buttons=@[@"Отмена",@"Промежуточное действие",@"Сохранить"];
    ShowDialog(@"Проверка длинного диалога",DialogBody(),nil,buttons,^(NSInteger index){received=index;});
    YMCDialogContentHost *host=CheckDialogLayout(YES);
    // Exercise the real target/action and handler with a harmless callback.
    M3Button *stale=host.actions[1];
    [stale sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg && received==1,@"Dialog action did not dismiss and deliver the original index");
    ShowDialog(@"Проверка смены диалога",DialogBody(),nil,buttons,^(NSInteger index){received=100+index;});
    UIView *replacement=gDlg;
    [stale sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(gDlg==replacement && received==1,@"Stale button reached the replacement handler");
    NSCAssert([gRoot accessibilityPerformEscape] && !gDlg,@"Replacement dialog did not close");
    UITextField *first=Field(@"локальное значение",@"Первое поле",@"Пример A",UIKeyboardTypeDefault);
    UITextField *second=Field(@"второе значение",@"Второе поле",@"Пример B",UIKeyboardTypeDefault);
    UIStackView *fieldStack=FieldStack(@[first,second]);
    UIWindow *originalKey=nil;
    for(UIWindow *w in gWindow.windowScene.windows)if(w.isKeyWindow){originalKey=w;break;}
    ShowDialog(@"Проверка ввода",DialogBody(),fieldStack,buttons,^(NSInteger index){
        NSCAssert([first.text isEqualToString:@"локальное значение"]&&[second.text isEqualToString:@"второе значение"],@"Input lost while dismissing");
        received=index;
    });
    NSCAssert(gDlgField==first,@"Original first field not selected");
    host=CheckDialogLayout(YES);
    NSArray<NSString *> *captions=@[@"Первое поле",@"Второе поле"];
    for(NSUInteger i=0;i<fieldStack.arrangedSubviews.count;i++){
        UIStackView *row=(UIStackView *)fieldStack.arrangedSubviews[i];
        UITextField *field=@[first,second][i];
        UILabel *caption=(UILabel *)row.arrangedSubviews.firstObject;
        NSCAssert(row.arrangedSubviews.count==2&&row.arrangedSubviews.lastObject==field&&
            [caption.text isEqualToString:field.accessibilityLabel]&&!caption.isAccessibilityElement&&
            [caption.text isEqualToString:captions[i]],
            @"Visible caption, AX label and actual input must remain aligned");
        NSCAssert(caption.bounds.size.height>0&&caption.bounds.size.height>=[caption sizeThatFits:CGSizeMake(caption.bounds.size.width,CGFLOAT_MAX)].height-1,
            @"Field caption clipped/wrapped incorrectly");
        if(Arg(@"--large"))NSCAssert(caption.font.pointSize>M3Font(@"labelLarge").pointSize,@"Caption did not scale");
        [host.scroll scrollRectToVisible:[caption convertRect:caption.bounds toView:host.scroll] animated:NO];
        NSCAssert(CGRectIntersectsRect(host.scroll.bounds,[caption convertRect:caption.bounds toView:host.scroll]),@"Caption unreachable");
        NSCAssert(field.bounds.size.height>=MAX(48,ceil(field.font.lineHeight)+16)-1,@"Dialog input is undersized");
        if(Arg(@"--large"))NSCAssert(field.font.pointSize>M3Font(@"bodyMedium").pointSize,@"Input did not scale");
        [host.scroll scrollRectToVisible:[field convertRect:field.bounds toView:host.scroll] animated:NO];
        NSCAssert(CGRectContainsRect(CGRectInset(host.scroll.bounds,-1,-1),[field convertRect:field.bounds toView:host.scroll]),@"Dialog input is unreachable");
    }
    [host.actions[2] sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg && received==2 && (!originalKey || originalKey.isKeyWindow),@"Input dialog did not preserve handler/key window");
    // Escape is dismissal, not a destructive action index.
    ShowDialog(@"Проверка закрытия",DialogBody(),nil,buttons,^(NSInteger index){received=99;});
    CheckDialogLayout(YES);
    NSCAssert([gRoot accessibilityPerformEscape] && !gDlg && received==2 && !gSheet.accessibilityElementsHidden,@"Dialog escape did not restore sheet without firing action");
    if(keepOpen) {
        ShowDialog(@"Проверка длинного диалога",DialogBody(),nil,buttons,nil);
        CheckDialogLayout(YES); // ends on last action, making the overflow screenshot useful
    }
}
// Rasterize the image actually assigned to the compact capsule in identical
// monochrome ink. A color change or an invisible/empty image cannot satisfy
// the six distinct status semantics below.
static NSData *CompactGlyphSilhouette(UIImage *glyph){
    UIGraphicsImageRendererFormat *format=[UIGraphicsImageRendererFormat defaultFormat];
    format.scale=1;format.opaque=YES;format.preferredRange=UIGraphicsImageRendererFormatRangeStandard;
    UIGraphicsImageRenderer *renderer=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(24,24) format:format];
    UIImage *rendered=[renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx){
        CGContextSetFillColorWithColor(ctx.CGContext,UIColor.whiteColor.CGColor);
        CGContextFillRect(ctx.CGContext,CGRectMake(0,0,24,24));
        [[glyph imageWithTintColor:UIColor.blackColor renderingMode:UIImageRenderingModeAlwaysOriginal]
            drawInRect:CGRectMake(2,2,20,20)];
    }];
    return UIImagePNGRepresentation(rendered);
}
// Check the production expanded lens, not an approximated text fixture.
static void CheckExpandedCapsuleReading(void) {
    UIFont *base=M3Font(@"labelLarge");
    UIFont *scaled=M3SettingsFont(@"labelLarge",gPill.traitCollection);
    BOOL larger=scaled.pointSize>base.pointSize+.01;
    NSCAssert(fabs(gPillLabel.font.pointSize-(larger?scaled:base).pointSize)<.01,@"Expanded label ignored the current text category");
    CGRect root=gRoot.view.bounds;
    UIEdgeInsets safe=gRoot.view.safeAreaInsets;
    YMCCapsuleArea area=YMCCapsuleAvailableArea(root.size.width,root.size.height,safe.left,safe.right,safe.top,safe.bottom);
    NSString *word=nil;StatusKind(&word);
    NSString *full=[NSString stringWithFormat:@"YMcensure · %@",word];
    if(!larger){
        CGSize need=[gPillLabel sizeThatFits:CGSizeMake(300,24)];
        BOOL hasBadge=!gSafeMode&&YMCEnabled()&&(gCurrentTid!=nil||RecentSubstitution());
        CGSize badge=hasBadge?[gBadge sizeThatFits:CGSizeZero]:CGSizeZero;
        YMCCapsuleSize before=YMCCapsuleMeasure(area,ceil(need.width),ceil(badge.width),hasBadge,false);
        NSCAssert(!gPillLabel.hidden&&[gPillLabel.text isEqualToString:full]&&gPillLabel.numberOfLines==1&&
                  gPillLabel.bounds.size.height==24&&gPillHost.bounds.size.width==before.width&&
                  gPillHost.bounds.size.height==before.height&&gBadge.hidden==!before.showBadge,
                  @"Default-size expanded appearance changed");
        return;
    }
    if(gPillLabel.hidden){
        UILabel *measure=[UILabel new];measure.font=scaled;measure.text=word;
        CGSize one=[measure sizeThatFits:CGSizeMake(CGFLOAT_MAX,CGFLOAT_MAX)];
        NSCAssert(!YMCCapsuleReadingSize(area,one.width,one.height,0,false).width,
                  @"Fell back even though the scaled one-line status fits");
        CGFloat limit=ceil(2*scaled.lineHeight)+1;
        CGFloat width=floor(YMCCapsuleReadingWidth(area,MAX(44,limit+8)));
        if(width>0){
            measure.numberOfLines=0;measure.lineBreakMode=NSLineBreakByWordWrapping;
            CGSize two=[measure sizeThatFits:CGSizeMake(width,CGFLOAT_MAX)];
            NSCAssert(ceil(two.width)>width||ceil(two.height)>limit||!YMCCapsuleReadingSize(area,width,two.height,0,false).width,
                      @"Fell back despite room for a two-line status");
        }
        NSCAssert(gBadge.hidden&&!gPillStateSymbol.hidden&&gPillStateSymbol.image&&gPillHost.onActivate&&
                  gPillHost.bounds.size.width<=44&&gPillHost.bounds.size.height<=44&&
                  [gPillHost.accessibilityValue hasPrefix:word],@"Invalid expanded fit fallback");
        return;
    }
    NSCAssert([gPillLabel.text isEqualToString:full]||[gPillLabel.text isEqualToString:word],
              @"Expanded text lost its status");
    BOOL wrap=gPillLabel.numberOfLines==0;
    CGSize need=[gPillLabel sizeThatFits:CGSizeMake(wrap?gPillLabel.bounds.size.width:CGFLOAT_MAX,CGFLOAT_MAX)];
    NSCAssert(ceil(need.width)<=gPillLabel.bounds.size.width+.01&&ceil(need.height)<=gPillLabel.bounds.size.height+.01&&
              CGRectContainsRect(gPill.bounds,gPillLabel.frame)&&!CGRectIntersectsRect(gDot.frame,gPillLabel.frame)&&
              (gBadge.hidden||(!CGRectIntersectsRect(gBadge.frame,gPillLabel.frame)&&CGRectContainsRect(gPill.bounds,gBadge.frame))),
              @"Live expanded text or optional badge clipped at %@",gPill.traitCollection.preferredContentSizeCategory);
}
static void CheckCompactCapsuleStatus(NSString *symbol,NSMutableDictionary<NSString *,NSData *> *signatures){
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSInteger savedDock=[ud integerForKey:kDockKey];BOOL savedExpanded=gPillExpanded;
    CGRect expandedFrame=gPillHost.frame;
    BOOL initialGlyphFallback=gPillLabel.hidden;
    NSString *statusValue=[gPillHost.accessibilityValue copy];
    NSString *expandedLabel=[gPillLabel.text copy];
    NSArray *gestures=[gPill.gestureRecognizers copy];
    BOOL axHidden=gPillHost.accessibilityElementsHidden;
    [ud setInteger:-1 forKey:kDockKey];gPillExpanded=NO;LayoutPill();
    CGRect root=gRoot.view.bounds;
    UIEdgeInsets safe=gRoot.view.safeAreaInsets;
    YMCCapsuleArea area=YMCCapsuleAvailableArea(root.size.width,root.size.height,safe.left,safe.right,safe.top,safe.bottom);
    NSCAssert(fabs(gPillHost.frame.size.width-MIN(44,area.right-area.left))<.01&&
              fabs(gPillHost.frame.size.height-MIN(44,area.bottom-area.top))<.01&&
              fabs(gPillHost.frame.origin.x-area.left)<.01,@"Compact presentation changed hit geometry");
    NSCAssert(gPillLabel.hidden&&gBadge.hidden&&!gPillStateSymbol.hidden&&
              gPillStateSymbol.image&&[gPillStateSymbolName isEqualToString:symbol]&&
              ![gDot.layer animationForKey:@"pulse"],@"Compact state lost its steady non-color glyph");
    NSCAssert(CGRectContainsRect(gPill.bounds,gDot.frame)&&
              CGRectContainsRect(gDot.bounds,gPillStateSymbol.frame)&&
              gPillStateSymbol.frame.size.width>0&&gPillStateSymbol.frame.size.height>0,
              @"Compact indicator clipped or escaped capsule");
    NSCAssert(!gPillBrand.isAccessibilityElement&&!gPillBrand.userInteractionEnabled&&
              !gPillStateSymbol.isAccessibilityElement&&!gPillStateSymbol.userInteractionEnabled&&
              gPillStateSymbol.superview==gDot&&gPillBrand.superview==gPill.contentView&&
              gPillHost.isAccessibilityElement&&gPill.accessibilityElementsHidden&&
              (gPillHost.accessibilityTraits&UIAccessibilityTraitButton)&&
              [gPillHost.accessibilityLabel isEqualToString:@"Меню YMcensure"]&&
              [gPillHost.accessibilityValue isEqualToString:statusValue]&&
              [gPillHost.accessibilityHint isEqualToString:@"Развернуть индикатор"]&&
              gPillHost.accessibilityElementsHidden==axHidden&&gPillHost.onActivate&&
              [gPill.gestureRecognizers isEqualToArray:gestures],
              @"Compact decoration changed the existing action or accessibility ownership");
    BOOL largest=[gPill.traitCollection.preferredContentSizeCategory isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge];
    if(largest){
        NSCAssert(gPillBrand.hidden&&gDot.bounds.size.width>=20,@"Largest text category must use legible single-glyph fallback");
    }else if(gPillHost.bounds.size.width>=44&&gPillHost.bounds.size.height>=44&&
             [gPill.traitCollection.preferredContentSizeCategory isEqualToString:UIContentSizeCategoryLarge]){
        NSCAssert(!gPillBrand.hidden,@"Normal compact capsule lost visible YMC branding");
    }
    if(!gPillBrand.hidden){
        CGSize need=[gPillBrand sizeThatFits:CGSizeMake(CGFLOAT_MAX,CGFLOAT_MAX)];
        NSCAssert([gPillBrand.text isEqualToString:@"YMC"]&&gPillBrand.font.pointSize>=11&&
                  gPillBrand.bounds.size.width>=need.width&&gPillBrand.bounds.size.height>=need.height&&
                  CGRectContainsRect(gPill.bounds,gPillBrand.frame)&&!CGRectIntersectsRect(gPillBrand.frame,gDot.frame),
                  @"Compact wordmark clipped or overlapped status");
    }
    NSCAssert(SheetContrastForColors(gDot.backgroundColor,gPillStateSymbol.tintColor,UIColor.clearColor,gDot.traitCollection)>=3.0,
              @"Status icon contrast insufficient on its opaque colored badge");
    NSData *sample=CompactGlyphSilhouette(gPillStateSymbol.image);
    NSCAssert(sample.length&&![sample isEqual:CompactGlyphSilhouette(nil)],@"Empty monochrome status image");
    for(NSString *seen in signatures){
        BOOL same=[signatures[seen] isEqual:sample];
        NSCAssert(same==[seen isEqualToString:symbol],@"Compact status glyphs indistinguishable without color");
    }
    signatures[symbol]=sample;
    [ud setInteger:savedDock forKey:kDockKey];gPillExpanded=savedExpanded;LayoutPill();
    CheckExpandedCapsuleReading();
    NSCAssert(CGRectEqualToRect(expandedFrame,gPillHost.frame)&&gPillLabel.hidden==initialGlyphFallback&&
              (initialGlyphFallback?!gPillStateSymbol.hidden:
               (gPillBrand.hidden&&gPillStateSymbol.hidden&&gDot.bounds.size.width==10&&gDot.bounds.size.height==10))&&
              [expandedLabel isEqualToString:gPillLabel.text]&&
              [statusValue isEqualToString:gPillHost.accessibilityValue]&&
              [gPillHost.accessibilityHint isEqualToString:@"Открыть настройки мода"],
              @"Expanded capsule did not restore its original presentation");
}
static void CheckListStatus(NSString *title,NSString *pill,NSString *dotRole,NSString *compactSymbol,NSMutableDictionary<NSString *,NSData *> *signatures) {
    FlushLayout();
    NSCAssert([gStatusTitle.text isEqualToString:title],@"Wrong list status: %@ (expected %@)",gStatusTitle.text,title);
    NSCAssert([gPillLabel.text hasSuffix:pill] && [gPillHost.accessibilityValue hasPrefix:pill],@"Capsule disagrees with status: %@",gPillLabel.text);
    NSCAssert([[gDot.backgroundColor resolvedColorWithTraitCollection:gDot.traitCollection] isEqual:
        [M3(dotRole) resolvedColorWithTraitCollection:gDot.traitCollection]],@"Status dot role disagrees with state");
    NSCAssert((gStatusTitle.accessibilityTraits&UIAccessibilityTraitHeader)!=0,@"Status heading is not accessible");
    M3GlassTestSetReduceTransparency(gStatusCard,NO);
    NSCAssert(SheetFillContrast(gStatusCard.contentView.backgroundColor,gStatusTitle.textColor,gStatusCard.traitCollection)>=4.5,
        @"List status title contrast insufficient");
    NSCAssert(SheetFillContrast(gStatusCard.contentView.backgroundColor,gStatusSub.textColor,gStatusCard.traitCollection)>=4.5,
        @"List status text contrast insufficient");
    for(UILabel *label in @[gStatusTitle,gStatusSub]){
        CGFloat ideal=[label sizeThatFits:CGSizeMake(label.bounds.size.width,CGFLOAT_MAX)].height;
        NSCAssert(label.bounds.size.height>=ideal-1,@"List status text is clipped: %@",title);
    }
    CheckCompactCapsuleStatus(compactSymbol,signatures);
}
static M3Chip *CheckMetadataChip(NSString *text,M3ChipStyle style){
    M3Chip *match=nil;
    for(UIView *item in gInfoRow.arrangedSubviews){
        if(![item isKindOfClass:M3Chip.class])continue;
        M3Chip *chip=(M3Chip *)item;
        NSCAssert(chip.isAccessibilityElement&&chip.accessibilityElementsHidden&&
            (chip.accessibilityTraits&UIAccessibilityTraitStaticText)&&
            !(chip.accessibilityTraits&UIAccessibilityTraitButton)&&
            [chip.accessibilityLabel isEqualToString:chip.text],
            @"Status chip missing single static accessibility fact");
        UILabel *label=(UILabel *)chip.subviews.firstObject;
        NSCAssert([label isKindOfClass:UILabel.class],@"Status chip visual label missing");
        CGFloat ideal=[label sizeThatFits:CGSizeMake(label.bounds.size.width,CGFLOAT_MAX)].height;
        NSCAssert([label.text isEqualToString:chip.text]&&
            CGRectContainsRect(CGRectInset(chip.bounds,-1,-1),label.frame)&&
            label.bounds.size.height>=ideal-1,
            @"Metadata chip does not fit its visible text: %@",chip.text);
        if([chip.text isEqualToString:text])match=chip;
    }
    NSCAssert(match&&match.style==style,@"Wrong metadata text/semantic color: %@",text);
    return match;
}
static void CheckMetadataChips(void){
    NSString *savedVersion=FixtureHostVersion;BOOL savedVerified=FixtureHostVerified;
    NSCAssert([StatusBuildChipText(@"abcdef12") isEqualToString:@"Сборка мода: abcdef12"]&&
        [StatusBuildChipText(@"unknown") isEqualToString:@"Сборка мода: не указана"]&&
        [StatusBuildChipText(nil) isEqualToString:@"Сборка мода: не указана"],
        @"Build metadata fallback/actual SHA label incorrect");
    FixtureHostVersion=@"823";FixtureHostVerified=YES;FlushLayout();
    CheckMetadataChip(StatusBuildChipText([NSString stringWithUTF8String:YMC_BUILD_SHA]),M3ChipNeutral);
    M3Chip *known=CheckMetadataChip(@"Яндекс Музыка 823 · версия проверена",M3ChipGood);
    NSArray *identity=[gInfoRow.arrangedSubviews copy];FlushLayout();
    NSCAssert([identity isEqualToArray:gInfoRow.arrangedSubviews]&&known.superview==gInfoRow,
        @"Unchanged metadata churned status chips");
    FixtureHostVerified=NO;FlushLayout();
    CheckMetadataChip(@"Яндекс Музыка 823 · версия не проверена",M3ChipError);
    FixtureHostVersion=@"?";FlushLayout();
    CheckMetadataChip(@"Яндекс Музыка: версия не указана · не проверена",M3ChipError);
    FixtureHostVersion=savedVersion;FixtureHostVerified=savedVerified;FlushLayout();
    CheckMetadataChip(StatusHostVersionChipText(savedVersion,savedVerified),savedVerified?M3ChipGood:M3ChipError);
}
static void CheckListDiagnosticLine(NSString *expected) {
    NSString *actual=ListDiagnosticStatusLine(gListCount,gListDate!=nil,gListError!=nil);
    NSCAssert([actual isEqualToString:expected],@"List diagnostic summary disagrees with local result: %@",actual);
}
static void CheckRefreshReceipt(void) {
    // Use the real target/action, but no real refresh backend or service.
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gRefresh&&gRefreshNotice.hidden&&gSheetOpen&&!gDlg,@"Refresh receipt fixture baseline");
    M3Button *button=(M3Button *)gSettingsPairs.firstObject.arrangedSubviews.lastObject;
    CheckAction(button,UIControlEventTouchUpInside,@selector(refresh));
    CGPoint initialOffset=gScroll.contentOffset;
    [gScroll scrollRectToVisible:[button convertRect:button.bounds toView:gScroll] animated:NO];
    CGFloat pressOffset=gScroll.contentOffset.y;
    NSDate *lastDate=gListDate;
    NSInteger lastCount=gListCount;
    NSString *title=[gStatusTitle.text copy], *subtitle=[gStatusSub.text copy];
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    FlushLayout();
    NSCAssert(!gDlg&&!gRoot.presentedViewController&&gSheetOpen&&!gRefreshNotice.hidden&&
              [gRefreshNotice.text isEqualToString:@"Обновление недоступно в этом запуске."],
              @"An absent handler must not appear to send or complete a refresh");
    __block NSUInteger handed=0;
    YMCSetRefreshHandler(^{handed++;});
    [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    YMCSetRefreshHandler(nil);
    FlushLayout();
    NSCAssert(handed==1&&!gRefreshNotice.hidden&&
              [gRefreshNotice.text isEqualToString:@"Команда обновления передана. Последний результат — в карточке состояния."],
              @"A real tap should yield one local, non-modal command receipt");
    NSCAssert(gListDate==lastDate&&gListCount==lastCount&&!gListError&&
              [gStatusTitle.text isEqualToString:title]&&[gStatusSub.text isEqualToString:subtitle],
              @"A command receipt must not invent a result or erase the retained snapshot");
    NSCAssert(!gDlg&&!gRoot.presentedViewController&&fabs(gScroll.contentOffset.y-pressOffset)<1.0,
              @"Refresh action replaced dialog/focus or moved the settings scroll position");
    NSCAssert(gRefreshNotice.window==gWindow&&gRefreshNotice.isAccessibilityElement&&
              (gRefreshNotice.accessibilityTraits&UIAccessibilityTraitStaticText)&&
              gRefreshNotice.numberOfLines==0&&gRefreshNotice.adjustsFontForContentSizeCategory&&
              gRefreshNotice.bounds.size.height>=[gRefreshNotice sizeThatFits:CGSizeMake(gRefreshNotice.bounds.size.width,CGFLOAT_MAX)].height-1,
              @"Inline receipt clipped or inaccessible at this content size");
    // Only the existing local callback changes the retained status.
    ApplyListResult(-1,@"DEMO failure after a local command");
    NSCAssert(gListDate==lastDate&&gListCount==lastCount&&gListError&&
              [gStatusTitle.text isEqualToString:@"Ошибка обновления списка"],
              @"A failed callback must still replace the old success presentation");
    ApplyListResult(lastCount,nil);
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    SetSheetOpen(YES);SettleUnanimatedFixtureSheet();FlushLayout();
    NSCAssert(gRefreshNotice.hidden&&!gRefreshNotice.text.length,
              @"A closed/reopened settings sheet retained an old command receipt");
    [gScroll setContentOffset:initialOffset animated:NO];
}
static void CheckStatusStates(void) {
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSCAssert(gSafeMode && YMCEnabled(),@"Safe-mode fixture baseline missing");
    NSMutableDictionary<NSString *,NSData *> *compactSignatures=[NSMutableDictionary dictionary];
    CheckListStatus(@"Безопасный режим",@"безопасный режим",@"error",@"shield",compactSignatures);
    NSString *safeCopy=[gStatusSub.text copy];
    NSCAssert(gSwMain.on&&[safeCopy containsString:@"Перехват отключён на этот запуск"]&&
        [safeCopy containsString:@"мог не дойти до контрольной отметки"]&&[safeCopy containsString:@"при быстром закрытии"]&&
        [safeCopy containsString:@"не подтверждает сбой"]&&[safeCopy containsString:@"сохранённые настройки"]&&
        [safeCopy containsString:@"перезапуск может"],@"Safe mode must explain uncertain marker and preserve saved settings");
    // Pure display formatter only; never invoke YMCDiagnostics or a live test.
    NSString *both=@"✓ Флаги совместимости: оба включены. Стабильность не проверялась.";
    NSString *incomplete=@"✗ Флаги совместимости: не все включены. Стабильность не проверялась.";
    NSCAssert([CompatibilityStatusLine(YES,YES) isEqualToString:both]&&
        [CompatibilityStatusLine(YES,NO) isEqualToString:incomplete]&&
        [CompatibilityStatusLine(NO,YES) isEqualToString:incomplete]&&
        [CompatibilityStatusLine(NO,NO) isEqualToString:incomplete],@"Compatibility flags must not claim crash protection or alter pass/error markers");
    gSafeMode=NO;
    [ud setBool:NO forKey:kEnabledKey];
    CheckListStatus(@"Подмена выключена",@"подмена выключена",@"outline",@"power",compactSignatures);
    [ud setBool:YES forKey:kEnabledKey];
    CheckListStatus(@"Ожидание списка",@"ожидание списка",@"warn",@"clock",compactSignatures);
    CheckListDiagnosticLine(@"✗ Результат получения списка за этот запуск ещё не поступил.");
    ApplyListResult(-1,@"DEMO initial error");
    CheckListStatus(@"Ошибка получения списка",@"ошибка списка",@"error",@"exclamationmark.triangle",compactSignatures);
    NSCAssert(!gListDate&&[gStatusSub.text containsString:@"успешного результата за этот запуск ещё не было"],@"Initial failure presented as old success");
    CheckListDiagnosticLine(@"✗ Ошибка получения списка. Успешного результата за этот запуск ещё не было.");
    ApplyListResult(0,nil);
    CheckListStatus(@"Получен пустой список",@"список пуст",@"warn",@"minus",compactSignatures);
    NSCAssert([gStatusSub.text containsString:@"0 записей"],@"Successful empty result was not distinguished");
    CheckListDiagnosticLine(@"✗ Получен пустой список: 0 записей. Можно повторить обновление.");
    NSDate *emptyDate=gListDate;
    ApplyListResult(-1,@"DEMO error");
    CheckListStatus(@"Ошибка получения списка",@"ошибка списка",@"error",@"exclamationmark.triangle",compactSignatures);
    NSCAssert(gListCount==0&&gListDate==emptyDate&&[gStatusSub.text containsString:@"0 записей"],@"Empty previous result was lost after error");
    CheckListDiagnosticLine(@"✗ Ошибка получения списка; предыдущий результат: 0 записей. Доступность не подтверждена.");
    ApplyListResult(37,nil);
    CheckListStatus(@"Список получен",@"список получен",@"good",@"checkmark",compactSignatures);
    NSCAssert([gStatusSub.text containsString:@"37 записей"]&&[gStatusSub.text containsString:@"не подтверждает воспроизведение"],@"Ready status overstated callback");
    CheckListDiagnosticLine(@"✓ Список замен получен: 37 записей. Это не подтверждает воспроизведение.");
    NSDate *readyDate=gListDate;
    ApplyListResult(-1,@"DEMO raw error");
    CheckListStatus(@"Ошибка обновления списка",@"ошибка обновления",@"error",@"exclamationmark.triangle",compactSignatures);
    NSCAssert(gListCount==37&&gListDate==readyDate&&[gStatusSub.text containsString:@"37 записей"]&&
        ![gStatusSub.text containsString:@"DEMO raw error"],@"Retained success was lost or raw error exposed");
    CheckListDiagnosticLine(@"✗ Ошибка обновления списка; предыдущий результат: 37 записей. Доступность не подтверждена.");
    ApplyListResult(8,nil);
    CheckListStatus(@"Список получен",@"список получен",@"good",@"checkmark",compactSignatures);
    NSCAssert(gListError==nil&&gListCount==8&&[gStatusSub.text containsString:@"8 записей"],@"Successful callback failed to clear error");
    CheckListDiagnosticLine(@"✓ Список замен получен: 8 записей. Это не подтверждает воспроизведение.");
    NSCAssert([SubstitutionDiagnosticLine(23) isEqualToString:@"Отмечено подмен за этот запуск: 23. Счётчик не подтверждает воспроизведение."],
              @"Substitution counter cannot claim playback success");
    CheckRefreshReceipt();
    gSafeMode=YES;
    CheckListStatus(@"Безопасный режим",@"безопасный режим",@"error",@"shield",compactSignatures);
    NSCAssert(gSwMain.on&&[gStatusSub.text isEqualToString:safeCopy],@"Status rewrote saved preference or startup explanation in safe mode");

    NSCAssert(compactSignatures.count==6,@"Not all compact status semantics exercised");
    // Preserve the default safe-mode baseline for all other screenshots;
    // dedicated DEMO captures show actual states driven by synthetic results.
    gSafeMode=!(Arg(@"--status-ready")||Arg(@"--status-error")||Arg(@"--status-empty"));
    gListCount=0;gListDate=nil;gListError=nil;
    if(Arg(@"--status-ready")||Arg(@"--status-error"))ApplyListResult(37,nil);
    if(Arg(@"--status-error"))ApplyListResult(-1,@"DEMO failure");
    if(Arg(@"--status-empty"))ApplyListResult(0,nil);
    FlushLayout();
}
static void CheckAnalyticsBreakdown(void) {
    NSCAssert([gAnalyticsCountLabel.text isEqualToString:@"За этот запуск · заблокировано попыток: 0"],@"Zero privacy counter missing");
    NSString *scope=gAnalyticsScopeLabel.text;
    NSCAssert([scope containsString:@"2 известных семейства"]&&[scope containsString:@"4 доменных правила"]&&
        [scope containsString:@"AppMetrica и Метрика"]&&[scope containsString:@"Счётчик показывает попытки запросов"]&&[scope containsString:@"не число уникальных трекеров"]&&
        [scope containsString:@"Рекламные события отдельно не определяются"]&&
        [scope containsString:@"не гарантия блокировки всей рекламы"],@"Privacy scope overstated or ambiguous");
    NSArray *oldChips=[gInfoRow.arrangedSubviews copy];
    MockBlockedCount=23;FlushLayout();
    NSCAssert([gAnalyticsCountLabel.text isEqualToString:@"За этот запуск · заблокировано попыток: 23"],@"Total not updated from existing count");
    NSCAssert([oldChips isEqualToArray:gInfoRow.arrangedSubviews],@"Analytics updates rebuilt unrelated status chips");
    MockAnalyticsEnabled=NO;FlushLayout();
    NSCAssert(!gSwBlock.on&&[gAnalyticsCountLabel.text hasSuffix:@"23"],@"Disabling protection erased historical session counts");
    MockAnalyticsEnabled=YES;FlushLayout();
    NSCAssert(gSwBlock.on&&[gAnalyticsCountLabel.text hasSuffix:@"23"],@"Re-enabling protection altered counts");
    for(UILabel *label in @[gAnalyticsCountLabel,gAnalyticsScopeLabel]){
        NSCAssert(label.window==gWindow && !label.hidden && label.numberOfLines==0 && label.adjustsFontForContentSizeCategory,@"Privacy details inaccessible or nonadaptive");
        CGFloat required=[label sizeThatFits:CGSizeMake(label.bounds.size.width,CGFLOAT_MAX)].height;
        NSCAssert(label.bounds.size.height>=required-1,@"Privacy detail text clipped");
        CGRect rect=[label convertRect:label.bounds toView:gScroll];
        CGFloat viewport=MAX(1,gScroll.bounds.size.height-gScroll.adjustedContentInset.top-gScroll.adjustedContentInset.bottom);
        if(rect.size.height<=viewport) {
            [gScroll scrollRectToVisible:rect animated:NO];
            NSCAssert(CGRectContainsRect(CGRectInset(gScroll.bounds,-1,-1),[label convertRect:label.bounds toView:gScroll]),@"Privacy detail not reachable");
        }else{
            // At the largest text sizes, a full paragraph can legitimately
            // exceed the viewport. Verify both edges instead of reducing type.
            CGFloat slice=MIN(24,viewport/2);
            CGRect start=CGRectMake(rect.origin.x,CGRectGetMinY(rect),rect.size.width,slice);
            CGRect end=CGRectMake(rect.origin.x,CGRectGetMaxY(rect)-slice,rect.size.width,slice);
            for(NSValue *edge in @[[NSValue valueWithCGRect:start],[NSValue valueWithCGRect:end]]){
                [gScroll scrollRectToVisible:edge.CGRectValue animated:NO];
                NSCAssert(CGRectContainsRect(CGRectInset(gScroll.bounds,-1,-1),edge.CGRectValue),@"Privacy paragraph edge is not reachable");
            }
        }
    }
    [gScroll setContentOffset:CGPointZero animated:NO];
}
static void MockExtrasBurst(NSInteger first,NSUInteger count,BOOL changeCount) {
    for(NSUInteger i=0;i<count;i++){
        if(changeCount)MockBlockedCount=first+(NSInteger)i;
        [NSNotificationCenter.defaultCenter postNotificationName:YMCExtrasChanged object:nil];
    }
}
static BOOL DisplayedExtrasCount(NSInteger value) {
    return [gAnalyticsCountLabel.text isEqualToString:[NSString stringWithFormat:@"За этот запуск · заблокировано попыток: %ld",(long)value]];
}
static void CheckExtrasCoalescing(void (^done)(NSString *)) {
    FlushLayout();
    // Let unrelated fixture layouts settle; use only synthetic observer
    // traffic through the same registration used in production.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        NSCAssert(gSheetOpen&&!gExtrasRefreshScheduled,@"Observer fixture did not start idle with open panel");
        NSUInteger scheduled=gExtrasTestScheduled,flushed=gExtrasTestFlushed,layouts=gExtrasTestLayouts;
        MockExtrasBurst(100,200,YES);
        NSCAssert(gExtrasTestScheduled==scheduled+1&&gExtrasTestFlushed==flushed&&gExtrasRefreshScheduled,@"Burst scheduled more than one render or rendered synchronously");
        CGFloat original=PanelTransparencyChoice(),before=ColorAlpha(M3GlassTestContentTint(gSheet));
        gPanelTransparencySlider.value=(float)(original<.5?.81:.19);
        CGFloat moved=gPanelTransparencySlider.value;
        [gPanelTransparencySlider sendActionsForControlEvents:UIControlEventValueChanged];
        NSCAssert(PanelTransparencyChoice()==moved&&fabs(ColorAlpha(M3GlassTestContentTint(gSheet))-before)>.01&&gExtrasTestFlushed==flushed,@"Pending extras timer delayed explicit slider action");
        gPanelTransparencySlider.value=(float)original;
        [gPanelTransparencySlider sendActionsForControlEvents:UIControlEventValueChanged];

        // Another burst before the scheduled flush must share that window.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,40*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            MockExtrasBurst(300,100,YES);
            NSCAssert(gExtrasTestScheduled==scheduled+1,@"Additional events restarted or multiplied pending refresh");
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,260*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            NSCAssert(DisplayedExtrasCount(399)&&!gExtrasDirty&&!gExtrasRefreshScheduled,@"First trailing refresh lost latest count");
            NSCAssert(gExtrasTestFlushed-flushed<=1&&gExtrasTestLayouts-layouts<=1,@"First burst was not bounded");
            // Any unrelated direct layout may have consumed the first dirty
            // flag. This second stable burst must exercise the timer itself.
            NSUInteger scheduled2=gExtrasTestScheduled,flushed2=gExtrasTestFlushed,layouts2=gExtrasTestLayouts;
            MockExtrasBurst(400,180,YES);
            NSCAssert(gExtrasTestScheduled==scheduled2+1&&gExtrasTestFlushed==flushed2,@"Trailing burst was not scheduled");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,260*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                NSCAssert(DisplayedExtrasCount(579)&&!gExtrasRefreshScheduled,@"Second trailing refresh lost latest count");
                NSCAssert(gExtrasTestFlushed==flushed2+1&&gExtrasTestLayouts==layouts2+1,@"Second burst did not produce exactly one targeted layout (flushes=%lu layouts=%lu)",(unsigned long)(gExtrasTestFlushed-flushed2),(unsigned long)(gExtrasTestLayouts-layouts2));

                // Notifications without a changed presentation should not
                // cause another sheet layout.
                NSUInteger unchangedFlush=gExtrasTestFlushed,unchangedLayout=gExtrasTestLayouts;
                MockExtrasBurst(0,100,NO);
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,260*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                    NSCAssert(DisplayedExtrasCount(579)&&gExtrasTestFlushed==unchangedFlush+1&&gExtrasTestLayouts==unchangedLayout,@"Unchanged extras performed needless layout");
                    NSCAssert([gRoot accessibilityPerformEscape]&&!gSheetOpen,@"Could not close panel for hidden observer test");
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,60*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                        NSUInteger hiddenScheduled=gExtrasTestScheduled,hiddenFlushed=gExtrasTestFlushed,hiddenLayouts=gExtrasTestLayouts;
                        MockExtrasBurst(580,120,YES);
                        NSCAssert(gExtrasTestScheduled==hiddenScheduled,@"Hidden sheet scheduled observer layout");
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,180*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                            NSCAssert(gExtrasTestScheduled==hiddenScheduled&&gExtrasTestFlushed==hiddenFlushed&&gExtrasTestLayouts==hiddenLayouts,@"Hidden observer generated work");
                            NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen&&DisplayedExtrasCount(699),@"Opening sheet did not refresh latest hidden count immediately");
                            NSString *result=[NSString stringWithFormat:@" observer: 700 synthetic notifications, scheduled=%lu flushed=%lu targetedLayouts=%lu hiddenLayouts=0 slider immediate",
                               (unsigned long)(gExtrasTestScheduled-scheduled),(unsigned long)(gExtrasTestFlushed-flushed),(unsigned long)(gExtrasTestLayouts-layouts)];
                            NSLog(@"%@",result);
                            MockBlockedCount=23;FlushLayout();
                            done(result);
                        });
                    });
                });
            });
        });
    });
}
static void CheckTransitionOpen(CGFloat offset) {
    NSCAssert(gSheetOpen&&!gSheetTransitionPending&&!gSheet.hidden&&!gScrim.hidden&&gScrim.alpha>.99,@"Latest open transition did not settle visible");
    NSCAssert(gSheet.accessibilityViewIsModal&&gPillHost.accessibilityElementsHidden&&VisibleSheetFocus(UnderlyingFocusTarget()),
        @"Open transition did not retain underlying focus ownership");
    NSCAssert(fabs(CGRectGetMaxY(gSheet.frame)-CGRectGetMaxY(gRoot.view.bounds))<1,@"Open sheet settled outside viewport");
    NSCAssert(fabs(gScroll.contentOffset.y-offset)<1,@"Sheet scroll position changed during transition");
}
static void CheckNativeModalFocus(void (^done)(void)) {
    UIView *expectedFocus=UnderlyingFocusTarget();
    NSCAssert(VisibleSheetFocus(expectedFocus),@"Expected visible open sheet focus");
    uint64_t shareGeneration=gSheetTransitionGeneration,shareSerial=gDialogPresentationSerial;
    NSCAssert(OpenSheetTargetCurrent(gWindow,gRoot,shareGeneration,shareSerial),@"Current visible panel should permit a local report");
    UIViewController *modal=[UIViewController new];
    modal.modalPresentationStyle=UIModalPresentationPageSheet;
    modal.view.backgroundColor=M3(@"surface");
    __block BOOL handled=NO;
    ShowDialog(@"Проверка фокуса",@"Локальный тест нативного окна",nil,@[@"OK"],^(NSInteger index){
        handled=index==0;
        [gRoot presentViewController:modal animated:NO completion:nil];
    });
    NSCAssert(UnderlyingFocusTarget()==nil,@"Custom modal did not own focus");
    NSCAssert(!OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Report may present over custom modal");
    YMCDialogContentHost *host=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    [host.actions.firstObject sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(handled&&!gDlg,@"Dialog did not deliver original handler");
    // The actual dialog handler has synchronously presented another UIKit
    // controller; its prior fade/focus completion must not target the sheet.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,80*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        NSCAssert(gRoot.presentedViewController==modal&&UnderlyingFocusTarget()==nil,@"Native presentation lost accessibility ownership after dialog dismissal");
        NSCAssert(!OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Report may present over native modal");
        [modal dismissViewControllerAnimated:NO completion:^{
            NSCAssert(!gRoot.presentedViewController&&UnderlyingFocusTarget()==expectedFocus&&VisibleSheetFocus(expectedFocus),@"Underlying focus owner not restored after native dismissal");
            NSCAssert(!OpenSheetTargetCurrent(gWindow,gRoot,shareGeneration,shareSerial)&&
                      OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Report collected before another dialog may target current panel");
            done();
        }];
    });
}
static void CheckPillCollapseLifecycle(void) {
    // All operations below use the real capsule's action, transition guard
    // and timer. Disable animations and manually fire the timer; no 4s wait.
    NSCAssert(![UIView areAnimationsEnabled]&&!UIAccessibilityIsVoiceOverRunning(),@"Collapse fixture needs deterministic animations and actual VoiceOver off");
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSInteger savedDock=[ud integerForKey:kDockKey];
    NSCAssert(!savedDock&&!gPillExpanded&&gSheetOpen,@"Expected initially undocked, open panel");
    SettleUnanimatedFixtureSheet();
    uint64_t reportGeneration=gSheetTransitionGeneration,reportSerial=gDialogPresentationSerial;
    NSCAssert(OpenSheetTargetCurrent(gWindow,gRoot,reportGeneration,reportSerial),@"Current open panel should own report");
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    NSCAssert(!OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Closed panel may share a report");
    NSCAssert(!gCollapseTimer,@"Undocked capsule scheduled collapse");
    [ud setInteger:-1 forKey:kDockKey];LayoutPill();
    NSCAssert(gPillLabel.hidden,@"Expected docked, collapsed capsule");
    NSCAssert([gPillHost accessibilityActivate]&&gPillExpanded&&!gSheetOpen&&!gPillLabel.hidden,@"First tap did not expand docked capsule");
    NSTimer *expanded=gCollapseTimer;
    NSCAssert(expanded.valid,@"Expansion did not schedule collapse");

    // Exercise the same policy path as the accessibility notification
    // without enabling VoiceOver or installing YMCUIStart.
    SchedulePillCollapseForVoiceOver(YES);
    NSCAssert(!gCollapseTimer&&!expanded.valid&&gPillExpanded,@"VoiceOver policy did not cancel pending collapse");
    SchedulePillCollapse();
    NSTimer *beforeDrag=gCollapseTimer;
    NSCAssert(beforeDrag.valid,@"Eligible capsule did not resume after VoiceOver policy");
    gPillDragging=YES;SchedulePillCollapse();
    NSCAssert(!gCollapseTimer&&!beforeDrag.valid,@"Collapse scheduled while dragging");
    gPillDragging=NO;LayoutPill();SchedulePillCollapse();
    NSTimer *beforeOpen=gCollapseTimer;
    NSCAssert(beforeOpen.valid,@"Cancelled drag did not permit new collapse timer");

    NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen,@"Second tap did not open settings");
    SettleUnanimatedFixtureSheet();
    NSCAssert(!beforeOpen.valid&&!gCollapseTimer,@"Opening settings did not cancel capsule collapse");
    for(int i=0;i<8;i++)SchedulePillCollapse();
    [beforeOpen fire];
    NSCAssert(!gCollapseTimer&&gPillExpanded,@"Open sheet rescheduled collapse or stale timer hid capsule");

    SetSheetOpen(NO);uint64_t retiredClose=gSheetTransitionGeneration;
    SettleUnanimatedFixtureSheet();
    NSTimer *retiredTimer=gCollapseTimer;
    NSCAssert(retiredTimer.valid&&gPillExpanded&&gSheet.hidden,@"Current completed close did not resume collapse");
    SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
    NSCAssert(!retiredTimer.valid&&!gCollapseTimer,@"Reopening did not cancel resumed timer");
    NSCAssert(!FinishSheetTransition(retiredClose,NO,YES)&&!gCollapseTimer&&gSheetOpen,@"Late close completion armed timer during reopen");

    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    NSTimer *currentTimer=gCollapseTimer;
    NSCAssert(currentTimer.valid&&currentTimer!=retiredTimer,@"Latest close did not arm a distinct timer");
    NSCAssert(!FinishSheetTransition(retiredClose,NO,YES)&&gCollapseTimer==currentTimer,@"Retired completion restarted current timer");
    [retiredTimer fire];
    NSCAssert(gCollapseTimer==currentTimer&&currentTimer.valid&&gPillExpanded,@"Retired timer modified current expansion");
    [currentTimer fire];
    NSCAssert(!gCollapseTimer&&!currentTimer.valid&&!gPillExpanded&&gPillLabel.hidden,@"Live timer did not collapse exactly once");
    CheckCapsule();

    [ud setInteger:savedDock forKey:kDockKey];LayoutPill();
    NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen,@"Undocked capsule did not reopen panel");
    SettleUnanimatedFixtureSheet();
    NSCAssert(!gCollapseTimer,@"Restored undocked panel armed timer");
    NSCAssert(!OpenSheetTargetCurrent(gWindow,gRoot,reportGeneration,reportSerial)&&
              OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Reopened panel accepted stale report generation");
}

static void CheckRapidSheetTransitions(void (^done)(NSString *)) {
    CheckPillCollapseLifecycle();
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSInteger savedDock=[ud integerForKey:kDockKey];
    [ud setInteger:-1 forKey:kDockKey];SetPillExpanded(YES);
    NSCAssert(gPillExpanded&&!gCollapseTimer,@"Open sheet armed collapse timer");
    FlushLayout();
    CGFloat range=MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height+gScroll.adjustedContentInset.bottom);
    CGFloat offset=MIN(100,range/2);
    NSCAssert(offset>1,@"Transition fixture did not exercise nonzero scroll");
    [gScroll setContentOffset:CGPointMake(0,offset) animated:NO];
    BOOL animated=!UIAccessibilityIsReduceMotionEnabled();
    [UIView setAnimationsEnabled:YES];
    SetSheetOpen(NO);uint64_t close1=gSheetTransitionGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,35*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        SetSheetOpen(YES);uint64_t open2=gSheetTransitionGeneration;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,35*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            SetSheetOpen(NO);uint64_t close3=gSheetTransitionGeneration;
            // Simulate the exact stale-same-target completion race, in
            // addition to the real interrupted UIKit animation callbacks.
            NSCAssert(!FinishSheetTransition(close1,NO,YES),@"Older close completion applied to a newer close");
            NSCAssert(!FinishSheetTransition(open2,YES,NO),@"Interrupted open completion applied to later transition");
            if(animated)NSCAssert(gSheetTransitionPending&&!gSheet.hidden&&!gScrim.hidden&&gSheet.accessibilityViewIsModal&&UnderlyingFocusTarget()==nil&&!gCollapseTimer,@"Stale completion hid a still-closing panel, armed a timer or restored focus early");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,35*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                SetSheetOpen(YES);
                NSCAssert(!FinishSheetTransition(close3,NO,YES)&&gSheetOpen&&!gSheet.hidden&&!gCollapseTimer,@"Stale close applied after reversal");
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW,650*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                    CheckTransitionOpen(offset);
                    SetSheetOpen(NO);
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,400*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                        NSCAssert(!gSheetOpen&&!gSheetTransitionPending&&gSheet.hidden&&gScrim.hidden&&gScrim.alpha<.01,@"Latest close did not settle hidden");
                        NSCAssert(!gSheet.accessibilityViewIsModal&&!gPillHost.accessibilityElementsHidden&&UnderlyingFocusTarget()==gPillHost,@"Close did not restore capsule accessibility");
                        NSTimer *completedCloseTimer=gCollapseTimer;
                        NSCAssert(completedCloseTimer.valid&&gPillExpanded,@"Actual animated close did not arm one timer");
                        SetSheetOpen(YES);
                        NSCAssert(!completedCloseTimer.valid&&!gCollapseTimer,@"Actual animated reopen retained timer");
                        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,650*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                            CheckTransitionOpen(offset);
                            [UIView setAnimationsEnabled:NO];
                            [ud setInteger:savedDock forKey:kDockKey];SetPillExpanded(NO);
                            NSCAssert(!gCollapseTimer,@"Restoring undocked capsule retained collapse timer");
                            CheckNativeModalFocus(^{
                                [gScroll setContentOffset:CGPointZero animated:NO];
                                done([NSString stringWithFormat:@" capsule one-shot timer suspension/resume/manual expiration, rapid transitions settled, scroll=%.1f, native modal focus guard; actualMotion=%@",offset,animated?@"YES":@"Reduce Motion"]);
                            });
                        });
                    });
                });
            });
        });
    });
}
static void PrepareRebuiltFixture(void) {
    gRoot.view.userInteractionEnabled=NO;
    gRoot.overrideUserInterfaceStyle=Arg(@"--light")?UIUserInterfaceStyleLight:UIUserInterfaceStyleDark;
    if(@available(iOS 17.0,*))gRoot.traitOverrides.preferredContentSizeCategory=Arg(@"--large")?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge;
    FlushLayout();
}
typedef void (^FixtureLyricsDelivery)(NSDictionary *);
static FixtureLyricsDelivery BeginDeferredLyricsSearch(BOOL submit) {
    NSCAssert(FixtureLyricsSearchEnabled&&OpenSheetTargetCurrent(gWindow,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),
              @"Deferred search fixture needs a settled sheet");
    __block FixtureLyricsDelivery result=nil;
    __block NSUInteger requests=0;
    gLyricsSearchTestDefer=^(NSString *track,FixtureLyricsDelivery delivery){
        NSCAssert([track isEqualToString:@"42"],@"Unexpected synthetic search ID");
        requests++;result=[delivery copy];
    };
    [gSettingsButtons[1] sendActionsForControlEvents:UIControlEventTouchUpInside]; // real Find action
    YMCDialogContentHost *host=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    NSCAssert(gDlgField&&host.actions.count==2,@"Expected real search confirmation");
    gDlgField.text=@" 42 ";
    void (^retiredHandler)(NSInteger)=[gDlgHandler copy];
    [host.actions[submit?1:0] sendActionsForControlEvents:UIControlEventTouchUpInside];
    [host.actions[1] sendActionsForControlEvents:UIControlEventTouchUpInside]; // retired button
    retiredHandler(1); // retained/replayed choice must not start a second search
    gLyricsSearchTestDefer=nil;
    NSCAssert(!gDlg&&requests==(submit?1u:0u)&&(result!=nil)==submit,@"Search did not consume its explicit choice exactly once");
    return result;
}
static void CheckDeferredLyricsSearch(void (^done)(void)) {
    // The actual production button and its returned UI delivery are used.
    // Real lookup stubs still abort; only inert fixture results are supplied.
    FixtureLyricsSearchEnabled=YES;
    FixtureLyricsSourceReads=0;FixtureLyricsHistoryIntents=0;
    NSDictionary *demo=@{@"plain":@"DEMO"};
    for(NSUInteger i=0;i<2;i++){
        NSDictionary *entry=i?demo:nil;
        FixtureLyricsDelivery closed=BeginDeferredLyricsSearch(YES);
        SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
        closed(entry);
        NSCAssert(!gSheetOpen&&!gDlg&&!gRoot.presentedViewController,@"Deferred result escaped a closed sheet");
        SetSheetOpen(YES);SettleUnanimatedFixtureSheet();

        FixtureLyricsDelivery reopened=BeginDeferredLyricsSearch(YES);
        SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
        SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
        reopened(entry);
        NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Deferred result targeted a reopened sheet");

        FixtureLyricsDelivery replaced=BeginDeferredLyricsSearch(YES);
        ShowDialog(@"DEMO",@"Следующий диалог",nil,@[@"OK"],nil);
        UIView *replacement=gDlg;
        replaced(entry);
        NSCAssert(gDlg==replacement&&!gRoot.presentedViewController,@"Deferred result replaced a newer dialog");
        DismissDialog();

        FixtureLyricsDelivery cancelled=BeginDeferredLyricsSearch(YES);
        BeginDeferredLyricsSearch(NO);
        cancelled(entry);
        NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Older search presented after a later cancelled search");

        FixtureLyricsDelivery history=BeginDeferredLyricsSearch(YES);
        [gSettingsButtons[5] sendActionsForControlEvents:UIControlEventTouchUpInside]; // isolated native history intent stub
        history(entry);
        NSCAssert(FixtureLyricsHistoryIntents==i+1&&!gDlg&&!gRoot.presentedViewController,
                   @"Deferred result survived newer native presentation intent");
    }
    NSCAssert(!FixtureLyricsSourceReads,@"Retired nil result read source state");
    FixtureLyricsDelivery overlapped=BeginDeferredLyricsSearch(YES);
    UIViewController *cover=[UIViewController new];
    cover.modalPresentationStyle=UIModalPresentationPageSheet;
    cover.view.backgroundColor=M3(@"surface");
    [gRoot presentViewController:cover animated:NO completion:^{
        NSCAssert(gRoot.presentedViewController==cover,@"Expected inert modal");
        overlapped(nil);
        NSCAssert(gRoot.presentedViewController==cover&&!gDlg&&!FixtureLyricsSourceReads,
                   @"Deferred result escaped active native presentation");
        [cover dismissViewControllerAnimated:NO completion:^{
            FixtureLyricsDelivery failure=BeginDeferredLyricsSearch(YES);
            failure(nil);
            UIView *failureDialog=gDlg;
            NSCAssert(failureDialog&&FixtureLyricsSourceReads==1&&!gRoot.presentedViewController,
                      @"Current nil result did not show its original dialog");
            failure(demo);
            NSCAssert(gDlg==failureDialog&&!gRoot.presentedViewController,@"Duplicate completion changed the failure dialog");
            DismissDialog();

            FixtureLyricsDelivery older=BeginDeferredLyricsSearch(YES);
            FixtureLyricsDelivery latest=BeginDeferredLyricsSearch(YES);
            older(demo);
            NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Older result won against a newer active search");
            latest(demo);
            // UIKit presentation may settle on its next turn even without animations.
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,80*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
                UINavigationController *nav=(UINavigationController *)gRoot.presentedViewController;
                NSCAssert([nav isKindOfClass:UINavigationController.class]&&[nav.topViewController.title isEqualToString:@"Текст трека"]&&!gDlg,
                           @"Current success did not present original preview");
                [nav dismissViewControllerAnimated:NO completion:^{
                    // Same search serial/sheet still current after native preview
                    // dismissal; even its replay must not create a second result.
                    latest(nil);
                    NSCAssert(!gRoot.presentedViewController&&!gDlg&&FixtureLyricsSourceReads==1,
                               @"Duplicate completion presented again after preview dismissal");
                    FixtureLyricsDelivery retired=BeginDeferredLyricsSearch(YES);
                    YMCWindow *oldWindow=gWindow;
                    UIWindowScene *scene=oldWindow.windowScene;
                    oldWindow.windowScene=nil;
                    EnsureWindow();PrepareRebuiltFixture();
                    NSCAssert(gWindow!=oldWindow&&gWindow.windowScene==scene,@"Expected actual overlay rebuild");
                    SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
                    retired(nil);
                    NSCAssert(!gDlg&&!gRoot.presentedViewController&&FixtureLyricsSourceReads==1,
                               @"Old search escaped its retired overlay");
                    FixtureLyricsSearchEnabled=NO;
                    NSLog(@"PASS: deferred search UI ownership, closed/reopened/rebuilt, newer intent, canceled/duplicate/retired choices, active success/nil");
                    done();
                }];
            });
        }];
    }];
}
typedef void (^FixtureSelfTestDelivery)(NSString *,BOOL);
static UIButton *FixtureSelfTestButton(void) {
    return (UIButton *)gSettingsPairs.firstObject.arrangedSubviews.firstObject;
}
static FixtureSelfTestDelivery BeginDeferredSelfTest(void) {
    UIButton *control=FixtureSelfTestButton();
    __block FixtureSelfTestDelivery result=nil;
    __block NSUInteger requests=0;
    gSelfTestTestDefer=^(FixtureSelfTestDelivery delivery){requests++;result=[delivery copy];};
    [control sendActionsForControlEvents:UIControlEventTouchUpInside];
    gSelfTestTestDefer=nil;
    NSCAssert(requests==1&&result&&!gDlg&&control.enabled,@"Real verification action did not produce one deferred UI delivery");
    return result;
}
static UIView *CheckSelfTestResult(NSString *expected) {
    YMCDialogContentHost *host=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    NSCAssert(gDlg&&host.stack.arrangedSubviews.count>=2&&host.actions.count==2,@"Expected verification result dialog");
    UILabel *title=(UILabel *)host.stack.arrangedSubviews[0],*body=(UILabel *)host.stack.arrangedSubviews[1];
    NSCAssert([title.text isEqualToString:@"Проверка работы"]&&[body.text isEqualToString:expected]&&
               [host.actions[0].currentTitle isEqualToString:@"Отчёт"]&&[host.actions[1].currentTitle isEqualToString:@"Закрыть"],
               @"Current verification changed its result or actions");
    return gDlg;
}
static void CheckDeferredSelfTest(void (^done)(void)) {
    // Only immutable synthetic result strings. The actual diagnostics and
    // request stubs still abort, and no report/share button is activated.
    NSString *pass=@"DEMO PASS",*warn=@"DEMO WARNING";
    FixtureSelfTestDelivery closed=BeginDeferredSelfTest();
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    closed(pass,YES);
    NSCAssert(!gSheetOpen&&!gDlg&&!gRoot.presentedViewController,@"Verification presented after close");
    SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
    FixtureSelfTestDelivery reopened=BeginDeferredSelfTest();
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
    reopened(warn,NO);
    NSCAssert(!gDlg&&!gRoot.presentedViewController&&FixtureSelfTestButton().enabled,@"Verification targeted reopened sheet");

    FixtureSelfTestDelivery replaced=BeginDeferredSelfTest();
    RememberDialogReturnFocus(gSheetCloseButton);
    UIView *focus=gDialogReturnFocus;uint64_t focusGeneration=gDialogReturnGeneration;
    NSCAssert(focus==gSheetCloseButton,@"Expected explicit newer dialog focus");
    ShowDialog(@"DEMO",@"Следующий диалог",nil,@[@"OK"],nil);
    UIView *replacement=gDlg;
    replaced(warn,NO);
    NSCAssert(replacement&&gDlg==replacement&&gDialogReturnFocus==focus&&gDialogReturnGeneration==focusGeneration,
               @"Verification displaced newer dialog or its return focus");
    DismissDialog();
    FixtureSelfTestDelivery dismissed=BeginDeferredSelfTest();
    ShowDialog(@"DEMO",@"Следующий диалог",nil,@[@"OK"],nil);DismissDialog();
    dismissed(pass,YES);
    NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Verification ignored completed newer dialog");

    FixtureLyricsSearchEnabled=YES;
    NSUInteger historyIntents=FixtureLyricsHistoryIntents,sourceReads=FixtureLyricsSourceReads;
    FixtureSelfTestDelivery history=BeginDeferredSelfTest();
    [gSettingsButtons[5] sendActionsForControlEvents:UIControlEventTouchUpInside]; // inert history intent
    history(pass,YES);
    NSCAssert(FixtureLyricsHistoryIntents==historyIntents+1&&!gDlg&&FixtureSelfTestButton().enabled,
               @"Verification ignored newer native presentation intent");
    FixtureSelfTestDelivery cancelled=BeginDeferredSelfTest();
    BeginDeferredLyricsSearch(NO);
    cancelled(warn,NO);
    NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Verification ignored newer cancelled search");
    FixtureSelfTestDelivery beforeSearch=BeginDeferredSelfTest();
    FixtureLyricsDelivery search=BeginDeferredLyricsSearch(YES);
    beforeSearch(pass,YES);
    NSCAssert(!gDlg&&!gRoot.presentedViewController,@"Verification superseded newer active search");
    search(nil);
    NSCAssert(gDlg&&FixtureLyricsSourceReads==sourceReads+1,@"Newer search lost its current nil result");
    DismissDialog();
    FixtureLyricsDelivery beforeVerification=BeginDeferredLyricsSearch(YES);
    UIButton *control=FixtureSelfTestButton();
    [gScroll scrollRectToVisible:[control convertRect:control.bounds toView:gScroll] animated:NO];
    NSCAssert(VisibleSheetFocus(control),@"Verification focus fixture control must be visible");
    FixtureSelfTestDelivery current=BeginDeferredSelfTest();
    beforeVerification(nil);
    NSCAssert(!gDlg&&!gRoot.presentedViewController&&FixtureLyricsSourceReads==sourceReads+1,
               @"Newer verification did not supersede deferred search");
    current(pass,YES);
    UIView *result=CheckSelfTestResult(pass);
    NSCAssert(gDialogReturnFocus==control&&FixtureSelfTestButton().enabled,@"Current success lost return focus or disabled its action");
    current(warn,NO);
    NSCAssert(gDlg==result&&CheckSelfTestResult(pass)==result,@"Replayed verification replaced current result");
    YMCDialogContentHost *currentHost=(YMCDialogContentHost *)gDlg.subviews.firstObject;
    [currentHost.actions[1] sendActionsForControlEvents:UIControlEventTouchUpInside];
    NSCAssert(!gDlg,@"Current verification Close action failed");
    current(warn,NO);
    NSCAssert(!gDlg&&control.enabled,@"Replayed verification reopened after close");

    FixtureSelfTestDelivery older=BeginDeferredSelfTest();
    FixtureSelfTestDelivery latest=BeginDeferredSelfTest();
    older(pass,YES);
    NSCAssert(!gDlg&&!gRoot.presentedViewController&&control.enabled,@"Older verification won against latest request");
    latest(warn,NO);CheckSelfTestResult(warn);DismissDialog();
    NSCAssert(control.enabled,@"Current warning disabled verification action");
    // A current synthetic result delivered synchronously also owns the
    // correct UI; never rely on the dispatch delay for setting up ownership.
    gSelfTestTestDefer=^(FixtureSelfTestDelivery delivery){delivery(pass,YES);};
    [control sendActionsForControlEvents:UIControlEventTouchUpInside];
    gSelfTestTestDefer=nil;
    CheckSelfTestResult(pass);DismissDialog();
    NSCAssert(control.enabled,@"Synchronous current result disabled verification action");
    FixtureLyricsSearchEnabled=NO;

    FixtureSelfTestDelivery overlapped=BeginDeferredSelfTest();
    UIViewController *cover=[UIViewController new];
    cover.modalPresentationStyle=UIModalPresentationPageSheet;
    cover.view.backgroundColor=M3(@"surface");
    [gRoot presentViewController:cover animated:NO completion:^{
        NSCAssert(gRoot.presentedViewController==cover,@"Expected inert modal");
        overlapped(warn,NO);
        NSCAssert(gRoot.presentedViewController==cover&&!gDlg,@"Verification escaped active native modal");
        [cover dismissViewControllerAnimated:NO completion:^{
            FixtureSelfTestDelivery retired=BeginDeferredSelfTest();
            UIButton *oldButton=FixtureSelfTestButton();
            YMCWindow *oldWindow=gWindow;UIWindowScene *scene=oldWindow.windowScene;
            oldWindow.windowScene=nil;EnsureWindow();PrepareRebuiltFixture();
            NSCAssert(gWindow!=oldWindow&&gWindow.windowScene==scene,@"Expected actual overlay rebuild");
            SetSheetOpen(YES);SettleUnanimatedFixtureSheet();
            __block NSUInteger retiredStarts=0;
            gSelfTestTestDefer=^(FixtureSelfTestDelivery delivery){retiredStarts++;};
            [oldButton sendActionsForControlEvents:UIControlEventTouchUpInside];
            gSelfTestTestDefer=nil;
            retired(pass,YES);
            NSCAssert(!retiredStarts&&!gDlg&&!gRoot.presentedViewController&&FixtureSelfTestButton()!=oldButton&&FixtureSelfTestButton().enabled,
                       @"Retired control/result affected rebuilt verification UI");
            NSLog(@"PASS: deferred verification UI ownership, closed/reopened/rebuilt, dialog/focus and modal overlap, cross-search intent, latest/success/warning/replay");
            done();
        }];
    }];
}
static NSUInteger OverlayCount(UIWindowScene *scene) {
    NSUInteger count=0;
    for(UIWindow *window in scene.windows)if([window isKindOfClass:YMCWindow.class]&&window.windowScene==scene)count++;
    return count;
}
static void CheckFreshOverlay(YMCWindow *previous,UIWindowScene *scene,CGFloat selection,NSUInteger chips) {
    NSCAssert(gWindow!=previous&&gWindow.windowScene==scene&&OverlayCount(scene)==1,@"EnsureWindow did not recreate exactly one attached overlay");
    NSCAssert(!OpenSheetTargetCurrent(previous,gRoot,gSheetTransitionGeneration,gDialogPresentationSerial),@"Retired window may target rebuilt overlay with report");
    NSCAssert(!gSheetOpen&&!gSheetTransitionPending&&gSheet.hidden&&gScrim.hidden&&UnderlyingFocusTarget()==gPillHost,@"Rebuilt overlay did not start closed and focusable");
    NSCAssert(!CGRectIsEmpty(gPillHost.frame)&&!gPillDragging&&!gPillExpanded&&!gCollapseTimer,@"Retired capsule state affected rebuilt UI");
    CheckCapsule();
    NSCAssert(fabs(gScroll.contentOffset.y)<1,@"New sheet inherited previous scroll offset");
    NSCAssert(gInfoRow.arrangedSubviews.count==chips&&gInfoFill.superview==gInfoRow,@"Rebuilt status chips were not populated");
    CheckSliderValue(selection);
    YMCWindow *replacement=gWindow;
    EnsureWindow();EnsureWindow();
    NSCAssert(gWindow==replacement&&OverlayCount(scene)==1,@"Repeated EnsureWindow duplicated overlay");
}
static void CheckPickerCancellationRace(void (^done)(void)) {
    UIWindowScene *scene=gWindow.windowScene;
    UIWindow *host=nil;
    for(UIWindow *w in scene.windows)if(w!=gWindow&&!w.hidden){if(!host)host=w;if(w.isKeyWindow){host=w;break;}}
    NSCAssert(host&&host.windowScene==scene,@"Cancellation fixture lacks a connected host window");
    [host makeKeyWindow];
    YMCActions *actions=[YMCActions shared];
    YMCImportPresentation saved=gLyricsImport;
    NSString *savedMessage=gLyricsImportMessage;

    // A connected failed presentation (no picker owner) must restore its
    // own previous key window, not leave the overlay incorrectly key.
    uint64_t failed=YMCImportBegin(&gLyricsImport);
    NSCAssert(failed!=0,@"Could not establish connected orphan fixture");
    actions.lyricsPickerToken=failed;actions.lyricsPickerController=nil;actions.lyricsPickerCancelPendingToken=0;
    actions.lyricsPickerOwnerWindow=gWindow;actions.lyricsPickerPreviousWindow=host;
    [gWindow makeKeyWindow];EnsureWindow();
    NSCAssert(gLyricsImport.phase==YMCImportIdle&&host.isKeyWindow&&!actions.lyricsPickerOwnerWindow&&!actions.lyricsPickerPreviousWindow,
        @"Connected failed chooser did not restore its own host key window");

    // Exercise actual cancellation delegate; no document browser is shown.
    UIDocumentPickerViewController *picker=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
    uint64_t token=YMCImportBegin(&gLyricsImport);
    NSCAssert(token&&token!=failed,@"Cancellation fixture token invalid");
    actions.lyricsPickerToken=token;actions.lyricsPickerController=picker;
    actions.lyricsPickerOwnerWindow=gWindow;actions.lyricsPickerPreviousWindow=host;
    [gWindow makeKeyWindow];FlushLayout();
    [actions documentPickerWasCancelled:picker];
    NSCAssert(!actions.lyricsPickerController&&actions.lyricsPickerCancelPendingToken==token&&gLyricsImport.phase==YMCImportChoosing,
        @"Accepted cancellation did not own its pending transition");
    EnsureWindow();SetSheetOpen(NO);SetSheetOpen(YES);FlushLayout();
    NSCAssert(gLyricsImport.generation==token&&gLyricsImport.phase==YMCImportChoosing&&
        actions.lyricsPickerCancelPendingToken==token&&actions.lyricsPickerPreviousWindow==host&&
        actions.lyricsPickerOwnerWindow==gWindow&&gWindow.isKeyWindow&&!gLyricsImportButton.enabled,
        @"Ensure/reopen consumed pending cancel before its key restoration");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,420*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        NSCAssert(gLyricsImport.generation==token&&gLyricsImport.phase==YMCImportIdle&&gLyricsImportButton.enabled&&host.isKeyWindow&&
            !actions.lyricsPickerCancelPendingToken&&!actions.lyricsPickerPreviousWindow&&!actions.lyricsPickerOwnerWindow,
            @"Accepted cancellation did not finish and restore the connected host");
        NSCAssert(!gRoot.presentedViewController,@"Cancellation fixture unexpectedly presented a native modal");
        gLyricsImport=saved;gLyricsImportMessage=savedMessage;FlushLayout();done();
    });
}
static void CheckLiveCollapseTimerRebuild(CGFloat selection,NSUInteger chips) {
    // The other modal/drag detachments exercise ineligible collapse. Also
    // detach a closed overlay that really owns a valid pending timer.
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSInteger savedDock=[ud integerForKey:kDockKey];
    NSCAssert(!savedDock&&!gPillExpanded&&gSheetOpen,@"Expected open, undocked panel before timer-only rebuild");
    SetSheetOpen(NO);SettleUnanimatedFixtureSheet();
    [ud setInteger:-1 forKey:kDockKey];LayoutPill();
    NSCAssert([gPillHost accessibilityActivate]&&gPillExpanded,@"Could not expand before live timer rebuild");
    NSTimer *retiredTimer=gCollapseTimer;
    NSCAssert(retiredTimer.valid,@"Pre-rebuild eligible capsule lacks live timer");
    YMCWindow *previous=gWindow;
    UIWindowScene *scene=previous.windowScene;
    previous.windowScene=nil;
    EnsureWindow();PrepareRebuiltFixture();
    CheckFreshOverlay(previous,scene,selection,chips);
    NSCAssert(!retiredTimer.valid,@"Rebuild retained timer for old window");
    NSCAssert([gPillHost accessibilityActivate]&&gPillExpanded,@"Could not expand rebuilt capsule");
    NSTimer *newTimer=gCollapseTimer;
    [retiredTimer fire];
    NSCAssert(newTimer.valid&&gCollapseTimer==newTimer&&gPillExpanded,@"Old timer affected newly rebuilt capsule");
    [ud setInteger:savedDock forKey:kDockKey];SetPillExpanded(NO);
    NSCAssert(!newTimer.valid&&!gCollapseTimer,@"Restoring defaults retained rebuilt capsule timer");
    NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen,@"Undocked rebuilt capsule failed to reopen");
    SettleUnanimatedFixtureSheet();
}

static void CheckOverlayRebuild(void (^done)(NSString *)) {
    MoveTransparency(.37125);
    CGFloat selection=PanelTransparencyChoice();
    YMCWindow *previous=gWindow;
    YMCRoot *previousRoot=gRoot;
    UIWindowScene *scene=previous.windowScene;
    UIScrollView *oldScroll=gScroll;
    UIStackView *oldInfo=gInfoRow;
    NSString *oldSignature=[gInfoSig copy];
    NSUInteger chips=oldInfo.arrangedSubviews.count;
    NSCAssert(chips>1&&scene.activationState==UISceneActivationStateForegroundActive,@"Fixture needs initialized chips and active scene");
    CGFloat maxOffset=MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height);
    [gScroll setContentOffset:CGPointMake(0,MIN(80,maxOffset/2)) animated:NO];
    NSCAssert(gScroll.contentOffset.y>1,@"Fixture needs nonzero old scroll");

    // Exercise active local import presentation state without entering a
    // picker, touching a database, or running its backend.
    YMCImportPresentation saved=gLyricsImport;
    NSString *savedMessage=gLyricsImportMessage;
    uint64_t token=YMCImportBegin(&gLyricsImport);
    NSCAssert(token&&YMCImportPicked(&gLyricsImport,token),@"Synthetic reading import not established");
    FlushLayout();

    __block BOOL oldHandlerCalled=NO;
    UITextField *field=Field(@"DEMO",@"Локальное поле",@"Пример",UIKeyboardTypeDefault);
    ShowDialog(@"DEMO",@"Локальная проверка отсоединения",field,@[@"OK"],^(NSInteger index){oldHandlerCalled=YES;});
    UIView *oldDialog=gDlg;
    uint64_t oldDialogGeneration=gSheetTransitionGeneration,oldDialogSerial=gDialogPresentationSerial;
    NSCAssert(oldDialog&&gDlgField==field,@"Expected inert custom dialog before detachment");
    gPillDragging=YES;gPillExpanded=YES;SchedulePillCollapse();
    NSCAssert(!gCollapseTimer,@"Open sheet or dragging capsule armed a collapse timer");

    // Apple documents setting this property to nil to detach a window.
    // The host scene itself remains active and untouched.
    previous.windowScene=nil;
    NSCAssert(previous.windowScene==nil,@"Overlay did not detach");
    EnsureWindow();PrepareRebuiltFixture();
    CheckFreshOverlay(previous,scene,selection,chips);
    NSCAssert(!DismissedDialogFocusTarget(previous,oldDialogGeneration,oldDialogSerial)&&
        !DismissedDialogFocusTarget(previous,gSheetTransitionGeneration,gDialogPresentationSerial),
        @"Retired dismissal window must not retarget rebuilt overlay");
    NSCAssert(gRoot!=previousRoot&&gScroll!=oldScroll&&gInfoRow!=oldInfo&&[gInfoSig isEqualToString:oldSignature],@"Old window view/cache reused instead of rebuilt");
    NSCAssert(!previousRoot.onLayout&&!previousRoot.onEscape&&!previous.rootViewController,@"Retired root retained active callbacks/hierarchy");
    NSCAssert(!gDlg&&!gDlgField&&!gDlgHandler&&!gPrevKey&&!oldDialog.superview&&!oldHandlerCalled,@"Retired custom dialog or key-window state survived");
    NSCAssert(gLyricsImport.generation==token&&YMCImportBusy(gLyricsImport)&&!gLyricsImportButton.enabled&&!gLyricsImportStatus.hidden,@"Rebuild lost active import generation/presentation");
    gLyricsImport=saved;gLyricsImportMessage=savedMessage;FlushLayout();

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,400*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
        NSCAssert(!field.isFirstResponder&&!oldHandlerCalled&&!gDlg,@"Old delayed autofocus/callback escaped its retired dialog");
        NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen,@"Recreated capsule did not open its own sheet");
        FlushLayout();

        // Inert UIKit modal exercises real presentation attachment without
        // opening a picker or performing any backend operations.
        __block YMCWindow *nativeWindow=gWindow;
        __block YMCRoot *nativeRoot=gRoot;
        __block UIViewController *modal=[UIViewController new];
        modal.modalPresentationStyle=UIModalPresentationPageSheet;
        modal.view.backgroundColor=M3(@"surface");
        [nativeRoot presentViewController:modal animated:NO completion:^{
            NSCAssert(nativeRoot.presentedViewController==modal,@"Native modal fixture not presented");
            YMCActions *actions=[YMCActions shared];
            YMCImportPresentation beforeChoosing=gLyricsImport;
            NSString *beforeMessage=gLyricsImportMessage;

            // The inert presented controller substitutes solely for the
            // chooser's UIViewController attachment properties. No picker
            // methods/delegate/backend actions are invoked.
            uint64_t validToken=YMCImportBegin(&gLyricsImport);
            actions.lyricsPickerToken=validToken;actions.lyricsPickerOwnerWindow=nativeWindow;
            actions.lyricsPickerController=(UIDocumentPickerViewController *)modal;
            EnsureWindow();
            NSCAssert(gWindow==nativeWindow&&nativeRoot.presentedViewController==modal&&gLyricsImport.phase==YMCImportChoosing&&
                gLyricsImport.generation==validToken&&actions.lyricsPickerController==(id)modal,@"Valid attached presentation/chooser was abandoned");
            NSCAssert(YMCImportCancel(&gLyricsImport,validToken),@"Synthetic attached choice could not finish");
            actions.lyricsPickerController=nil;actions.lyricsPickerToken=0;actions.lyricsPickerOwnerWindow=nil;

            // Establish a Choosing token whose actual weak picker has no
            // presenting window. Do not keep a strong fixture owner alive.
            uint64_t orphan=YMCImportBegin(&gLyricsImport);
            NSCAssert(orphan!=0,@"Synthetic orphan chooser could not begin");
            actions.lyricsPickerToken=orphan;
            actions.lyricsPickerPreviousWindow=nativeWindow;actions.lyricsPickerOwnerWindow=nativeWindow;
            @autoreleasepool{
                UIDocumentPickerViewController *unpresented=[[UIDocumentPickerViewController alloc]initForOpeningContentTypes:@[UTTypeJSON] asCopy:YES];
                actions.lyricsPickerController=unpresented;
            }
            NSCAssert(!actions.lyricsPickerController.presentingViewController&&!actions.lyricsPickerController.viewIfLoaded.window,
                @"Expected detached weak picker, not an active service chooser");

            nativeWindow.windowScene=nil;
            __weak YMCWindow *weakWindow=nativeWindow;
            __weak YMCRoot *weakRoot=nativeRoot;
            __weak UIViewController *weakModal=modal;
            nativeWindow=nil;nativeRoot=nil;modal=nil;
            // Let the presentation completion return with only weak fixture
            // references. UIKit may keep or release its native controller.
            dispatch_async(dispatch_get_main_queue(),^{
                EnsureWindow();PrepareRebuiltFixture();
                CheckFreshOverlay(weakWindow,scene,selection,chips);
                NSCAssert(gLyricsImport.phase==YMCImportIdle&&gLyricsImport.generation==orphan&&gLyricsImportButton.enabled&&gLyricsImportStatus.hidden,
                    @"Lost Choosing presentation left the rebuilt import permanently busy");
                NSCAssert(!actions.lyricsPickerController&&!actions.lyricsPickerPreviousWindow&&!actions.lyricsPickerOwnerWindow&&actions.lyricsPickerToken==0,@"Orphan chooser ownership retained");
                uint64_t retry=YMCImportBegin(&gLyricsImport);
                NSCAssert(retry&&retry!=orphan&&YMCImportCancel(&gLyricsImport,retry),@"Orphan cancellation did not permit new import token");
                gLyricsImport=beforeChoosing;gLyricsImportMessage=beforeMessage;FlushLayout();

                YMCWindow *survivingWindow=weakWindow;
                YMCRoot *survivingRoot=weakRoot;
                UIViewController *survivingModal=weakModal;
                BOOL survivingPresentation=survivingModal&&survivingRoot.presentedViewController==survivingModal;
                if(survivingPresentation&&survivingWindow)
                    NSCAssert(survivingWindow.rootViewController==survivingRoot,@"Rebuild destructively removed a retained native presentation");
                void (^finish)(void)=^{
                    survivingWindow.hidden=YES;survivingWindow.rootViewController=nil; // fixture cleanup only
                    NSCAssert([gPillHost accessibilityActivate]&&gSheetOpen,@"Second rebuilt overlay could not open");
                    FlushLayout();
                    CheckPickerCancellationRace(^{
                        CheckLiveCollapseTimerRebuild(selection,chips);
                        done([NSString stringWithFormat:@" detached/rebuilt overlay with dialog, picker, and live capsule timer; chips and fractional slider preserved, Reading retained, orphan Choosing retry enabled, pending cancel and key restoration verified, native ownership after fixture release=%@",survivingPresentation?@"retained by UIKit":@"released by UIKit"]);
                    });
                };
                if(survivingPresentation)[survivingModal dismissViewControllerAnimated:NO completion:finish];
                else finish();
            });
        }];
    });
}
static void CheckImport(void) {
    NSCAssert(gLyricsImportButton.enabled && gLyricsImportStatus.hidden,@"Initial import UI wrong");
    uint64_t token=YMCImportBegin(&gLyricsImport);
    FlushLayout();
    NSCAssert(!gLyricsImportButton.enabled && !gLyricsImportStatus.hidden,@"Picker pending UI wrong");
    NSCAssert(YMCImportPicked(&gLyricsImport,token),@"Reading transition failed");
    FlushLayout();
    NSCAssert(!gLyricsImportButton.enabled && [gLyricsImportStatus.messageLabel.text hasPrefix:@"Импортирую"],@"Reading feedback not rendered");
    NSCAssert(YMCImportFinish(&gLyricsImport,token,NO),@"Failure transition failed");
    gLyricsImportMessage=@"Импорт не удался. Тестовый JSON не соответствует формату базы. Старая база и ручные тексты не изменены.";
    FlushLayout();
    NSCAssert(gLyricsImportButton.enabled && !gLyricsImportStatus.hidden && !gLyricsImportStatus.spinner.isAnimating,@"Retry feedback not rendered");
    NSCAssert([gLyricsImportStatus.messageLabel.text isEqualToString:gLyricsImportMessage],@"Failure message lost");
}
// Synthetic high-contrast artwork behind the real overlay, deliberately
// giving the native lens detailed shapes to refract instead of a flat color.
@interface PanelBackdropView : UIView
@property(nonatomic,strong) CAGradientLayer *wash;
@property(nonatomic,strong) CAShapeLayer *lines;
@end
@implementation PanelBackdropView
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        self.wash=[CAGradientLayer layer];
        self.wash.colors=@[(id)[UIColor colorWithRed:.90 green:.12 blue:.10 alpha:1].CGColor,
            (id)[UIColor colorWithRed:.92 green:.54 blue:.08 alpha:1].CGColor,
            (id)[UIColor colorWithRed:.05 green:.55 blue:.63 alpha:1].CGColor,
            (id)[UIColor colorWithRed:.08 green:.04 blue:.20 alpha:1].CGColor];
        self.wash.locations=@[@0,@.34,@.70,@1];
        self.wash.startPoint=CGPointMake(0,0);self.wash.endPoint=CGPointMake(1,1);
        [self.layer addSublayer:self.wash];
        self.lines=[CAShapeLayer layer];self.lines.fillColor=UIColor.clearColor.CGColor;
        self.lines.strokeColor=[UIColor colorWithWhite:1 alpha:.52].CGColor;
        self.lines.lineWidth=9;
        [self.layer addSublayer:self.lines];
    }
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];[CATransaction setDisableActions:YES];
    self.wash.frame=self.bounds;self.lines.frame=self.bounds;
    CGFloat w=self.bounds.size.width,h=self.bounds.size.height;
    UIBezierPath *path=[UIBezierPath bezierPath];
    for(NSUInteger i=0;i<6;i++){
        CGFloat y=h/7*(i+1);
        [path moveToPoint:CGPointMake(0,y)];
        [path addCurveToPoint:CGPointMake(w,y-40) controlPoint1:CGPointMake(w*.32,y-65) controlPoint2:CGPointMake(w*.65,y+45)];
    }
    self.lines.path=path.CGPath;[CATransaction commit];
}
@end
@interface PanelFixtureScene : UIResponder<UIWindowSceneDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic,strong) UIWindowScene *scene;
@property(nonatomic) BOOL started;
- (void)awaitCompactCaptureStage:(NSUInteger)step deadline:(CFTimeInterval)deadline;
- (void)finishCompactCaptureStage:(NSUInteger)step stage:(NSString *)stage base:(NSString *)base deadline:(CFTimeInterval)deadline;
@end
@implementation PanelFixtureScene
- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    if (![scene isKindOfClass:UIWindowScene.class]) return;
    self.scene=(UIWindowScene *)scene;
    self.window=[[UIWindow alloc]initWithWindowScene:self.scene];
    UIViewController *host=[UIViewController new];
    host.overrideUserInterfaceStyle=Arg(@"--light")?UIUserInterfaceStyleLight:UIUserInterfaceStyleDark;
    if(Arg(@"--glass-probe")){
        // A controlled chromatic stimulus in a separate, normal-level
        // host UIWindow. No image drawn into the overlay or effect view.
        host.view=[UIView new];
        host.view.backgroundColor=Arg(@"--probe-green")?
            [UIColor colorWithRed:.02 green:.72 blue:.05 alpha:1]:
            [UIColor colorWithRed:.95 green:.03 blue:.94 alpha:1];
    }else host.view=[[PanelBackdropView alloc]initWithFrame:CGRectZero];
    UILabel *label=[UILabel new]; label.text=@"ЛОКАЛЬНЫЙ UI-ТЕСТ · DEMO"; label.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; label.textColor=UIColor.whiteColor; label.translatesAutoresizingMaskIntoConstraints=NO;
    [host.view addSubview:label];
    [NSLayoutConstraint activateConstraints:@[[label.centerXAnchor constraintEqualToAnchor:host.view.centerXAnchor],[label.topAnchor constraintEqualToAnchor:host.view.safeAreaLayoutGuide.topAnchor constant:8]]];
    self.window.rootViewController=host; [self.window makeKeyAndVisible];
}
- (void)sceneDidBecomeActive:(UIScene *)scene {
    if(self.started)return; self.started=YES;
    if (@available(iOS 16.0,*)) {
        UIInterfaceOrientationMask mask=Arg(@"--landscape")?UIInterfaceOrientationMaskLandscapeRight:UIInterfaceOrientationMaskPortrait;
        [self.window.rootViewController setNeedsUpdateOfSupportedInterfaceOrientations];
        [self.scene requestGeometryUpdateWithPreferences:[[UIWindowSceneGeometryPreferencesIOS alloc]initWithInterfaceOrientations:mask] errorHandler:^(NSError *e){ NSLog(@"Orientation request: %@",e); }];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,750*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self openAtAttempt:0];});
}
- (void)openAtAttempt:(NSInteger)attempt {
    CGSize size=self.window.bounds.size;
    BOOL ready=Arg(@"--landscape")?size.width>size.height:size.height>size.width;
    if(!ready&&attempt<15){dispatch_after(dispatch_time(DISPATCH_TIME_NOW,300*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self openAtAttempt:attempt+1];});return;}
    NSCAssert(ready,@"Could not change actual simulator orientation");
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    [ud removeObjectForKey:kPosKey];[ud setInteger:0 forKey:kDockKey];[ud setBool:YES forKey:kEnabledKey];
    if(!Arg(@"--transparency-restore")){
        [ud removeObjectForKey:kPanelTransparencyKey];[ud removeObjectForKey:kPanelDensityKey];
    }
    if(Arg(@"--glass-probe"))[ud setDouble:1 forKey:kPanelTransparencyKey];
    // Real UI, no YMCUIStart, player/native hook installation or refresh handler.
    gSafeMode=YES; BuildUI(self.scene);
    // Install only this local UI observer, never YMCUIStart/hook installation.
    InstallExtrasObserver();
    // The fixture exercises only explicit programmatic interactions below.
    gRoot.view.userInteractionEnabled=NO;
    gRoot.overrideUserInterfaceStyle=Arg(@"--light")?UIUserInterfaceStyleLight:UIUserInterfaceStyleDark;
    if (@available(iOS 17.0,*))
        gRoot.traitOverrides.preferredContentSizeCategory=Arg(@"--large")?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge;
    [UIView setAnimationsEnabled:NO];
    FlushLayout();
    if(Arg(@"--glass-probe")){
        if(!Arg(@"--probe-capsule"))NSCAssert([gPillHost accessibilityActivate],@"Glass probe could not open real sheet");
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self finishGlassProbe];});
        return;
    }
    NSCAssert([gPillHost accessibilityActivate],@"Capsule accessibility action missing");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,350*NSEC_PER_MSEC),dispatch_get_main_queue(),^{[self checkPanel];});
}
- (void)finishGlassProbe {
    FlushLayout();
    BOOL capsule=Arg(@"--probe-capsule");
    NSCAssert(gWindow!=self.window&&gWindow.windowScene==self.window.windowScene&&gWindow.windowLevel>self.window.windowLevel,
        @"Probe must use a separate higher-level overlay UIWindow");
    NSCAssert(capsule?(!gSheetOpen&&gSheet.hidden):(gSheetOpen&&!gSheet.hidden),@"Glass probe surface not visible");
    NSCAssert(fabs(PanelTransparencyChoice()-1)<1e-6,@"Probe must use maximum saved transparency");
    CGRect rect=capsule?gPillHost.frame:gSheet.frame;
    CGRect viewport=gRoot.view.bounds;
    NSCAssert(rect.size.width>0&&rect.size.height>0,@"Probe lens frame missing");
    UIVisualEffectView *materialView=capsule?gPill:gSheet;
    NSString *materialName=materialView.effect?NSStringFromClass(materialView.effect.class):@"nil";
    NSDictionary *metadata=@{
        @"compatibility":([NSBundle.mainBundle.infoDictionary[@"UIDesignRequiresCompatibility"] boolValue])?@YES:@NO,
        @"backdrop":Arg(@"--probe-green")?@"green":@"magenta",
        @"style":Arg(@"--light")?@"light":@"dark",
        @"surface":capsule?@"capsule":@"sheet",
        @"viewport":@[@(viewport.size.width),@(viewport.size.height)],
        @"rect":@[@(rect.origin.x),@(rect.origin.y),@(rect.size.width),@(rect.size.height)],
        @"reduceTransparency":(UIAccessibilityIsReduceTransparencyEnabled())?@YES:@NO,
        @"accessibilityContrast":@(gRoot.traitCollection.accessibilityContrast),
        @"highAccessibilityContrast":(gRoot.traitCollection.accessibilityContrast==UIAccessibilityContrastHigh)?@YES:@NO,
        @"separateWindow":(gWindow!=self.window)?@YES:@NO,
        @"overlayWindowLevel":@(gWindow.windowLevel),
        @"hostWindowLevel":@(self.window.windowLevel),
        @"rootAlpha":@(gRoot.view.alpha),@"windowAlpha":@(gWindow.alpha),
        @"rootOpaque":(gRoot.view.opaque)?@YES:@NO,@"windowOpaque":(gWindow.opaque)?@YES:@NO,
        @"rootBackgroundAlpha":@(CGColorGetAlpha(gRoot.view.backgroundColor.CGColor)),
        @"windowBackgroundAlpha":@(CGColorGetAlpha(gWindow.backgroundColor.CGColor)),
        @"scrimAlpha":@(gScrim.alpha),
        @"scrimBackgroundAlpha":@(CGColorGetAlpha(gScrim.backgroundColor.CGColor)),
        @"material":materialName,
        @"materialAlpha":@(materialView.alpha),
        @"materialOpaque":(materialView.opaque)?@YES:@NO,
        @"materialContentBackgroundAlpha":@(materialView.contentView.backgroundColor?CGColorGetAlpha(materialView.contentView.backgroundColor.CGColor):0),
    };
    NSString *marker=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/glass-probe.json"];
    NSError *error=nil;
    NSData *json=[NSJSONSerialization dataWithJSONObject:metadata options:NSJSONWritingPrettyPrinted error:&error];
    NSCAssert(json!=nil,@"Probe metadata serialization failed: %@",error);
    NSCAssert([[NSFileManager defaultManager] createDirectoryAtPath:marker.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error],@"Probe marker folder: %@",error);
    NSCAssert([json writeToFile:marker options:NSDataWritingAtomic error:&error],@"Probe marker write: %@",error);
}
- (void)checkPanel {
    FlushLayout(); CheckSheetContrastInputs(); CheckPanelTransparency(); CheckStatusStates(); CheckMetadataChips(); CheckAnalyticsBreakdown(); CheckGeometry(Arg(@"--large"),Arg(@"--landscape"));
    if(Arg(@"--transition")) CheckSheetFlick();
    if(Arg(@"--analytics")){
        CheckExtrasCoalescing(^(NSString *result){[self finishPanelChecks:result];});
    }else if(Arg(@"--transition")){
        CheckRapidSheetTransitions(^(NSString *result){
            CheckDeferredLyricsSearch(^{
                CheckDeferredSelfTest(^{[self finishPanelChecks:[result stringByAppendingString:@"; deferred search/verification delivery ownership (synthetic)"]];});
            });
        });
    }else if(Arg(@"--rebuild")){
        CheckOverlayRebuild(^(NSString *result){[self finishPanelChecks:result];});
    }else [self finishPanelChecks:@""];
}
- (void)finishPanelChecks:(NSString *)extrasResult {
    CheckImport();
    NSCAssert([gRoot accessibilityPerformEscape],@"Escape did not close actual sheet");
    NSCAssert(!gSheetOpen,@"Sheet failed to close");
    NSCAssert([gPillHost accessibilityActivate],@"Capsule failed to reopen sheet");
    FlushLayout();
    NSCAssert(!gLyricsImportStatus.hidden && [gLyricsImportStatus.messageLabel.text isEqualToString:gLyricsImportMessage],@"Import feedback lost on reopening");
    CheckDialogFocusWhileScrolled();
    if(Arg(@"--transition")){CheckManualLyricsConfirmations();CheckOwnSubConfirmations();CheckBackgroundProbeReportCopy();}
    CheckSyntheticDialogs(Arg(@"--dialog"));
    if(Arg(@"--keyboard")){
        UITextField *input=Field(@"Локальная проверка",@"Поле ввода",@"Пример",UIKeyboardTypeDefault);
        ShowDialog(@"Ввод текста",DialogBody(),FieldStack(@[input]),@[@"Отмена",@"Сохранить"],nil);
        // Explicit programmatic focus only; all user taps remain disabled.
        AwaitStableKeyboardLayout(gDlg,input,CACurrentMediaTime()+6,nil,0,0,^{
            NSCAssert(input.isFirstResponder && gWindow.isKeyWindow,@"Actual dialog no longer auto-focuses its first field");
            YMCDialogContentHost *host=CheckDialogLayout(YES);
            CGRect keyboard=[gDlg convertRect:gDlg.keyboardLayoutGuide.layoutFrame toView:gRoot.view];
            CGRect card=[host.card convertRect:host.card.bounds toView:gRoot.view];
            NSCAssert(CGRectGetMaxY(card)<=CGRectGetMinY(keyboard)+1,@"Card overlaps the active keyboard layout guide: card=%@ guide=%@",NSStringFromCGRect(card),NSStringFromCGRect(keyboard));
            [host.scroll scrollRectToVisible:CGRectInset([input convertRect:input.bounds toView:host.scroll],0,-4) animated:NO];
            NSCAssert(CGRectContainsRect(CGRectInset(host.scroll.bounds,-1,-1),[input convertRect:input.bounds toView:host.scroll]),
                @"Focused input is offscreen: input=%@ viewport=%@ content=%@",NSStringFromCGRect([input convertRect:input.bounds toView:host.scroll]),
                NSStringFromCGRect(host.scroll.bounds),NSStringFromCGSize(host.scroll.contentSize));
            NSLog(@"Dialog keyboard guide: %@ card: %@",NSStringFromCGRect(keyboard),NSStringFromCGRect(card));
            [self finishMarker:[NSString stringWithFormat:@" focused keyboard guide=%@",NSStringFromCGRect(keyboard)]];
        });
        return;
    }else if(Arg(@"--dialog")) {
        NSCAssert(gDlg!=nil,@"Dialog screenshot fixture missing");
    }else if(Arg(@"--analytics")){
        CGRect details=[gAnalyticsCountLabel.superview convertRect:gAnalyticsCountLabel.superview.bounds toView:gScroll];
        [gScroll scrollRectToVisible:details animated:NO];
        NSCAssert(CGRectContainsRect(CGRectInset(gScroll.bounds,-1,-1),[gAnalyticsCountLabel.superview convertRect:gAnalyticsCountLabel.superview.bounds toView:gScroll]),@"Privacy breakdown screenshot not reachable");
    }else if(Arg(@"--import")){
        CGRect status=[gLyricsImportStatus convertRect:gLyricsImportStatus.bounds toView:gStack];
        CGRect inScroll=[gStack convertRect:status toView:gScroll];
        CGFloat end=MAX(0,gScroll.contentSize.height-gScroll.bounds.size.height+gScroll.adjustedContentInset.bottom);
        [gScroll setContentOffset:CGPointMake(0,MIN(end,MAX(0,CGRectGetMinY(inScroll)-20))) animated:NO];
        NSCAssert(CGRectIntersectsRect(gScroll.bounds,[gLyricsImportStatus convertRect:gLyricsImportStatus.bounds toView:gScroll]),@"Import feedback is not reachable");
    }else if(Arg(@"--capsule")) {
        NSCAssert([gRoot accessibilityPerformEscape],@"Capsule scenario failed to close sheet");
    } else [gScroll setContentOffset:CGPointZero animated:NO];
    [self finishMarker:extrasResult];
}
// Simulator-only screenshot handshake. The shell asks for each fixed
// stage only after taking the preceding real simctl screenshot. The app
// never renders a substitute PNG and does not progress without a request.
- (void)awaitCompactCaptureStage:(NSUInteger)step deadline:(CFTimeInterval)deadline {
    NSArray<NSString *> *stages=@[@"capsule-compact-ready",@"capsule-compact-error",
                                 @"capsule-compact-error-large",@"capsule-compact-done"];
    NSCAssert(step<stages.count,@"Invalid compact snapshot step");
    NSString *stage=stages[step];
    NSString *base=[[NSHomeDirectory() stringByAppendingPathComponent:@"Documents"] stringByAppendingPathComponent:stage];
    NSString *request=[base stringByAppendingString:@".request"];
    if(![[NSFileManager defaultManager] fileExistsAtPath:request]){
        if(CACurrentMediaTime()>=deadline){NSCAssert(NO,@"Timed out waiting for fixture-only compact snapshot request: %@",stage);return;}
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            [self awaitCompactCaptureStage:step deadline:deadline];
        });
        return;
    }
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSCAssert(!gSheetOpen&&gSheet.hidden&&gScrim.hidden&&!gSheetTransitionPending&&!gDlg&&
              gPillHost.window==gWindow&&!gWindow.hidden&&!gPillHost.hidden&&gWindow.windowScene&&
              gWindow.windowScene==self.window.windowScene,
              @"Compact capture requires the actual visible closed overlay");
    if(step==0){
        // This is the existing --capsule synthetic baseline, not a live list
        // result or any user preference. Restore it after the last capture.
        NSCAssert(![ud integerForKey:kDockKey]&&!gPillExpanded&&gSafeMode&&
                  gListCount==0&&!gListDate&&!gListError&&YMCEnabled()&&
                  [gPill.traitCollection.preferredContentSizeCategory isEqualToString:UIContentSizeCategoryLarge],
                  @"Unexpected initial compact snapshot fixture state");
        [ud setInteger:-1 forKey:kDockKey];gPillExpanded=NO;
        gSafeMode=NO;ApplyListResult(37,nil);
    }else if(step==1){
        ApplyListResult(-1,@"DEMO failure");
    }else if(step==2){
        if(@available(iOS 17.0,*))gRoot.traitOverrides.preferredContentSizeCategory=UIContentSizeCategoryAccessibilityExtraExtraExtraLarge;
    }else{
        // Acknowledge only after the shell has captured the large-text state;
        // restore every fixture value changed by this sequence.
        if(@available(iOS 17.0,*))gRoot.traitOverrides.preferredContentSizeCategory=UIContentSizeCategoryLarge;
        [ud setInteger:0 forKey:kDockKey];gPillExpanded=NO;
        gSafeMode=YES;gListCount=0;gListDate=nil;gListError=nil;
    }
    // Yield to UIKit for trait/layout propagation. Do not mark the screenshot
    // ready until the real capsule reports the requested content-size trait.
    dispatch_async(dispatch_get_main_queue(),^{
        [self finishCompactCaptureStage:step stage:stage base:base deadline:CACurrentMediaTime()+3];
    });
}
- (void)finishCompactCaptureStage:(NSUInteger)step stage:(NSString *)stage base:(NSString *)base deadline:(CFTimeInterval)deadline {
    FlushLayout();
    BOOL done=step==3,large=step==2;
    if(![gPill.traitCollection.preferredContentSizeCategory isEqualToString:
         (large?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge)]){
        if(CACurrentMediaTime()>=deadline){NSCAssert(NO,@"Compact screenshot content-size trait did not propagate");return;}
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,100*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
            [self finishCompactCaptureStage:step stage:stage base:base deadline:deadline];
        });
        return;
    }
    CheckCapsule();
    NSCAssert(!gSheetOpen&&gSheet.hidden&&gScrim.hidden&&!gSheetTransitionPending&&!gDlg&&
              !gWindow.hidden&&!gPillHost.hidden&&gPillHost.window==gWindow&&UnderlyingFocusTarget()==gPillHost,
              @"Compact screenshot lost the closed visible overlay");
    NSUserDefaults *ud=NSUserDefaults.standardUserDefaults;
    NSString *summary;
    if(done){
        NSCAssert(![ud integerForKey:kDockKey]&&!gPillExpanded&&gSafeMode&&
                  gListCount==0&&!gListDate&&!gListError&&
                  !gPillLabel.hidden&&gPillBrand.hidden&&gPillStateSymbol.hidden&&
                  [gPillHost.accessibilityValue hasPrefix:@"безопасный режим"],
                  @"Compact screenshot fixture did not restore its baseline");
        summary=@"PASS compact screenshot fixture restored baseline";
    }else{
        NSString *symbol=step==0?@"checkmark":@"exclamationmark.triangle";
        NSString *status=step==0?@"список получен":@"ошибка обновления";
        CGRect root=gRoot.view.bounds;
        UIEdgeInsets safe=gRoot.view.safeAreaInsets;
        YMCCapsuleArea area=YMCCapsuleAvailableArea(root.size.width,root.size.height,safe.left,safe.right,safe.top,safe.bottom);
        NSCAssert([ud integerForKey:kDockKey]==-1&&!gPillExpanded&&fabs(gPillHost.frame.origin.x-area.left)<.01&&
                  fabs(gPillHost.bounds.size.width-44)<.01&&fabs(gPillHost.bounds.size.height-44)<.01&&
                  gPillLabel.hidden&&gBadge.hidden&&gPillBrand.hidden==large&&
                  !gPillStateSymbol.hidden&&gPillStateSymbol.image&&
                  [gPillStateSymbolName isEqualToString:symbol]&&
                  [gPillHost.accessibilityValue hasPrefix:status]&&
                  ![gDot.layer animationForKey:@"pulse"]&&UnderlyingFocusTarget()==gPillHost,
                  @"Compact screenshot would not show the requested actual stage: %@",stage);
        if(large)NSCAssert(gDot.bounds.size.width>=20,@"Large compact glyph not enlarged");
        else NSCAssert([gPillBrand.text isEqualToString:@"YMC"],@"Compact brand missing");
        NSData *sample=CompactGlyphSilhouette(gPillStateSymbol.image);
        NSCAssert(sample.length&&![sample isEqual:CompactGlyphSilhouette(nil)],@"Compact screenshot glyph has no non-color shape");
        summary=[NSString stringWithFormat:@"PASS compact screenshot %@ (synthetic); frame=%@ category=%@ symbol=%@ wordmark=%@",
                 stage,NSStringFromCGRect(gPillHost.frame),gPill.traitCollection.preferredContentSizeCategory,symbol,large?@"hidden":@"YMC"];
    }
    NSError *error=nil;
    NSCAssert([summary writeToFile:[base stringByAppendingString:@".ready"] atomically:YES encoding:NSUTF8StringEncoding error:&error],
              @"Compact screenshot ready marker write: %@",error);
    if(!done)[self awaitCompactCaptureStage:step+1 deadline:CACurrentMediaTime()+45];
}
- (void)finishMarker:(NSString *)suffix {
    NSString *marker=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/panel-test-passed"];
    NSString *result=[NSString stringWithFormat:@"PASS actual settings sheet native/legacy/opaque material, deterministic RGB/gray contrast inputs, native continuous slider, saved-vs-system AX override semantics, migrated/exact saved transparency and passive groups, callback status transitions/retention (synthetic), qualified safe-mode and compatibility/list summaries, explicit mod build/host version metadata and accessible chip identity/wrapping, analytics scope/total/retention (synthetic), capsule bounds/shadow, six compact monochrome status glyphs and unchanged hit geometry/AX, modal/escape, scroll reachability, import state/retention, long dialog/reflow/actions, persistent prefilled field captions and AX labels, visible dialog return focus/scroll retention, synthetic input; viewport=%@ category=%@ shadowEdgeError=%.9fpt%@",NSStringFromCGRect(gRoot.view.bounds),gRoot.traitCollection.preferredContentSizeCategory,MaxShadowEdgeError,suffix];
    NSError *error=nil;
    NSCAssert([[NSFileManager defaultManager] createDirectoryAtPath:marker.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&error],@"marker directory: %@",error);
    NSCAssert([result writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:&error],@"marker write: %@",error);
    if(Arg(@"--capsule")&&Arg(@"--compact-snapshots"))
        [self awaitCompactCaptureStage:0 deadline:CACurrentMediaTime()+45];
}
@end
@interface PanelFixtureApp : UIResponder<UIApplicationDelegate>@end
@implementation PanelFixtureApp
- (UIInterfaceOrientationMask)application:(UIApplication *)application supportedInterfaceOrientationsForWindow:(UIWindow *)window {
    return Arg(@"--landscape")?UIInterfaceOrientationMaskLandscapeRight:UIInterfaceOrientationMaskPortrait;
}
- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)session options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config=[[UISceneConfiguration alloc]initWithName:@"Default" sessionRole:session.role];
    config.delegateClass=PanelFixtureScene.class;return config;
}
@end
int main(int argc,char **argv){@autoreleasepool{return UIApplicationMain(argc,argv,nil,NSStringFromClass(PanelFixtureApp.class));}}
