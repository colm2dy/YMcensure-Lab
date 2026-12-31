#import "YMCTheme.h"
#import "YMCGlassMotion.h"
#include <math.h>

static UIColor *H(uint32_t h) {
    return [UIColor colorWithRed:((h >> 16) & 255) / 255.0 green:((h >> 8) & 255) / 255.0 blue:(h & 255) / 255.0 alpha:1];
}

UIColor *M3(NSString *role) {
    static NSDictionary *dark, *light; static NSMutableDictionary *cache; static dispatch_once_t o;
    dispatch_once(&o, ^{
        cache = [NSMutableDictionary dictionary];
        dark = @{
            @"surface": H(0x15130B), @"surfaceContainerLow": H(0x1E1B13), @"surfaceContainer": H(0x221F17),
            @"surfaceContainerHigh": H(0x2D2A21), @"surfaceContainerHighest": H(0x38342C),
            @"onSurface": H(0xE9E2D4), @"onSurfaceVariant": H(0xCDC6B4), @"outline": H(0x969080), @"outlineVariant": H(0x4B4739),
            @"primary": H(0xE9C349), @"onPrimary": H(0x3C2F00), @"primaryContainer": H(0x574500), @"onPrimaryContainer": H(0xFFE088),
            @"secondaryContainer": H(0x4D4632), @"onSecondaryContainer": H(0xEBE1BF),
            @"good": H(0xA6D28E), @"onGood": H(0x0A3910), @"goodContainer": H(0x23441A), @"onGoodContainer": H(0xC2EFA8),
            @"warn": H(0xFFB77A), @"warnContainer": H(0x5C3A00), @"onWarnContainer": H(0xFFDDB5),
            @"error": H(0xFFB4AB), @"errorContainer": H(0x93000A), @"onErrorContainer": H(0xFFDAD6),
        };
        light = @{
            @"surface": H(0xFFF8EE), @"surfaceContainerLow": H(0xFAF3E5), @"surfaceContainer": H(0xF4EDDF),
            @"surfaceContainerHigh": H(0xEEE7D9), @"surfaceContainerHighest": H(0xE8E1D4),
            @"onSurface": H(0x1E1B13), @"onSurfaceVariant": H(0x4B4739), @"outline": H(0x7C7767), @"outlineVariant": H(0xCDC6B4),
            @"primary": H(0x6D5E00), @"onPrimary": H(0xFFFFFF), @"primaryContainer": H(0xF9E076), @"onPrimaryContainer": H(0x211B00),
            @"secondaryContainer": H(0xEFE2BB), @"onSecondaryContainer": H(0x211B00),
            @"good": H(0x3A6A27), @"onGood": H(0xFFFFFF), @"goodContainer": H(0xC2EFA8), @"onGoodContainer": H(0x042100),
            @"warn": H(0x8B4F00), @"warnContainer": H(0xFFDDB5), @"onWarnContainer": H(0x2D1600),
            @"error": H(0xBA1A1A), @"errorContainer": H(0xFFDAD6), @"onErrorContainer": H(0x410002),
        };
    });
    @synchronized (cache) {
        UIColor *c = cache[role];
        if (!c) {
            UIColor *d = dark[role], *l = light[role];
            if (!d || !l) return UIColor.magentaColor;
            c = [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *tc) {
                return tc.userInterfaceStyle == UIUserInterfaceStyleLight ? l : d;
            }];
            cache[role] = c;
        }
        return c;
    }
}

UIFont *M3Font(NSString *style) {
    static NSDictionary *map; static dispatch_once_t o;
    dispatch_once(&o, ^{
        map = @{
            @"displaySmall": @[@36, @(UIFontWeightRegular)], @"headlineMedium": @[@28, @(UIFontWeightRegular)],
            @"headlineSmall": @[@24, @(UIFontWeightMedium)], @"titleLarge": @[@22, @(UIFontWeightRegular)],
            @"titleMedium": @[@16, @(UIFontWeightMedium)], @"titleSmall": @[@14, @(UIFontWeightMedium)],
            @"bodyLarge": @[@16, @(UIFontWeightRegular)], @"bodyMedium": @[@14, @(UIFontWeightRegular)], @"bodySmall": @[@12, @(UIFontWeightRegular)],
            @"labelLarge": @[@14, @(UIFontWeightMedium)], @"labelMedium": @[@12, @(UIFontWeightMedium)], @"labelSmall": @[@11, @(UIFontWeightMedium)],
        };
    });
    NSArray *a = map[style] ?: map[@"bodyMedium"];
    return [UIFont systemFontOfSize:[a[0] doubleValue] weight:[a[1] doubleValue]];
}

