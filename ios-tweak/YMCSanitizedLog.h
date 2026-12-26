#pragma once
#import <Foundation/Foundation.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>

// This helper is for an explicit, local diagnostic share only. It never writes
// the raw log, contacts a service, or returns any substrings of a log line.
enum { YMCLogReportMaxBytes=4*1024*1024 };
typedef NS_ENUM(NSUInteger, YMCLogMarker) {
    YMCLogUnknown=0, YMCLogStart, YMCLogSafeStart, YMCLogPrimaryFailure,
    YMCLogExtraFailure, YMCLogRequest, YMCLogPanelShown, YMCLogManualRefresh,
    YMCLogMarkerCount
};

static inline BOOL YMCLogDigit(unichar c) { return c>='0'&&c<='9'; }
static inline NSUInteger YMCLogTwoDigits(NSString *text,NSUInteger i) {
    return ([text characterAtIndex:i]-'0')*10+([text characterAtIndex:i+1]-'0');
}
static inline BOOL YMCLogStarts(NSString *text,NSRange range,NSString *prefix) {
    return range.length>=prefix.length&&
        [text compare:prefix options:NSLiteralSearch range:NSMakeRange(range.location,prefix.length)]==NSOrderedSame;
}
static inline BOOL YMCLogExact(NSString *text,NSRange range,NSString *label) {
    return range.length==label.length&&YMCLogStarts(text,range,label);
}

// Only the established envelope [YYYY-MM-DD HH:mm:ss +0000] message qualifies.
// No timestamp, source URL, error detail, identifier or other payload is copied.
static inline YMCLogMarker YMCLogClassify(NSString *text,NSRange line) {
    NSUInteger start=line.location,n=line.length;
    if(n&&[text characterAtIndex:start+n-1]=='\r')n--; // CRLF
    if(n<28||[text characterAtIndex:start]!='[')return YMCLogUnknown;
    for(NSUInteger i=1;i<=19;i++){
        unichar c=[text characterAtIndex:start+i];
        if(i==5||i==8){if(c!='-')return YMCLogUnknown;}
        else if(i==11){if(c!=' ')return YMCLogUnknown;}
        else if(i==14||i==17){if(c!=':')return YMCLogUnknown;}
        else if(!YMCLogDigit(c))return YMCLogUnknown;
    }
    if(!YMCLogExact(text,NSMakeRange(start+20,8),@" +0000] "))return YMCLogUnknown;
    NSUInteger month=YMCLogTwoDigits(text,start+6),day=YMCLogTwoDigits(text,start+9);
    if(month<1||month>12||day<1||day>31||YMCLogTwoDigits(text,start+12)>23||
       YMCLogTwoDigits(text,start+15)>59||YMCLogTwoDigits(text,start+18)>59)return YMCLogUnknown;
    NSRange message=NSMakeRange(start+28,n-28);
    if(YMCLogStarts(text,message,@"успешный старт:"))return YMCLogStart;
    if(YMCLogStarts(text,message,@"БЕЗОПАСНЫЙ РЕЖИМ:"))return YMCLogSafeStart;
    if(YMCLogStarts(text,message,@"список: не скачался"))return YMCLogPrimaryFailure;
    if(YMCLogStarts(text,message,@"доп. список: не скачался"))return YMCLogExtraFailure;
    if(YMCLogStarts(text,message,@"запрос:"))return YMCLogRequest;
    if(YMCLogExact(text,message,@"интерфейс: плашка показана"))return YMCLogPanelShown;
    if(YMCLogExact(text,message,@"ручное обновление списка"))return YMCLogManualRefresh;
    return YMCLogUnknown;
}

static inline NSString *YMCLogReportForData(NSData *data) {
    if(!data.length||data.length>YMCLogReportMaxBytes)return nil;
    NSString *text=[[NSString alloc]initWithData:data encoding:NSUTF8StringEncoding];
    if(!text.length)return nil;
    NSUInteger counts[YMCLogMarkerCount]={0},lines=0,start=0;
    while(start<text.length){
        NSRange rest=NSMakeRange(start,text.length-start);
        NSRange newline=[text rangeOfString:@"\n" options:NSLiteralSearch range:rest];
        if(newline.location==NSNotFound){
            // A live writer may not have finished the last line. Count it as
            // unknown rather than interpreting a partial event.
            counts[YMCLogUnknown]++;lines++;
            break;
        }
        counts[YMCLogClassify(text,NSMakeRange(start,newline.location-start))]++;lines++;
        start=newline.location+1;
    }
    // Every output character is a literal or a count derived in this loop.
    // These are marker counts, not unique requests or diagnoses of crashes.
    return [NSString stringWithFormat:
        @"YMcensure · отчёт по журналу\n"
        @"Только счётчики известных маркеров; исходные строки и время не включены.\n"
        @"Это число строк с маркерами, не число уникальных запросов, запусков или сбоев. Период журнала в отчёте не указан.\n"
        @"Строк в снимке: %lu\n"
        @"Успешный старт (маркер): %lu\n"
        @"Ранний запуск в безопасном режиме (маркер): %lu\n"
        @"Основной список не скачался (маркер): %lu\n"
        @"Доп. список не скачался (маркер): %lu\n"
        @"Запросы (строки с маркером): %lu\n"
        @"Плашка показана (маркер): %lu\n"
        @"Ручное обновление списка (маркер команды, не результата): %lu\n"
        @"Остальные строки: %lu\n"
        @"Исходный журнал не изменён.",
        (unsigned long)lines,(unsigned long)counts[YMCLogStart],
        (unsigned long)counts[YMCLogSafeStart],(unsigned long)counts[YMCLogPrimaryFailure],
        (unsigned long)counts[YMCLogExtraFailure],(unsigned long)counts[YMCLogRequest],
        (unsigned long)counts[YMCLogPanelShown],(unsigned long)counts[YMCLogManualRefresh],
        (unsigned long)counts[YMCLogUnknown]];
}

// Open the one requested local file without following its final symlink.
// O_NONBLOCK prevents waiting on a FIFO before fstat establishes regular-file
// eligibility. All size checks and reads use this same descriptor; no
// unbounded dataWithContentsOfFile call or write is performed.
static inline NSData *YMCReadLogSnapshot(NSURL *url) {
    if(!url.isFileURL||url.host.length||url.user.length||url.password.length||url.port||
       url.query||url.fragment||![url.path hasPrefix:@"/"])return nil;
    const char *path=url.fileSystemRepresentation;
    if(!path)return nil;
    int fd=open(path,O_RDONLY|O_NOFOLLOW|O_NONBLOCK|O_CLOEXEC);
    if(fd<0)return nil;
    @try {
        struct stat st;
        if(fstat(fd,&st)!=0||!S_ISREG(st.st_mode)||st.st_size<=0||st.st_size>YMCLogReportMaxBytes)return nil;
        NSMutableData *snapshot=[NSMutableData data];
        unsigned char buffer[16*1024];
        while(snapshot.length<=YMCLogReportMaxBytes){
            NSUInteger room=(NSUInteger)YMCLogReportMaxBytes+1-snapshot.length;
            ssize_t got=read(fd,buffer,MIN(sizeof(buffer),room));
            if(got<0)return nil;
            if(!got)break;
            [snapshot appendBytes:buffer length:(NSUInteger)got];
        }
        return snapshot.length&&snapshot.length<=YMCLogReportMaxBytes?[snapshot copy]:nil;
    } @finally { close(fd); }
}

static inline NSString *YMCLogReportForLocalFile(NSURL *url) {
    return YMCLogReportForData(YMCReadLogSnapshot(url));
}
