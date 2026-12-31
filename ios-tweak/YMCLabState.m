#import "YMCLabState.h"
#import "YMCLabRules.h"
#import <stdlib.h>
#import <limits.h>
#import <math.h>

static BOOL LabID(id value) {
    return [value isKindOfClass:NSString.class] && [[NSUUID alloc] initWithUUIDString:value] != nil;
}
static NSString *LabTitle(id value) {
    if (![value isKindOfClass:NSString.class]) return @"";
    NSString *clean = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return clean.length <= 80 ? clean : [clean substringToIndex:80];
}
static NSArray<NSString *> *CleanIDs(id values) {
    if (![values isKindOfClass:NSArray.class]) return @[];
    NSMutableOrderedSet *set = [NSMutableOrderedSet orderedSet];
    for (id v in values) if (LabID(v)) [set addObject:v];
    return set.array;
}
static NSDictionary *DefaultAppearance(void) {
    return @{@"background":@0,@"cover":@0,@"alignment":@0,@"accent":@0,@"motion":@0,@"crossfade":@0};
}
static NSInteger AppearanceLimit(NSString *key) {
    if ([key isEqual:@"background"]) return 3;
    if ([key isEqual:@"cover"]) return 2;
    if ([key isEqual:@"alignment"]) return 1;
    if ([key isEqual:@"accent"] || [key isEqual:@"motion"]) return 1;
    if ([key isEqual:@"crossfade"]) return 6;
    return -1;
}

@interface YMCLabState ()
@property(nonatomic,strong) NSURL *url;
@property(nonatomic,strong) NSMutableDictionary *data;
@property(nonatomic,readwrite) BOOL writable;
@property(nonatomic) BOOL dirty;
@end