UIFont *M3SettingsFont(NSString *style, UITraitCollection *traits) {
    UIFontTextStyle role = UIFontTextStyleBody;
    if ([style hasPrefix:@"headline"]) role = UIFontTextStyleTitle2;
    else if ([style hasPrefix:@"title"]) role = UIFontTextStyleHeadline;
    else if ([style hasPrefix:@"label"]) role = UIFontTextStyleSubheadline;
    else if ([style isEqual:@"bodySmall"]) role = UIFontTextStyleFootnote;
    UIFont *base = M3Font(style);
    // Use the exact supplied typeface only when it is already registered by
    // the authorized app/device. No font file is embedded or distributed.
    UIFont *menuFace = [UIFont fontWithName:@"YSMusic-HeadlineBold" size:base.pointSize];
    return [[UIFontMetrics metricsForTextStyle:role] scaledFontForFont:(menuFace ?: base) compatibleWithTraitCollection:traits];
}
UILabel *M3SettingsLabel(NSString *style, NSString *color, NSString *text) {
    UILabel *label=[UILabel new];
    label.font=M3SettingsFont(style,label.traitCollection);
    label.adjustsFontForContentSizeCategory=YES;
    label.textColor=M3(color); label.text=text; label.numberOfLines=0;
    label.lineBreakMode=NSLineBreakByWordWrapping;
    [label setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisVertical];
    return label;
}

void M3Elevate(UIView *v, NSInteger level) {
    // UIVisualEffectView requires its own rounded clip; use an external shadow host.
    if ([v isKindOfClass:[UIVisualEffectView class]]) return;
    v.layer.shadowColor = UIColor.blackColor.CGColor;
    v.layer.shadowOpacity = level ? 0.32 : 0;
    v.layer.shadowRadius = level * 1.6 + 1;
    v.layer.shadowOffset = CGSizeMake(0, level);
    v.layer.masksToBounds = NO;
}

static void Haptic(void) {
    UIImpactFeedbackGenerator *g = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    [g impactOccurred];
}

#pragma mark - жидкое стекло

@interface M3GlassHost : UIVisualEffectView
@property (nonatomic, strong) UIView *tintView;
@property (nonatomic, strong) CAGradientLayer *sheen;
@property (nonatomic, strong) UIVisualEffect *normalEffect;
@property (nonatomic, strong) UIColor *semanticTint;
@property (nonatomic) CGFloat semanticAlpha;
@property (nonatomic) BOOL capsule;
@property (nonatomic) BOOL sheet;
@property (nonatomic) BOOL group;
@property (nonatomic) CGFloat panelTransparency;
@property (nonatomic) BOOL nativeGlass;
@property (nonatomic) BOOL transparencyReduced;
- (void)applyTransparencyReduced:(BOOL)reduced;
- (void)applyTint;
@end

CGFloat M3ClampPanelTransparency(CGFloat value) {
    if(!isfinite(value))return .5;
    return MIN(1,MAX(0,value));
}
CGFloat M3InterpolatePanelTransparency(CGFloat value,CGFloat dense,CGFloat balanced,CGFloat transparent) {
    CGFloat t=M3ClampPanelTransparency(value);
    return t<=.5?dense+(balanced-dense)*(2*t):balanced+(transparent-balanced)*(2*t-1);
}
static UIColor *PanelSurfaceColor(CGFloat value, UITraitCollection *traits) {
    UIColor *dense=[M3(@"surfaceContainerHigh") resolvedColorWithTraitCollection:traits];
    UIColor *open=[M3(@"surface") resolvedColorWithTraitCollection:traits];
    CGFloat t=MIN(1,2*M3ClampPanelTransparency(value));
    CGFloat dr,dg,db,da,lr,lg,lb,la;
    if(![dense getRed:&dr green:&dg blue:&db alpha:&da]||![open getRed:&lr green:&lg blue:&lb alpha:&la])return t<.5?dense:open;
    return [UIColor colorWithRed:dr+(lr-dr)*t green:dg+(lg-dg)*t blue:db+(lb-db)*t alpha:da+(la-da)*t];
}

