#import "YMCPlayerView.h"
#import "YMCTransportMath.h"
#import "YMCLayoutMetrics.h"
#import "YMCBackdropTone.h"
#import "YMCRoundedGlyphs.h"
#import "YMCChromeMaterial.h"
#import <QuartzCore/QuartzCore.h>

@implementation YMCPlayerState
- (id)copyWithZone:(NSZone *)zone {
    YMCPlayerState *s=[[[self class] allocWithZone:zone] init];
    s.itemID=self.itemID; s.title=self.title; s.artist=self.artist; s.artwork=self.artwork; s.lyrics=self.lyrics; s.activeLyricsRange=self.activeLyricsRange;
    s.playing=self.playing;s.lyricsVisible=self.lyricsVisible; s.shuffle=self.shuffle; s.seekable=self.seekable; s.repeat=self.repeat; s.duration=self.duration;
    s.favorite=self.favorite;s.volumeAvailable=self.volumeAvailable;s.volume=self.volume;s.outputDisplayName=self.outputDisplayName;s.chromeStyle=self.chromeStyle;
    s.elapsed=self.elapsed; s.availableActions=self.availableActions; return s;
}
- (instancetype)init { if ((self=[super init])) { _itemID=@""; _title=@""; _artist=@""; _availableActions=[NSIndexSet indexSet]; _activeLyricsRange=NSMakeRange(NSNotFound,0); } return self; }
@end

static YMCPlayerState *ChromeSnapshot(YMCPlayerState *s) {
    YMCPlayerState *c=[YMCPlayerState new];
    c.itemID=s.itemID;c.title=s.title;c.artist=s.artist;c.artwork=s.artwork;
    c.playing=s.playing;c.lyricsVisible=s.lyricsVisible;c.shuffle=s.shuffle;c.seekable=s.seekable;c.repeat=s.repeat;
    c.duration=s.duration;c.elapsed=s.elapsed;c.availableActions=s.availableActions;
    c.favorite=s.favorite;c.volumeAvailable=s.volumeAvailable;c.volume=s.volume;c.outputDisplayName=s.outputDisplayName;
    c.chromeStyle=(YMCPlayerChromeStyle)ymc_chrome_normalize((int)s.chromeStyle);
    return c;
}

static UIStackView *Stack(NSArray<UIView *> *views, UILayoutConstraintAxis axis, CGFloat spacing) {
    UIStackView *s=[[UIStackView alloc] initWithArrangedSubviews:views]; s.axis=axis; s.spacing=spacing; return s;
}
static void Fill(UIView *parent, UIView *child, CGFloat pad) {
    [parent addSubview:child]; child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[
        [child.topAnchor constraintEqualToAnchor:parent.topAnchor constant:pad],
        [child.bottomAnchor constraintEqualToAnchor:parent.bottomAnchor constant:-pad],
        [child.leadingAnchor constraintEqualToAnchor:parent.leadingAnchor constant:pad],
        [child.trailingAnchor constraintEqualToAnchor:parent.trailingAnchor constant:-pad]]];
}
static void CenterSize(UIView *parent,UIView *child,CGFloat w,CGFloat h) {
    [parent addSubview:child]; child.translatesAutoresizingMaskIntoConstraints=NO;
    [NSLayoutConstraint activateConstraints:@[[child.centerXAnchor constraintEqualToAnchor:parent.centerXAnchor], [child.centerYAnchor constraintEqualToAnchor:parent.centerYAnchor], [child.widthAnchor constraintEqualToConstant:w], [child.heightAnchor constraintEqualToConstant:h]]];
}
static UILabel *Text(UIFontTextStyle style, UIColor *color) {
    UILabel *l=[UILabel new]; l.font=[UIFont preferredFontForTextStyle:style]; l.adjustsFontForContentSizeCategory=NO; l.textColor=color; l.numberOfLines=0; return l;
}
static NSString *Clock(double s) { char out[32]; ymc_clock(out,sizeof out,s); return [NSString stringWithUTF8String:out]; }
static UIColor *White(CGFloat opacity) { return [UIColor colorWithWhite:1 alpha:opacity]; }