@implementation YMCLabState
+ (instancetype)defaultState {
    NSURL *base = [[NSFileManager defaultManager] URLForDirectory:NSApplicationSupportDirectory inDomain:NSUserDomainMask appropriateForURL:nil create:YES error:nil];
    if(!base)return [[self alloc] initWithURL:[NSURL URLWithString:@"about:blank"]];
    NSURL *folder = [base URLByAppendingPathComponent:@"YMCLocalAudio" isDirectory:YES];
    if(![[NSFileManager defaultManager] createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil])
        return [[self alloc] initWithURL:[NSURL URLWithString:@"about:blank"]];
    return [[self alloc] initWithURL:[folder URLByAppendingPathComponent:@"lab-state.json"]];
}
- (instancetype)initWithURL:(NSURL *)url {
    if (!(self = [super init])) return nil;
    _url = url;
    _data = [@{@"version":@1,@"playlists":@[],@"favorites":@[],@"lyrics":@{},@"appearance":DefaultAppearance(),@"presets":@[],@"stats":@{}} mutableCopy];
    _writable = url.isFileURL;
    if (!url.isFileURL) return self;
    if (![[NSFileManager defaultManager] fileExistsAtPath:url.path]) return self;
    NSData *raw = [NSData dataWithContentsOfURL:url];
    id root = raw ? [NSJSONSerialization JSONObjectWithData:raw options:0 error:nil] : nil;
    // Refuse to overwrite unknown or malformed metadata.
    if (![root isKindOfClass:NSDictionary.class] || ![root[@"version"] isEqual:@1]) {
        _writable = NO; return self;
    }
    NSMutableArray *playlists = [NSMutableArray array];
    NSMutableSet *ids = [NSMutableSet set];
    if ([root[@"playlists"] isKindOfClass:NSArray.class]) for (id p in root[@"playlists"]) {
        if (![p isKindOfClass:NSDictionary.class] || !LabID(p[@"id"]) || [ids containsObject:p[@"id"]] || !LabTitle(p[@"name"]).length) continue;
        [ids addObject:p[@"id"]];
        [playlists addObject:@{@"id":p[@"id"],@"name":LabTitle(p[@"name"]),@"tracks":CleanIDs(p[@"tracks"])}];
    }
    _data[@"playlists"] = playlists.copy;
    _data[@"favorites"] = CleanIDs(root[@"favorites"]);
    NSMutableDictionary *lyrics = [NSMutableDictionary dictionary];
    if ([root[@"lyrics"] isKindOfClass:NSDictionary.class]) for (id key in root[@"lyrics"]) {
        id t=root[@"lyrics"][key];
        if (LabID(key) && [t isKindOfClass:NSString.class] && [t length]<=128000) lyrics[key]=t;
    }
    _data[@"lyrics"]=lyrics.copy;
    NSMutableDictionary *appearance=[DefaultAppearance() mutableCopy];
    if ([root[@"appearance"] isKindOfClass:NSDictionary.class]) for (NSString *key in appearance.allKeys) {
        id number=root[@"appearance"][key];
        if ([number isKindOfClass:NSNumber.class] && [number integerValue]>=0 && [number integerValue]<=AppearanceLimit(key)) appearance[key]=number;
    }
    _data[@"appearance"]=appearance.copy;
    NSMutableArray *presets=[NSMutableArray array];NSMutableSet *presetIDs=[NSMutableSet set];
    if([root[@"presets"] isKindOfClass:NSArray.class]) for(id preset in root[@"presets"]){
        if(presets.count>=40||![preset isKindOfClass:NSDictionary.class]||!LabID(preset[@"id"])||[presetIDs containsObject:preset[@"id"]]||!LabTitle(preset[@"name"]).length||![preset[@"look"] isKindOfClass:NSDictionary.class])continue;
        NSMutableDictionary *look=[NSMutableDictionary dictionary];
        for(NSString *key in @[@"background",@"cover",@"alignment",@"accent",@"motion"]){
            id value=preset[@"look"][key];if([value isKindOfClass:NSNumber.class]&&[value integerValue]>=0&&[value integerValue]<=AppearanceLimit(key))look[key]=value;
        }
        if(!look.count)continue;[presetIDs addObject:preset[@"id"]];[presets addObject:@{@"id":preset[@"id"],@"name":LabTitle(preset[@"name"]),@"look":look.copy}];
    }
    _data[@"presets"]=presets.copy;
    NSMutableDictionary *stats=[NSMutableDictionary dictionary];
    if ([root[@"stats"] isKindOfClass:NSDictionary.class]) for(id key in root[@"stats"]) {
        id value=root[@"stats"][key];
        if (!LabID(key) || ![value isKindOfClass:NSDictionary.class]) continue;
        double seconds=[value[@"seconds"] isKindOfClass:NSNumber.class]?[value[@"seconds"] doubleValue]:0;
        NSInteger plays=[value[@"plays"] isKindOfClass:NSNumber.class]?[value[@"plays"] integerValue]:0;
        if (isfinite(seconds) && seconds>=0 && plays>=0) stats[key]=@{@"seconds":@(seconds),@"plays":@(plays),@"last":@([value[@"last"] isKindOfClass:NSNumber.class]?[value[@"last"] doubleValue]:0)};
    }
    _data[@"stats"]=stats.copy;
    return self;
}
- (BOOL)commit:(NSMutableDictionary *)next {
    if (!self.writable) return NO;
    NSData *raw=[NSJSONSerialization dataWithJSONObject:next options:0 error:nil];
    if (!raw || ![raw writeToURL:self.url options:NSDataWritingAtomic error:nil]) return NO;
    self.data=next; self.dirty=NO; return YES;
}
- (BOOL)flush { @synchronized(self) { return !self.dirty || [self commit:[self.data mutableCopy]]; } }
- (NSArray *)playlists { @synchronized(self) {return self.data[@"playlists"]; } }
- (NSDictionary *)statistics { @synchronized(self) { return self.data[@"stats"]; } }
- (NSDictionary *)appearance { @synchronized(self) { return self.data[@"appearance"]; } }
- (NSArray *)presets { @synchronized(self) {return self.data[@"presets"]; } }
- (BOOL)isFavorite:(NSString *)identifier { @synchronized(self) { return identifier && [self.data[@"favorites"] containsObject:identifier]; } }
- (BOOL)toggleFavorite:(NSString *)identifier {
    if(!LabID(identifier))return NO;
    @synchronized(self) {
        NSMutableDictionary *next=[self.data mutableCopy]; NSMutableArray *array=[next[@"favorites"] mutableCopy];
        if([array containsObject:identifier])[array removeObject:identifier];else[array addObject:identifier];
        next[@"favorites"]=array.copy;return [self commit:next];
    }
}
- (NSString *)createPlaylist:(NSString *)name {return [self createPlaylist:name trackIDs:@[]];}
- (NSString *)createPlaylist:(NSString *)name trackIDs:(NSArray<NSString *> *)ids {
    name=LabTitle(name); if(!name.length)return nil;
    @synchronized(self) {
        if([self.data[@"playlists"] count]>=200)return nil;
        NSMutableDictionary *next=[self.data mutableCopy]; NSMutableArray *array=[next[@"playlists"] mutableCopy];
        NSString *identifier=NSUUID.UUID.UUIDString;
        [array addObject:@{@"id":identifier,@"name":name,@"tracks":CleanIDs(ids)}];next[@"playlists"]=array.copy;
        return [self commit:next]?identifier:nil;
    }
}
- (BOOL)deletePlaylist:(NSString *)identifier {
    @synchronized(self) {
        NSMutableDictionary *next=[self.data mutableCopy];NSMutableArray *array=[next[@"playlists"] mutableCopy];
        NSUInteger idx=[array indexOfObjectPassingTest:^BOOL(NSDictionary *p, __unused NSUInteger n, __unused BOOL *stop){return [p[@"id"] isEqual:identifier];}];
        if(idx==NSNotFound)return NO; [array removeObjectAtIndex:idx];next[@"playlists"]=array.copy;return [self commit:next];
    }
}
- (NSArray *)tracksInPlaylist:(NSString *)identifier {
    for(NSDictionary *p in self.playlists)if([p[@"id"] isEqual:identifier])return p[@"tracks"];
    return @[];
}
- (BOOL)changeTrack:(NSString *)trackID playlist:(NSString *)playlistID add:(BOOL)add {
    if(!LabID(trackID))return NO;
    @synchronized(self) {
        NSMutableDictionary *next=[self.data mutableCopy];NSMutableArray *array=[next[@"playlists"] mutableCopy];
        NSUInteger idx=[array indexOfObjectPassingTest:^BOOL(NSDictionary *p,__unused NSUInteger n,__unused BOOL *stop){return [p[@"id"] isEqual:playlistID];}];
        if(idx==NSNotFound)return NO;
        NSMutableDictionary *p=[array[idx] mutableCopy];NSMutableArray *list=[p[@"tracks"] mutableCopy];
        if(add && ![list containsObject:trackID])[list addObject:trackID];
        if(!add)[list removeObject:trackID];
        p[@"tracks"]=list.copy;array[idx]=p.copy;next[@"playlists"]=array.copy;return [self commit:next];
    }
}
- (BOOL)addTrack:(NSString *)t toPlaylist:(NSString *)p{return [self changeTrack:t playlist:p add:YES];}
- (BOOL)removeTrack:(NSString *)t fromPlaylist:(NSString *)p{return [self changeTrack:t playlist:p add:NO];}
- (BOOL)removeMetadataForTrack:(NSString *)identifier {
    if(!LabID(identifier))return NO;
    @synchronized(self) {
        NSMutableDictionary *next=[self.data mutableCopy];
        NSMutableArray *fav=[next[@"favorites"] mutableCopy];[fav removeObject:identifier];next[@"favorites"]=fav.copy;
        NSMutableArray *lists=[NSMutableArray array];for(NSDictionary *p in next[@"playlists"]){NSMutableDictionary *copy=[p mutableCopy];NSMutableArray *ids=[p[@"tracks"] mutableCopy];[ids removeObject:identifier];copy[@"tracks"]=ids.copy;[lists addObject:copy.copy];}next[@"playlists"]=lists.copy;
        NSMutableDictionary *lyrics=[next[@"lyrics"] mutableCopy];[lyrics removeObjectForKey:identifier];next[@"lyrics"]=lyrics.copy;
        NSMutableDictionary *stats=[next[@"stats"] mutableCopy];[stats removeObjectForKey:identifier];next[@"stats"]=stats.copy;return [self commit:next];
    }
}
- (NSString *)lyricsForTrack:(NSString *)identifier { @synchronized(self){return identifier?self.data[@"lyrics"][identifier]?:@"":@"";} }
- (BOOL)setLyrics:(NSString *)text forTrack:(NSString *)identifier {
    if(!LabID(identifier)||![text isKindOfClass:NSString.class]||text.length>128000)return NO;
    @synchronized(self){NSMutableDictionary *next=[self.data mutableCopy];NSMutableDictionary *map=[next[@"lyrics"] mutableCopy];if(text.length)map[identifier]=text;else[map removeObjectForKey:identifier];next[@"lyrics"]=map.copy;return [self commit:next];}
}
- (BOOL)setAppearanceValue:(NSInteger)value forKey:(NSString *)key {
    if(value<0||value>AppearanceLimit(key))return NO;
    @synchronized(self){NSMutableDictionary *next=[self.data mutableCopy];NSMutableDictionary *p=[next[@"appearance"] mutableCopy];p[key]=@(value);next[@"appearance"]=p.copy;return [self commit:next];}
}
- (BOOL)saveAppearancePreset:(NSString *)name {
    name=LabTitle(name);if(!name.length)return NO;
    @synchronized(self){NSMutableDictionary *next=[self.data mutableCopy];NSMutableArray *presets=[next[@"presets"] mutableCopy];if(presets.count>=40)return NO;
        NSMutableDictionary *look=[NSMutableDictionary dictionary];for(NSString *key in @[@"background",@"cover",@"alignment",@"accent",@"motion"])look[key]=next[@"appearance"][key];
        [presets addObject:@{@"id":NSUUID.UUID.UUIDString,@"name":name,@"look":look.copy}];next[@"presets"]=presets.copy;return [self commit:next];}
}
- (BOOL)applyAppearancePreset:(NSString *)identifier {
    @synchronized(self){for(NSDictionary *p in self.data[@"presets"])if([p[@"id"] isEqual:identifier]){
        NSMutableDictionary *next=[self.data mutableCopy];NSMutableDictionary *look=[next[@"appearance"] mutableCopy];
        [look addEntriesFromDictionary:p[@"look"]];next[@"appearance"]=look.copy;return [self commit:next];
    }return NO;}
}
- (BOOL)deleteAppearancePreset:(NSString *)identifier {
    @synchronized(self){NSMutableDictionary *next=[self.data mutableCopy];NSMutableArray *presets=[next[@"presets"] mutableCopy];
        NSUInteger idx=[presets indexOfObjectPassingTest:^BOOL(NSDictionary *p,__unused NSUInteger i,__unused BOOL *stop){return [p[@"id"] isEqual:identifier];}];
        if(idx==NSNotFound)return NO;[presets removeObjectAtIndex:idx];next[@"presets"]=presets.copy;return [self commit:next];}
}
- (void)recordPlay:(NSString *)identifier { [self record:identifier seconds:0 plays:1]; }
- (void)recordSeconds:(double)seconds forTrack:(NSString *)identifier { if(isfinite(seconds)&&seconds>0&&seconds<=5)[self record:identifier seconds:seconds plays:0]; }
- (void)record:(NSString *)identifier seconds:(double)seconds plays:(NSInteger)plays {
    if(!LabID(identifier)||!self.writable)return;
    @synchronized(self){NSMutableDictionary *stats=[self.data[@"stats"] mutableCopy];NSDictionary *v=stats[identifier];stats[identifier]=@{@"seconds":@([v[@"seconds"] doubleValue]+seconds),@"plays":@([v[@"plays"] integerValue]+plays),@"last":@(plays>0?[NSDate date].timeIntervalSince1970:[v[@"last"] doubleValue])};self.data[@"stats"]=stats.copy;self.dirty=YES;}
}
@end