@implementation M3GlassHost
- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}
- (void)transparencyChanged:(NSNotification *)event {
    if (NSThread.isMainThread) [self applyTransparencyReduced:UIAccessibilityIsReduceTransparencyEnabled()];
    else dispatch_async(dispatch_get_main_queue(), ^{ [self applyTransparencyReduced:UIAccessibilityIsReduceTransparencyEnabled()]; });
}
- (void)applyBorder {
    BOOL light = self.traitCollection.userInterfaceStyle == UIUserInterfaceStyleLight;
    BOOL highContrast = self.traitCollection.accessibilityContrast == UIAccessibilityContrastHigh;
    UIColor *edge = (self.transparencyReduced || highContrast)
        ? [M3(@"outline") resolvedColorWithTraitCollection:self.traitCollection]
        : [UIColor colorWithWhite:light ? 0.18 : 1 alpha:light ? 0.22 : 0.35];
    self.layer.borderColor = edge.CGColor;
    self.layer.borderWidth = self.nativeGlass && !self.transparencyReduced ? 0 : (highContrast ? 1.5 : 1);
}
- (void)applyTint {
    // Opaque accessibility materials and passive inner fills use contentView,
    // never opacity on UIVisualEffectView itself. The top-level sheet is
    // the only lens in its hierarchy; inner groups are colored content.
    BOOL hasSemantic=self.semanticTint&&self.semanticAlpha>0;
    UIColor *semantic=hasSemantic?self.semanticTint:M3(@"surfaceContainerHigh");
    BOOL light=self.traitCollection.userInterfaceStyle==UIUserInterfaceStyleLight;
    BOOL contrast=self.traitCollection.accessibilityContrast==UIAccessibilityContrastHigh;
    if(self.transparencyReduced) {
        self.contentView.backgroundColor=[semantic resolvedColorWithTraitCollection:self.traitCollection];
        self.tintView.hidden=YES;
        return;
    }
    if(self.group) {
        CGFloat coverage;
        if(contrast)coverage=.98;
        else if(hasSemantic)coverage=light?M3InterpolatePanelTransparency(self.panelTransparency,.94,.82,.72):
            M3InterpolatePanelTransparency(self.panelTransparency,.84,.80,.76);
        else coverage=light?M3InterpolatePanelTransparency(self.panelTransparency,.94,.90,.86):
            M3InterpolatePanelTransparency(self.panelTransparency,.84,.74,.68);
        // For lighter presets choose the more extreme system-role surface
        // (dark/light) behind dense content, rather than changing gold text
        // or flattening the entire sheet. Semantic status colors are retained.
        UIColor *fill=!hasSemantic&&!contrast?PanelSurfaceColor(self.panelTransparency,self.traitCollection):semantic;
        self.contentView.backgroundColor=[[fill resolvedColorWithTraitCollection:self.traitCollection] colorWithAlphaComponent:MAX(coverage,self.semanticAlpha)];
        self.tintView.hidden=YES;
        return;
    }
    self.contentView.backgroundColor=UIColor.clearColor;
    self.tintView.hidden=NO;
    if(self.sheet) {
        self.tintView.backgroundColor=[M3(@"surfaceContainerHigh") resolvedColorWithTraitCollection:self.traitCollection];
        self.tintView.alpha=contrast?.68:(light?M3InterpolatePanelTransparency(self.panelTransparency,.29,.24,.20):
            M3InterpolatePanelTransparency(self.panelTransparency,.40,.32,.25));
    } else {
        self.tintView.backgroundColor=self.semanticTint?:UIColor.clearColor;
        self.tintView.alpha=self.semanticAlpha;
    }
}
- (void)applyTransparencyReduced:(BOOL)reduced {
    self.transparencyReduced = reduced;
    UIVisualEffect *target = reduced ? nil : self.normalEffect;
    if (self.effect != target) self.effect = target;
    self.sheen.hidden = reduced || self.nativeGlass || self.group;
    [self applyBorder];
    [self applyTint];
}
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if(previousTraitCollection.userInterfaceStyle != self.traitCollection.userInterfaceStyle ||
       previousTraitCollection.accessibilityContrast != self.traitCollection.accessibilityContrast) {
        [self applyBorder];
        [self applyTint];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    self.tintView.frame = self.contentView.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.sheen.frame = self.contentView.bounds;
    if (self.capsule) {
        CGFloat r = MIN(self.bounds.size.width, self.bounds.size.height) / 2.0;
        self.layer.cornerRadius = r;
        self.sheen.cornerRadius = r;
    }
    [CATransaction commit];
}
@end

