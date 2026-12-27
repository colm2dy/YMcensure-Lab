#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
// Source component for explicit embedding by a cooperating, authorized host.
// No audio engine, background session, overlay window or runtime discovery.
typedef NS_ENUM(NSInteger, YMCPlayerAction) {
    YMCPlayerActionCollapse, YMCPlayerActionQueue, YMCPlayerActionPrevious,
    YMCPlayerActionPlayPause, YMCPlayerActionNext, YMCPlayerActionRepeat,
    YMCPlayerActionLyrics, YMCPlayerActionYMC, YMCPlayerActionShuffle,
    // Optional real host actions; new values append to the stable original nine.
    YMCPlayerActionFavorite, YMCPlayerActionMore, YMCPlayerActionOutput
};
typedef NS_ENUM(NSInteger, YMCPlayerChromeStyle) {
    YMCPlayerChromeStyleArtwork=0, // default, cover-derived matte field
    YMCPlayerChromeStyleOLED=1     // true black field, unchanged color cover
};
typedef NS_ENUM(NSInteger, YMCPlayerRepeat) {
    YMCPlayerRepeatOff, YMCPlayerRepeatAll, YMCPlayerRepeatOne
};
@interface YMCPlayerState : NSObject <NSCopying>
// itemID identifies a particular playback occurrence, not merely a catalogue ID;
// use a new occurrence ID on repeats/replays if native content needs rebinding.
@property(nonatomic,copy) NSString *itemID, *title, *artist;
@property(nonatomic,strong,nullable) UIImage *artwork;
// Kept for source compatibility; V4 never renders/copies lyric text into its own view.
// The mounted host lyrics content owns these data and its timing.
@property(nonatomic,copy,nullable) NSString *lyrics;
// Kept for source compatibility; ignored by the V4 chrome.
@property(nonatomic) NSRange activeLyricsRange;
@property(nonatomic) BOOL playing, lyricsVisible, shuffle, seekable;
@property(nonatomic) BOOL favorite, volumeAvailable;
@property(nonatomic) float volume; // Actual host-provided normalized volume, never global or inferred.
@property(nonatomic,copy,nullable) NSString *outputDisplayName;
@property(nonatomic) YMCPlayerRepeat repeat;
// Host-owned preference. Persist in the cooperating host settings, not this UIView.
@property(nonatomic) YMCPlayerChromeStyle chromeStyle;
@property(nonatomic) NSTimeInterval duration, elapsed;
// Capabilities are supplied by the host rather than inferred from screen content.
@property(nonatomic,copy) NSIndexSet *availableActions;
@end

@class YMCPlayerView;
@protocol YMCPlayerDelegate <NSObject>
- (void)playerView:(YMCPlayerView *)view requestAction:(YMCPlayerAction)action forItemID:(NSString *)itemID;
- (void)playerView:(YMCPlayerView *)view requestSeek:(NSTimeInterval)seconds forItemID:(NSString *)itemID;
@optional
// Volume is shown only when the host declares availability and implements this callback.
- (void)playerView:(YMCPlayerView *)view requestVolume:(float)value forItemID:(NSString *)itemID;
// Supply scaled host fonts for chrome labels only. The mounted lyrics content is untouched.
// Nil uses native SF Pro for chrome.
- (nullable UIFont *)playerView:(YMCPlayerView *)view fontForStyle:(UIFontTextStyle)style;
@end
@interface YMCPlayerView : UIView
@property(nonatomic,weak,nullable) id<YMCPlayerDelegate> delegate;
// Stable content-only slot. The cooperating host mounts one detached root UIView,
// or the root of a child UIViewController whose containment the host manages.
// This object never reparents, creates, styles, scrolls or synchronizes the child.
// Do not mount a complete player/lyrics screen that already owns header/transport.
@property(nonatomic,strong,readonly) UIView *hostLyricsContainer;
// After mounting and updating the root for the current host item, explicitly bind it.
// Rejects foreign, duplicate, stale and ownerless views. Main thread only.
// Capture this generation with the current delegate/item before async host loading.
// A stale callback (including the same owner returning after a handoff) is rejected.
@property(nonatomic,readonly) NSUInteger hostLyricsBindingGeneration;
- (BOOL)markHostLyricsContentReady:(UIView *)content forItemID:(NSString *)itemID owner:(id<YMCPlayerDelegate>)owner generation:(NSUInteger)generation;
// Invalidates visibility without removing the content or affecting child containment.
// Also invalidated on item/owner change. The host can reuse/rebind its same root.
- (BOOL)clearHostLyricsContentReadyForOwner:(id<YMCPlayerDelegate>)owner generation:(NSUInteger)generation;
// YES only while the host root/current item/current owner still match.
@property(nonatomic,readonly,getter=isHostLyricsContentReady) BOOL hostLyricsContentReady;
@property(nonatomic,readonly) YMCPlayerChromeStyle appliedChromeStyle;
// Feed a fresh state on changes, including when a requested action completes.
// UI-thread API. Deliberately does not optimistically toggle playback or mode.
- (void)render:(YMCPlayerState *)state animated:(BOOL)animated;
@end
NS_ASSUME_NONNULL_END
