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
typedef NS_ENUM(NSInteger, YMCPlayerRepeat) {
    YMCPlayerRepeatOff, YMCPlayerRepeatAll, YMCPlayerRepeatOne
};
@interface YMCPlayerState : NSObject <NSCopying>
@property(nonatomic,copy) NSString *itemID, *title, *artist;
@property(nonatomic,strong,nullable) UIImage *artwork;
@property(nonatomic,copy,nullable) NSString *lyrics;
// Optional character range of a genuinely active lyric from the host, or NSMakeRange(NSNotFound,0).
// No highlight is invented for plain text.
@property(nonatomic) NSRange activeLyricsRange;
@property(nonatomic) BOOL playing, lyricsVisible, shuffle, seekable;
@property(nonatomic) BOOL favorite, volumeAvailable;
@property(nonatomic) float volume; // Actual host-provided normalized volume, never global or inferred.
@property(nonatomic,copy,nullable) NSString *outputDisplayName;
@property(nonatomic) YMCPlayerRepeat repeat;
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
// Supply scaled host fonts when available. Nil uses native SF Pro.
- (nullable UIFont *)playerView:(YMCPlayerView *)view fontForStyle:(UIFontTextStyle)style;
@end
@interface YMCPlayerView : UIView
@property(nonatomic,weak,nullable) id<YMCPlayerDelegate> delegate;
// Feed a fresh state on changes, including when a requested action completes.
// UI-thread API. Deliberately does not optimistically toggle playback or mode.
- (void)render:(YMCPlayerState *)state animated:(BOOL)animated;
@end
NS_ASSUME_NONNULL_END