typedef NS_ENUM(NSUInteger, M3GlassKind) { M3GlassKindPanel, M3GlassKindCapsule, M3GlassKindSheet, M3GlassKindGroup };
static UIVisualEffectView *GlassBase(CGFloat r, M3GlassKind kind) {
    BOOL capsule=kind==M3GlassKindCapsule, sheet=kind==M3GlassKindSheet, group=kind==M3GlassKindGroup;
    // Only the capsule and top-level sheet can be native lenses. Groups
    // intentionally have no visual effect, even on older iOS versions.
    UIVisualEffect *effect = group?nil:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterial];
    BOOL nativeGlass = NO;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 260000
    if (@available(iOS 26.0, *)) {
        if (capsule || sheet) {
            UIGlassEffect *liquid = [UIGlassEffect effectWithStyle:UIGlassEffectStyleRegular];
            liquid.interactive = capsule;
            effect = liquid;
            nativeGlass = YES;
        }
    }
#endif
    M3GlassHost *glass = [[M3GlassHost alloc] initWithEffect:effect];
    glass.normalEffect = effect;
    glass.capsule = capsule;
    glass.sheet = sheet;
    glass.group = group;
    glass.panelTransparency=.5;
    glass.nativeGlass = nativeGlass;
    glass.layer.cornerRadius = r;
    glass.layer.cornerCurve = capsule ? kCACornerCurveCircular : kCACornerCurveContinuous;
    glass.clipsToBounds = YES;

    CAGradientLayer *sheen = [CAGradientLayer layer];
    sheen.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.14].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
    sheen.locations = @[@0, @0.6];
    sheen.startPoint = CGPointMake(0.5, 0); sheen.endPoint = CGPointMake(0.5, 1);
    sheen.cornerRadius = r;
    [glass.contentView.layer addSublayer:sheen];
    glass.sheen = sheen;

    UIView *tint = [UIView new];
    tint.backgroundColor = UIColor.clearColor;
    tint.userInteractionEnabled = NO;
    [glass.contentView addSubview:tint];
    glass.tintView = tint;
    [[NSNotificationCenter defaultCenter] addObserver:glass selector:@selector(transparencyChanged:) name:UIAccessibilityReduceTransparencyStatusDidChangeNotification object:nil];
    [glass applyTransparencyReduced:UIAccessibilityIsReduceTransparencyEnabled()];
    return glass;
}

UIVisualEffectView *M3GlassPanel(CGFloat r) { return GlassBase(r,M3GlassKindPanel); }
UIVisualEffectView *M3GlassCapsule(void) { return GlassBase(999,M3GlassKindCapsule); }
UIVisualEffectView *M3GlassSheet(CGFloat r) { return GlassBase(r,M3GlassKindSheet); }
UIVisualEffectView *M3GlassGroup(CGFloat r) { return GlassBase(r,M3GlassKindGroup); }

void M3GlassSetPanelTransparency(UIVisualEffectView *glass,CGFloat value) {
    if(![glass isKindOfClass:M3GlassHost.class])return;
    M3GlassHost *host=(M3GlassHost *)glass;
    if(!host.sheet&&!host.group)return;
    CGFloat clamped=M3ClampPanelTransparency(value);
    if(host.panelTransparency==clamped)return;
    host.panelTransparency=clamped;
    [host applyTint]; // Continuous content-only change; the lens stays intact.
}

void M3GlassTint(UIVisualEffectView *glass, UIColor *color, CGFloat alpha) {
    if (![glass isKindOfClass:[M3GlassHost class]]) return;
    M3GlassHost *h = (M3GlassHost *)glass;
    alpha = MIN(1, MAX(0, alpha));
    if ([h.semanticTint isEqual:color] && h.semanticAlpha == alpha) return;
    h.semanticTint = color;
    h.semanticAlpha = alpha;
    if (h.transparencyReduced || UIAccessibilityIsReduceMotionEnabled()) [h applyTint];
    else [UIView animateWithDuration:0.20 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ [h applyTint]; } completion:nil];
}
#ifdef YMC_GLASS_TESTING
void M3GlassTestSetReduceTransparency(UIVisualEffectView *glass, BOOL reduced) {
    if ([glass isKindOfClass:M3GlassHost.class]) [(M3GlassHost *)glass applyTransparencyReduced:reduced];
}
UIColor *M3GlassTestContentTint(UIVisualEffectView *glass) {
    if(![glass isKindOfClass:M3GlassHost.class])return UIColor.clearColor;
    M3GlassHost *host=(M3GlassHost *)glass;
    if(host.tintView.hidden)return UIColor.clearColor;
    UIColor *resolved=[host.tintView.backgroundColor resolvedColorWithTraitCollection:host.traitCollection];
    return [resolved colorWithAlphaComponent:host.tintView.alpha*CGColorGetAlpha(resolved.CGColor)];
}
#endif

