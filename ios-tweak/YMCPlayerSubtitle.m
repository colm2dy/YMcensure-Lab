#import "YMCPlayerSubtitle.h"
#import "YMCNativeGlass.h"
#import "YMCNowPlayingLyrics.h"
#import <QuartzCore/QuartzCore.h>
#include <math.h>

// Maple's track subtitle only. A header route, title, mini player or lyrics
// panel is never a target. No inspection of host text, AX labels or values.
static NSString *const SubtitleID=@"big_player_component_subtitle";
static UILabel *Projection;
static __weak UIView *LastRoot;
static CFTimeInterval LastProbe;
static BOOL Probing;
static NSUInteger Checks,ViewHits,AXHits,Unavailable,Rejected,Shown;
static NSString *LastRejection=@"—"; // fixed reason codes only
static void Count(NSUInteger *n){if(*n<9999)(*n)++;}
static void Remove(void){
    [Projection removeFromSuperview];Projection=nil;
}
typedef struct {
    NSUInteger remaining,axRemaining,hits;
    BOOL incomplete,ax;
    CGRect frame;
    __strong UIView *owner;
    __strong NSString *reason;
} Search;
static void Reject(Search *s,NSString *reason){
    s->incomplete=YES;s->reason=reason;
}

static void Match(Search *s,UIView *owner,CGRect frame,BOOL ax){
    s->hits++;
    if(s->hits!=1)return;
    s->owner=owner;s->frame=frame;s->ax=ax;
}
static void Visit(UIView *view,UIView *root,NSUInteger depth,Search *s,NSMutableArray<UIView *> *hosts){
    if(view==Projection||view.hidden||view.alpha<.05||view.accessibilityElementsHidden)return;
    if(depth>18||!s->remaining){Reject(s,@"view-limit");return;}
    s->remaining--;
    if([view isKindOfClass:UIScrollView.class]){
        UIScrollView *scroll=(UIScrollView *)view;
        if(scroll.dragging||scroll.decelerating){Reject(s,@"scroll");return;}
    }
    if([view.accessibilityIdentifier isEqual:SubtitleID]){
        // A tappable artist can be a button. Its title, target and hit region
        // remain owned by the host, just as for a label with a gesture.
        if(([view isKindOfClass:UIControl.class]&&![view isKindOfClass:UIButton.class])||
           [view isKindOfClass:UIScrollView.class]){Reject(s,@"control");return;}
        Match(s,view,view.bounds,NO);
    }
    // SwiftUI may expose public accessibility children only on the hosting
    // container, not on the enclosing controller's root.
    if(view==root||[NSStringFromClass(view.class) containsString:@"Hosting"]){
        if(hosts.count>=8){Reject(s,@"host-limit");return;}
        [hosts addObject:view];
    }
    for(UIView *child in view.subviews.copy){
        if(s->incomplete||s->hits>1)break;
        Visit(child,root,depth+1,s,hosts);
    }
}
static BOOL ValidRect(CGRect r){
    return !CGRectIsNull(r)&&!CGRectIsEmpty(r)&&!CGRectIsInfinite(r)&&
        isfinite(r.origin.x)&&isfinite(r.origin.y)&&isfinite(r.size.width)&&isfinite(r.size.height);
}
static void MatchAX(UIAccessibilityElement *e,UIView *host,UIView *root,Search *s){
    // Use the element's declared coordinate space. A local frame belongs to
    // its actual container, which need not be the host enumerating the item.
    CGRect local=e.accessibilityFrameInContainerSpace,frame;
    if(!CGRectIsNull(local)){
        id container=e.accessibilityContainer;
        if(![container isKindOfClass:UIView.class]){Reject(s,@"ax-container");return;}
        UIView *owner=container;
        if(owner.window!=root.window||(owner!=host&&![owner isDescendantOfView:host])){
            Reject(s,@"ax-scope");return;
        }
        if(!ValidRect(local)||!CGRectContainsRect(owner.bounds,local)){Reject(s,@"ax-local");return;}
        frame=owner==root?local:[owner convertRect:local toView:root];
        for(UIView *v=owner;v&&v!=host;v=v.superview){
            if(v.hidden||v.alpha<.05||v.accessibilityElementsHidden||
               (v.clipsToBounds&&!CGRectContainsRect([v convertRect:v.bounds toView:root],frame))){
                Reject(s,@"ax-clipped");return;
            }
        }
    }else{
        // Only an absent local frame permits the original screen-space path.
        CGRect screen=e.accessibilityFrame;
        if(!ValidRect(screen)){Reject(s,@"ax-screen");return;}
        frame=[root convertRect:screen fromCoordinateSpace:root.window.screen.coordinateSpace];
    }
    CGRect hostBounds=[host convertRect:host.bounds toView:root];
    if(!ValidRect(frame)||!CGRectContainsRect(hostBounds,frame)){Reject(s,@"ax-host");return;}
    Match(s,root,frame,YES);
}
static void InspectAX(UIView *host,UIView *root,Search *s,NSHashTable *visited){
    // Limit work to a small public container owned by this exact player.
    // An incomplete/ambiguous search cannot authorize a projection.
    @try{
        NSArray *items=host.accessibilityElements;
        if(items&&![items isKindOfClass:NSArray.class]){Reject(s,@"ax-array");return;}
        if(!items.count){
            if(@available(iOS 17.0,*))items=host.automationElements;
            if(items&&![items isKindOfClass:NSArray.class]){Reject(s,@"ax-array");return;}
        }
        NSInteger n=items.count?(NSInteger)items.count:[host accessibilityElementCount];
        if(n==NSNotFound||n<=0)return;
        if((NSUInteger)n>s->axRemaining){Reject(s,@"ax-limit");return;}
        for(NSInteger i=0;i<n&&s->hits<2;i++){
            s->axRemaining--;
            id element=items.count?items[i]:[host accessibilityElementAtIndex:i];
            if(![element isKindOfClass:UIAccessibilityElement.class]||[visited containsObject:element])continue;
            [visited addObject:element];
            UIAccessibilityElement *e=element;
            if(![e.accessibilityIdentifier isEqual:SubtitleID])continue;
            MatchAX(e,host,root,s);
            if(s->incomplete)return;
        }
    }@catch(__unused NSException *exception){Reject(s,@"ax-exception");}
}
static BOOL Usable(UIView *root,Search *s){
    if(s->incomplete||s->hits!=1||!s->owner||s->owner.window!=root.window)return NO;
    CGRect r=[s->owner convertRect:s->frame toView:root];
    if(!ValidRect(r)||r.size.width<40||r.size.height<12||r.size.height>52||!CGRectContainsRect(root.bounds,r)||
       !CGRectContainsRect(root.window.bounds,[root convertRect:r toView:root.window]))return NO;
    for(UIView *v=s->owner;v&&v!=root;v=v.superview){
        if(v.clipsToBounds&&!CGRectContainsRect([v convertRect:v.bounds toView:root],r))return NO;
    }
    return YES;
}
static void Refresh(UIView *root){
    if(!NSThread.isMainThread||Probing)return;
    if(root!=LastRoot){Remove();LastRoot=root;LastProbe=0;}
    if(!root||!root.window){Remove();return;}
    NSString *line=YMCNowLyricsPlayerLine();
    if(!line.length){
        Remove();
        if(!YMCNativeGlassDiagnosticsRunning())return;
    }
    CFTimeInterval now=CACurrentMediaTime();
    if(LastProbe>0&&now-LastProbe<(Projection ? .18 : .75))return;
    LastProbe=now;Probing=YES;
    @try{
        Count(&Checks);
        Search s={.remaining=512,.axRemaining=96};
        NSMutableArray *hosts=[NSMutableArray array];
        Visit(root,root,0,&s,hosts);
        if(!s.incomplete&&!s.hits){
            NSHashTable *visited=[NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
            for(UIView *host in hosts){
                InspectAX(host,root,&s,visited);
                if(s.incomplete||s.hits>1)break;
            }
        }
        if(!Usable(root,&s)){
            if(s.incomplete||s.hits){
                Count(&Rejected);
                LastRejection=s.reason?:(s.hits>1?@"duplicate":(s.ax?@"ax-geometry":@"view-geometry"));
            }else Count(&Unavailable);
            Remove();return;
        }
        Count(s.ax?&AXHits:&ViewHits);
        if(!line.length||!root.window.isKeyWindow||![line isEqual:YMCNowLyricsPlayerLine()]){Remove();return;}
        // Never replace a host-owned value or action. Remove our noninteractive
        // one-line surface on a gap, transition, lost identifier or switch-off.
        if(Projection.superview!=s.owner){
            Remove();
            Projection=[[UILabel alloc]initWithFrame:s.frame];
            Projection.accessibilityIdentifier=@"ymc.player.synced.line";
            Projection.userInteractionEnabled=NO;Projection.isAccessibilityElement=NO;
            Projection.accessibilityElementsHidden=YES;
            Projection.opaque=YES;Projection.backgroundColor=UIColor.secondarySystemBackgroundColor;
            Projection.textColor=UIColor.labelColor;
            Projection.numberOfLines=1;Projection.adjustsFontSizeToFitWidth=YES;
            Projection.minimumScaleFactor=.8;Projection.lineBreakMode=NSLineBreakByTruncatingTail;
            Projection.clipsToBounds=YES;
            [s.owner addSubview:Projection];
        }
        if(!CGRectEqualToRect(Projection.frame,s.frame))Projection.frame=s.frame;
        CGFloat size=MIN(17,s.frame.size.height*.74);
        if(fabs(Projection.font.pointSize-size)>.01)
            Projection.font=[UIFont systemFontOfSize:size weight:UIFontWeightMedium];
        if(![Projection.text isEqual:line]){Projection.text=line;Count(&Shown);}
    }@finally{Probing=NO;}
}
void YMCPlayerSubtitleInstall(void){
    YMCNativeGlassSetPlayerSubtitleHandler(^(UIView *root){Refresh(root);});
}
NSString *YMCPlayerSubtitleDiagnostics(void){
    return [NSString stringWithFormat:@"Строка в плеере · проверок %lu · UIView %lu · AX %lu · нет ID %lu · неоднозначно или вне границ %lu · показано %lu · последний отказ %@",
        (unsigned long)Checks,(unsigned long)ViewHits,(unsigned long)AXHits,(unsigned long)Unavailable,(unsigned long)Rejected,(unsigned long)Shown,LastRejection];
}
