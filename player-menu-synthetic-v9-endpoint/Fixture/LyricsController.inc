// Original test-only host lyrics controller; its content, fonts, active index,
// accessibility and scroll belong exclusively to this cooperative host.
// This is an approximation of the supplied visual hierarchy, not Yandex's font,
// lyrics or renderer. An actual content-only host keeps its existing own view.
@interface FixtureLyricsVC : UIViewController <UITextViewDelegate>
@property(nonatomic,readonly) UITextView *textView;
@property(nonatomic,readonly) NSUInteger activeLineIndex;
- (void)showOriginalFixtureTextForItemID:(NSString *)itemID;
- (void)showActiveLineIndex:(NSUInteger)index animated:(BOOL)animated;
@end
@implementation FixtureLyricsVC {
    NSArray<NSString *> *_fixtureLines;
    NSUInteger _activeLineIndex;
}
- (void)loadView {
    UITextView *t=[UITextView new];t.backgroundColor=UIColor.clearColor;t.editable=NO;t.selectable=NO;
    t.textContainerInset=UIEdgeInsetsMake(FIXTURE_LYRICS_TOP,FIXTURE_LYRICS_SIDE,FIXTURE_LYRICS_BOTTOM,FIXTURE_LYRICS_SIDE);t.textContainer.lineFragmentPadding=0;
    t.accessibilityIdentifier=@"fixture.host.lyrics";t.accessibilityLabel=@"Текст тестового хоста";t.isAccessibilityElement=YES;
    t.delegate=self;t.alwaysBounceVertical=YES;t.showsVerticalScrollIndicator=YES;t.adjustsFontForContentSizeCategory=NO;
    self.view=t;
    [self showOriginalFixtureTextForItemID:@"sample-1"];
}
- (UITextView *)textView {return (UITextView *)self.view;}
- (NSUInteger)activeLineIndex {return _activeLineIndex;}
- (void)showOriginalFixtureTextForItemID:(NSString *)itemID {
    NSMutableArray<NSString *> *list=[NSMutableArray array];
    BOOL first=[itemID isEqualToString:@"sample-1"];
    const char *const *words=first?fixture_lyrics_sample1:fixture_lyrics_sample2;
    size_t count=first?FIXTURE_LYRICS_COUNT(fixture_lyrics_sample1):FIXTURE_LYRICS_COUNT(fixture_lyrics_sample2);
    for(size_t i=0;i<count;i++)[list addObject:[NSString stringWithUTF8String:words[i]]];
    _fixtureLines=[list copy];_activeLineIndex=NSNotFound;
    [self showActiveLineIndex:0 animated:NO];
    [self.textView setContentOffset:CGPointZero animated:NO];
}
- (void)showActiveLineIndex:(NSUInteger)index animated:(BOOL)animated {
    if(index>=_fixtureLines.count||_activeLineIndex==index)return;
    _activeLineIndex=index;
    BOOL contrast=UIAccessibilityDarkerSystemColorsEnabled();
    NSMutableAttributedString *text=[[NSMutableAttributedString alloc]initWithString:@""];
    for(NSUInteger i=0;i<_fixtureLines.count;i++) {
        FixtureLyricStyle ls=fixture_lyric_style(i,index,contrast);
        UIFont *system=[UIFont systemFontOfSize:ls.pointSize weight:UIFontWeightBlack];
        UIFontDescriptor *rounded=[system.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        UIFont *font=rounded?[UIFont fontWithDescriptor:rounded size:ls.pointSize]:system;
        NSMutableParagraphStyle *ps=[NSMutableParagraphStyle new];ps.alignment=NSTextAlignmentCenter;ps.lineSpacing=FIXTURE_LYRICS_LINE_GAP;ps.paragraphSpacing=ls.paragraphGap;ps.lineBreakMode=NSLineBreakByWordWrapping;
        NSDictionary *attrs=@{NSFontAttributeName:font,NSForegroundColorAttributeName:[UIColor colorWithWhite:1 alpha:ls.opacity],NSParagraphStyleAttributeName:ps};
        NSString *line=i+1<_fixtureLines.count?[_fixtureLines[i] stringByAppendingString:@"\n"]:_fixtureLines[i];
        [text appendAttributedString:[[NSAttributedString alloc]initWithString:line attributes:attrs]];
    }
    UITextView *t=self.textView;CGPoint offset=t.contentOffset;
    void (^apply)(void)=^{
        t.attributedText=text;
        t.accessibilityValue=[NSString stringWithFormat:@"Текущая строка %lu из %lu: %@. Весь текст: %@",(unsigned long)(index+1),(unsigned long)self->_fixtureLines.count,self->_fixtureLines[index],[self->_fixtureLines componentsJoinedByString:@"\n"]];
        [t layoutIfNeeded];[t setContentOffset:offset animated:NO];
    };
    // Only the test host requests a new active index; there is no timer, audio
    // or inference from playback snapshots. A size/opacity style change is
    // accompanied by a short crossfade when requested (not fake timed lyrics).
    if(animated&&t.window&&!UIAccessibilityIsReduceMotionEnabled())
        [UIView transitionWithView:t duration:.18 options:UIViewAnimationOptionTransitionCrossDissolve|UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
    else apply();
}
@end
static BOOL FixtureLineStyleMatches(UITextView *view,NSUInteger i,NSUInteger active) {
    NSArray *lines=[view.attributedText.string componentsSeparatedByString:@"\n"];
    if(i>=lines.count||!((NSString *)lines[i]).length)return NO;
    NSUInteger offset=0;for(NSUInteger n=0;n<i;n++)offset+=((NSString *)lines[n]).length+1;
    NSDictionary *attrs=[view.attributedText attributesAtIndex:offset effectiveRange:NULL];
    UIFont *font=attrs[NSFontAttributeName];UIColor *color=attrs[NSForegroundColorAttributeName];NSParagraphStyle *ps=attrs[NSParagraphStyleAttributeName];
    FixtureLyricStyle expected=fixture_lyric_style(i,active,UIAccessibilityDarkerSystemColorsEnabled());CGFloat white=0,alpha=0;
    return font&&fabs(font.pointSize-expected.pointSize)<.1&&[color getWhite:&white alpha:&alpha]&&white>.99&&fabs(alpha-expected.opacity)<.01&&ps.alignment==NSTextAlignmentCenter&&fabs(ps.paragraphSpacing-expected.paragraphGap)<.1;
}