#pragma mark - чип

@implementation M3Chip {
    UILabel *_label;
    UITraitCollection *_settingsTraits;
    CGFloat _settingsWidth;
}
+ (instancetype)chip:(NSString *)text style:(M3ChipStyle)style {
    M3Chip *c = [M3Chip new];
    c.style = style; c.text = text;
    return c;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:f])) {
        _label = [UILabel new];
        _label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_label];
        self.layer.cornerRadius = 8;
        self.layer.borderWidth = 0;
    }
    return self;
}
- (void)setText:(NSString *)t { _text = [t copy]; [self restyle]; }
- (void)setNoCheck:(BOOL)n { _noCheck = n; [self restyle]; }
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (prev.userInterfaceStyle != self.traitCollection.userInterfaceStyle) [self restyle];
}
- (void)setStyle:(M3ChipStyle)s { _style = s; [self restyle]; }
- (void)restyle {
    BOOL small = (_style == M3ChipGood || _style == M3ChipNeutral || _style == M3ChipError || _style == M3ChipBadge);
    NSString *fontRole = small ? @"labelMedium" : @"labelLarge";
    _label.font = _settingsTraits ? M3SettingsFont(fontRole,_settingsTraits) : M3Font(fontRole);
    NSString *t = _text ?: @"";
    if (_style == M3ChipFilterSelected && !_noCheck) t = [@"✓ " stringByAppendingString:t];
    _label.text = t;
    UIColor *bg = UIColor.clearColor, *fg = M3(@"onSurfaceVariant"), *border = nil;
    switch (_style) {
        case M3ChipFilter: border = M3(@"outline"); break;
        case M3ChipFilterSelected: bg = M3(@"secondaryContainer"); fg = M3(@"onSecondaryContainer"); break;
        case M3ChipGood: bg = M3(@"goodContainer"); fg = M3(@"onGoodContainer"); break;
        case M3ChipBadge: bg = M3(@"good"); fg = M3(@"onGood"); break;
        case M3ChipNeutral: bg = M3(@"surfaceContainerHighest"); fg = M3(@"onSurfaceVariant"); break;
        case M3ChipError: bg = M3(@"errorContainer"); fg = M3(@"onErrorContainer"); break;
    }
    self.backgroundColor = bg; _label.textColor = fg;
    self.layer.borderWidth = border ? 1 : 0;
    self.layer.borderColor = border.CGColor;
    self.layer.cornerRadius = small ? 8 : 8;
    [self invalidateIntrinsicContentSize];
}
- (CGSize)sizeThatFits:(CGSize)s {
    BOOL small = (_style == M3ChipGood || _style == M3ChipNeutral || _style == M3ChipError || _style == M3ChipBadge);
    CGFloat padding=small?16:28;
    if (_settingsTraits) {
        CGFloat available=MAX(1,_settingsWidth-padding);
        CGSize ls=[_label sizeThatFits:CGSizeMake(available,CGFLOAT_MAX)];
        return CGSizeMake(MIN(_settingsWidth,ceil(ls.width)+padding),MAX(small?24:32,ceil(ls.height)+10));
    }
    CGSize ls = [_label sizeThatFits:CGSizeMake(300, 30)];
    return CGSizeMake(ceil(ls.width) + padding, small ? 24 : 32);
}
- (CGSize)intrinsicContentSize { return [self sizeThatFits:CGSizeZero]; }
- (void)fitSettingsWidth:(CGFloat)width traits:(UITraitCollection *)traits {
    width=MAX(1,width);
    if (_settingsTraits && [_settingsTraits isEqual:traits] && _settingsWidth==width) return;
    _settingsTraits=traits; _settingsWidth=width; _label.numberOfLines=0;
    _label.lineBreakMode=NSLineBreakByWordWrapping;
    [self restyle];
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = _settingsTraits ? CGRectInset(self.bounds, MIN(8,self.bounds.size.width/4), 3) : self.bounds;
}
@end

#pragma mark - переключатель

