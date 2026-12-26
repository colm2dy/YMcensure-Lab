#import "../YMCSanitizedLog.h"
#import <assert.h>
#import <stdio.h>
#import <string.h>

// Only fictional placeholders, no service data or real user's log.
int main(void) {
    @autoreleasepool {
        NSString *fixture=
            @"[2099-12-31 23:59:59 +0000] успешный старт: FAKE_SENTINEL id=987654\n"
            @"[2099-01-02 03:04:05 +0000] БЕЗОПАСНЫЙ РЕЖИМ: FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] список: не скачался https://example.invalid/path?secret=FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] доп. список: не скачался /fake/private/FAKE_SENTINEL\r\n"
            @"[2099-01-02 03:04:05 +0000] запрос: https://example.invalid/FAKE_SENTINEL?token=987654\n"
            @"[2099-01-02 03:04:05 +0000] запрос: data:text/plain,%46%41%4B%45%5F%53%45%4E%54%49%4E%45%4C\n"
            @"[2099-01-02 03:04:05 +0000] интерфейс: плашка показана\n"
            @"[2099-01-02 03:04:05 +0000] ручное обновление списка\n"
            @"[2099-01-02 03:04:05 +0000] Keychain operation FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] data:text/plain,%46%41%4B%45 запрос: FAKE_SENTINEL\n"
            @"[2099-99-02 03:04:05 +0000] запрос: FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0300] запрос: FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] список: получен FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] интерфейс: плашка показана FAKE_SENTINEL\n"
            @"[2099-01-02 03:04:05 +0000] запрос: FAKE_SENTINEL"; // unfinished last line
        NSData *bytes=[fixture dataUsingEncoding:NSUTF8StringEncoding];
        NSString *expected=
            @"YMcensure · отчёт по журналу\n"
            @"Только счётчики известных маркеров; исходные строки и время не включены.\n"
        @"Это число строк с маркерами, не число уникальных запросов, запусков или сбоев. Период журнала в отчёте не указан.\n"
            @"Строк в снимке: 15\n"
            @"Успешный старт (маркер): 1\n"
            @"Ранний запуск в безопасном режиме (маркер): 1\n"
            @"Основной список не скачался (маркер): 1\n"
            @"Доп. список не скачался (маркер): 1\n"
            @"Запросы (строки с маркером): 2\n"
            @"Плашка показана (маркер): 1\n"
            @"Ручное обновление списка (маркер команды, не результата): 1\n"
            @"Остальные строки: 7\n"
            @"Исходный журнал не изменён.";
        NSString *report=YMCLogReportForData(bytes);
        assert([report isEqualToString:expected]);
        for(NSString *forbidden in @[@"FAKE_SENTINEL",@"example.invalid",@"987654",@"2099",@"Keychain",@"data:text/plain",@"%46%41",@"fake/private"])
            assert(![report containsString:forbidden]);
        assert(!YMCLogReportForData(nil)&&!YMCLogReportForData([NSData data]));
        const unsigned char invalid[]={0xff,0xfe,0xff};
        assert(!YMCLogReportForData([NSData dataWithBytes:invalid length:sizeof(invalid)]));
        // A 4 MiB snapshot is accepted. Its one unfinished synthetic line is
        // unknown, and the report remains bounded independently of line size.
        NSMutableData *limit=[NSMutableData dataWithLength:YMCLogReportMaxBytes];
        memset(limit.mutableBytes,'X',limit.length);
        NSString *limitReport=YMCLogReportForData(limit);
        assert([limitReport containsString:@"Строк в снимке: 1\n"]&&
               [limitReport containsString:@"Остальные строки: 1\n"]&&limitReport.length<1024);
        NSData *over=[NSMutableData dataWithLength:YMCLogReportMaxBytes+1];
        assert(!YMCLogReportForData(over));
        NSFileManager *fm=NSFileManager.defaultManager;
        NSURL *dir=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
        assert([fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:NULL]);
        NSURL *regular=[dir URLByAppendingPathComponent:@"fixture.log"],*link=[dir URLByAppendingPathComponent:@"alias.log"],
              *large=[dir URLByAppendingPathComponent:@"large.log"],*empty=[dir URLByAppendingPathComponent:@"empty.log"],
              *fifo=[dir URLByAppendingPathComponent:@"fifo.log"],*missing=[dir URLByAppendingPathComponent:@"missing.log"],
              *exact=[dir URLByAppendingPathComponent:@"exact.log"];
        assert([bytes writeToURL:regular atomically:YES]);
        assert([YMCLogReportForLocalFile(regular) isEqualToString:expected]);
        assert([[NSData dataWithContentsOfURL:regular] isEqualToData:bytes]); // read-only
        assert([fm createSymbolicLinkAtURL:link withDestinationURL:regular error:NULL]);
        assert(!YMCLogReportForLocalFile(link)&&!YMCLogReportForLocalFile(dir)&&!YMCLogReportForLocalFile(missing));
        assert(mkfifo(fifo.fileSystemRepresentation,0600)==0);
        assert(!YMCLogReportForLocalFile(fifo)); // regular check cannot block here
        assert([over writeToURL:large atomically:YES]&&[limit writeToURL:exact atomically:YES]);
        assert(!YMCLogReportForLocalFile(large)&&[YMCLogReportForLocalFile(exact) isEqualToString:limitReport]);
        assert([[NSData data] writeToURL:empty atomically:YES]&&!YMCLogReportForLocalFile(empty));
        assert([fm removeItemAtURL:dir error:NULL]);
        puts("PASS: fixed log counters only, strict envelope, unknown/unfinished lines, bounded read, no symlink/FIFO, original untouched");
    }
}
