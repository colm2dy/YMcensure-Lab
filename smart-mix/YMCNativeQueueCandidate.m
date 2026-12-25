#import "YMCNativeQueueCandidate.h"

static NSString *YMCPath(NSURL *url) {
    if(!url.isFileURL||url.host.length||url.user.length||url.password.length||url.port||
       url.query!=nil||url.fragment!=nil||!url.path.length||![url.path hasPrefix:@"/"])return nil;
    // Do not resolve or standardize an AVPlayerItem URL into an authorized one.
    NSArray *components=[url.path componentsSeparatedByString:@"/"];
    if([components containsObject:@"."]||[components containsObject:@".."])return nil;
    return url.path;
}
static NSDictionary *YMCImportedIdentityAndURL(NSURL *url,YMCLocalMediaStore *store, NSURL **authorizedURL) {
    NSString *path=YMCPath(url);
    if(!path||!store)return nil;
    // Match the exact UUID-named file in the user's import store; other file
    // URLs, including arbitrary app-cache files, are intentionally ineligible.
    for(NSDictionary *record in store.tracks){
        if(![record[@"file"] isEqual:path.lastPathComponent])continue;
        NSURL *allowed=[store fileURLForTrack:record];
        if(!allowed||![YMCPath(allowed) isEqual:path]||
           ![url.absoluteString isEqualToString:allowed.absoluteString])return nil;
        id identity=nil;NSNumber *size=nil;NSDate *modified=nil;
        if(![allowed getResourceValue:&identity forKey:NSURLFileResourceIdentifierKey error:nil]||
           ![allowed getResourceValue:&size forKey:NSURLFileSizeKey error:nil]||
           ![allowed getResourceValue:&modified forKey:NSURLContentModificationDateKey error:nil]||
           !identity||!size.unsignedLongLongValue||!modified)return nil;
        if(authorizedURL)*authorizedURL=allowed;
        return @{@"path":path,@"fileID":identity,@"size":size,@"modified":modified,@"record":record[@"id"]};
    }
    return nil;
}
static NSDictionary *YMCImportedIdentity(NSURL *url,YMCLocalMediaStore *store) {
    return YMCImportedIdentityAndURL(url,store,NULL);
}
BOOL YMCQueueURLIsImported(NSURL *url,YMCLocalMediaStore *store) {
    return YMCImportedIdentity(url,store)!=nil;
}
static NSURL *YMCCandidateURL(AVPlayerItem *item) {
    AVAsset *asset=item.asset;
    // Do not request metadata/protection/duration on unapproved service assets.
    return [asset isKindOfClass:AVURLAsset.class]?((AVURLAsset *)asset).URL:nil;
}
@interface YMCNativeQueueCandidate ()
@property(nonatomic,readwrite,strong) NSURL *outgoingURL;
@property(nonatomic,readwrite,strong) NSURL *incomingURL;
@property(nonatomic,weak) AVQueuePlayer *queue;
@property(nonatomic,strong) NSArray<AVPlayerItem *> *items;
@property(nonatomic,strong) NSDictionary *outgoingIdentity;
@property(nonatomic,strong) NSDictionary *incomingIdentity;
@end
@implementation YMCNativeQueueCandidate
+ (instancetype)snapshotQueue:(AVQueuePlayer *)queue store:(YMCLocalMediaStore *)store {
    // All item identity checks/cancellation callbacks must be serialized by the caller.
    if(!NSThread.isMainThread||!queue||!store)return nil;
    NSArray<AVPlayerItem *> *items=queue.items;
    if(items.count<2||items.count>256||queue.currentItem!=items[0])return nil;
    NSURL *out=YMCCandidateURL(items[0]),*in=YMCCandidateURL(items[1]);
    NSURL *localOut=nil,*localIn=nil;
    NSDictionary *a=YMCImportedIdentityAndURL(out,store,&localOut),*b=YMCImportedIdentityAndURL(in,store,&localIn);
    if(!a||!b||[a[@"record"] isEqual:b[@"record"]]||[a[@"fileID"] isEqual:b[@"fileID"]])return nil;
    YMCNativeQueueCandidate *candidate=[self new];candidate.queue=queue;
    candidate.items=[items copy];
    candidate.outgoingURL=localOut;candidate.incomingURL=localIn;
    candidate.outgoingIdentity=a;candidate.incomingIdentity=b;
    return candidate;
}
- (BOOL)filesStillMatchStore:(YMCLocalMediaStore *)store {
    return [YMCImportedIdentity(self.outgoingURL,store) isEqual:self.outgoingIdentity] &&
           [YMCImportedIdentity(self.incomingURL,store) isEqual:self.incomingIdentity];
}
- (BOOL)isCurrentForQueue:(AVQueuePlayer *)queue store:(YMCLocalMediaStore *)store {
    if(!NSThread.isMainThread||!queue||self.queue!=queue||queue.currentItem!=self.items.firstObject)return NO;
    NSArray<AVPlayerItem *> *items=queue.items;
    if(items.count!=self.items.count)return NO;
    for(NSUInteger i=0;i<items.count;i++)if(items[i]!=self.items[i])return NO;
    return [YMCImportedIdentity(YMCCandidateURL(items[0]),store) isEqual:self.outgoingIdentity]&&
           [YMCImportedIdentity(YMCCandidateURL(items[1]),store) isEqual:self.incomingIdentity];
}
@end