@implementation M3Switch {
    UIView *_track, *_thumb;
    CAGradientLayer *_sheen;
    CAShapeLayer *_check;
}
- (instancetype)initWithFrame:(CGRect)f {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 52, 44)])) {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        _track = [[UIView alloc] initWithFrame:CGRectMake(0, 6, 52, 32)];
        _track.layer.cornerRadius = 16; _track.layer.borderWidth = 2; _track.userInteractionEnabled = NO;
        _sheen = [CAGradientLayer layer];
        _sheen.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.35].CGColor, (id)[UIColor colorWithWhite:1 alpha:0].CGColor];
        _sheen.locations = @[@0, @0.6]; _sheen.startPoint = CGPointMake(0.5, 0); _sheen.endPoint = CGPointMake(0.5, 1);
        _sheen.frame = _track.bounds; _sheen.cornerRadius = 16;
        [_track.layer addSublayer:_sheen];
        _thumb = [UIView new]; _thumb.userInteractionEnabled = NO;
        _check = [CAShapeLayer layer];
        UIBezierPath *p = [UIBezierPath bezierPath];
        [p moveToPoint:CGPointMake(7, 12.5)]; [p addLineToPoint:CGPointMake(10.5, 16)]; [p addLineToPoint:CGPointMake(17, 8.5)];
        _check.path = p.CGPath; _check.fillColor = UIColor.clearColor.CGColor; _check.lineWidth = 2;
        _check.lineCap = kCALineCapRound; _check.lineJoin = kCALineJoinRound;
        [self addSubview:_track]; [self addSubview:_thumb]; [_thumb.layer addSublayer:_check];
        [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
        [self apply];
    }
    return self;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(52, 44); }
- (NSString *)accessibilityValue { return _on ? @"Включено" : @"Выключено"; }
- (BOOL)accessibilityActivate {
    if (!self.enabled) return NO;
    [self tapped]; return YES;
}
- (void)toggleFromLabel { if (self.enabled) [self tapped]; }
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (prev.userInterfaceStyle != self.traitCollection.userInterfaceStyle) [self apply];
}
- (void)apply {
    if (_on) {
        _track.backgroundColor = M3(@"primary"); _track.layer.borderColor = M3(@"primary").CGColor;
        _thumb.bounds = CGRectMake(0, 0, 24, 24); _thumb.center = CGPointMake(CGRectGetMidX(self.bounds)+10, CGRectGetMidY(self.bounds)); _thumb.backgroundColor = M3(@"onPrimary");
        _check.strokeColor = M3(@"onPrimaryContainer").CGColor; _check.hidden = NO;
    } else {
        _track.backgroundColor = M3(@"surfaceContainerHighest"); _track.layer.borderColor = M3(@"outline").CGColor;
        _thumb.bounds = CGRectMake(0, 0, 16, 16); _thumb.center = CGPointMake(CGRectGetMidX(self.bounds)-10, CGRectGetMidY(self.bounds)); _thumb.backgroundColor = M3(@"outline");
        _check.hidden = YES;
    }
    _thumb.layer.cornerRadius = _thumb.bounds.size.width / 2;
}
- (void)setOn:(BOOL)on { [self setOn:on animated:NO]; }
- (void)setOn:(BOOL)on animated:(BOOL)animated {
    if (_on == on) { if (!animated) [self apply]; return; }
    _on = on;
    // One interruptible animation, rather than queued completion blocks that can
    // momentarily show an older state after rapid toggles.
    if (animated && !UIAccessibilityIsReduceMotionEnabled()) {
        [UIView animateWithDuration:0.25 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0
                            options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                         animations:^{ [self apply]; } completion:nil];
    } else {
        [_thumb.layer removeAllAnimations];
        [_track.layer removeAllAnimations];
        [self apply];
    }
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _track.frame = CGRectMake(CGRectGetMidX(self.bounds)-26, CGRectGetMidY(self.bounds)-16, 52, 32);
    _sheen.frame = _track.bounds;
    [self apply];
}
- (void)tapped {
    if (!self.enabled) return;
    [self setOn:!_on animated:YES];
    Haptic();
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}
@end

#pragma mark - кнопка

