#import "YMCLRCLIBProvider.h"
#import "YMCLRCLIBFormat.h"

static const NSUInteger Limit=300*1024;
static NSCache *Cache;
static dispatch_semaphore_t Slot;
static NSObject *Gate;
static NSTimeInterval WaitUntil;
static NSTimeInterval LastRequest;
static NSString *InFlightKey;
#ifdef YMC_LRCLIB_TESTING
static NSData *(^TestTransport)(NSURL *);
void YMCLRCLIBTestUseTransport(NSData *(^transport)(NSURL *)){TestTransport=[transport copy];}
#endif
static void Init(void){static dispatch_once_t once;dispatch_once(&once,^{Cache=[NSCache new];Cache.countLimit=48;Gate=[NSObject new];Slot=dispatch_semaphore_create(1);});}
static NSString *Key(NSString *t,NSString *a,NSString *b,NSInteger d){
    if(!YMCLRCLIBSearchURL(t,a,b,d))return nil;
    // Array identity is unambiguous even when metadata contains punctuation.
    NSArray *key=@[YMCLRCLIBCleanTitle(t),LyricsMetadataNorm(a),LyricsMetadataNorm(b)?:@"",@(d)];
    NSData *encoded=[NSJSONSerialization dataWithJSONObject:key options:0 error:NULL];
    return encoded?[[NSString alloc]initWithData:encoded encoding:NSUTF8StringEncoding]:nil;
}
void YMCLRCLIBClear(void){Init();[Cache removeAllObjects];}
static NSDictionary *Hit(NSString *k){
    if(!k.length)return nil;Init();
    NSDictionary *hit=[Cache objectForKey:k];
    return [hit[@"until"] doubleValue]>NSProcessInfo.processInfo.systemUptime?hit:nil;
}
NSDictionary *YMCLRCLIBCached(NSString *title,NSString *artist,NSString *album,NSInteger durationMs){
    if(!YMCLRCLIBEnabled())return nil;
    id entry=Hit(Key(title,artist,album,durationMs))[@"entry"];
    return [entry isKindOfClass:NSDictionary.class]?entry:nil;
}

@interface YMCLRCLIBTransfer:NSObject<NSURLSessionDataDelegate>
@property(nonatomic,strong) NSMutableData *bytes;
@property(nonatomic,strong) dispatch_semaphore_t done;
@property(nonatomic) NSInteger status;
@property(nonatomic) double retry;
@property(nonatomic) BOOL complete,valid;
@end
@implementation YMCLRCLIBTransfer
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    (void)session;(void)task;(void)response;(void)request;completionHandler(nil); // no metadata forwarded elsewhere
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    (void)session;(void)task;
    if(![response isKindOfClass:NSHTTPURLResponse.class]){completionHandler(NSURLSessionResponseCancel);return;}
    NSHTTPURLResponse *http=(NSHTTPURLResponse *)response;self.status=http.statusCode;
    if(self.status==429){
        NSString *delay=[http valueForHTTPHeaderField:@"Retry-After"];
        double seconds=[delay doubleValue];
        if(!(seconds>0)){
            NSDateFormatter *fmt=[NSDateFormatter new];fmt.locale=[[NSLocale alloc]initWithLocaleIdentifier:@"en_US_POSIX"];
            fmt.dateFormat=@"EEE, dd MMM yyyy HH:mm:ss zzz";fmt.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];
            seconds=[[fmt dateFromString:delay?:@""] timeIntervalSinceNow];
        }
        self.retry=isfinite(seconds)&&seconds>0?seconds:60;
    }
    self.valid=self.status==200&&[response.URL.scheme.lowercaseString isEqual:@"https"]&&
        [response.URL.host.lowercaseString isEqual:@"lrclib.net"]&&
        [response.MIMEType.lowercaseString isEqual:@"application/json"]&&
        (response.expectedContentLength<0||response.expectedContentLength<=(int64_t)Limit);
    completionHandler(self.valid?NSURLSessionResponseAllow:NSURLSessionResponseCancel);
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    (void)session;
    if(!self.valid||data.length>Limit-self.bytes.length){self.valid=NO;[task cancel];return;}
    [self.bytes appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    (void)session;(void)task;self.complete=!error&&self.valid;dispatch_semaphore_signal(self.done);
}
@end