@interface YMCLabQueue ()
@property(nonatomic,strong) NSMutableArray<NSString *> *list;
@property(nonatomic,copy,readwrite,nullable) NSString *current;
@end
@implementation YMCLabQueue
- (instancetype)init {if((self=[super init]))_list=[NSMutableArray array];return self;}
- (NSArray *)items{return self.list.copy;}
- (void)resetWithIDs:(NSArray *)ids current:(NSString *)identifier { self.list=[CleanIDs(ids) mutableCopy];self.current=identifier&&[self.list containsObject:identifier] ? identifier:nil; }
- (BOOL)select:(NSString *)identifier {if(!identifier||![self.list containsObject:identifier])return NO;self.current=identifier;return YES;}
- (NSString *)relative:(int)offset {NSUInteger idx=self.current?[self.list indexOfObject:self.current]:NSNotFound;ptrdiff_t pos=YMCLabQueueStep(self.list.count,idx==NSNotFound?-1:(ptrdiff_t)idx,offset);return pos>=0?self.list[(NSUInteger)pos]:nil;}
- (NSString *)next {return [self relative:1];}
- (NSString *)previous {return [self relative:-1];}
- (void)append:(NSString *)identifier {if(LabID(identifier)&&![self.list containsObject:identifier])[self.list addObject:identifier];}
- (void)playNext:(NSString *)identifier {
    if(!LabID(identifier)||[identifier isEqual:self.current])return;
    [self.list removeObject:identifier];NSUInteger idx=self.current?[self.list indexOfObject:self.current]:NSNotFound;
    [self.list insertObject:identifier atIndex:idx==NSNotFound?0:idx+1];
}
- (void)remove:(NSString *)identifier {if(!LabID(identifier))return;[self.list removeObject:identifier];if([self.current isEqual:identifier])self.current=nil;}
- (void)retainIDs:(NSSet *)valid {for(NSString *identifier in self.list.copy)if(![valid containsObject:identifier])[self remove:identifier];}
- (BOOL)moveFrom:(NSUInteger)from to:(NSUInteger)to {if(from>=self.list.count||to>=self.list.count)return NO;NSString *v=self.list[from];[self.list removeObjectAtIndex:from];[self.list insertObject:v atIndex:to];return YES;}
- (void)shuffleUpcoming {NSUInteger pos=self.current?[self.list indexOfObject:self.current]:NSNotFound;NSUInteger first=pos==NSNotFound?0:pos+1;for(NSUInteger i=self.list.count;i>first+1;i--){NSUInteger j=first+arc4random_uniform((uint32_t)(i-first));[self.list exchangeObjectAtIndex:i-1 withObjectAtIndex:j];}}
- (void)clearUpcoming {NSUInteger pos=self.current?[self.list indexOfObject:self.current]:NSNotFound;NSUInteger first=pos==NSNotFound?0:pos+1;if(first<self.list.count)[self.list removeObjectsInRange:NSMakeRange(first,self.list.count-first)];}
@end