@implementation M3Button {
    M3ButtonStyle _style;
    BOOL _hasSymbol;
    NSLayoutConstraint *_settingsHeight;
    CGFloat _settingsWidth;
    UITraitCollection *_settingsTraits;
}
+ (instancetype)button:(NSString *)title style:(M3ButtonStyle)style symbol:(NSString *)symbol {
    M3Button *b = [M3Button buttonWithType:UIButtonTypeCustom];
    b->_style = style;
    UIColor *bg = UIColor.clearColor, *fg = M3(@"primary");
    switch (style) {
        case M3ButtonFilled: bg = M3(@"primary"); fg = M3(@"onPrimary"); break;
        case M3ButtonTonal: bg = M3(@"secondaryContainer"); fg = M3(@"onSecondaryContainer"); break;
        case M3ButtonOutlined: b.layer.borderWidth = 1; b.layer.borderColor = M3(@"outline").CGColor; break;
        case M3ButtonText: break;
    }
    b.backgroundColor = bg;
    b.layer.cornerRadius = 20; b.clipsToBounds = YES;
    b.titleLabel.font = M3Font(@"labelLarge");
    b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:fg forState:UIControlStateNormal];
    b.tintColor = fg;
    if (symbol.length) {
        UIImageSymbolConfiguration *cfg = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightMedium];
        [b setImage:[UIImage systemImageNamed:symbol withConfiguration:cfg] forState:UIControlStateNormal];
        b.imageEdgeInsets = UIEdgeInsetsMake(0, -4, 0, 4);
        b.titleEdgeInsets = UIEdgeInsetsMake(0, 4, 0, -4);
        b->_hasSymbol = YES;
    }
    return b;
}
- (CGFloat)settingsNaturalWidthForTraits:(UITraitCollection *)traits {
    UIFont *f=M3SettingsFont(@"labelLarge",traits);
    CGFloat imageWidth=_hasSymbol?self.currentImage.size.width+8:0;
    return ceil([self.currentTitle sizeWithAttributes:@{NSFontAttributeName:f}].width)+24+imageWidth;
}
- (void)fitSettingsWidth:(CGFloat)width traits:(UITraitCollection *)traits {
    width=MAX(1,width);
    if (_settingsHeight && [_settingsTraits isEqual:traits] && fabs(_settingsWidth-width)<.1) return;
    _settingsWidth=width; _settingsTraits=traits;
    self.titleLabel.font=M3SettingsFont(@"labelLarge",traits);
    self.titleLabel.numberOfLines=0;
    self.titleLabel.lineBreakMode=NSLineBreakByWordWrapping;
    self.titleLabel.textAlignment=self.contentHorizontalAlignment==UIControlContentHorizontalAlignmentLeft?NSTextAlignmentLeft:NSTextAlignmentCenter;
    CGFloat imageWidth=_hasSymbol?self.currentImage.size.width+8:0;
    CGFloat titleWidth=MAX(1,width-24-imageWidth);
    CGSize fit=[self.titleLabel sizeThatFits:CGSizeMake(titleWidth,CGFLOAT_MAX)];
    CGFloat height=MAX(44,ceil(MAX(fit.height,self.currentImage.size.height))+18);
    if (!_settingsHeight) { _settingsHeight=[self.heightAnchor constraintEqualToConstant:height]; _settingsHeight.active=YES; }
    else _settingsHeight.constant=height;
    [self invalidateIntrinsicContentSize]; [self setNeedsLayout];
}
- (CGSize)intrinsicContentSize {
    if (_settingsHeight) return CGSizeMake(MIN(_settingsWidth,[self settingsNaturalWidthForTraits:_settingsTraits]),_settingsHeight.constant);
    CGSize s = [super intrinsicContentSize];
    return CGSizeMake(s.width + 40 + (_hasSymbol ? 8 : 0), 40);
}
- (void)layoutSubviews {
    [super layoutSubviews];
    if (!_settingsHeight) return;
    CGFloat width=self.bounds.size.width,height=self.bounds.size.height;
    CGFloat imageWidth=_hasSymbol?self.currentImage.size.width:0;
    CGFloat gap=_hasSymbol?8:0;
    CGFloat available=MAX(1,width-24-imageWidth-gap);
    CGSize fit=[self.titleLabel sizeThatFits:CGSizeMake(available,CGFLOAT_MAX)];
    CGFloat tw=MIN(available,ceil(fit.width));
    CGFloat x=self.contentHorizontalAlignment==UIControlContentHorizontalAlignmentLeft?12:MAX(12,(width-imageWidth-gap-tw)/2);
    if (_hasSymbol) self.imageView.frame=CGRectMake(x,(height-self.currentImage.size.height)/2,imageWidth,self.currentImage.size.height);
    self.titleLabel.frame=CGRectMake(x+imageWidth+gap,(height-fit.height)/2,tw,fit.height);
}
- (void)setHighlighted:(BOOL)h {
    [super setHighlighted:h];
    if (UIAccessibilityIsReduceMotionEnabled()) {
        self.transform = CGAffineTransformIdentity;
        self.alpha = 1;
        return;
    }
    // Size-aware press/release from liquid-glass, driven by UIKit's spring.
    YMCGlassMotion m = YMCGlassMotionForSize(self.bounds.size.width, self.bounds.size.height);
    [UIView animateWithDuration:h ? m.pressDuration : m.releaseDuration delay:0
         usingSpringWithDamping:h ? m.pressDamping : m.releaseDamping initialSpringVelocity:0
         options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.transform = h ? CGAffineTransformMakeScale(m.scale, m.scale) : CGAffineTransformIdentity;
    } completion:nil];
}
- (void)traitCollectionDidChange:(UITraitCollection *)prev {
    [super traitCollectionDidChange:prev];
    if (_style == M3ButtonOutlined) self.layer.borderColor = M3(@"outline").CGColor;
}
@end

