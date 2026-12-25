#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
// Experimental metadata only: no audio URLs, external account data or network requests.
@interface YMCLabState : NSObject
@property(nonatomic,readonly) NSArray<NSDictionary *> *playlists;
@property(nonatomic,readonly) NSDictionary<NSString *,NSDictionary *> *statistics;
@property(nonatomic,readonly) NSDictionary *appearance;
@property(nonatomic,readonly) NSArray<NSDictionary *> *presets;
@property(nonatomic,readonly) BOOL writable;
- (instancetype)initWithURL:(NSURL *)url;
+ (instancetype)defaultState;
- (BOOL)isFavorite:(NSString *)identifier;
- (BOOL)toggleFavorite:(NSString *)identifier;
- (nullable NSString *)createPlaylist:(NSString *)name;
- (nullable NSString *)createPlaylist:(NSString *)name trackIDs:(NSArray<NSString *> *)ids;
- (BOOL)deletePlaylist:(NSString *)identifier;
- (BOOL)addTrack:(NSString *)trackID toPlaylist:(NSString *)playlistID;
- (BOOL)removeTrack:(NSString *)trackID fromPlaylist:(NSString *)playlistID;
- (NSArray<NSString *> *)tracksInPlaylist:(NSString *)identifier;
- (BOOL)removeMetadataForTrack:(NSString *)identifier;
- (NSString *)lyricsForTrack:(NSString *)identifier;
- (BOOL)setLyrics:(NSString *)text forTrack:(NSString *)identifier;
- (BOOL)setAppearanceValue:(NSInteger)value forKey:(NSString *)key;
- (BOOL)saveAppearancePreset:(NSString *)name;
- (BOOL)applyAppearancePreset:(NSString *)identifier;
- (BOOL)deleteAppearancePreset:(NSString *)identifier;
- (void)recordPlay:(NSString *)identifier;
- (void)recordSeconds:(double)seconds forTrack:(NSString *)identifier;
- (BOOL)flush;
@end

// Clean-room playback queue: stable IDs, no dependence on filtered library rows.
@interface YMCLabQueue : NSObject
@property(nonatomic,readonly) NSArray<NSString *> *items;
@property(nonatomic,readonly,nullable) NSString *current;
- (void)resetWithIDs:(NSArray<NSString *> *)ids current:(nullable NSString *)identifier;
- (BOOL)select:(NSString *)identifier;
- (nullable NSString *)next;
- (nullable NSString *)previous;
- (void)append:(NSString *)identifier;
- (void)playNext:(NSString *)identifier;
- (void)remove:(NSString *)identifier;
- (void)retainIDs:(NSSet<NSString *> *)valid;
- (BOOL)moveFrom:(NSUInteger)from to:(NSUInteger)to;
- (void)shuffleUpcoming;
- (void)clearUpcoming;
@end

// M3U metadata only. Resolve local filenames to already imported IDs; never opens referenced paths or URLs.
@interface YMCLabPlaylist : NSObject
+ (NSDictionary *)matchM3U:(NSString *)text tracks:(NSArray<NSDictionary *> *)tracks; // ids, unmatched, remote
+ (NSString *)exportM3U:(NSArray<NSDictionary *> *)tracks;
@end

// User-provided LRC only. No generated/fetched timestamps or song content.
@interface YMCLabLyrics : NSObject
@property(nonatomic,readonly) NSString *plainText;
@property(nonatomic,readonly) NSArray<NSDictionary *> *lines; // @{time: seconds, text: NSString}
- (instancetype)initWithText:(NSString *)text;
- (NSInteger)lineAtTime:(double)seconds; // -1 before first timestamp or when unsynced
@end
NS_ASSUME_NONNULL_END