@implementation YMCLabPlaylist
+ (NSDictionary *)matchM3U:(NSString *)text tracks:(NSArray<NSDictionary *> *)tracks {
    if(![text isKindOfClass:NSString.class]||text.length>512000)return @{@"ids":@[],@"unmatched":@0,@"remote":@0};
    NSMutableDictionary *byName=[NSMutableDictionary dictionary];
    for(NSDictionary *track in tracks){
        NSString *name=[track[@"original"] isKindOfClass:NSString.class]?[track[@"original"] lastPathComponent]:nil;
        if(!name.length||!LabID(track[@"id"]))continue;
        name=name.lowercaseString;NSMutableArray *matches=byName[name]?:[NSMutableArray array];[matches addObject:track[@"id"]];byName[name]=matches;
    }
    NSMutableOrderedSet *matched=[NSMutableOrderedSet orderedSet];NSUInteger unmatched=0,remote=0;
    for(NSString *raw in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]){
        NSString *line=[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if([line hasPrefix:@"\uFEFF"])line=[line substringFromIndex:1];
        if(!line.length||[line hasPrefix:@"#"])continue;
        if([line containsString:@"://"]||[line.lowercaseString hasPrefix:@"data:"]||[line.lowercaseString hasPrefix:@"file:"]){remote++;continue;}
        NSString *basename=[[line stringByReplacingOccurrencesOfString:@"\\" withString:@"/"] lastPathComponent].lowercaseString;
        NSArray *ids=byName[basename];
        if(ids.count==1)[matched addObject:ids.firstObject];else unmatched++;
    }
    return @{@"ids":matched.array,@"unmatched":@(unmatched),@"remote":@(remote)};
}
+ (NSString *)exportM3U:(NSArray<NSDictionary *> *)tracks {
    NSMutableString *out=[NSMutableString stringWithString:@"#EXTM3U\n"];
    NSCharacterSet *controls=NSCharacterSet.controlCharacterSet;
    for(NSDictionary *track in tracks){
        NSString *name=[track[@"original"] isKindOfClass:NSString.class]?[track[@"original"] lastPathComponent]:nil;
        if(!name.length||[name rangeOfCharacterFromSet:controls].location!=NSNotFound)continue;
        NSString *title=[track[@"title"] isKindOfClass:NSString.class]?track[@"title"]:@"";
        NSString *artist=[track[@"artist"] isKindOfClass:NSString.class]?track[@"artist"]:@"";
        NSString *caption=[NSString stringWithFormat:@"%@%@%@",artist,artist.length?@" — ":@"",title];
        caption=[[caption componentsSeparatedByCharactersInSet:controls] componentsJoinedByString:@" "];
        double d=[track[@"duration"] doubleValue];NSInteger seconds=isfinite(d)&&d>=0&&d<=INT_MAX?(NSInteger)d:0;
        [out appendFormat:@"#EXTINF:%ld,%@\n./%@\n",(long)seconds,caption,name];
    }
    return out;
}
@end

