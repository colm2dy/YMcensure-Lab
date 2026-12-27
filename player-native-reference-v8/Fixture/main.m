#import <UIKit/UIKit.h>
#import <math.h>
#import "../Sources/YMCPlayerView.h"
#import "../Sources/YMCLayoutMetrics.h"
// Standalone test harness. No audio, network, player library or launch into other apps.
static UIView *FindView(UIView *v, NSString *ident) {
    if([v.accessibilityIdentifier isEqualToString:ident])return v;
    for(UIView *sub in v.subviews){UIView *r=FindView(sub,ident);if(r)return r;}return nil;
}
static BOOL Inside(UIView *possible,UIView *ancestor){for(UIView *v=possible;v;v=v.superview)if(v==ancestor)return YES;return NO;}
// Do not accept the iOS 26 default system-type selected tile inside the custom
// rounded glass. This invariant catches the V4 visual regression before capture.
static BOOL PlainGlyphButton(UIButton *b){
    if(!b||b.buttonType!=UIButtonTypeCustom||b.configuration||b.currentBackgroundImage)return NO;
    if([b backgroundImageForState:UIControlStateNormal]||[b backgroundImageForState:UIControlStateSelected])return NO;
    return !b.backgroundColor||CGColorGetAlpha(b.backgroundColor.CGColor)<.01;
}
static BOOL BareTransportButton(UIButton *b,UIView *chrome){
    if(!PlainGlyphButton(b)||!b.imageView.image||b.bounds.size.width<43.9||b.bounds.size.height<43.9)return NO;
    CGFloat white=0,alpha=0;if(![b.tintColor getWhite:&white alpha:&alpha]||white<.90||alpha<.9)return NO;
    // The local chrome must have no intervening material/opaque disk around transport.
    for(UIView *v=b.superview;v&&v!=chrome;v=v.superview)if([v isKindOfClass:UIVisualEffectView.class])return NO;
    UIView *holder=b.superview;if(holder&&holder.backgroundColor&&CGColorGetAlpha(holder.backgroundColor.CGColor)>.01)return NO;
    return YES;
}
static BOOL CircularFavorite(UIVisualEffectView *plate,UIButton *heart){
    if(!plate||!heart||plate.hidden||!Inside(heart,plate)||!PlainGlyphButton(heart)||!plate.clipsToBounds)return NO;
    CGFloat white=0,alpha=0;if(![heart.tintColor getWhite:&white alpha:&alpha]||white<.90||alpha<.90)return NO;
    if(fabs(plate.bounds.size.width-YMC_FAVORITE_GLASS_SIZE)>.75||fabs(plate.bounds.size.height-YMC_FAVORITE_GLASS_SIZE)>.75||fabs(plate.layer.cornerRadius-YMC_FAVORITE_GLASS_SIZE/2)>.25)return NO;
    if(![plate.layer.cornerCurve isEqualToString:kCACornerCurveCircular]||heart.bounds.size.width<43.9||heart.bounds.size.height<43.9)return NO;
    if(UIAccessibilityIsReduceTransparencyEnabled())return !plate.effect&&plate.backgroundColor&&CGColorGetAlpha(plate.backgroundColor.CGColor)>.99;
#if defined(__IPHONE_26_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_26_0
    if(@available(iOS 26.0,*))return [plate.effect isKindOfClass:UIGlassEffect.class];
#endif
    return [plate.effect isKindOfClass:UIBlurEffect.class];
}
static UIControl *FindControl(UIView *v, NSString *ident) {
    if([v isKindOfClass:UIControl.class] && [v.accessibilityIdentifier isEqualToString:ident])return (UIControl *)v;
    for(UIView *sub in v.subviews){UIControl *c=FindControl(sub,ident);if(c)return c;} return nil;
}
static UIImage *Cover(void) {
    NSString *path=[[NSBundle mainBundle] pathForResource:@"cover" ofType:@"png"];
    return [UIImage imageWithContentsOfFile:path];
}
// Original test-only host lyrics controller; its content, fonts, timing and scroll
// belong exclusively to this cooperative host, not the player chrome.
@interface FixtureLyricsVC : UIViewController <UITextViewDelegate>
@property(nonatomic,readonly) UITextView *textView;
- (void)showOriginalFixtureTextForItemID:(NSString *)itemID;
@end
@implementation FixtureLyricsVC
- (void)loadView {
    UITextView *t=[UITextView new];t.backgroundColor=UIColor.clearColor;t.editable=NO;t.selectable=NO;
    t.textContainerInset=UIEdgeInsetsMake(9,0,15,0);t.textContainer.lineFragmentPadding=0;
    t.accessibilityIdentifier=@"fixture.host.lyrics";t.accessibilityLabel=@"Текст тестового хоста";t.isAccessibilityElement=YES;
    t.delegate=self;t.alwaysBounceVertical=YES;t.showsVerticalScrollIndicator=YES;t.adjustsFontForContentSizeCategory=NO;
    self.view=t;
    [self showOriginalFixtureTextForItemID:@"sample-1"];
}
- (UITextView *)textView {return (UITextView *)self.view;}
- (void)showOriginalFixtureTextForItemID:(NSString *)itemID {
    NSString *words=[itemID isEqualToString:@"sample-1"]?@"Гаснет вечер.\nНад водой медленно загорается новый свет.\nУтро ближе, чем кажется.\nНочь хранит тишину.\nПо дороге ввысь.\nСлышно дыхание ветра.\nМы идём за горизонтом.\nТам начинается день.":@"Другой день.\nНовый свет над водой.\nДорога продолжается.";
    UIFont *font=[UIFont systemFontOfSize:25 weight:UIFontWeightMedium];
    NSMutableParagraphStyle *ps=[NSMutableParagraphStyle new];ps.lineSpacing=7;ps.paragraphSpacing=17;
    NSDictionary *attrs=@{NSFontAttributeName:font,NSForegroundColorAttributeName:[UIColor colorWithWhite:.93 alpha:1],NSParagraphStyleAttributeName:ps};
    self.textView.attributedText=[[NSAttributedString alloc]initWithString:words attributes:attrs];
    self.textView.accessibilityValue=words;[self.textView setContentOffset:CGPointZero animated:NO];
}
@end
static NSString *const FixtureChromeKey=@"fixture.chromeStyle.v8";
@interface FixtureVC : UIViewController <YMCPlayerDelegate>
@end
@implementation FixtureVC {
    YMCPlayerView *_player; YMCPlayerState *_model; FixtureLyricsVC *_nativeLyrics; NSUInteger _actions, _seeks, _volumeChanges; YMCPlayerAction _last; double _seek; BOOL _hold;
}
- (void)loadView {
    _player=[[YMCPlayerView alloc]initWithFrame:UIScreen.mainScreen.bounds]; self.view=_player; _player.delegate=self;
    _model=[YMCPlayerState new]; _model.itemID=@"sample-1"; _model.title=@"После заката"; _model.artist=@"YMC Studio • демо";
    _model.artwork=Cover(); _model.duration=214; _model.elapsed=104; _model.playing=YES; _model.seekable=YES;
    _model.lyrics=@"Гаснет вечер.\nНад водой медленно загорается новый свет.\nУтро ближе, чем кажется.";
    BOOL coreOnly=[NSProcessInfo.processInfo.arguments containsObject:@"-coreOnly"];
    _model.availableActions=[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(YMCPlayerActionCollapse,coreOnly?YMCPlayerActionShuffle+1:YMCPlayerActionOutput+1)];
    _model.volumeAvailable=!coreOnly;_model.volume=.28;_model.favorite=YES;_model.outputDisplayName=coreOnly?nil:@"Системный выход";
    NSArray *args=NSProcessInfo.processInfo.arguments;
    _model.chromeStyle=[self savedChromeStyle];
    if([args containsObject:@"-black"]||[args containsObject:@"-blackLyrics"])_model.chromeStyle=YMCPlayerChromeStyleOLED;
    else if([args containsObject:@"-artwork"]||[args containsObject:@"-lyrics"]||[args containsObject:@"-coreOnly"]||[args containsObject:@"-unboundLyrics"]||[args containsObject:@"-acceptance"])_model.chromeStyle=YMCPlayerChromeStyleArtwork;
    [_player render:_model animated:NO];
    // Host, not the chrome, performs normal UIKit child containment and layout.
    if(![NSProcessInfo.processInfo.arguments containsObject:@"-unboundLyrics"]){
        _nativeLyrics=[FixtureLyricsVC new];[self addChildViewController:_nativeLyrics];
        UIView *slot=_player.hostLyricsContainer,*content=_nativeLyrics.view;
        [slot addSubview:content];content.translatesAutoresizingMaskIntoConstraints=NO;
        [NSLayoutConstraint activateConstraints:@[[content.topAnchor constraintEqualToAnchor:slot.topAnchor],[content.bottomAnchor constraintEqualToAnchor:slot.bottomAnchor],[content.leadingAnchor constraintEqualToAnchor:slot.leadingAnchor],[content.trailingAnchor constraintEqualToAnchor:slot.trailingAnchor]]];
        [_nativeLyrics didMoveToParentViewController:self];[_player markHostLyricsContentReady:content forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration];
    }
}
- (YMCPlayerChromeStyle)savedChromeStyle {return [[NSUserDefaults standardUserDefaults] integerForKey:FixtureChromeKey]==YMCPlayerChromeStyleOLED?YMCPlayerChromeStyleOLED:YMCPlayerChromeStyleArtwork;}
- (void)selectChromeStyle:(YMCPlayerChromeStyle)style {
    _model.chromeStyle=style==YMCPlayerChromeStyleOLED?YMCPlayerChromeStyleOLED:YMCPlayerChromeStyleArtwork;
    [[NSUserDefaults standardUserDefaults] setInteger:_model.chromeStyle forKey:FixtureChromeKey];[_player render:_model animated:NO];
}
- (void)showFixtureSettings {
    UIAlertController *menu=[UIAlertController alertControllerWithTitle:@"Оформление плеера" message:@"Настройка тестового хоста. Выбор сохраняется здесь, не в компоненте." preferredStyle:UIAlertControllerStyleActionSheet];
    NSArray *titles=@[@"По цвету обложки",@"Глубокий чёрный (OLED)"];
    for(NSInteger n=0;n<titles.count;n++){
        NSString *title=_model.chromeStyle==n?[NSString stringWithFormat:@"✓ %@",titles[n]]:titles[n];
        [menu addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){[self selectChromeStyle:(YMCPlayerChromeStyle)n];}]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];
    UIPopoverPresentationController *pop=menu.popoverPresentationController;pop.sourceView=[self button:YMCPlayerActionYMC];pop.sourceRect=pop.sourceView.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}
