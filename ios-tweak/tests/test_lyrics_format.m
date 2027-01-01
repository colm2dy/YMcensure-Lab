#import "../YMCLyricsFormat.h"
#import <assert.h>
#import <stdio.h>
// Deserialize the same synthetic JSON both ways: a legacy database must
// remain readable, while an identical new import is rejected as a whole.
static void CheckLegacyFieldAndStrictRejection(NSDictionary *good,NSDictionary *bad) {
    NSData *bytes=[NSJSONSerialization dataWithJSONObject:@{@"version":@1,@"tracks":@[good,bad]} options:0 error:NULL];
    assert(bytes);
    id raw=[NSJSONSerialization JSONObjectWithData:bytes options:0 error:NULL];
    assert(raw);
    NSDictionary *legacy=LyricsDatabaseIndex(raw);
    assert([legacy[@"count"] integerValue]==2);
    NSDictionary *expected=LyricsEntry(bad);
    assert(expected&&[LyricsDatabaseLookup(legacy,bad[@"id"],nil,nil,0) isEqual:expected]);
    assert(LyricsDatabaseLookup(legacy,good[@"id"],nil,nil,0));
    assert(!LyricsDatabaseIndexForImport(raw));
}
int main(void) {
  @autoreleasepool {
    NSDictionary *seen=@{@"t":@"Тест X",@"a":@"Автор",@"d":@180000};
    assert([LyricsMergeSeenMetadata(seen,@"Тест X",nil,0) isEqual:seen]);
    assert([LyricsMergeSeenMetadata(seen,@"тест x",@"Автор",0)[@"d"] isEqual:@180000]);
    assert([LyricsMergeSeenMetadata(seen,@"Тест X",@"Другой",0)[@"d"] isEqual:@0]);
    assert([LyricsMergeSeenMetadata(seen,@"Тест X",nil,181000)[@"a"] isEqual:@""]);
    assert([LyricsMergeSeenMetadata(seen,@"Тест X (live)",nil,0)[@"d"] isEqual:@0]);
    assert([LyricsMergeSeenMetadata(seen,@"Тест X",@"Автор",180000) isEqual:seen]);
    assert(LyricsDownloadURLValid(@"https://example.invalid/synthetic.txt?signature=demo"));
    assert(LyricsDownloadURLValid(@"data:text/plain;charset=utf-8,%D0%A2%D0%B5%D1%81%D1%82"));
    assert(!LyricsDownloadURLValid(@"data:text/plain;charset=utf-8,Message%20431"));
    assert(!LyricsDownloadURLValid(@"data:text/plain;charset=utf-8,%ZZ"));
    assert(!LyricsDownloadURLValid(@"https://u:p@example.invalid/a"));
    assert(!LyricsDownloadURLValid(@"http://example.invalid/a"));
    assert(!LyricsDownloadURLValid(@"file:///tmp/test")&&!LyricsDownloadURLValid(@123));
    assert(ValidLyricsID(@"123"));
    assert(!ValidLyricsID(@"12/3")&&!ValidLyricsID(@"abc")&&!ValidLyricsID(@"")&&!ValidLyricsID(nil)&&!ValidLyricsID((id)@123));
    assert(IsTimedLyrics(@"[00:02.30] Синтетическая строка"));
    assert(!IsTimedLyrics(@"[title:demo]\nСинтетическая строка")&&!IsTimedLyrics(@"Обычная строка")&&!IsTimedLyrics(nil));
    assert([LyricsEntry(@{@"plain":@"  Пример\n"})[@"plain"] isEqual:@"Пример"]);
    assert(LyricsEntry(@{@"synced":@"[00:02.3] Пример"})!=nil);
    assert(LyricsEntry(@{@"synced":@"Не LRC"})==nil&&LyricsEntry(@{@"plain":@123})==nil&&LyricsEntry(@{@"plain":@" "})==nil&&LyricsEntry(@[])==nil);
    assert([LyricsSourceURL(@"https://example.com/lyrics/{id}.json",@"123").absoluteString isEqual:@"https://example.com/lyrics/123.json"]);
    assert(!LyricsSourceURL(@"https://example.com/{id}/{id}",@"123")&&!LyricsSourceURL(@"https://example.com/123",@"123")&&!LyricsSourceURL(@"http://example.com/{id}",@"123"));
    assert(!LyricsSourceURL(@"https://user:pass@example.com/{id}",@"123")&&!LyricsSourceURL(@"https://example.com/{id}#fragment",@"123"));
    NSString *template=@"https://example.com/lyric?title={title}&artist={artist}&duration={duration_ms}";
    NSURL *url=LyricsSourceURLWithMetadata(template,@"1",@"Тест & #1",@"Исполнитель + guest",180000);
    assert(url&&[url.host isEqual:@"example.com"]);
    NSURLComponents *c=[NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    assert(c.queryItems.count==3&&[c.queryItems[0].value isEqual:@"Тест & #1"]&&[c.queryItems[1].value isEqual:@"Исполнитель + guest"]&&[c.queryItems[2].value isEqual:@"180000"]);
    assert(!LyricsSourceURLWithMetadata(template,@"1",@"Тест",nil,180000));
    assert(!LyricsSourceURLWithMetadata(@"https://{title}.example.com/{id}?artist={artist}&d={duration_ms}",@"1",@"X",@"Y",180000));
    assert(!LyricsSourceURLWithMetadata(@"https://example.com/{wrong}/{id}",@"1",@"X",@"Y",180000));
    assert(!LyricsSourceURLWithMetadata(@"https://example.com/{id}?title={title}",@"1",@"X",@"Y",180000));
    assert(LyricsMetadataMatches(@"ТЕСТ",@" Автор ",180000,@{@"title":@"тест", @"artist":@"Автор", @"durationMs":@181900}));
    assert(!LyricsMetadataMatches(@"Тест",@"Автор",180000,@{@"title":@"Тест (live)", @"artist":@"Автор", @"durationMs":@180000}));
    assert(!LyricsMetadataMatches(@"Тест",@"Автор",180000,@{@"title":@"Тест", @"artist":@"Автор", @"durationMs":@182001}));
    NSDictionary *exact=@{@"id":@"123", @"title":@"Тест", @"artist":@"Автор", @"durationMs":@180000, @"plain":@"Точная тестовая запись"};
    NSDictionary *byMeta=@{@"title":@"Тест   два", @"artist":@"Автор", @"durationMs":@190000, @"syncedLyrics":@"[00:01.00] Тестовая строка"};
    NSDictionary *d=LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[exact,byMeta]});
    assert(d&&[d[@"count"] integerValue]==2);
    assert([LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[exact,byMeta]}) isEqual:d]);
    assert([LyricsDatabaseLookup(d,@"123",nil,nil,0)[@"plain"] isEqual:@"Точная тестовая запись"]);
    assert(!LyricsDatabaseLookup(d,@"124",@"Тест",@"Автор",180000)); // exact ID not borrowed by another ID
    assert([LyricsDatabaseLookup(d,@"124",@"тест два",@"АВТОР",191999)[@"synced"] length]>0);
    assert(!LyricsDatabaseLookup(d,@"124",@"тест два (remix)",@"Автор",190000));
    assert(!LyricsDatabaseLookup(d,@"124",@"тест два",@"Автор",192001));
    NSDictionary *other=@{@"title":@"тест два", @"artist":@"автор", @"durationMs":@191000, @"plain":@"Вторая тестовая запись"};
    NSDictionary *ambiguous=LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[byMeta,other]});
    assert(ambiguous&&!LyricsDatabaseLookup(ambiguous,@"1",@"тест два",@"автор",190500));
    assert([LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[byMeta,other]}) isEqual:ambiguous]);
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[exact,exact]}));
    assert(!LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[exact,exact]}));
    assert(!LyricsDatabaseIndex(@{@"version":@2,@"tracks":@[exact]}));
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[@{@"title":@"Без автора",@"plain":@"Тест"}]}));
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[@{@"id":@123,@"plain":@"Тест"}]}));
    // Validate every explicitly supplied field before publishing any index.
    // These are synthetic placeholders only, never actual song lyrics.
    const NSUInteger limit=128*1024;
    NSString *plainLimit=[@"" stringByPaddingToLength:limit withString:@"X" startingAtIndex:0];
    NSString *timedLimit=[@"[00:00.00] " stringByPaddingToLength:limit withString:@"X" startingAtIndex:0];
    NSString *plainOver=[plainLimit stringByAppendingString:@"X"],*timedOver=[timedLimit stringByAppendingString:@"X"];
    NSDictionary *boundary=@{@"id":@"200", @"plain":plainLimit, @"synced":timedLimit};
    NSDictionary *boundaryIndex=LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[boundary]});
    NSDictionary *boundaryEntry=LyricsDatabaseLookup(boundaryIndex,@"200",nil,nil,0);
    assert([boundaryEntry[@"plain"] length]==limit&&[boundaryEntry[@"synced"] length]==limit);
    NSDictionary *aliases=@{@"id":@"201",@"plainLyrics":@"DEMO",@"lrc":@"[00:00.00] DEMO"};
    NSDictionary *aliasEntry=LyricsDatabaseLookup(LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[aliases]}),@"201",nil,nil,0);
    assert([aliasEntry[@"plain"] isEqual:@"DEMO"]&&[aliasEntry[@"synced"] isEqual:@"[00:00.00] DEMO"]);
    // Blank preferred fields must not hide populated aliases on import or reload.
    NSDictionary *aliasDB=@{@"version":@1,@"tracks":@[
        @{@"id":@"206",@"plain":@"",@"plainLyrics":@"  DEMO  "},
        @{@"id":@"207",@"plain":@"DEMO",@"synced":@" ",@"lrc":@"[00:00.00] DEMO"}]};
    NSDictionary *imported=LyricsDatabaseIndexForImport(aliasDB);
    assert([LyricsDatabaseLookup(imported,@"206",nil,nil,0)[@"plain"] isEqual:@"DEMO"]);
    assert([LyricsDatabaseLookup(imported,@"207",nil,nil,0)[@"synced"] isEqual:@"[00:00.00] DEMO"]);
    // Reload the serialized original, not an already-normalized index.
    NSData *aliasBytes=[NSJSONSerialization dataWithJSONObject:aliasDB options:0 error:NULL];
    assert(aliasBytes);
    id aliasReload=[NSJSONSerialization JSONObjectWithData:aliasBytes options:0 error:NULL];
    assert([LyricsDatabaseIndex(aliasReload) isEqual:imported]);
    NSDictionary *valid=@{@"id":@"202",@"plain":@"DEMO",@"synced":@"[00:00.00] DEMO"};
    // Even an unused alias must be well-formed; a valid companion field
    // formerly masked wrong types and oversized data.
    for(NSString *field in @[@"plain",@"plainLyrics",@"synced",@"syncedLyrics",@"lrc"]){
        NSMutableDictionary *bad=[valid mutableCopy];
        bad[field]=@123;
        CheckLegacyFieldAndStrictRejection(boundary,bad);
        bad[field]=NSNull.null;
        CheckLegacyFieldAndStrictRejection(boundary,bad);
        bad[field]=[field hasPrefix:@"plain"]?plainOver:timedOver;
        CheckLegacyFieldAndStrictRejection(boundary,bad);
        if(![field hasPrefix:@"plain"]){
            bad[field]=@"DEMO без тайминга";
            CheckLegacyFieldAndStrictRejection(boundary,bad);
        }
    }
    // Empty optional strings are allowed, but each row still needs at least
    // one usable text. Shared LyricsEntry tolerance is intentionally unchanged.
    assert(LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[@{@"id":@"203",@"plain":@"DEMO",@"synced":@" \n "}]}));
    assert(LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[@{@"id":@"204",@"plain":@"",@"synced":@"[00:00.00] DEMO"}]}));
    assert(!LyricsDatabaseIndexForImport(@{@"version":@1,@"tracks":@[@{@"id":@"205",@"plain":@"",@"synced":@" "}]}));
    assert([LyricsEntry(@{@"plain":@"DEMO",@"synced":@123})[@"plain"] isEqual:@"DEMO"]);
    puts("Lyrics format, metadata matching, ambiguous versions, strict local import fields and privacy-safe source templates OK");
  }
}
