"""Static contract check only. UIKit hit testing still requires iOS."""
from pathlib import Path
root=Path(__file__).resolve().parents[1]
g=(root/'YMCNativeGlass.m').read_text()
ui=(root/'YMCUI.m').read_text()
dock=g[g.index('// Exact fullscreen player only.'):g.index('void YMCNativeGlassSetPlayerMenuHandlers')]
def ordered(text,*pieces):
    start=0
    for piece in pieces:
        assert piece in text[start:], piece
        start=text.index(piece,start)+len(piece)
ordered(g,'if(IsBackgroundProbeControllerName(name))PlayerMenuAppeared(vc.view);','Schedule(vc.view);')
ordered(g,'static void Schedule(UIView *root)','YMCNativeGlassStyleTree(v)')
ordered(g,'void YMCNativeGlassStyleTree(UIView *root)','PlayerMenuReconcile(root);','if(!NativeGlassAllowed())return;')
ordered(dock,'BOOL clear=valid && PlayerMenuHits(root,frame,nil)==9','YMCSlotClearForMount','button.accessibilityLabel','YMCNativeGlassPlayerMenuButton(scene)==a','PlayerMenuMountGeometry(PlayerMenuMount,YES)','PlayerMenuOpen(scene)','[root addSubview:button]','if(!PlayerMenuMountGeometry(m,YES))','m.verified=YES','if(PlayerMenuChanged)PlayerMenuChanged();')
ordered(dock,'[w hitTest:', 'if(hit==button)hits++','b.userInteractionEnabled=NO','PlayerMenuHits(root,b.frame,nil)','b.userInteractionEnabled=YES','if(underlying!=9)return NO','PlayerMenuHits(root,b.frame,b)','[root bringSubviewToFront:b]','YMCSlotReady(')
ordered(ui,'YMCNativeGlassSetPlayerMenuHandlers(', 'SetSheetOpen(YES);','LayoutPill();')
assert 'gPillHost.hidden=gSheetOpen||gSheetTransitionPending||YMCNativeGlassPlayerMenuButton(gWindow.windowScene)!=nil' in ui
assert 'PlayerMenuRoot=nil;' in dock and '[PlayerMenuMonitor invalidate]' in dock
assert 'root.subviews.lastObject==b' not in dock and 'NSRunLoopCommonModes' in dock
assert 'scroll.dragging||scroll.decelerating' in dock
assert 'PlayerMenuMountGeometry' not in dock.split('UIView *YMCNativeGlassPlayerMenuButton',1)[1].split('static void PlayerMenuUnmount',1)[0]
assert 'insertArrangedSubview' not in dock and 'UIStackView' not in dock and 'PlayerMenuFindAnchors' not in g
ordered(g,'if(mini ? CapsuleHasMaterial(v)', 'if(mini)MiniRim(v,YES);','NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative)')
for marker in ['mask.fillColor=UIColor.clearColor','rim.userInteractionEnabled=NO','rim.accessibilityElementsHidden=YES','wash.badge=YES','UIAccessibilityDarkerSystemColorsEnabled()', 'UIAccessibilityIsReduceMotionEnabled()', 'NSProcessInfoThermalStateSerious','MPMediaItemPropertyArtwork']:
    assert marker in g,marker
print('PASS static Maple appearance -> scoped root -> 9 hits -> menu action -> floating fallback, native mini rim and accessibility gates')
