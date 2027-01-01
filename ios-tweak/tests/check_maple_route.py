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
ordered(dock,'PlayerMenuHits(root,frame,nil)!=9','button.accessibilityLabel','YMCNativeGlassPlayerMenuButton(scene)==a','PlayerMenuOpen(scene)','[root addSubview:button]','if(!PlayerMenuMountGeometry(m))','m.verified=YES','if(PlayerMenuChanged)PlayerMenuChanged();')
ordered(dock,'[w hitTest:', 'if(hit==button)hits++','YMCSlotReady(', 'PlayerMenuHits(root,b.frame,b)','m.verified && m.button.window.windowScene==scene && PlayerMenuMountGeometry(m)')
ordered(ui,'YMCNativeGlassSetPlayerMenuHandlers(', 'SetSheetOpen(YES);','LayoutPill();')
assert 'gPillHost.hidden=YMCNativeGlassPlayerMenuButton(gWindow.windowScene)!=nil' in ui
assert 'PlayerMenuRoot=nil;' in dock and '[m.monitor invalidate]' in dock
assert 'insertArrangedSubview' not in dock and 'UIStackView' not in dock and 'PlayerMenuFindAnchors' not in g
ordered(g,'if(mini ? CapsuleHasMaterial(v)', 'if(mini)MiniRim(v,YES);','NoteOutcome(identifier,YMCGlassOutcomeAlreadyNative)')
for marker in ['mask.fillColor=UIColor.clearColor','rim.userInteractionEnabled=NO','rim.accessibilityElementsHidden=YES','wash.badge=YES','UIAccessibilityDarkerSystemColorsEnabled()', 'UIAccessibilityIsReduceMotionEnabled()', 'NSProcessInfoThermalStateSerious','MPMediaItemPropertyArtwork']:
    assert marker in g,marker
print('PASS static Maple appearance -> scoped root -> 9 hits -> menu action -> floating fallback, native mini rim and accessibility gates')