// Template vectors are rendered once, from the same rounded path data as the design preflight.
static UIImage *RoundedGlyph(YMCGlyph glyph) {
    static UIImage *icons[YMCGlyphCount]; static dispatch_once_t once;
    dispatch_once(&once,^{
        for (NSInteger i=0;i<YMCGlyphCount;i++) {
            CGFloat size=i==YMCGlyphPrevious||i==YMCGlyphNext?YMC_TRANSPORT_GLYPH:i==YMCGlyphPause?YMC_PAUSE_GLYPH:i==YMCGlyphPlay?YMC_PLAY_GLYPH:i==YMCGlyphFavorite||i==YMCGlyphFavoriteOn?23:i==YMCGlyphMore?20:i==YMCGlyphQueue?23:YMC_ACTION_GLYPH;
            UIGraphicsImageRendererFormat *f=[UIGraphicsImageRendererFormat defaultFormat];f.opaque=NO;
            UIGraphicsImageRenderer *r=[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(size,size) format:f];
            UIImage *image=[r imageWithActions:^(UIGraphicsImageRendererContext *render){
                CGContextRef c=render.CGContext;CGContextScaleCTM(c,size/24,size/24);
                YMCGlyphSpec spec=ymc_glyphs[i];
                if(spec.mirrored){CGContextTranslateCTM(c,24,0);CGContextScaleCTM(c,-1,1);}
                CGContextSetRGBFillColor(c,1,1,1,1);CGContextSetRGBStrokeColor(c,1,1,1,1);
                CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
                for(size_t j=0;j<spec.count;j++){
                    YMCGlyphShape shape=spec.shapes[j];CGContextBeginPath(c);
                    for(size_t k=0;k<shape.count;k++){
                        YMCPathCommand p=shape.commands[k];
                        switch(p.verb){
                            case YMCPathMove: CGContextMoveToPoint(c,p.x1,p.y1);break;
                            case YMCPathLine: CGContextAddLineToPoint(c,p.x1,p.y1);break;
                            case YMCPathCubic: CGContextAddCurveToPoint(c,p.x1,p.y1,p.x2,p.y2,p.x3,p.y3);break;
                            case YMCPathClose: CGContextClosePath(c);break;
                        }
                    }
                    if(shape.stroke>0){CGContextSetLineWidth(c,shape.stroke);CGContextStrokePath(c);}else CGContextFillPath(c);
                }
            }];icons[i]=[image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    });
    return icons[glyph];
}
static UIImage *RoundedActionGlyph(YMCPlayerAction a) {
    switch(a){
        case YMCPlayerActionQueue:return RoundedGlyph(YMCGlyphQueue);
        case YMCPlayerActionPrevious:return RoundedGlyph(YMCGlyphPrevious);
        case YMCPlayerActionPlayPause:return RoundedGlyph(YMCGlyphPlay);
        case YMCPlayerActionNext:return RoundedGlyph(YMCGlyphNext);
        case YMCPlayerActionRepeat:return RoundedGlyph(YMCGlyphRepeat);
        case YMCPlayerActionLyrics:return RoundedGlyph(YMCGlyphLyrics);
        case YMCPlayerActionShuffle:return RoundedGlyph(YMCGlyphShuffle);
        case YMCPlayerActionFavorite:return RoundedGlyph(YMCGlyphFavorite);
        case YMCPlayerActionMore:return RoundedGlyph(YMCGlyphMore);
        case YMCPlayerActionOutput:return RoundedGlyph(YMCGlyphOutput);
        default:return nil;
    }
}

// iOS 26 system-type UIButton draws a selected rounded rectangle even over
// custom template artwork. This chrome already owns its glass and active marker,
// so use plain custom buttons and exact glyphs for every relevant state.
static void ApplyButtonGlyph(UIButton *button,UIImage *glyph){
    if(!glyph)return;
    [button setImage:glyph forState:UIControlStateNormal];
    [button setImage:glyph forState:UIControlStateSelected];
    [button setImage:glyph forState:UIControlStateHighlighted];
    [button setImage:glyph forState:UIControlStateSelected|UIControlStateHighlighted];
}

// Generate a tiny, graded and blurred field from artwork explicitly provided by the host.
// The field is cached against image identity, so render-on-playback-tick never resamples it.
static UIImage *ArtworkField(UIImage *image) {
    if (!image.CGImage) return nil;
    enum {n=YMC_BG_DIM,bytes=n*n*4}; uint8_t src[bytes]={0},temp[bytes]={0},blurred[bytes]={0};
    CGColorSpaceRef rgb=CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx=CGBitmapContextCreate(src,n,n,8,n*4,rgb,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);
    if(!ctx){CGColorSpaceRelease(rgb);return nil;}
    CGContextSetRGBFillColor(ctx,.15,.13,.20,1); CGContextFillRect(ctx,CGRectMake(0,0,n,n));
    CGContextSetInterpolationQuality(ctx,kCGInterpolationHigh);
    CGContextDrawImage(ctx,CGRectMake(0,0,n,n),image.CGImage); CGContextRelease(ctx);
    ymc_blur_pass(src,temp,n,YMC_BG_BLUR,false); ymc_blur_pass(temp,blurred,n,YMC_BG_BLUR,true);
    for(int i=0;i<bytes;i+=4)ymc_grade(blurred[i]/255.f,blurred[i+1]/255.f,blurred[i+2]/255.f,&src[i]);
    CFDataRef data=CFDataCreate(kCFAllocatorDefault,src,bytes); CGDataProviderRef provider=CGDataProviderCreateWithCFData(data);
    CGImageRef graded=CGImageCreate(n,n,8,32,n*4,rgb,kCGImageAlphaLast|kCGBitmapByteOrder32Big,provider,NULL,true,kCGRenderingIntentDefault);
    UIImage *result=graded?[UIImage imageWithCGImage:graded scale:1 orientation:image.imageOrientation]:nil;
    if(graded)CGImageRelease(graded); CGDataProviderRelease(provider); CFRelease(data); CGColorSpaceRelease(rgb); return result;
}

// UIKit still owns slider touch tracking, AX increment/decrement and events.
// A transparent 26pt thumb keeps the physical handle; the two slim layers draw the visual only.
@interface YMCScrubber : UISlider
@property(nonatomic) BOOL previewing;
@end
@implementation YMCScrubber {
    CALayer *_rail,*_fill;
    BOOL _previewing;
}
@synthesize previewing=_previewing;
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        UIGraphicsImageRendererFormat *f=[UIGraphicsImageRendererFormat defaultFormat]; f.opaque=NO; f.scale=2;
        UIImage *blank=[[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(26,26) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c){}];
        UIImage *track=[[[UIGraphicsImageRenderer alloc]initWithSize:CGSizeMake(2,2) format:f] imageWithActions:^(UIGraphicsImageRendererContext *c){}];
        for(NSNumber *state in @[@(UIControlStateNormal),@(UIControlStateHighlighted),@(UIControlStateDisabled)]){
            [self setThumbImage:blank forState:state.unsignedIntegerValue]; [self setMinimumTrackImage:track forState:state.unsignedIntegerValue]; [self setMaximumTrackImage:track forState:state.unsignedIntegerValue];
        }
        _rail=[CALayer layer];_fill=[CALayer layer];_rail.masksToBounds=YES;[_rail addSublayer:_fill];[self.layer addSublayer:_rail];
        self.semanticContentAttribute=UISemanticContentAttributeForceLeftToRight;
    } return self;
}
- (CGRect)trackRectForBounds:(CGRect)bounds { return CGRectMake(0,CGRectGetMidY(bounds)-YMC_TRACK_REST/2,bounds.size.width,YMC_TRACK_REST); }
- (CGRect)thumbRectForBounds:(CGRect)bounds trackRect:(CGRect)rect value:(float)value {
    float unit=fmaxf(0,fminf(1,(value-self.minimumValue)/fmaxf(.0001f,self.maximumValue-self.minimumValue)));
    CGFloat x=CGRectGetMinX(rect)+CGRectGetWidth(rect)*unit;
    return CGRectMake(x-13,CGRectGetMidY(bounds)-13,26,26);
}
- (void)setValue:(float)value { [super setValue:value]; [self setNeedsLayout]; }
- (void)setValue:(float)value animated:(BOOL)animated { [super setValue:value animated:animated]; [self setNeedsLayout]; }
- (void)setEnabled:(BOOL)enabled { [super setEnabled:enabled]; [self setNeedsLayout]; }
- (void)setPreviewing:(BOOL)p { _previewing=p;[self setNeedsLayout]; }
- (void)layoutSubviews {
    [super layoutSubviews];[CATransaction begin];[CATransaction setDisableActions:YES];
    CGFloat h=_previewing?YMC_TRACK_DRAG:YMC_TRACK_REST,w=self.bounds.size.width;
    _rail.frame=CGRectMake(0,CGRectGetMidY(self.bounds)-h/2,w,h);_rail.cornerRadius=h/2;
    _rail.backgroundColor=White(self.enabled?.26:.12).CGColor;
    _fill.frame=CGRectMake(0,0,w*fmax(0,fmin(1,self.value)),h);_fill.cornerRadius=_previewing?h/2:0;
    _fill.backgroundColor=White(self.enabled?.87:.35).CGColor;[CATransaction commit];
}
@end

// Observes structure of our own designated slot only, never the host's interior.
// A root replacement/duplicate invalidates the previous readiness immediately.
@interface YMCHostLyricsSlot : UIView
@property(nonatomic,copy) void (^structureChanged)(void);
@end
@implementation YMCHostLyricsSlot
- (void)didAddSubview:(UIView *)subview { [super didAddSubview:subview];if(_structureChanged)_structureChanged(); }
- (void)willRemoveSubview:(UIView *)subview { if(_structureChanged)_structureChanged();[super willRemoveSubview:subview]; }
@end

@implementation YMCPlayerView {
    UIImageView *_field;
    CAGradientLayer *_back;
    UIScrollView *_scroll;
    UIStackView *_all, *_body, *_info, *_artworkBlock, *_metaRow, *_compactRow, *_footer;
    UIView *_stage, *_artShadow, *_top, *_spacer, *_upper, *_volumeRow,*_lyricBlock;
    UIImageView *_art,*_compactArt;
    UIView *_hostLyricsContainer,*_lyricsArea;
    UILabel *_lyricsStatus;
    __weak UIView *_boundLyricsRoot;
    __weak id<YMCPlayerDelegate> _boundLyricsOwner;
    NSString *_boundLyricsItemID;NSUInteger _lyricsBindingGeneration;
    BOOL _materialConfigured,_materialSolid;NSUInteger _materialSelection;YMCPlayerChromeStyle _materialStyle;
    UILabel *_title, *_artist, *_compactTitle, *_compactArtist, *_elapsed, *_remaining, *_outputName;
    
    YMCScrubber *_slider,*_volumeSlider;
    NSMutableDictionary<NSNumber *,UIButton *> *_buttons,*_compactButtons;
    UIButton *_favorite,*_more,*_compactFavorite,*_compactMore;
    UIVisualEffectView *_favoriteDisk,*_compactFavoriteDisk;
    UIView *_outputAction;
    NSMutableDictionary<NSNumber *,UIVisualEffectView *> *_glasses;
    YMCPlayerState *_state;
    NSString *_dragItemID,*_volumeItemID;
    BOOL _scrubbing, _volumeScrubbing, _wide;
    NSLayoutConstraint *_square, *_coverWidth, *_wideWidth, *_contentWidth, *_contentBottom, *_fitHeight, *_transportHeight, *_actionHeight, *_scrollTop, *_lyricsTop;
    UIImage *_previousArtwork;
    UIView *_progress,*_transport;
    UIStackView *_actions;
    }