@interface YMCLabLyrics ()
@property(nonatomic,copy,readwrite) NSString *plainText;
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *lines;
@property(nonatomic,strong) NSData *times;
@end
@implementation YMCLabLyrics
- (instancetype)initWithText:(NSString *)text {
    if(!(self=[super init]))return nil;
    if(![text isKindOfClass:NSString.class])text=@"";
    if(text.length>128000)text=[text substringToIndex:128000];
    static NSRegularExpression *tag,*offset;static dispatch_once_t once;
    dispatch_once(&once,^{tag=[NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d{1,3}):(\\d{2})(?:[.:](\\d{1,3}))?\\]" options:0 error:nil];offset=[NSRegularExpression regularExpressionWithPattern:@"(?im)^\\[offset:([+-]?\\d+)\\]" options:0 error:nil];});
    NSTextCheckingResult *off=[offset firstMatchInString:text options:0 range:NSMakeRange(0,text.length)];
    double delta=off?[[text substringWithRange:[off rangeAtIndex:1]] doubleValue]/1000.0:0;
    delta=fmax(-60,fmin(60,delta));
    NSMutableArray *parsed=[NSMutableArray array],*plain=[NSMutableArray array];
    for(NSString *raw in [text componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]){
        NSString *line=[raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];NSMutableArray *times=[NSMutableArray array];
        for(NSUInteger n=0;n<64;n++){
            NSTextCheckingResult *m=[tag firstMatchInString:line options:0 range:NSMakeRange(0,line.length)];if(!m)break;
            unsigned mins=(unsigned)[[line substringWithRange:[m rangeAtIndex:1]] intValue],sec=(unsigned)[[line substringWithRange:[m rangeAtIndex:2]] intValue];
            NSRange f=[m rangeAtIndex:3];unsigned fraction=f.location==NSNotFound?0:(unsigned)[[line substringWithRange:f] intValue];
            double time=YMCLabLrcSeconds(mins,sec,fraction,f.location==NSNotFound?0:(unsigned)f.length,delta);
            if(time>=0)[times addObject:@(time)];
            line=[[line substringFromIndex:NSMaxRange(m.range)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        }
        if(!line.length)continue;
        if([line hasPrefix:@"["]&&[line hasSuffix:@"]"]&&[line containsString:@":"]&&times.count==0)continue;
        [plain addObject:line];
        for(NSNumber *t in times)if(parsed.count<20000)[parsed addObject:@{@"time":t,@"text":line}];
    }
    [parsed sortUsingComparator:^NSComparisonResult(NSDictionary *a,NSDictionary *b){return [a[@"time"] compare:b[@"time"]];}];
    _plainText=plain.count?[plain componentsJoinedByString:@"\n"]:text;_lines=parsed.copy;
    NSMutableData *timeBytes=[NSMutableData dataWithCapacity:_lines.count*sizeof(double)];
    for(NSDictionary *line in _lines){double t=[line[@"time"] doubleValue];[timeBytes appendBytes:&t length:sizeof(t)];}_times=timeBytes.copy;
    return self;
}
- (NSInteger)lineAtTime:(double)seconds {
    return (NSInteger)YMCLabActiveLine(self.times.bytes,self.times.length/sizeof(double),seconds);
}
@end