void M3FitSettingsPair(UIStackView *pair, CGFloat width, UITraitCollection *traits) {
    NSArray *items=pair.arrangedSubviews;
    if (items.count!=2 || ![items[0] isKindOfClass:M3Button.class] || ![items[1] isKindOfClass:M3Button.class]) return;
    CGFloat half=MAX(1,(width-pair.spacing)/2);
    BOOL vertical=UIContentSizeCategoryIsAccessibilityCategory(traits.preferredContentSizeCategory);
    for(M3Button *b in items) if([b settingsNaturalWidthForTraits:traits]>half) vertical=YES;
    pair.axis=vertical?UILayoutConstraintAxisVertical:UILayoutConstraintAxisHorizontal;
    // In a vertical pair, independently measured button heights may differ.
    pair.distribution=vertical?UIStackViewDistributionFill:UIStackViewDistributionFillEqually;
    for(M3Button *b in items) [b fitSettingsWidth:vertical?width:half traits:traits];
}
void M3FitSettingsSwitchRow(UIStackView *row, BOOL vertical) {
    UIView *text=row.arrangedSubviews.firstObject;
    if (!text || row.arrangedSubviews.count!=2) return;
    NSString *key=@"ymc.settings.switch.textWidth";
    NSLayoutConstraint *textWidth=nil;
    for(NSLayoutConstraint *c in row.constraints) if([c.identifier isEqualToString:key]) {textWidth=c;break;}
    if(vertical) {
        row.axis=UILayoutConstraintAxisVertical;
        row.alignment=UIStackViewAlignmentLeading;
        if(!textWidth) {textWidth=[text.widthAnchor constraintEqualToAnchor:row.layoutMarginsGuide.widthAnchor];textWidth.identifier=key;textWidth.active=YES;}
    } else {
        textWidth.active=NO;
        row.axis=UILayoutConstraintAxisHorizontal;
        row.alignment=UIStackViewAlignmentCenter;
    }
}

@implementation M3ImportStatusView
- (instancetype)initWithFrame:(CGRect)frame {
    if((self=[super initWithFrame:frame])){
        self.axis=UILayoutConstraintAxisHorizontal;self.spacing=10;self.alignment=UIStackViewAlignmentTop;
        _spinner=[[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.color=M3(@"primary");_spinner.hidesWhenStopped=YES;_spinner.isAccessibilityElement=NO;
        _messageLabel=M3SettingsLabel(@"bodyMedium",@"onSurfaceVariant",@"");
        [_spinner setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [self addArrangedSubview:_spinner];[self addArrangedSubview:_messageLabel];
        self.hidden=YES;
    }return self;
}
@end
void M3ApplyImportPresentation(M3Button *button, M3ImportStatusView *status,
                               YMCImportPresentation state, NSString *message) {
    if(!button||!status)return;
    BOOL busy=YMCImportBusy(state);
    button.enabled=!busy;button.alpha=busy?.55:1;
    BOOL visible=state.phase!=YMCImportIdle;
    status.hidden=!visible;
    NSString *text=message?:@"";
    if(state.phase==YMCImportChoosing)text=@"Выбор файла…";
    else if(state.phase==YMCImportReading)text=@"Импортирую базу… Проверяю файл и сохраняю записи.";
    if(![status.messageLabel.text isEqualToString:text])status.messageLabel.text=text;
    BOOL animate=state.phase==YMCImportReading&&!UIAccessibilityIsReduceMotionEnabled();
    if(animate){if(!status.spinner.isAnimating)[status.spinner startAnimating];}
    else if(status.spinner.isAnimating)[status.spinner stopAnimating];
}
