#import "YMCNativeQueueCandidate.h"
#import <assert.h>
#import <stdio.h>
#import <string.h>

// Numeric PCM silence, no protected music or network source.
static NSData *SilentWav(void) {
    unsigned char hdr[44]={0};
    memcpy(hdr,"RIFF",4);memcpy(hdr+8,"WAVEfmt ",8);memcpy(hdr+36,"data",4);
    uint32_t length=16000,chunk=length+36,fmt=16,rate=8000,bytes=16000;
    uint16_t pcm=1,channels=1,block=2,bits=16;
    memcpy(hdr+4,&chunk,4);memcpy(hdr+16,&fmt,4);memcpy(hdr+20,&pcm,2);
    memcpy(hdr+22,&channels,2);memcpy(hdr+24,&rate,4);memcpy(hdr+28,&bytes,4);
    memcpy(hdr+32,&block,2);memcpy(hdr+34,&bits,2);memcpy(hdr+40,&length,4);
    NSMutableData *data=[NSMutableData dataWithBytes:hdr length:sizeof(hdr)];[data increaseLengthBy:length];return data;
}
static AVPlayerItem *Item(NSURL *url){return [AVPlayerItem playerItemWithURL:url];}
int main(void) {
    @autoreleasepool {
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *temp=[[NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
        assert([fm createDirectoryAtURL:temp withIntermediateDirectories:YES attributes:nil error:nil]);
        NSURL *source=[temp URLByAppendingPathComponent:@"local-test.wav"];
        assert([SilentWav() writeToURL:source atomically:YES]);
        NSError *err=nil;
        YMCLocalMediaStore *store=[[YMCLocalMediaStore alloc] initWithDirectory:[temp URLByAppendingPathComponent:@"imported" isDirectory:YES] error:&err];
        assert(store);
        NSDictionary *first=[store importFile:source error:&err],*second=[store importFile:source error:&err];
        assert(first&&second);
        NSURL *a=[store fileURLForTrack:first],*b=[store fileURLForTrack:second];
        assert(a&&b&&YMCQueueURLIsImported(a,store)&&YMCQueueURLIsImported(b,store));
        assert(!YMCQueueURLIsImported(source,store)); // local does not imply authorized
        assert(!YMCQueueURLIsImported([NSURL URLWithString:@"https://example.invalid/track"],store)); // URL string only; never accessed
        // Only literal store URLs qualify, even if a different spelling normalizes
        // to the same file. Test the raw predicate without opening alias assets.
        NSRange slash=[a.absoluteString rangeOfString:@"/" options:NSBackwardsSearch];
        NSString *prefix=[a.absoluteString substringToIndex:slash.location];
        for(NSString *spelling in @[
            [NSString stringWithFormat:@"%@/../imported/%@",prefix,a.lastPathComponent],
            [NSString stringWithFormat:@"%@/%%2e/%@",prefix,a.lastPathComponent],
            [a.absoluteString stringByAppendingString:@"?source=alias"],
            [a.absoluteString stringByAppendingString:@"#alias"]
        ]){
            NSURL *alias=[NSURL URLWithString:spelling];
            assert(alias && ![alias.absoluteString isEqual:a.absoluteString] && !YMCQueueURLIsImported(alias,store));
        }
        NSURLComponents *remote=[NSURLComponents componentsWithURL:a resolvingAgainstBaseURL:NO];
        remote.host=@"example.invalid";assert(!YMCQueueURLIsImported(remote.URL,store));
        AVPlayerItem *ia=Item(a),*ib=Item(b);
        AVQueuePlayer *queue=[AVQueuePlayer queuePlayerWithItems:@[ia,ib]];
        NSArray *original=[queue.items copy];
        YMCNativeQueueCandidate *snapshot=[YMCNativeQueueCandidate snapshotQueue:queue store:store];
        if(!snapshot)fprintf(stderr,"could not capture imported queue\n");
        assert(snapshot&&[snapshot.outgoingURL isEqual:a]&&[snapshot.incomingURL isEqual:b]);
        assert([snapshot isCurrentForQueue:queue store:store]);
        assert([queue.items isEqualToArray:original]&&queue.currentItem==ia&&queue.rate==0); // untouched, never played
        AVQueuePlayer *unapproved=[AVQueuePlayer queuePlayerWithItems:@[Item(a),Item(source)]];
        assert(![YMCNativeQueueCandidate snapshotQueue:unapproved store:store]);
        AVQueuePlayer *duplicate=[AVQueuePlayer queuePlayerWithItems:@[Item(a),Item(a)]];
        assert(![YMCNativeQueueCandidate snapshotQueue:duplicate store:store]);
        [queue removeItem:ib]; // fixture simulates a user queue change; snapshot never mutates
        assert(![snapshot isCurrentForQueue:queue store:store]);
        AVQueuePlayer *queue2=[AVQueuePlayer queuePlayerWithItems:@[Item(a),Item(b)]];
        snapshot=[YMCNativeQueueCandidate snapshotQueue:queue2 store:store];
        assert(snapshot);
        assert([store removeTrack:second error:&err]);
        assert(![snapshot isCurrentForQueue:queue2 store:store]&&!YMCQueueURLIsImported(b,store));
        [queue removeAllItems];[queue2 removeAllItems];[unapproved removeAllItems];[duplicate removeAllItems];
        assert([fm removeItemAtURL:temp error:nil]);
        puts("PASS: real AVQueuePlayer read-only snapshot, explicit local import provenance, duplicate/unapproved rejection, queue change and removed file invalidation");
    }
}
