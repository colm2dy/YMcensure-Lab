#import "../YMCLabState.h"
#import <assert.h>
#import <stdio.h>
int main(void) {
    @autoreleasepool {
        NSString *a=NSUUID.UUID.UUIDString,*b=NSUUID.UUID.UUIDString,*c=NSUUID.UUID.UUIDString,*d=NSUUID.UUID.UUIDString;
        YMCLabQueue *q=[YMCLabQueue new];
        [q resetWithIDs:@[a,b,c,a] current:b];
        assert(q.items.count==3 && [q.next isEqual:c] && [q.previous isEqual:a]);
        [q playNext:d]; assert([q.next isEqual:d] && q.items.count==4);
        assert([q select:d]); assert([q.previous isEqual:b]); assert([q moveFrom:3 to:0]); assert([q.current isEqual:d]);
        [q retainIDs:[NSSet setWithArray:@[b,d]]]; assert(q.items.count==2);
        [q clearUpcoming]; assert([q.current isEqual:d] && q.next==nil);
        [q resetWithIDs:@[a,b,c,d] current:a]; [q shuffleUpcoming];
        assert([q.items.firstObject isEqual:a]); assert([NSSet setWithArray:q.items].count==4);
        [q resetWithIDs:@[] current:nil]; assert(q.next==nil && q.previous==nil);
        YMCLabLyrics *l=[[YMCLabLyrics alloc] initWithText:@"[ti:Test]\n[offset:100]\n[00:02.30][00:04.5] synthetic one\n[00:06] synthetic two"];
        assert(l.lines.count==3 && [l lineAtTime:2.39]==-1 && [l lineAtTime:2.41]==0 && [l lineAtTime:4.7]==1 && [l lineAtTime:20]==2);
        assert([l.plainText containsString:@"synthetic one"]);
        YMCLabLyrics *plain=[[YMCLabLyrics alloc] initWithText:@"plain synthetic example"];
        assert(plain.lines.count==0 && [plain lineAtTime:12]==-1 && [plain.plainText isEqual:@"plain synthetic example"]);
        YMCLabLyrics *invalid=[[YMCLabLyrics alloc] initWithText:@"[00:99] invalid time"];
        assert(invalid.lines.count==0);
        NSArray *tracks=@[@{@"id":a,@"title":@"One",@"artist":@"Test",@"original":@"a.mp3",@"duration":@5},
                          @{@"id":b,@"title":@"Two",@"artist":@"Test",@"original":@"b.flac",@"duration":@6},
                          @{@"id":c,@"title":@"Duplicate",@"artist":@"Test",@"original":@"b.flac",@"duration":@7}];
        NSDictionary *matched=[YMCLabPlaylist matchM3U:@"#EXTM3U\n./a.mp3\nfolder/b.flac\nhttps://example.com/song.mp3\nmissing.wav" tracks:tracks];
        assert([matched[@"ids"] count]==1 && [matched[@"ids"][0] isEqual:a]);
        assert([matched[@"unmatched"] intValue]==2 && [matched[@"remote"] intValue]==1);
        NSString *m3u=[YMCLabPlaylist exportM3U:@[tracks.firstObject]];
        assert([m3u containsString:@"#EXTM3U"]&&[m3u containsString:@"./a.mp3"]&&![m3u containsString:@"http"]);
        NSDictionary *roundTrip=[YMCLabPlaylist matchM3U:m3u tracks:tracks];
        assert([roundTrip[@"ids"][0] isEqual:a]);
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *temp=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
        assert([fm createDirectoryAtURL:temp withIntermediateDirectories:YES attributes:nil error:nil]);
        NSURL *url=[temp URLByAppendingPathComponent:@"state.json"];
        YMCLabState *state=[[YMCLabState alloc] initWithURL:url]; assert(state.writable);
        assert([state toggleFavorite:a] && [state isFavorite:a]); assert([state toggleFavorite:a] && ![state isFavorite:a]);
        NSString *p=[state createPlaylist:@"Demo"]; assert(p);
        assert([state addTrack:a toPlaylist:p]); assert([state addTrack:a toPlaylist:p]); assert([state tracksInPlaylist:p].count==1);
        assert([state setLyrics:@"synthetic" forTrack:a]);
        assert([state setAppearanceValue:3 forKey:@"background"]); assert(![state setAppearanceValue:4 forKey:@"background"]);
        assert([state saveAppearancePreset:@"Dark"]);NSString *preset=state.presets.firstObject[@"id"];
        assert([state setAppearanceValue:0 forKey:@"background"]);assert([state setAppearanceValue:4 forKey:@"crossfade"]);
        assert([state applyAppearancePreset:preset]);assert([state.appearance[@"background"] intValue]==3&&[state.appearance[@"crossfade"] intValue]==4);
        [state recordPlay:a]; [state recordSeconds:0.5 forTrack:a]; [state recordSeconds:2.5 forTrack:a]; [state recordSeconds:99 forTrack:a];assert([state flush]);
        YMCLabState *reload=[[YMCLabState alloc] initWithURL:url];
        assert([reload tracksInPlaylist:p].count==1 && [[reload lyricsForTrack:a] isEqual:@"synthetic"]);
        assert([reload.statistics[a][@"seconds"] doubleValue]==3.0 && [reload.statistics[a][@"plays"] intValue]==1);
        assert([reload.appearance[@"background"] intValue]==3&&[reload.appearance[@"crossfade"] intValue]==4);
        assert(reload.presets.count==1&&[reload deleteAppearancePreset:preset]);
        assert([reload removeMetadataForTrack:a]);assert([reload tracksInPlaylist:p].count==0 && [reload lyricsForTrack:a].length==0);
        assert([@"damaged" writeToURL:url atomically:YES encoding:NSUTF8StringEncoding error:nil]);
        YMCLabState *bad=[[YMCLabState alloc] initWithURL:url]; assert(!bad.writable && ![bad toggleFavorite:a]);
        assert([[NSString stringWithContentsOfURL:url encoding:NSUTF8StringEncoding error:nil] isEqual:@"damaged"]);
        assert([fm removeItemAtURL:temp error:nil]);
        puts("Lab state: queue, LRC, appearance, playlists, favorites and listening stats OK");
    }
}