- (instancetype)initWithFrame:(CGRect)frame { if ((self=[super initWithFrame:frame])) [self build]; return self; }
- (instancetype)initWithCoder:(NSCoder *)coder { if ((self=[super initWithCoder:coder])) [self build]; return self; }

- (UIButton *)button:(YMCPlayerAction)a title:(NSString *)name {
    UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.configuration=nil;
    b.backgroundColor=UIColor.clearColor;b.showsTouchWhenHighlighted=NO;
    b.tag=a;b.tintColor=White(.96);
    b.isAccessibilityElement=YES;b.accessibilityTraits|=UIAccessibilityTraitButton;
    b.accessibilityLabel=name; b.accessibilityIdentifier=[NSString stringWithFormat:@"ymc.action.%ld",(long)a];
    UIImage *glyph=RoundedActionGlyph(a);
    if(glyph)ApplyButtonGlyph(b,glyph);
    else if(a==YMCPlayerActionYMC) { [b setTitle:@"YMC" forState:UIControlStateNormal]; b.titleLabel.font=[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];[b setTitleColor:White(.88) forState:UIControlStateNormal]; }
    [b.heightAnchor constraintGreaterThanOrEqualToConstant:44].active=YES; [b.widthAnchor constraintGreaterThanOrEqualToConstant:44].active=YES;
    [b addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    _buttons[@(a)]=b; b.enabled=NO; return b;
}
- (UIView *)glassButton:(YMCPlayerAction)a title:(NSString *)name diameter:(CGFloat)diameter {
    UIView *holder=[UIView new]; holder.isAccessibilityElement=NO;
    UIVisualEffectView *material=[[UIVisualEffectView alloc] initWithEffect:nil];material.userInteractionEnabled=YES;
    material.accessibilityIdentifier=[NSString stringWithFormat:@"ymc.chrome.glass.%ld",(long)a];
    material.layer.cornerRadius=diameter/2;material.layer.cornerCurve=kCACornerCurveContinuous;material.clipsToBounds=YES;
    CenterSize(holder,material,diameter,diameter);_glasses[@(a)]=material;
    // Each action retains its own 44pt-or-larger target inside real native glass.
    UIButton *b=[self button:a title:name];Fill(material.contentView,b,0); return holder;
}
// The reference transport controls are large white glyphs without material,
// tint tiles or circles. Preserve the existing centered hit zones and provide
// only subtle, immediate glyph opacity feedback (no animation or new action).
- (UIView *)plainTransportButton:(YMCPlayerAction)a title:(NSString *)name targetSize:(CGFloat)targetSize {
    UIView *holder=[UIView new];holder.isAccessibilityElement=NO;
    UIButton *b=[self button:a title:name];CenterSize(holder,b,targetSize,targetSize);
    [b addTarget:self action:@selector(transportPress:) forControlEvents:UIControlEventTouchDown|UIControlEventTouchDragEnter];
    [b addTarget:self action:@selector(transportRelease:) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside|UIControlEventTouchCancel|UIControlEventTouchDragExit];
    return holder;
}
- (void)transportPress:(UIButton *)b {if(b.enabled)b.imageView.alpha=.72;}
- (void)transportRelease:(UIButton *)b {b.imageView.alpha=1;}
- (UIButton *)optionalButton:(YMCPlayerAction)a title:(NSString *)name compact:(BOOL)compact {
    UIButton *existing=_buttons[@(a)];UIButton *b=[self button:a title:name];
    [b.widthAnchor constraintEqualToConstant:44].active=YES;[b.heightAnchor constraintEqualToConstant:44].active=YES;
    if(compact){_compactButtons[@(a)]=b;_buttons[@(a)]=existing;b.accessibilityIdentifier=[NSString stringWithFormat:@"ymc.action.%ld.compact",(long)a];}
    return b;
}
// A circle is an actual 44×44 native material disk, not system selected
// background. Both artwork and compact lyrics rows keep their original width.
- (UIVisualEffectView *)favoriteDiskForButton:(UIButton *)b compact:(BOOL)compact {
    UIVisualEffectView *plate=[[UIVisualEffectView alloc] initWithEffect:nil];plate.userInteractionEnabled=YES;
    plate.isAccessibilityElement=NO;
    plate.accessibilityIdentifier=compact?@"ymc.chrome.favoriteGlass.compact":@"ymc.chrome.favoriteGlass";
    plate.layer.cornerRadius=YMC_FAVORITE_GLASS_SIZE/2;plate.layer.cornerCurve=kCACornerCurveCircular;plate.clipsToBounds=YES;
    [plate.widthAnchor constraintEqualToConstant:YMC_FAVORITE_GLASS_SIZE].active=YES;[plate.heightAnchor constraintEqualToConstant:YMC_FAVORITE_GLASS_SIZE].active=YES;
    Fill(plate.contentView,b,0);
    if(!compact)_glasses[@(YMCPlayerActionFavorite)]=plate;
    return plate;
}
- (void)show:(BOOL)show arranged:(UIView *)view in:(UIStackView *)stack index:(NSUInteger)index {
    BOOL exists=[stack.arrangedSubviews containsObject:view];
    if(show&&!exists)[stack insertArrangedSubview:view atIndex:MIN(index,stack.arrangedSubviews.count)];
    else if(!show&&exists){[stack removeArrangedSubview:view];[view removeFromSuperview];}
}
- (BOOL)canVolume:(YMCPlayerState *)s { return s.volumeAvailable && isfinite(s.volume) && [self.delegate respondsToSelector:@selector(playerView:requestVolume:forItemID:)]; }
- (void)updateOptional:(YMCPlayerState *)s {
    BOOL favorite=self.delegate&&[s.availableActions containsIndex:YMCPlayerActionFavorite],more=self.delegate&&[s.availableActions containsIndex:YMCPlayerActionMore],output=self.delegate&&[s.availableActions containsIndex:YMCPlayerActionOutput];
    [self show:favorite arranged:_favoriteDisk in:_metaRow index:1];[self show:more arranged:_more in:_metaRow index:2];
    [self show:favorite arranged:_compactFavoriteDisk in:_compactRow index:2];[self show:more arranged:_compactMore in:_compactRow index:3];
    [self show:output arranged:_outputAction in:_actions index:4];
    BOOL volume=[self canVolume:s];[self show:volume arranged:_volumeRow in:_info index:3];
    [self show:output&&s.outputDisplayName.length arranged:_outputName in:_footer index:1];_outputName.text=s.outputDisplayName;_buttons[@(YMCPlayerActionOutput)].accessibilityValue=s.outputDisplayName;
    _volumeSlider.enabled=volume;
    if(!_volumeScrubbing){_volumeSlider.value=fmaxf(0,fminf(1,s.volume));_volumeSlider.accessibilityValue=[NSString stringWithFormat:@"%d%%",(int)lrintf(_volumeSlider.value*100)];}
    [self setNeedsLayout];
}
- (void)build {
    _buttons=[NSMutableDictionary dictionary];_compactButtons=[NSMutableDictionary dictionary];_glasses=[NSMutableDictionary dictionary];self.backgroundColor=[UIColor colorWithRed:.23 green:.24 blue:.32 alpha:1];
    _field=[UIImageView new];_field.accessibilityIdentifier=@"ymc.chrome.coverField";_field.isAccessibilityElement=NO;_field.contentMode=UIViewContentModeScaleAspectFill;_field.clipsToBounds=YES;_field.userInteractionEnabled=NO;Fill(self,_field,0);
    _back=[CAGradientLayer layer];_back.startPoint=CGPointMake(.2,0);_back.endPoint=CGPointMake(.85,1);
    _back.colors=@[(id)[UIColor colorWithRed:.48 green:.28 blue:.37 alpha:1].CGColor,(id)[UIColor colorWithRed:.20 green:.24 blue:.35 alpha:1].CGColor];
    [_field.layer addSublayer:_back];
    _scroll=[UIScrollView new];_scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    _scroll.showsVerticalScrollIndicator=NO;_scroll.alwaysBounceVertical=NO;_scroll.bounces=NO;[self addSubview:_scroll];_scroll.translatesAutoresizingMaskIntoConstraints=NO;
    UILayoutGuide *safe=self.safeAreaLayoutGuide;
    _scrollTop=[_scroll.topAnchor constraintEqualToAnchor:safe.topAnchor];
    [NSLayoutConstraint activateConstraints:@[_scrollTop,[_scroll.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],[_scroll.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],[_scroll.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor]]];
    _top=[UIView new];[_top.heightAnchor constraintEqualToConstant:44].active=YES;
    UIButton *grip=[self button:YMCPlayerActionCollapse title:@"Свернуть плеер"];CenterSize(_top,grip,88,44);
    UIView *gripMark=[UIView new];gripMark.userInteractionEnabled=NO;gripMark.layer.cornerRadius=YMC_GRIP_HEIGHT/2;gripMark.backgroundColor=White(.47);CenterSize(grip,gripMark,YMC_GRIP_WIDTH,YMC_GRIP_HEIGHT);
    _stage=[UIView new];_stage.clipsToBounds=NO;_artShadow=[UIView new];
    [_stage addSubview:_artShadow];_artShadow.translatesAutoresizingMaskIntoConstraints=NO;
    _coverWidth=[_artShadow.widthAnchor constraintEqualToAnchor:_stage.widthAnchor];
    [NSLayoutConstraint activateConstraints:@[[_artShadow.topAnchor constraintEqualToAnchor:_stage.topAnchor],[_artShadow.bottomAnchor constraintEqualToAnchor:_stage.bottomAnchor],[_artShadow.centerXAnchor constraintEqualToAnchor:_stage.centerXAnchor],_coverWidth]];
    _artShadow.layer.shadowColor=UIColor.blackColor.CGColor;_artShadow.layer.shadowOpacity=.20;_artShadow.layer.shadowRadius=18;_artShadow.layer.shadowOffset=CGSizeMake(0,8);
    _art=[UIImageView new];_art.accessibilityIdentifier=@"ymc.content.artwork";_art.backgroundColor=White(.07);_art.contentMode=UIViewContentModeScaleAspectFill;
    _art.layer.cornerRadius=YMC_COVER_RADIUS;_art.layer.cornerCurve=kCACornerCurveContinuous;_art.clipsToBounds=YES;_art.isAccessibilityElement=NO;Fill(_artShadow,_art,0);
    _lyricsArea=[UIView new];_lyricsArea.isAccessibilityElement=NO;_lyricsArea.clipsToBounds=YES;
    YMCHostLyricsSlot *slot=[YMCHostLyricsSlot new];_hostLyricsContainer=slot;_hostLyricsContainer.isAccessibilityElement=NO;
    __weak typeof(self) weakSelf=self;slot.structureChanged=^{typeof(self) owner=weakSelf;if(owner&&owner->_boundLyricsRoot)[owner invalidateLyricsBinding];};
    _hostLyricsContainer.accessibilityIdentifier=@"ymc.content.hostLyricsContainer";
    _hostLyricsContainer.hidden=YES;_hostLyricsContainer.accessibilityElementsHidden=YES;
    Fill(_lyricsArea,_hostLyricsContainer,0);
    _lyricsStatus=Text(UIFontTextStyleBody,White(.77));_lyricsStatus.textAlignment=NSTextAlignmentCenter;
    _lyricsStatus.text=@"Экран текста не подключён.\nЕго предоставляет приложение.";
    _lyricsStatus.accessibilityIdentifier=@"ymc.content.lyricsUnavailable";
    _lyricsStatus.isAccessibilityElement=YES;_lyricsStatus.hidden=YES;_lyricsStatus.accessibilityElementsHidden=YES;
    [_lyricsArea addSubview:_lyricsStatus];_lyricsStatus.translatesAutoresizingMaskIntoConstraints=NO;
    [_lyricsStatus setContentCompressionResistancePriority:UILayoutPriorityDefaultLow forAxis:UILayoutConstraintAxisVertical];
    [NSLayoutConstraint activateConstraints:@[[_lyricsStatus.centerYAnchor constraintEqualToAnchor:_lyricsArea.centerYAnchor],[_lyricsStatus.leadingAnchor constraintEqualToAnchor:_lyricsArea.leadingAnchor constant:12],[_lyricsStatus.trailingAnchor constraintEqualToAnchor:_lyricsArea.trailingAnchor constant:-12],[_lyricsStatus.topAnchor constraintGreaterThanOrEqualToAnchor:_lyricsArea.topAnchor constant:8],[_lyricsStatus.bottomAnchor constraintLessThanOrEqualToAnchor:_lyricsArea.bottomAnchor constant:-8]]];
    _title=Text(UIFontTextStyleHeadline,White(1));_title.accessibilityTraits|=UIAccessibilityTraitHeader;_title.accessibilityIdentifier=@"ymc.track.title";
    _artist=Text(UIFontTextStyleBody,White(.82));UIStackView *meta=Stack(@[_title,_artist],UILayoutConstraintAxisVertical,2);
    _metaRow=Stack(@[meta],UILayoutConstraintAxisHorizontal,4);_metaRow.alignment=UIStackViewAlignmentCenter;
    _favorite=[self optionalButton:YMCPlayerActionFavorite title:@"В избранное" compact:NO];_favoriteDisk=[self favoriteDiskForButton:_favorite compact:NO];_more=[self optionalButton:YMCPlayerActionMore title:@"Дополнительные действия" compact:NO];
    _compactArt=[UIImageView new];_compactArt.contentMode=UIViewContentModeScaleAspectFill;_compactArt.clipsToBounds=YES;_compactArt.layer.cornerRadius=YMC_COVER_RADIUS;_compactArt.layer.cornerCurve=kCACornerCurveContinuous;
    _compactArt.backgroundColor=White(.07);_compactArt.accessibilityIdentifier=@"ymc.content.compactArtwork";_compactArt.isAccessibilityElement=NO;
    [_compactArt.widthAnchor constraintEqualToConstant:YMC_LYRICS_THUMB_SIZE].active=YES;[_compactArt.heightAnchor constraintEqualToConstant:YMC_LYRICS_THUMB_SIZE].active=YES;
    _compactTitle=Text(UIFontTextStyleHeadline,White(1));_compactTitle.accessibilityIdentifier=@"ymc.track.compactTitle";_compactTitle.accessibilityTraits|=UIAccessibilityTraitHeader;
    _compactArtist=Text(UIFontTextStyleBody,White(.82));UIStackView *compactMeta=Stack(@[_compactTitle,_compactArtist],UILayoutConstraintAxisVertical,2);
    _compactRow=Stack(@[_compactArt,compactMeta],UILayoutConstraintAxisHorizontal,4);_compactRow.alignment=UIStackViewAlignmentCenter;
    _compactRow.accessibilityIdentifier=@"ymc.content.compactHeader";
    // Let Dynamic Type expand the header rather than compressing its own labels.
    [_compactTitle setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh+1 forAxis:UILayoutConstraintAxisVertical];
    [_compactArtist setContentCompressionResistancePriority:UILayoutPriorityDefaultHigh+1 forAxis:UILayoutConstraintAxisVertical];
    [_compactRow setCustomSpacing:13 afterView:_compactArt];
    _compactFavorite=[self optionalButton:YMCPlayerActionFavorite title:@"В избранное" compact:YES];_compactFavoriteDisk=[self favoriteDiskForButton:_compactFavorite compact:YES];_compactMore=[self optionalButton:YMCPlayerActionMore title:@"Дополнительные действия" compact:YES];
    _upper=[UIView new];_upper.clipsToBounds=NO;_artworkBlock=Stack(@[_stage,_metaRow],UILayoutConstraintAxisVertical,46);_artworkBlock.clipsToBounds=NO;Fill(_upper,_artworkBlock,0);
    // Explicit header and content region: do not ask a vertical UIStackView to
    // divide surplus height between two views without intrinsic sizes. Native
    // V4 showed that it stretched the header and collapsed the scroll region.
    _lyricBlock=[UIView new];_lyricBlock.hidden=YES;_lyricBlock.isAccessibilityElement=NO;
    [_upper addSubview:_lyricBlock];_lyricBlock.translatesAutoresizingMaskIntoConstraints=NO;_lyricsTop=[_lyricBlock.topAnchor constraintEqualToAnchor:_upper.topAnchor constant:YMC_LYRICS_TOP_OFFSET];
    [_lyricBlock addSubview:_compactRow];_compactRow.translatesAutoresizingMaskIntoConstraints=NO;
    [_lyricBlock addSubview:_lyricsArea];_lyricsArea.translatesAutoresizingMaskIntoConstraints=NO;
    NSLayoutConstraint *preferredHeader=[_compactRow.heightAnchor constraintEqualToConstant:YMC_LYRICS_THUMB_SIZE];preferredHeader.priority=UILayoutPriorityDefaultHigh-1;
    NSLayoutConstraint *usableLyrics=[_lyricsArea.heightAnchor constraintGreaterThanOrEqualToConstant:YMC_LYRICS_MIN_USABLE_HEIGHT];usableLyrics.priority=UILayoutPriorityDefaultHigh;
    [NSLayoutConstraint activateConstraints:@[_lyricsTop,[_lyricBlock.leadingAnchor constraintEqualToAnchor:_upper.leadingAnchor],[_lyricBlock.trailingAnchor constraintEqualToAnchor:_upper.trailingAnchor],[_lyricBlock.bottomAnchor constraintEqualToAnchor:_upper.bottomAnchor],
        [_compactRow.topAnchor constraintEqualToAnchor:_lyricBlock.topAnchor],[_compactRow.leadingAnchor constraintEqualToAnchor:_lyricBlock.leadingAnchor],[_compactRow.trailingAnchor constraintEqualToAnchor:_lyricBlock.trailingAnchor],[_compactRow.heightAnchor constraintGreaterThanOrEqualToConstant:YMC_LYRICS_THUMB_SIZE],preferredHeader,
        [_lyricsArea.topAnchor constraintEqualToAnchor:_compactRow.bottomAnchor constant:YMC_LYRICS_CONTENT_GAP],[_lyricsArea.leadingAnchor constraintEqualToAnchor:_lyricBlock.leadingAnchor],[_lyricsArea.trailingAnchor constraintEqualToAnchor:_lyricBlock.trailingAnchor],[_lyricsArea.bottomAnchor constraintEqualToAnchor:_lyricBlock.bottomAnchor],[_lyricsArea.heightAnchor constraintGreaterThanOrEqualToConstant:0],usableLyrics]];
    _slider=[[YMCScrubber alloc]initWithFrame:CGRectZero];_slider.minimumValue=0;_slider.maximumValue=1;
    _slider.accessibilityLabel=@"Позиция воспроизведения";_slider.accessibilityIdentifier=@"ymc.transport.seek";[_slider.heightAnchor constraintEqualToConstant:44].active=YES;_slider.enabled=NO;
    [_slider addTarget:self action:@selector(startSeek:) forControlEvents:UIControlEventTouchDown];
    [_slider addTarget:self action:@selector(changeSeek:) forControlEvents:UIControlEventValueChanged];
    [_slider addTarget:self action:@selector(finishSeek:) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside];
    [_slider addTarget:self action:@selector(cancelSeek:) forControlEvents:UIControlEventTouchCancel];
    _elapsed=Text(UIFontTextStyleCaption2,White(.82));_remaining=Text(UIFontTextStyleCaption2,_elapsed.textColor);_remaining.textAlignment=NSTextAlignmentRight;
    _elapsed.isAccessibilityElement=NO;_remaining.isAccessibilityElement=NO;
    UIStackView *times=Stack(@[_elapsed,_remaining],UILayoutConstraintAxisHorizontal,8);times.distribution=UIStackViewDistributionFillEqually;
    UIStackView *progress=Stack(@[_slider,times],UILayoutConstraintAxisVertical,0);_progress=progress;
    UIStackView *transport=Stack(@[[self plainTransportButton:YMCPlayerActionPrevious title:@"Предыдущий трек" targetSize:YMC_TRANSPORT_TARGET_SIZE],[self plainTransportButton:YMCPlayerActionPlayPause title:@"Воспроизвести" targetSize:YMC_PLAY_TARGET_SIZE],[self plainTransportButton:YMCPlayerActionNext title:@"Следующий трек" targetSize:YMC_TRANSPORT_TARGET_SIZE]],UILayoutConstraintAxisHorizontal,2);transport.distribution=UIStackViewDistributionFillEqually;transport.layoutMarginsRelativeArrangement=YES;transport.insetsLayoutMarginsFromSafeArea=NO;transport.layoutMargins=UIEdgeInsetsMake(0,8,0,8);
    _transport=transport;_transportHeight=[transport.heightAnchor constraintEqualToConstant:76];_transportHeight.active=YES;
    _actions=Stack(@[[self glassButton:YMCPlayerActionRepeat title:@"Повтор" diameter:YMC_GLASS_SIZE],[self glassButton:YMCPlayerActionLyrics title:@"Текст" diameter:YMC_GLASS_SIZE],[self glassButton:YMCPlayerActionYMC title:@"YMC" diameter:YMC_GLASS_SIZE],[self glassButton:YMCPlayerActionShuffle title:@"Перемешать" diameter:YMC_GLASS_SIZE],[self glassButton:YMCPlayerActionQueue title:@"Очередь воспроизведения" diameter:YMC_GLASS_SIZE]],UILayoutConstraintAxisHorizontal,0);_actions.distribution=UIStackViewDistributionFillEqually;
    _outputAction=[self glassButton:YMCPlayerActionOutput title:@"Аудиовыход" diameter:YMC_GLASS_SIZE];
    _actionHeight=[_actions.heightAnchor constraintEqualToConstant:50];_actionHeight.active=YES;
    _outputName=Text(UIFontTextStyleCaption1,White(.70));_outputName.textAlignment=NSTextAlignmentCenter;_outputName.isAccessibilityElement=NO;
    _footer=Stack(@[_actions],UILayoutConstraintAxisVertical,0);
    _volumeSlider=[[YMCScrubber alloc]initWithFrame:CGRectZero];_volumeSlider.minimumValue=0;_volumeSlider.maximumValue=1;
    _volumeSlider.accessibilityLabel=@"Громкость";_volumeSlider.accessibilityIdentifier=@"ymc.transport.volume";
    [_volumeSlider.heightAnchor constraintEqualToConstant:44].active=YES;_volumeSlider.enabled=NO;
    [_volumeSlider addTarget:self action:@selector(startVolume:) forControlEvents:UIControlEventTouchDown];
    [_volumeSlider addTarget:self action:@selector(changeVolume:) forControlEvents:UIControlEventValueChanged];
    [_volumeSlider addTarget:self action:@selector(finishVolume:) forControlEvents:UIControlEventTouchUpInside|UIControlEventTouchUpOutside];
    [_volumeSlider addTarget:self action:@selector(cancelVolume:) forControlEvents:UIControlEventTouchCancel];
    UIImageView *speakerLow=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"speaker.fill"]];speakerLow.tintColor=White(.65);speakerLow.contentMode=UIViewContentModeScaleAspectFit;speakerLow.isAccessibilityElement=NO;
    UIImageView *speakerHigh=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:@"speaker.wave.3.fill"]];speakerHigh.tintColor=White(.65);speakerHigh.contentMode=UIViewContentModeScaleAspectFit;speakerHigh.isAccessibilityElement=NO;
    [speakerLow.widthAnchor constraintEqualToConstant:18].active=YES;[speakerHigh.widthAnchor constraintEqualToConstant:22].active=YES;
    UIStackView *volume=Stack(@[speakerLow,_volumeSlider,speakerHigh],UILayoutConstraintAxisHorizontal,7);volume.alignment=UIStackViewAlignmentCenter;_volumeRow=volume;
    _spacer=[UIView new];[_spacer.heightAnchor constraintGreaterThanOrEqualToConstant:0].active=YES;
    NSLayoutConstraint *empty=[_spacer.heightAnchor constraintEqualToConstant:0];empty.priority=UILayoutPriorityFittingSizeLevel;empty.active=YES;
    [_spacer setContentHuggingPriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisVertical];[_spacer setContentCompressionResistancePriority:UILayoutPriorityFittingSizeLevel forAxis:UILayoutConstraintAxisVertical];
    _info=Stack(@[progress,transport,_spacer,_footer],UILayoutConstraintAxisVertical,0);_info.layoutMarginsRelativeArrangement=NO;
    _body=Stack(@[_upper,_info],UILayoutConstraintAxisVertical,13);_all=Stack(@[_top,_body],UILayoutConstraintAxisVertical,0);
    [_scroll addSubview:_all];_all.translatesAutoresizingMaskIntoConstraints=NO;UILayoutGuide *content=_scroll.contentLayoutGuide,*frame=_scroll.frameLayoutGuide;
    _contentWidth=[_all.widthAnchor constraintEqualToConstant:300]; _contentBottom=[_all.bottomAnchor constraintEqualToAnchor:content.bottomAnchor constant:-16];
    _fitHeight=[_all.heightAnchor constraintEqualToAnchor:frame.heightAnchor constant:-16];_fitHeight.priority=UILayoutPriorityDefaultHigh-1;
    [NSLayoutConstraint activateConstraints:@[[_all.topAnchor constraintEqualToAnchor:content.topAnchor],_contentBottom,_fitHeight,_contentWidth,[_all.centerXAnchor constraintEqualToAnchor:content.centerXAnchor],[content.widthAnchor constraintEqualToAnchor:frame.widthAnchor]]];
    _square=[_stage.heightAnchor constraintEqualToAnchor:_artShadow.widthAnchor];_square.active=YES;_wideWidth=[_upper.widthAnchor constraintEqualToAnchor:_all.widthAnchor multiplier:.44];
    [self updateMaterial];[[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(materialChanged:) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [self updateFonts];[self updateMetrics];
}
- (void)materialChanged:(NSNotification *)n { [self updateMaterial]; }
- (YMCPlayerChromeStyle)appliedChromeStyle { return _state.chromeStyle==YMCPlayerChromeStyleOLED?YMCPlayerChromeStyleOLED:YMCPlayerChromeStyleArtwork; }
- (void)applyChromeStyle {
    BOOL black=self.appliedChromeStyle==YMCPlayerChromeStyleOLED;
    self.backgroundColor=black?UIColor.blackColor:[UIColor colorWithRed:.23 green:.24 blue:.32 alpha:1];
    _field.hidden=black; // exact OLED black outside chrome; original album image is untouched.
}
- (void)applyGlass:(UIVisualEffectView *)plate material:(YMCChromeMaterial)m {
    UIColor *tint=White(m.tintAlpha);UIVisualEffect *effect=nil;BOOL nativeGlass=NO;
    if(m.nativeMaterialAllowed){
#if defined(__IPHONE_26_0) && __IPHONE_OS_VERSION_MAX_ALLOWED >= __IPHONE_26_0
        if(@available(iOS 26.0,*)){
            UIGlassEffect *glass=[UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
            glass.tintColor=tint;glass.interactive=YES;effect=glass;nativeGlass=YES;
        }else
#endif
        effect=[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark];
    }
    plate.effect=effect;
    plate.backgroundColor=nativeGlass?UIColor.clearColor:[UIColor colorWithWhite:m.backgroundWhite alpha:m.backgroundAlpha];
}
- (void)updateMaterial {
    BOOL solid=UIAccessibilityIsReduceTransparencyEnabled();YMCPlayerChromeStyle style=self.appliedChromeStyle;
    NSUInteger selection=0;for(NSNumber *k in _glasses)if(_buttons[k].selected)selection|=(1UL<<k.unsignedIntegerValue);
    if(_materialConfigured&&_materialStyle==style&&_materialSolid==solid&&_materialSelection==selection)return;
    _materialConfigured=YES;_materialStyle=style;_materialSolid=solid;_materialSelection=selection;
    for(NSNumber *k in _glasses){
        UIVisualEffectView *plate=_glasses[k];BOOL selected=_buttons[k].selected;
        YMCChromeMaterial m=k.integerValue==YMCPlayerActionFavorite?ymc_chrome_favorite_material((int)style,selected,solid):ymc_chrome_material((int)style,selected,solid);
        [self applyGlass:plate material:m];
    }
    [self applyGlass:_compactFavoriteDisk material:ymc_chrome_favorite_material((int)style,_compactFavorite.selected,solid)];
}
- (UIFont *)fontForStyle:(UIFontTextStyle)style size:(CGFloat)size weight:(UIFontWeight)weight {
    id<YMCPlayerDelegate> d=self.delegate;UIFont *f=[d respondsToSelector:@selector(playerView:fontForStyle:)]?[d playerView:self fontForStyle:style]:nil;
    return f?:[[UIFontMetrics metricsForTextStyle:style] scaledFontForFont:[UIFont systemFontOfSize:size weight:weight] compatibleWithTraitCollection:self.traitCollection];
}
- (void)updateFonts {
    if(!_title||!_lyricsStatus||!_artist)return;
    _title.font=[self fontForStyle:UIFontTextStyleHeadline size:YMC_TITLE_SIZE weight:UIFontWeightSemibold];
    _artist.font=[self fontForStyle:UIFontTextStyleBody size:YMC_ARTIST_SIZE weight:UIFontWeightRegular];
    _elapsed.font=[self fontForStyle:UIFontTextStyleCaption2 size:YMC_TIME_SIZE weight:UIFontWeightMedium];_remaining.font=_elapsed.font;
    _compactTitle.font=[self fontForStyle:UIFontTextStyleHeadline size:16 weight:UIFontWeightSemibold];_compactArtist.font=[self fontForStyle:UIFontTextStyleBody size:16 weight:UIFontWeightRegular];
    _outputName.font=[self fontForStyle:UIFontTextStyleCaption1 size:12 weight:UIFontWeightMedium];
    _lyricsStatus.font=[self fontForStyle:UIFontTextStyleBody size:16 weight:UIFontWeightRegular];
}
- (UIView *)hostLyricsContainer { return _hostLyricsContainer; }
- (BOOL)isHostLyricsContentReady {
    UIView *root=_boundLyricsRoot;id<YMCPlayerDelegate> owner=self.delegate;
    return owner!=nil&&_boundLyricsOwner==owner&&_boundLyricsItemID.length>0&&[_boundLyricsItemID isEqualToString:_state.itemID]&&root!=nil&&root.superview==_hostLyricsContainer&&_hostLyricsContainer.subviews.count==1;
}
- (void)refreshLyricsVisibility {
    BOOL visible=_state.lyricsVisible,ready=self.isHostLyricsContentReady;
    _hostLyricsContainer.hidden=!visible||!ready;
    _hostLyricsContainer.accessibilityElementsHidden=!visible||!ready;
    _lyricsStatus.hidden=!visible||ready;
    _lyricsStatus.accessibilityElementsHidden=!visible||ready;
    UIButton *lyrics=_buttons[@(YMCPlayerActionLyrics)];
    lyrics.accessibilityValue=visible?(ready?@"Включено":@"Экран текста не подключён"):@"Выключено";
}
- (NSUInteger)hostLyricsBindingGeneration {return _lyricsBindingGeneration;}
- (BOOL)markHostLyricsContentReady:(UIView *)content forItemID:(NSString *)itemID owner:(id<YMCPlayerDelegate>)owner generation:(NSUInteger)generation {
    NSAssert(NSThread.isMainThread,@"bind lyrics on main thread");
    if(!content||!owner||owner!=self.delegate||generation!=_lyricsBindingGeneration||itemID.length==0||![_state.itemID isEqualToString:itemID]||content.superview!=_hostLyricsContainer||_hostLyricsContainer.subviews.count!=1)return NO;
    _boundLyricsRoot=content;_boundLyricsOwner=owner;_boundLyricsItemID=[itemID copy];[self refreshLyricsVisibility];return YES;
}
- (void)invalidateLyricsBinding {
    _lyricsBindingGeneration++;_boundLyricsRoot=nil;_boundLyricsOwner=nil;_boundLyricsItemID=nil;[self refreshLyricsVisibility];
}
- (BOOL)clearHostLyricsContentReadyForOwner:(id<YMCPlayerDelegate>)owner generation:(NSUInteger)generation {
    NSAssert(NSThread.isMainThread,@"unbind lyrics on main thread");
    if(!owner||owner!=self.delegate||generation!=_lyricsBindingGeneration)return NO;
    [self invalidateLyricsBinding];return YES;
}
- (void)setDelegate:(id<YMCPlayerDelegate>)delegate {
    if(_delegate!=delegate)[self invalidateLyricsBinding];
    if(_delegate!=delegate && _scrubbing){_scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[_slider cancelTrackingWithEvent:nil];}
    if(_delegate!=delegate&&_volumeScrubbing){_volumeScrubbing=NO;_volumeItemID=nil;_volumeSlider.previewing=NO;[_volumeSlider cancelTrackingWithEvent:nil];}
    _delegate=delegate;[self updateFonts];if(_state)[self render:_state animated:NO];
}
- (void)traitCollectionDidChange:(UITraitCollection *)old { [super traitCollectionDidChange:old];[self updateFonts];[self setNeedsLayout]; }
- (void)updateMetrics {
    CGFloat width=self.bounds.size.width-self.safeAreaInsets.left-self.safeAreaInsets.right;
    CGFloat lift=fmin(12,fmax(0,self.safeAreaInsets.top-44));
    CGFloat h=self.bounds.size.height-self.safeAreaInsets.top-self.safeAreaInsets.bottom+lift;
    if(width<200||h<200)return;
    YMCPlayerMetrics m=ymc_layout(width,h,UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory));
    _scrollTop.constant=-lift;
    _contentWidth.constant=m.contentWidth;BOOL named=[_footer.arrangedSubviews containsObject:_outputName];
    CGFloat bottomPad=named?fmax(0,m.bottomPad-16):m.bottomPad;_contentBottom.constant=-bottomPad;_fitHeight.constant=-bottomPad;
    if(m.wide!=_wide){_wide=m.wide;_wideWidth.active=NO;_body.axis=_wide?UILayoutConstraintAxisHorizontal:UILayoutConstraintAxisVertical;_body.alignment=_wide?UIStackViewAlignmentCenter:UIStackViewAlignmentFill;_wideWidth.active=_wide;}
    _coverWidth.constant=m.coverExtra;_artworkBlock.spacing=m.stageGap-m.coverExtra;_body.spacing=m.wide?m.stageGap:m.timingGap;_lyricsTop.constant=m.wide?0:YMC_LYRICS_TOP_OFFSET;
    [_info setCustomSpacing:m.transportGap afterView:_progress];[_info setCustomSpacing:m.actionGap afterView:_transport];
    if([_info.arrangedSubviews containsObject:_volumeRow])[_info setCustomSpacing:8 afterView:_volumeRow];
    _transportHeight.constant=m.transportHeight;_actionHeight.constant=m.actionHeight;
}
- (void)layoutSubviews {
    [self updateMetrics];[super layoutSubviews];
    if(_scroll.bounds.size.height>0)_scroll.scrollEnabled=_scroll.contentSize.height>_scroll.bounds.size.height+1;
    [self refreshLyricsVisibility];[CATransaction begin];[CATransaction setDisableActions:YES];_back.frame=_field.bounds;
    _artShadow.layer.shadowPath=[UIBezierPath bezierPathWithRoundedRect:_artShadow.bounds cornerRadius:YMC_COVER_RADIUS].CGPath;[CATransaction commit];
}
- (void)render:(YMCPlayerState *)s animated:(BOOL)animated {
    NSAssert(NSThread.isMainThread,@"render on main thread");
    BOOL itemChanged=![_state.itemID isEqualToString:s.itemID];BOOL modeChanged=(_state.lyricsVisible!=s.lyricsVisible);BOOL hadState=_state!=nil;
    BOOL hadNative=self.isHostLyricsContentReady;
    if(itemChanged||(_boundLyricsOwner!=nil&&_boundLyricsOwner!=self.delegate))[self invalidateLyricsBinding];
    if(_scrubbing&&(itemChanged||!s.seekable||ymc_total(s.duration)==0)){_scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[_slider cancelTrackingWithEvent:nil];}
    if(_volumeScrubbing&&(itemChanged||![self canVolume:s])){_volumeScrubbing=NO;_volumeItemID=nil;_volumeSlider.previewing=NO;[_volumeSlider cancelTrackingWithEvent:nil];}
    _state=ChromeSnapshot(s);_title.text=s.title;_artist.text=s.artist;_art.image=s.artwork;
    _compactTitle.text=s.title;_compactArtist.text=s.artist;_compactArt.image=s.artwork;
    [self updateOptional:s];
    if(_previousArtwork!=s.artwork||!hadState){
        _previousArtwork=s.artwork;_field.image=ArtworkField(s.artwork);
        [CATransaction begin];[CATransaction setDisableActions:YES];
        _back.colors=_field.image?@[(id)[UIColor colorWithWhite:.06 alpha:YMC_BACKGROUND_WASH].CGColor,(id)[UIColor colorWithRed:.10 green:.09 blue:.17 alpha:YMC_BACKGROUND_SHADE].CGColor]:@[(id)[UIColor colorWithRed:.36 green:.24 blue:.34 alpha:1].CGColor,(id)[UIColor colorWithRed:.20 green:.24 blue:.34 alpha:1].CGColor];
        [CATransaction commit];
    }
    void (^swap)(void)=^{self->_artShadow.hidden=s.lyricsVisible;self->_artworkBlock.hidden=s.lyricsVisible;self->_lyricBlock.hidden=!s.lyricsVisible;[self refreshLyricsVisibility];};
    // Never snapshot, cross-fade or animate an adopted native lyrics subtree.
    if(hadState&&modeChanged&&animated&&!hadNative&&!self.isHostLyricsContentReady&&!UIAccessibilityIsReduceMotionEnabled()){
        [UIView transitionWithView:_upper duration:.25 options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionBeginFromCurrentState|UIViewAnimationOptionAllowAnimatedContent animations:swap completion:nil];
    }else swap();
    [_buttons enumerateKeysAndObjectsUsingBlock:^(NSNumber *n,UIButton *b,BOOL *stop){b.enabled=(self.delegate!=nil&&[s.availableActions containsIndex:n.unsignedIntegerValue]);b.alpha=b.enabled?1:.32;if(!b.enabled&&(n.integerValue==YMCPlayerActionPrevious||n.integerValue==YMCPlayerActionPlayPause||n.integerValue==YMCPlayerActionNext))b.imageView.alpha=1;}];
    [_compactButtons enumerateKeysAndObjectsUsingBlock:^(NSNumber *n,UIButton *b,BOOL *stop){b.enabled=(self.delegate!=nil&&[s.availableActions containsIndex:n.unsignedIntegerValue]);b.alpha=b.enabled?1:.32;}];
    for(UIButton *f in @[_favorite,_compactFavorite]){f.tintColor=White(.96);f.selected=s.favorite;ApplyButtonGlyph(f,RoundedGlyph(s.favorite?YMCGlyphFavoriteOn:YMCGlyphFavorite));f.accessibilityValue=s.favorite?@"В избранном":@"Не в избранном";if(s.favorite)f.accessibilityTraits|=UIAccessibilityTraitSelected;else f.accessibilityTraits&=~UIAccessibilityTraitSelected;}
    UIButton *play=_buttons[@(YMCPlayerActionPlayPause)];play.accessibilityLabel=s.playing?@"Пауза":@"Воспроизвести";ApplyButtonGlyph(play,RoundedGlyph(s.playing?YMCGlyphPause:YMCGlyphPlay));
    ApplyButtonGlyph(_buttons[@(YMCPlayerActionRepeat)],RoundedGlyph(s.repeat==YMCPlayerRepeatOne?YMCGlyphRepeatOne:YMCGlyphRepeat));
    _buttons[@(YMCPlayerActionRepeat)].accessibilityValue=s.repeat==YMCPlayerRepeatOne?@"Один трек":s.repeat==YMCPlayerRepeatAll?@"Вся очередь":@"Выключен";
    _buttons[@(YMCPlayerActionYMC)].tintColor=White(.76);_buttons[@(YMCPlayerActionQueue)].tintColor=White(.9);
    for(NSNumber *k in @[@(YMCPlayerActionLyrics),@(YMCPlayerActionShuffle),@(YMCPlayerActionRepeat)]){
        BOOL on=k.integerValue==YMCPlayerActionLyrics?s.lyricsVisible:k.integerValue==YMCPlayerActionShuffle?s.shuffle:(s.repeat!=YMCPlayerRepeatOff);
        UIButton *b=_buttons[k];b.selected=on;if(k.integerValue!=YMCPlayerActionRepeat)b.accessibilityValue=on?@"Включено":@"Выключено";
        if(on)b.accessibilityTraits|=UIAccessibilityTraitSelected;else b.accessibilityTraits&=~UIAccessibilityTraitSelected;
        b.tintColor=on?[UIColor colorWithWhite:.10 alpha:1]:White(.87);
    }
    [self applyChromeStyle];[self updateMaterial];[self refreshLyricsVisibility];
    _slider.enabled=self.delegate&&s.seekable&&ymc_total(s.duration)>0;
    if(!_scrubbing){_slider.value=ymc_total(s.duration)>0?ymc_position(s.elapsed,s.duration)/s.duration:0;[self showTime:s.elapsed];}
}
- (void)showTime:(double)position {
    double total=ymc_total(_state.duration);double p=ymc_position(position,total);
    _elapsed.text=Clock(p);_remaining.text=total>0?[NSString stringWithFormat:@"−%@",Clock(total-p)]:@"--:--";
    _slider.accessibilityValue=total>0?[NSString stringWithFormat:@"%@ из %@",Clock(p),Clock(total)]:@"Длительность неизвестна";
}
- (void)tapped:(UIButton *)b { if(b.enabled&&[_state.availableActions containsIndex:(NSUInteger)b.tag]) [self.delegate playerView:self requestAction:(YMCPlayerAction)b.tag forItemID:_state.itemID]; }
- (void)startSeek:(UISlider *)s { if(!s.enabled)return;_scrubbing=YES;_dragItemID=[_state.itemID copy];_slider.previewing=YES; }
- (void)changeSeek:(UISlider *)s {
    if(!s.enabled)return;double p=ymc_seek(s.value,_state.duration);[self showTime:p];[_slider setNeedsLayout];
    if(!_scrubbing&&!s.tracking){[self restoreSeek];[self.delegate playerView:self requestSeek:p forItemID:_state.itemID];}
}
- (void)restoreSeek {
    _slider.value=ymc_total(_state.duration)>0?ymc_position(_state.elapsed,_state.duration)/_state.duration:0;[self showTime:_state.elapsed];
}
- (void)finishSeek:(UISlider *)s {
    BOOL valid=_scrubbing&&s.enabled&&[_dragItemID isEqualToString:_state.itemID];double requested=ymc_seek(s.value,_state.duration);
    _scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;[self restoreSeek];if(valid)[self.delegate playerView:self requestSeek:requested forItemID:_state.itemID];
}
- (void)cancelSeek:(UISlider *)s { _scrubbing=NO;_dragItemID=nil;_slider.previewing=NO;if(_state)[self render:_state animated:NO]; }
- (void)restoreVolume {
    _volumeSlider.value=fmaxf(0,fminf(1,_state.volume));_volumeSlider.accessibilityValue=[NSString stringWithFormat:@"%d%%",(int)lrintf(_volumeSlider.value*100)];
}
- (void)startVolume:(UISlider *)s {if(!s.enabled)return;_volumeScrubbing=YES;_volumeItemID=[_state.itemID copy];_volumeSlider.previewing=YES;}
- (void)changeVolume:(UISlider *)s {
    if(!s.enabled||![self canVolume:_state])return;float value=fmaxf(0,fminf(1,s.value));s.accessibilityValue=[NSString stringWithFormat:@"%d%%",(int)lrintf(value*100)];[s setNeedsLayout];
    if(!_volumeScrubbing&&!s.tracking){[self restoreVolume];[self.delegate playerView:self requestVolume:value forItemID:_state.itemID];}
}
- (void)finishVolume:(UISlider *)s {
    BOOL valid=_volumeScrubbing&&s.enabled&&[_volumeItemID isEqualToString:_state.itemID]&&[self canVolume:_state];float value=fmaxf(0,fminf(1,s.value));
    _volumeScrubbing=NO;_volumeItemID=nil;_volumeSlider.previewing=NO;[self restoreVolume];if(valid)[self.delegate playerView:self requestVolume:value forItemID:_state.itemID];
}
- (void)cancelVolume:(UISlider *)s {_volumeScrubbing=NO;_volumeItemID=nil;_volumeSlider.previewing=NO;[self restoreVolume];}
@end
