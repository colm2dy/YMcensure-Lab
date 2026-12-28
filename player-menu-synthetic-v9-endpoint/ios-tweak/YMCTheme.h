// Material 3 (тёмная схема) для интерфейса мода: цвета, типографика, формы, компоненты.
#import <UIKit/UIKit.h>
#import "YMCImportPresentation.h"

UIColor *M3(NSString *role);          // surface, surfaceContainerHigh, primary, onPrimary, ...
UIFont *M3Font(NSString *style);      // titleLarge, bodyMedium, labelLarge, ...
// Opt-in Dynamic Type for the settings sheet; fixed host/capsule controls remain unchanged.
UIFont *M3SettingsFont(NSString *style, UITraitCollection *traits);
UILabel *M3SettingsLabel(NSString *style, NSString *color, NSString *text);
void M3Elevate(UIView *v, NSInteger level);   // тень уровня 1–5

// «Жидкое стекло»: блюр, следующий системной теме, с лёгким бликом сверху и тонкой световой обводкой.
UIVisualEffectView *M3GlassPanel(CGFloat cornerRadius);
UIVisualEffectView *M3GlassSheet(CGFloat cornerRadius); // regular native glass from iOS 26, one lens for the sheet
UIVisualEffectView *M3GlassGroup(CGFloat cornerRadius); // passive content fill, no stacked glass lens
UIVisualEffectView *M3GlassCapsule(void);     // радиус = половине высоты на любом размере — настоящая капсула
CGFloat M3ClampPanelTransparency(CGFloat value);
CGFloat M3InterpolatePanelTransparency(CGFloat value,CGFloat dense,CGFloat balanced,CGFloat transparent);
void M3GlassSetPanelTransparency(UIVisualEffectView *glass,CGFloat value); // continuous content tint only
void M3GlassTint(UIVisualEffectView *glass, UIColor *color, CGFloat alpha);   // цветная подсветка поверх стекла; alpha 0 — убрать

typedef NS_ENUM(NSInteger, M3ChipStyle) { M3ChipFilter, M3ChipFilterSelected, M3ChipGood, M3ChipNeutral, M3ChipError, M3ChipBadge };

@interface M3Chip : UIView
@property (nonatomic, copy) NSString *text;
@property (nonatomic) BOOL noCheck;   // без галочки у выбранного
@property (nonatomic) M3ChipStyle style;
+ (instancetype)chip:(NSString *)text style:(M3ChipStyle)style;
- (void)fitSettingsWidth:(CGFloat)width traits:(UITraitCollection *)traits;
@end

@interface M3Switch : UIControl
@property (nonatomic) BOOL on;
- (void)setOn:(BOOL)on animated:(BOOL)animated;
- (void)toggleFromLabel;
@end

typedef NS_ENUM(NSInteger, M3ButtonStyle) { M3ButtonFilled, M3ButtonTonal, M3ButtonOutlined, M3ButtonText };

@interface M3Button : UIButton
+ (instancetype)button:(NSString *)title style:(M3ButtonStyle)style symbol:(NSString *)symbol;
- (CGFloat)settingsNaturalWidthForTraits:(UITraitCollection *)traits;
- (void)fitSettingsWidth:(CGFloat)width traits:(UITraitCollection *)traits;
@end

void M3FitSettingsPair(UIStackView *pair, CGFloat width, UITraitCollection *traits);
void M3FitSettingsSwitchRow(UIStackView *row, BOOL vertical);

// Inline status for authorized local JSON import; no progress percentage is invented.
@interface M3ImportStatusView : UIStackView
@property(nonatomic,readonly) UILabel *messageLabel;
@property(nonatomic,readonly) UIActivityIndicatorView *spinner;
@end
void M3ApplyImportPresentation(M3Button *button, M3ImportStatusView *status,
                               YMCImportPresentation state, NSString *message);
#ifdef YMC_GLASS_TESTING
void M3GlassTestSetReduceTransparency(UIVisualEffectView *glass, BOOL reduced);
UIColor *M3GlassTestContentTint(UIVisualEffectView *glass);
#endif
