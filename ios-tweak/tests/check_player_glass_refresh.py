"""Static source wiring only. UIKit scope and material remain native-test-only."""
from pathlib import Path
src=(Path(__file__).resolve().parents[1]/"YMCNativeGlass.m").read_text()
def section(a,b):
    return src.split(a,1)[1].split(b,1)[0]
scope=section("static UIView *ActivePlayerRootForView(","// Explicit, local, memory-only diagnostic")
assert "ActivePlayerRoots containsObject" in scope and "window.isKeyWindow" in scope
assert "UISceneActivationStateForegroundActive" in scope and "YMCPlayerGlassScopeVisible" in scope
target=section("static NSString *Target(","static BOOL Fits(")
assert "PlayerSettingIDs() containsObject:identifier" in target and "ActivePlayerRootForView(view)" in target
look=section("static void ScanPlayerRow(","static void PlayerMenuReconcile(UIView *root);")
assert "depth>14" in look and "NSUInteger budget=900" in look
assert "PlayerSettingIDs() containsObject:v.accessibilityIdentifier" in look and "YMCStyleNativeControl(v)" in look
assert all(x not in look for x in ["accessibilityLabel", "accessibilityValue", "hitTest:", "addSubview:", "PlayerMenuReconcile(", "MPNowPlayingInfoCenter"])
prune=section("static void PrunePlayerRowStyles(","static void Record(")
assert "state.playerSetting" in prune and "ActivePlayerRootForView(v)!=state.playerScope" in prune
assert "Restore(v)" in prune and "RestorePlayerRowForRoot(root)" in prune
monitor=section("static void PlayerMenuStartMonitor(","static void PlayerMenuAppeared(")
assert "YMCPlayerGlassRefreshDue" in monitor and "RefreshPlayerRow(root)" in monitor
assert "ActivePlayerRootForView(root)==root" in monitor
layout=section("SEL layout=@selector(viewDidLayoutSubviews);","SEL appear=@selector(viewDidAppear:)")
assert "RememberPlayerRoot(vc.view)" in layout and "ActivatePlayerRoot(" not in layout
appear=section("SEL appear=@selector(viewDidAppear:);","static void HookView(")
assert "ActivatePlayerRoot(vc.view)" in appear
assert "DeactivatePlayerRoot(vc.viewIfLoaded)" in appear
assert "PlayerMenuDisappeared(vc.viewIfLoaded)" in appear
print("PASS static player row: exact recognized IDs, appearance-owned scope, bounded row-only refresh, no extra button/AX lookup, lifecycle cleanup")
