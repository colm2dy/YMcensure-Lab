#import <Foundation/Foundation.h>
#import "YMCPlayerAppearancePolicy.h"

// Keep storage local to the app. Do not migrate unrelated panel/background
// settings. Non-strings and unknown/old strings mean artwork.
static NSString *const YMCAppearanceDefaultsKey=@"ymc_player_appearance";
static inline YMCPlayerAppearance YMCAppearanceRead(NSUserDefaults *defaults) {
    id raw=[defaults objectForKey:YMCAppearanceDefaultsKey];
    return [raw isKindOfClass:NSString.class] && [raw isEqualToString:@"oled"]
        ? YMCPlayerAppearanceOLED : YMCPlayerAppearanceArtwork;
}
static inline void YMCAppearanceWrite(NSUserDefaults *defaults,YMCPlayerAppearance mode) {
    [defaults setObject:[NSString stringWithUTF8String:YMCAppearanceEncode(mode)] forKey:YMCAppearanceDefaultsKey];
}

// Main thread only. The cooperating host owns and retains the adapter.
// Return YES only after the attached, actual player has applied the mode.
// Never register from a diagnostic, overlay or playback observation alone.
// Register after mounting; explicitly detach before that player disappears.
@protocol YMCPlayerAppearanceRenderer <NSObject>
- (BOOL)ymcApplyPlayerAppearance:(YMCPlayerAppearance)appearance;
@end

BOOL YMCRegisterPlayerAppearanceRenderer(id<YMCPlayerAppearanceRenderer> renderer);
void YMCUnregisterPlayerAppearanceRenderer(id<YMCPlayerAppearanceRenderer> renderer);
YMCPlayerAppearance YMCPreferredPlayerAppearance(void);
