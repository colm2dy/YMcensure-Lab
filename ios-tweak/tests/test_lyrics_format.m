#import "../YMCLyricsFormat.h"
#import <assert.h>
#import <stdio.h>
int main(void) {
  @autoreleasepool {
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
    assert([LyricsDatabaseLookup(d,@"123",nil,nil,0)[@"plain"] isEqual:@"Точная тестовая запись"]);
    assert(!LyricsDatabaseLookup(d,@"124",@"Тест",@"Автор",180000)); // exact ID not borrowed by another ID
    assert([LyricsDatabaseLookup(d,@"124",@"тест два",@"АВТОР",191999)[@"synced"] length]>0);
    assert(!LyricsDatabaseLookup(d,@"124",@"тест два (remix)",@"Автор",190000));
    assert(!LyricsDatabaseLookup(d,@"124",@"тест два",@"Автор",192001));
    NSDictionary *other=@{@"title":@"тест два", @"artist":@"автор", @"durationMs":@191000, @"plain":@"Вторая тестовая запись"};
    NSDictionary *ambiguous=LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[byMeta,other]});
    assert(ambiguous&&!LyricsDatabaseLookup(ambiguous,@"1",@"тест два",@"автор",190500));
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[exact,exact]}));
    assert(!LyricsDatabaseIndex(@{@"version":@2,@"tracks":@[exact]}));
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[@{@"title":@"Без автора",@"plain":@"Тест"}]}));
    assert(!LyricsDatabaseIndex(@{@"version":@1,@"tracks":@[@{@"id":@123,@"plain":@"Тест"}]}));
    puts("Lyrics format, metadata matching, ambiguous versions, import and privacy-safe source templates OK");
  }
}