- (void)playerView:(YMCPlayerView *)view requestAction:(YMCPlayerAction)action forItemID:(NSString *)itemID {
    if(![_model.itemID isEqualToString:itemID])return;
    _actions++; _last=action;
    if(_hold)return;
    switch(action) {
        case YMCPlayerActionPlayPause: _model.playing=!_model.playing; break;
        case YMCPlayerActionLyrics: _model.lyricsVisible=!_model.lyricsVisible; break;
        case YMCPlayerActionRepeat: _model.repeat=(_model.repeat+1)%3; break;
        case YMCPlayerActionShuffle: _model.shuffle=!_model.shuffle; break;
        case YMCPlayerActionFavorite:_model.favorite=!_model.favorite;break;
        case YMCPlayerActionYMC:[self showFixtureSettings];return;
        default: break; // Fixture only records navigation; no fake menu or other engine.
    } [_player render:_model animated:YES];
}
- (void)playerView:(YMCPlayerView *)view requestSeek:(NSTimeInterval)seconds forItemID:(NSString *)itemID { if(![_model.itemID isEqualToString:itemID])return; _seeks++; _seek=seconds; if(_hold)return; _model.elapsed=seconds; [view render:_model animated:NO]; }
- (void)playerView:(YMCPlayerView *)view requestVolume:(float)value forItemID:(NSString *)itemID {if(![_model.itemID isEqualToString:itemID]||!_model.volumeAvailable)return;_volumeChanges++;if(_hold)return;_model.volume=value;[view render:_model animated:NO];}
- (UIButton *)button:(YMCPlayerAction)a { return (UIButton *)FindControl(_player,[NSString stringWithFormat:@"ymc.action.%ld",(long)a]); }
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated]; NSArray *args=NSProcessInfo.processInfo.arguments;
    if ([args containsObject:@"-acceptance"]){ dispatch_async(dispatch_get_main_queue(),^{ [self checkContract]; }); }
    else {
        if ([args containsObject:@"-lyrics"]||[args containsObject:@"-blackLyrics"]||[args containsObject:@"-unboundLyrics"]){_model.lyricsVisible=YES;[_player render:_model animated:NO];}
        if([args containsObject:@"-themeMenu"])[self showFixtureSettings];
        NSString *token=[[NSUserDefaults standardUserDefaults] stringForKey:@"ready"];
        if(token.length) dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(([args containsObject:@"-themeMenu"]?.65:.35)*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
            NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
            NSString *f=[NSString stringWithFormat:@"ready-%@.txt",token.lastPathComponent];
            [@"READY" writeToFile:[dir stringByAppendingPathComponent:f] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
        });
    }
}
- (void)checkContract {
    NSMutableArray *errors=[NSMutableArray array];
    #define CHECK(x, msg) do { if(!(x)) [errors addObject:(msg)]; } while(0)
    [_player layoutIfNeeded]; _hold=YES;
    BOOL ax=[NSProcessInfo.processInfo.arguments containsObject:@"-ax"];
    if(ax) CHECK([self.traitCollection.preferredContentSizeCategory isEqualToString:UIContentSizeCategoryAccessibilityExtraExtraExtraLarge],@"Missing XXXL fixture trait");
    UIView *slot=_player.hostLyricsContainer;UITextView *lines=_nativeLyrics.textView;
    UIView *status=FindView(_player,@"ymc.content.lyricsUnavailable");
    CHECK(slot!=nil&&slot.subviews.count==1&&lines.superview==slot&&_nativeLyrics.parentViewController==self,@"Host controller not mounted by owner");
    CHECK(_player.isHostLyricsContentReady&&slot.hidden&&slot.accessibilityElementsHidden,@"Host slot must remain hidden in artwork mode");
    CHECK(FindView(_player,@"ymc.content.lyrics")==nil,@"Duplicate chrome lyrics view exists");
    NSAttributedString *original=[lines.attributedText copy];NSString *originalAX=[lines.accessibilityValue copy];id<UITextViewDelegate> originalDelegate=lines.delegate;
    CHECK(![_player markHostLyricsContentReady:[UIView new] forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration],@"Foreign unattached root accepted");
    CHECK(![_player markHostLyricsContentReady:lines forItemID:@"wrong" owner:self generation:_player.hostLyricsBindingGeneration],@"Stale item binding accepted");
    FixtureVC *otherOwner=[FixtureVC new];CHECK(![_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:otherOwner generation:_player.hostLyricsBindingGeneration],@"Foreign owner accepted");
    UIImageView *art=(UIImageView *)FindView(_player,@"ymc.content.artwork");
    CHECK(art && art.image && !art.superview.hidden && lines && slot.hidden,@"Artwork entry mode invalid");
    UISlider *volume=(UISlider *)FindControl(_player,@"ymc.transport.volume");
    CHECK(volume&&volume.enabled,@"Declared real host volume absent");
    NSUInteger vn=_volumeChanges;[volume sendActionsForControlEvents:UIControlEventTouchDown];volume.value=.6;[volume sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_volumeChanges==vn,@"Volume emitted during drag");[volume sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(_volumeChanges==vn+1&&fabs(volume.value-.28)<.001,@"Volume committed speculatively or wrong route");
    CGRect cover=[art convertRect:art.bounds toView:_player];
    CGRect sliderFrame=[FindControl(_player,@"ymc.transport.seek") convertRect:FindControl(_player,@"ymc.transport.seek").bounds toView:_player];
    CGRect titleFrame=[FindView(_player,@"ymc.track.title") convertRect:FindView(_player,@"ymc.track.title").bounds toView:_player];
    BOOL portrait=_player.bounds.size.height>_player.bounds.size.width;
    if(portrait)CHECK(CGRectGetMaxY(cover)<CGRectGetMinY(titleFrame)&&CGRectGetMaxY(titleFrame)<=CGRectGetMinY(sliderFrame),@"Artwork/metadata/timeline overlap");
    CGFloat safeWidth=_player.bounds.size.width-_player.safeAreaInsets.left-_player.safeAreaInsets.right;
    CGFloat lift=fmin(12,fmax(0,_player.safeAreaInsets.top-44));CGFloat safeHeight=_player.bounds.size.height-_player.safeAreaInsets.top-_player.safeAreaInsets.bottom+lift;
    YMCPlayerMetrics metrics=ymc_layout(safeWidth,safeHeight,ax);
    if(!ax&&portrait&&_player.bounds.size.height>=800){
        CHECK(fabs(cover.size.width-(metrics.contentWidth+metrics.coverExtra))<2&&fabs(cover.size.height-cover.size.width)<1,@"Expanded album cover width or square aspect incorrect");
        if(safeWidth>=375&&safeWidth<=470)CHECK(cover.size.width>=.88*safeWidth&&cover.size.width<=.91*safeWidth,@"Album cover not expanded to the desired phone proportion");
        CHECK(fabs((CGRectGetMinY(titleFrame)-CGRectGetMinY(cover))-(metrics.contentWidth+metrics.stageGap))<6,@"Larger artwork shifted the metadata vertically");
    }
    for(NSInteger i=YMCPlayerActionCollapse; i<=YMCPlayerActionOutput; ++i) {
        UIButton *b=[self button:(YMCPlayerAction)i]; NSUInteger before=_actions;
        CHECK(b && b.enabled,@"Missing/enabled control"); CHECK(b.bounds.size.width>=43.9 && b.bounds.size.height>=43.9,@"Target smaller than 44 points");
        CHECK(PlainGlyphButton(b),@"System/configured button background risks square selected tile");
        if(i==YMCPlayerActionPrevious||i==YMCPlayerActionPlayPause||i==YMCPlayerActionNext){
            CGFloat target=i==YMCPlayerActionPlayPause?YMC_PLAY_TARGET_SIZE:YMC_TRANSPORT_TARGET_SIZE;
            CGFloat glyphSize=i==YMCPlayerActionPlayPause?YMC_PAUSE_GLYPH:YMC_TRANSPORT_GLYPH;
            CHECK(fabs([b imageForState:UIControlStateNormal].size.height-glyphSize)<.1&&fabs([b imageForState:UIControlStateNormal].size.width-glyphSize)<.1,@"Pause not enlarged or neighboring glyph size changed");
            CHECK(BareTransportButton(b,_player)&&fabs(b.bounds.size.width-target)<1&&fabs(b.bounds.size.height-target)<1,@"Transport has material, opaque holder or altered target");
            [b sendActionsForControlEvents:UIControlEventTouchDown];CHECK(b.imageView.alpha>.5&&b.imageView.alpha<.85,@"Transport press feedback missing or too strong");
            [b sendActionsForControlEvents:UIControlEventTouchCancel];CHECK(fabs(b.imageView.alpha-1)<.01&&_actions==before,@"Transport cancel changed action or kept dimmed glyph");
        }
        if(i!=YMCPlayerActionCollapse&&i!=YMCPlayerActionYMC){
            UIImage *glyph=[b imageForState:UIControlStateNormal];
            CHECK(glyph&&glyph.renderingMode==UIImageRenderingModeAlwaysTemplate&&glyph.size.width>15&&glyph.size.height>15,@"Rounded action template unavailable");
        }
        if(!ax&&portrait&&_player.bounds.size.height>=800){
            CGPoint center=[b convertPoint:CGPointMake(CGRectGetMidX(b.bounds),CGRectGetMidY(b.bounds)) toView:_player];
            CHECK(Inside([_player hitTest:center withEvent:nil],b),@"Control center not reachable in resting layout");
        }
        [b sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_actions==before+1 && _last==i,@"Wrong/duplicate action");
    }
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Пауза"],@"Action mutated playback without snapshot");
    UIImage *pauseGlyph=[[self button:YMCPlayerActionPlayPause] imageForState:UIControlStateNormal];
    _hold=NO; [[self button:YMCPlayerActionPlayPause] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(![pauseGlyph isEqual:[[self button:YMCPlayerActionPlayPause] imageForState:UIControlStateNormal]],@"Play/pause glyph did not follow host snapshot");
    CHECK(fabs([[self button:YMCPlayerActionPlayPause] imageForState:UIControlStateNormal].size.height-YMC_PLAY_GLYPH)<.1,@"Play glyph size unexpectedly changed");
    UIButton *repeatButton=[self button:YMCPlayerActionRepeat];UIImage *normalRepeat=[repeatButton imageForState:UIControlStateNormal];
    [repeatButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([normalRepeat isEqual:[repeatButton imageForState:UIControlStateNormal]]&&repeatButton.selected,@"Repeat All should keep normal glyph and mark selection");
    [repeatButton sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(![normalRepeat isEqual:[repeatButton imageForState:UIControlStateNormal]]&&repeatButton.selected,@"Repeat One glyph or selection missing");
    UIButton *heart=[self button:YMCPlayerActionFavorite];UIVisualEffectView *heartPlate=(UIVisualEffectView *)FindView(_player,@"ymc.chrome.favoriteGlass");
    CHECK(CircularFavorite(heartPlate,heart)&&heart.selected&&(heart.accessibilityTraits&UIAccessibilityTraitSelected),@"Artwork favorite is not a round 44pt glass disk");
    UIImage *filledHeart=[heart imageForState:UIControlStateSelected];
    [heart sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(!heart.selected&&CircularFavorite(heartPlate,heart)&&![filledHeart isEqual:[heart imageForState:UIControlStateNormal]],@"Favorite heart outline or circle missing");
    [heart sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(heart.selected&&CircularFavorite(heartPlate,heart)&&[filledHeart isEqual:[heart imageForState:UIControlStateSelected]],@"Favorite selection lost circular disk or filled heart");
    CHECK([[[self button:YMCPlayerActionPlayPause] accessibilityLabel] isEqualToString:@"Воспроизвести"],@"Host state not applied");
    [[self button:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK([self button:YMCPlayerActionLyrics].selected,@"Lyrics mode did not follow host snapshot");
    CHECK(!slot.hidden&&!slot.accessibilityElementsHidden&&status.hidden&&art.superview.hidden&&lines.superview==slot,@"Host content not presented exclusively");
    CHECK([lines.attributedText isEqualToAttributedString:original]&&[lines.accessibilityValue isEqualToString:originalAX]&&lines.delegate==originalDelegate,@"Host typography, text, delegate or AX mutated");
    [_player layoutIfNeeded];UIImageView *thumb=(UIImageView *)FindView(_player,@"ymc.content.compactArtwork");
    CHECK(thumb.image&&fabs(thumb.bounds.size.width-YMC_LYRICS_THUMB_SIZE)<.5&&!thumb.superview.superview.hidden,@"Compact lyric artwork missing");
    UIView *compactHeader=FindView(_player,@"ymc.content.compactHeader");
    CGRect thumbRect=[thumb convertRect:thumb.bounds toView:_player];
    CGRect headerRect=[compactHeader convertRect:compactHeader.bounds toView:_player];
    CGRect slotRect=[slot convertRect:slot.bounds toView:_player];
    // Native V4 passed identity checks but laid its text below an enormously tall header.
    // Explicit measured geometry catches the defect, not just content presence.
    CHECK(headerRect.size.height>=YMC_LYRICS_THUMB_SIZE-.5&&slotRect.size.height>=YMC_LYRICS_MIN_USABLE_HEIGHT-1,@"Native lyrics header or slot too small");
    if(!ax&&portrait&&_player.bounds.size.height>=800){
        CHECK(fabs(CGRectGetMinY(headerRect)-(CGRectGetMinY(cover)+YMC_LYRICS_TOP_OFFSET))<3,@"Native compact header not anchored at top");
        CHECK(fabs(CGRectGetMinY(thumbRect)-CGRectGetMinY(headerRect))<3&&fabs(headerRect.size.height-YMC_LYRICS_THUMB_SIZE)<3,@"Native compact header stretched vertically");
        CHECK(fabs(CGRectGetMinY(slotRect)-(CGRectGetMaxY(headerRect)+YMC_LYRICS_CONTENT_GAP))<2&&slotRect.size.height>=250,@"Native lyrics content collapsed or has gap");
        CHECK(fabs(slotRect.size.width-headerRect.size.width)<2&&fabs(lines.bounds.size.height-slot.bounds.size.height)<2&&fabs(lines.bounds.size.width-slot.bounds.size.width)<2,@"Host root does not fill the measured content region");
    }
    UIButton *compactFavorite=(UIButton *)FindControl(_player,@"ymc.action.9.compact");
    CHECK(PlainGlyphButton(compactFavorite)&&compactFavorite.selected&&PlainGlyphButton([self button:YMCPlayerActionLyrics])&&[self button:YMCPlayerActionLyrics].selected,@"Selected favorite/lyrics uses system tile instead of rounded glyph");
    UIVisualEffectView *compactStarPlate=(UIVisualEffectView *)FindView(_player,@"ymc.chrome.favoriteGlass.compact");
    CHECK(CircularFavorite(compactStarPlate,compactFavorite)&&(compactFavorite.accessibilityTraits&UIAccessibilityTraitSelected),@"Compact lyrics favorite lacks round native glass");
    CHECK(([self button:YMCPlayerActionLyrics].accessibilityTraits&UIAccessibilityTraitSelected)!=0,@"Selected accessibility meaning lost");
    CGRect after=[FindControl(_player,@"ymc.transport.seek") convertRect:FindControl(_player,@"ymc.transport.seek").bounds toView:_player];
    CHECK(fabs(CGRectGetMidY(after)-CGRectGetMidY(sliderFrame))<2,@"Lyrics moved shared timeline");
    if(!ax&&portrait&&_player.bounds.size.height>=800)CHECK(CGRectGetMaxY(slotRect)<=CGRectGetMinY(after)+1&&CGRectGetMinY(after)-CGRectGetMaxY(slotRect)<30,@"Lyrics slot intrudes on or leaves gap above transport");
    [lines layoutIfNeeded];CGFloat maxScroll=fmax(0,lines.contentSize.height-lines.bounds.size.height);[lines setContentOffset:CGPointMake(0,fmin(25,maxScroll)) animated:NO];
    CGPoint scrollOffset=lines.contentOffset;
    _model.lyrics=@"This string belongs only to a legacy snapshot and must NEVER appear.";_model.activeLyricsRange=NSMakeRange(0,4);_model.elapsed+=1;[_player render:_model animated:YES];
    CHECK([lines.attributedText isEqualToAttributedString:original]&&[lines.accessibilityValue isEqualToString:originalAX]&&lines.delegate==originalDelegate,@"Chrome duplicated/reformatted host text from snapshot");
    CHECK(fabs(lines.contentOffset.y-scrollOffset.y)<1,@"Chrome changed host lyric scrolling");
    id previousPref=[[NSUserDefaults standardUserDefaults] objectForKey:FixtureChromeKey];
    UIImage *coverIdentity=_model.artwork;UIView *field=FindView(_player,@"ymc.chrome.coverField");
    UIVisualEffectView *plate=(UIVisualEffectView *)FindView(_player,@"ymc.chrome.glass.7"); // utility YMC glass, not transport
    CHECK(field&&!field.hidden&&_player.appliedChromeStyle==YMCPlayerChromeStyleArtwork&&plate&&!plate.hidden,@"Default artwork field or utility glass missing");
    CHECK(!FindView(_player,@"ymc.chrome.glass.2")&&!FindView(_player,@"ymc.chrome.glass.3")&&!FindView(_player,@"ymc.chrome.glass.4"),@"Transport material view still mounted");
    [self selectChromeStyle:YMCPlayerChromeStyleOLED];[_player layoutIfNeeded];
    CHECK(_player.appliedChromeStyle==YMCPlayerChromeStyleOLED&&field.hidden&&[_player.backgroundColor isEqual:UIColor.blackColor]&&art.image==coverIdentity&&[self savedChromeStyle]==YMCPlayerChromeStyleOLED,@"OLED did not apply/persist while preserving cover");
    CHECK(CircularFavorite(compactStarPlate,compactFavorite)&&CircularFavorite(heartPlate,heart),@"OLED lost round favorite material");
    CHECK(BareTransportButton([self button:YMCPlayerActionPrevious],_player)&&BareTransportButton([self button:YMCPlayerActionPlayPause],_player)&&BareTransportButton([self button:YMCPlayerActionNext],_player),@"OLED added material or tinted transport glyph");
    CHECK(lines.superview==slot&&[lines.attributedText isEqualToAttributedString:original]&&[lines.accessibilityValue isEqualToString:originalAX]&&fabs(lines.contentOffset.y-scrollOffset.y)<1,@"Theme modified original lyrics or scroll");
    if(!ax&&portrait&&_player.bounds.size.height>=800){UIButton *play=[self button:YMCPlayerActionPlayPause];CGPoint center=[play convertPoint:CGPointMake(CGRectGetMidX(play.bounds),CGRectGetMidY(play.bounds)) toView:_player];CHECK(play.bounds.size.width>=44&&Inside([_player hitTest:center withEvent:nil],play),@"Theme blocked bare play hit target");}
    BOOL solid=UIAccessibilityIsReduceTransparencyEnabled();
    if(solid){CGFloat alpha=0;[plate.backgroundColor getWhite:NULL alpha:&alpha];CHECK(plate.effect==nil&&alpha>.99,@"Reduce Transparency is not opaque");}
    else {
#if defined(__IPHONE_26_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_26_0
        if(@available(iOS 26.0,*)){CHECK([plate.effect isKindOfClass:UIGlassEffect.class],@"Real iOS 26 glass absent");}else
#endif
        {CHECK([plate.effect isKindOfClass:UIBlurEffect.class],@"Older system material fallback absent");}
    }
    YMCPlayerState *reloaded=[_model copy];reloaded.chromeStyle=[self savedChromeStyle];YMCPlayerView *newChrome=[YMCPlayerView new];[newChrome render:reloaded animated:NO];
    CHECK(newChrome.appliedChromeStyle==YMCPlayerChromeStyleOLED&&[newChrome.backgroundColor isEqual:UIColor.blackColor],@"Persisted choice did not reload into fresh chrome");
    [self selectChromeStyle:YMCPlayerChromeStyleArtwork];CHECK(!field.hidden&&_player.appliedChromeStyle==YMCPlayerChromeStyleArtwork&&art.image==coverIdentity,@"Artwork theme did not restore");
    _model.chromeStyle=(YMCPlayerChromeStyle)999;[_player render:_model animated:NO];CHECK(_player.appliedChromeStyle==YMCPlayerChromeStyleArtwork,@"Unknown style did not fail safely");_model.chromeStyle=YMCPlayerChromeStyleArtwork;
    if(previousPref)[[NSUserDefaults standardUserDefaults] setObject:previousPref forKey:FixtureChromeKey];else [[NSUserDefaults standardUserDefaults] removeObjectForKey:FixtureChromeKey];
    CGRect themeAfter=[FindControl(_player,@"ymc.transport.seek") convertRect:FindControl(_player,@"ymc.transport.seek").bounds toView:_player];
    CHECK(fabs(CGRectGetMidY(themeAfter)-CGRectGetMidY(sliderFrame))<2,@"Theme changed chrome geometry");
    NSUInteger toggles=_actions;[[self button:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(_actions==toggles+1&&slot.hidden&&slot.accessibilityElementsHidden&&!art.superview.hidden,@"Host view not hidden on artwork mode");
    [[self button:YMCPlayerActionLyrics] sendActionsForControlEvents:UIControlEventTouchUpInside];
    CHECK(_actions==toggles+2&&_player.hostLyricsContainer==slot&&lines.superview==slot&&slot.subviews.count==1&&_nativeLyrics.parentViewController==self&&!slot.hidden,@"Host content was recreated/reparented or action duplicated");
    CHECK([lines.attributedText isEqualToAttributedString:original]&&lines.delegate==originalDelegate&&[lines.accessibilityValue isEqualToString:originalAX],@"Host content changed after mode reuse");
    NSUInteger boundGeneration=_player.hostLyricsBindingGeneration;UIView *duplicate=[UIView new];[slot addSubview:duplicate];
    CHECK(!_player.isHostLyricsContentReady&&slot.hidden&&_player.hostLyricsBindingGeneration!=boundGeneration,@"Duplicate mounted content did not invalidate binding");[duplicate removeFromSuperview];
    CHECK([_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration],@"Root rebind after duplicate removal failed");
    NSUInteger oldGeneration=_player.hostLyricsBindingGeneration;CHECK([_player clearHostLyricsContentReadyForOwner:self generation:oldGeneration],@"Host unbind rejected");
    CHECK(![_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:oldGeneration],@"Stale generation accepted");CHECK(slot.hidden&&!status.hidden&&slot.accessibilityElementsHidden&&lines.superview==slot,@"Unbound content visible or ownership changed");
    [_player layoutIfNeeded];CGRect unboundHeader=[compactHeader convertRect:compactHeader.bounds toView:_player];CGRect unboundSlot=[slot convertRect:slot.bounds toView:_player];
    CHECK(fabs(CGRectGetMinY(unboundHeader)-CGRectGetMinY(headerRect))<1&&fabs(unboundSlot.size.height-slotRect.size.height)<1,@"Unbound status changed native lyrics geometry");
    UIView *extra=[UIView new];[slot addSubview:extra];CHECK(![_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration],@"Duplicate root accepted");[extra removeFromSuperview];
    CHECK([_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration]&&!slot.hidden&&status.hidden,@"Host root reuse failed");
    UISlider *slider=(UISlider *)FindControl(_player,@"ymc.transport.seek"); NSUInteger n=_seeks;
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.5f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n,@"Seek emitted during drag");[slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n+1 && fabs(_seek-107)<.001,@"Seek not committed at lift");
    n=_seeks; _hold=YES; slider.value=.25f; [slider sendActionsForControlEvents:UIControlEventValueChanged];
    CHECK(_seeks==n+1 && fabs(_seek-53.5)<.001 && fabs(slider.value-.5f)<.001,@"Non-touch seek mutated state or duplicated request");
    _hold=NO; n=_seeks; [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.8f; [slider sendActionsForControlEvents:UIControlEventTouchCancel]; CHECK(_seeks==n,@"Cancelled drag committed");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; slider.value=.9f;[volume sendActionsForControlEvents:UIControlEventTouchDown];volume.value=.9;vn=_volumeChanges;_model.itemID=@"sample-2"; _model.lyrics=nil; _model.artwork=nil; [_player render:_model animated:NO];
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==n,@"Old seek reached next item");
    [volume sendActionsForControlEvents:UIControlEventTouchUpInside];CHECK(_volumeChanges==vn,@"Old volume drag reached next item");
    CHECK(art.image==nil&&thumb.image==nil&&slot.hidden&&slot.accessibilityElementsHidden&&!status.hidden&&!_player.isHostLyricsContentReady,@"Stale artwork or native lyrics visible for next item");
    CHECK(lines.superview==slot&&_nativeLyrics.parentViewController==self&&[lines.attributedText isEqualToAttributedString:original],@"Chrome destroyed or altered retained host controller");
    [_nativeLyrics showOriginalFixtureTextForItemID:_model.itemID];
    CHECK([_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:_player.hostLyricsBindingGeneration]&&!slot.hidden&&status.hidden,@"Host could not bind reused content for next track");
    [slider sendActionsForControlEvents:UIControlEventTouchDown]; NSUInteger ownerN=_seeks;NSUInteger previousGeneration=_player.hostLyricsBindingGeneration;_player.delegate=nil; _player.delegate=self;
    CHECK(![_player markHostLyricsContentReady:lines forItemID:_model.itemID owner:self generation:previousGeneration],@"Old owner generation was accepted after handoff");
    CHECK(!_player.isHostLyricsContentReady&&slot.hidden&&lines.superview==slot&&_nativeLyrics.parentViewController==self,@"Owner change retained visible stale binding or reparented controller");
    [slider sendActionsForControlEvents:UIControlEventTouchUpInside]; CHECK(_seeks==ownerN,@"Stale drag crossed delegate ownership");
    _model.seekable=NO; _model.volumeAvailable=NO;_model.availableActions=[NSIndexSet indexSetWithIndex:YMCPlayerActionCollapse]; [_player render:_model animated:NO];
    CHECK(!slider.enabled && ![self button:YMCPlayerActionPlayPause].enabled,@"Transport ignores capabilities");
    CHECK(FindControl(_player,@"ymc.transport.volume")==nil&&![self button:YMCPlayerActionFavorite]&&![self button:YMCPlayerActionMore]&&![self button:YMCPlayerActionOutput],@"Optional actions visible without host capabilities");
    CHECK(!FindView(_player,@"ymc.chrome.favoriteGlass")&&!FindView(_player,@"ymc.chrome.favoriteGlass.compact"),@"Unavailable favorite leaves an empty glass disk");
    _player.delegate=nil; CHECK(![self button:YMCPlayerActionCollapse].enabled,@"Control enabled without owner");
    NSString *measurements=[NSString stringWithFormat:@"coverY=%.1f coverW=%.1f chromeW=%.1f headerY=%.1f headerH=%.1f slotY=%.1f slotH=%.1f timelineY=%.1f",CGRectGetMinY(cover),cover.size.width,headerRect.size.width,CGRectGetMinY(headerRect),headerRect.size.height,CGRectGetMinY(slotRect),slotRect.size.height,CGRectGetMinY(after)];
    NSString *result=errors.count?[NSString stringWithFormat:@"FAIL: %@; %@",[errors componentsJoinedByString:@"; "],measurements]:[NSString stringWithFormat:@"PASS native anchored lyrics, circular favorite/utility glass, bare transport + hit/feedback, host reuse/AX and themes; %@",measurements];
    NSString *dir=NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
    NSString *token=[[NSUserDefaults standardUserDefaults] stringForKey:@"receipt"];
    NSString *f=[NSString stringWithFormat:@"acceptance-%@.txt",token.lastPathComponent?:@"manual"];
    [result writeToFile:[dir stringByAppendingPathComponent:f] atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    #undef CHECK
}
@end
@interface App : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end
@implementation App
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds]; UIViewController *container=[UIViewController new]; FixtureVC *fixture=[FixtureVC new];
    self.window.rootViewController=container; [container addChildViewController:fixture];
    BOOL ax=[NSProcessInfo.processInfo.arguments containsObject:@"-ax"];
    UITraitCollection *traits=[UITraitCollection traitCollectionWithPreferredContentSizeCategory:ax?UIContentSizeCategoryAccessibilityExtraExtraExtraLarge:UIContentSizeCategoryLarge];
    [container setOverrideTraitCollection:traits forChildViewController:fixture]; fixture.view.frame=container.view.bounds; fixture.view.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [container.view addSubview:fixture.view];[fixture didMoveToParentViewController:container];
    self.window.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;[self.window makeKeyAndVisible];return YES;
}
@end
int main(int argc,char *argv[]){ @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(App.class)); } }