static BOOL StillCurrent(BOOL (^check)(void)){return YMCLRCLIBEnabled()&&(!check||check());}
static NSData *Fetch(NSURL *url,BOOL (^check)(void)){
    if(!url||!StillCurrent(check))return nil;
#ifdef YMC_LRCLIB_TESTING
    if(TestTransport)return TestTransport(url);
#endif
    Init();NSTimeInterval now=NSProcessInfo.processInfo.systemUptime;
    @synchronized(Gate){
        if(now<WaitUntil)return nil;
        double spacing=.75-(now-LastRequest);
        if(spacing>0)[NSThread sleepForTimeInterval:spacing];
        if(!StillCurrent(check))return nil;
        LastRequest=NSProcessInfo.processInfo.systemUptime;
    }
    NSMutableURLRequest *req=[NSMutableURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:5];
    [req setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [req setValue:@"YMcensure iOS (https://github.com/colm2dy/YMcensure)" forHTTPHeaderField:@"User-Agent"];
    NSURLSessionConfiguration *cfg=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.protocolClasses=@[];cfg.HTTPCookieStorage=nil;cfg.HTTPShouldSetCookies=NO;cfg.URLCredentialStorage=nil;
    cfg.timeoutIntervalForRequest=5;cfg.timeoutIntervalForResource=8;cfg.URLCache=nil;
    YMCLRCLIBTransfer *d=[YMCLRCLIBTransfer new];d.bytes=[NSMutableData new];d.done=dispatch_semaphore_create(0);
    NSOperationQueue *queue=[NSOperationQueue new];queue.maxConcurrentOperationCount=1;
    NSURLSession *session=[NSURLSession sessionWithConfiguration:cfg delegate:d delegateQueue:queue];
    NSURLSessionDataTask *task=[session dataTaskWithRequest:req];[task resume];
    NSTimeInterval deadline=NSProcessInfo.processInfo.systemUptime+9;
    while(dispatch_semaphore_wait(d.done,dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC))!=0){
        if(!StillCurrent(check)||NSProcessInfo.processInfo.systemUptime>=deadline){[task cancel];[session invalidateAndCancel];return nil;}
    }
    [session finishTasksAndInvalidate];
    if(d.status==429){@synchronized(Gate){WaitUntil=NSProcessInfo.processInfo.systemUptime+d.retry;}return nil;}
    return d.complete&&StillCurrent(check)?[d.bytes copy]:nil;
}
NSDictionary *YMCLRCLIBLookup(NSString *title,NSString *artist,NSString *album,NSInteger durationMs){return YMCLRCLIBLookupIfCurrent(title,artist,album,durationMs,nil);}
NSDictionary *YMCLRCLIBLookupIfCurrent(NSString *title,NSString *artist,NSString *album,NSInteger durationMs,BOOL (^check)(void)){
    if(!StillCurrent(check))return nil;
    NSString *key=Key(title,artist,album,durationMs);
    if(!key)return nil;
    NSDictionary *cached=Hit(key);if(cached)return YMCLRCLIBCached(title,artist,album,durationMs);
    if(NSThread.isMainThread)return nil;
    Init();NSTimeInterval start=NSProcessInfo.processInfo.systemUptime,until=start+2;
    BOOL joined=NO;
    while(dispatch_semaphore_wait(Slot,dispatch_time(DISPATCH_TIME_NOW,150*NSEC_PER_MSEC))!=0){
        if(!StillCurrent(check))return nil;
        cached=Hit(key);if(cached)return YMCLRCLIBCached(title,artist,album,durationMs);
        // The lock screen and native lyric UI may request the same verified
        // metadata concurrently. Wait for that existing lookup rather than
        // reporting a false miss after the unrelated-track slot timeout.
        @synchronized(Gate){
            if(!joined&&[InFlightKey isEqual:key]){joined=YES;until=start+18;}
        }
        if(NSProcessInfo.processInfo.systemUptime>=until)return nil;
    }
    NSDictionary *entry=nil;
    @try{
        if(!StillCurrent(check))return nil;
        cached=Hit(key);if(cached)return YMCLRCLIBCached(title,artist,album,durationMs);
        @synchronized(Gate){InFlightKey=[key copy];}
        NSData *summary=Fetch(YMCLRCLIBSearchURL(title,artist,album,durationMs),check);
        id rows=summary?[NSJSONSerialization JSONObjectWithData:summary options:0 error:NULL]:nil;
        BOOL confirmed=[rows isKindOfClass:NSArray.class]&&[rows count]<=100;
        NSString *selected=YMCLRCLIBUniqueRecord(rows,title,artist,album,durationMs);
        if(selected.length&&StillCurrent(check)){
            NSData *data=Fetch(YMCLRCLIBRecordURL(selected),check);
            id raw=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:NULL]:nil;
            entry=YMCLRCLIBEntry(raw,selected,title,artist,album,durationMs);
            confirmed=entry!=nil; // transport/record errors must not poison future attempts
        }
        if(!StillCurrent(check))entry=nil;
        else if(confirmed)
            [Cache setObject:@{@"entry":entry?:NSNull.null,@"until":@(NSProcessInfo.processInfo.systemUptime+(entry?600:120))} forKey:key];
    }@finally{
        @synchronized(Gate){InFlightKey=nil;}
        dispatch_semaphore_signal(Slot);
    }
    return entry;
}
