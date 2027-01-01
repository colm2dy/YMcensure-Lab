#!/usr/bin/env python3
"""Offline verification. No SDK, repository scripts, services, media or packaging."""
import argparse
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
IOS = ROOT / "ios-tweak"

def check_routes():
    menu = (IOS / "YMCUI.m").read_text()
    local = (IOS / "YMCLocalPlayerVC.m").read_text()
    panel = (IOS / "YMCAuraPanel.m").read_text()
    audio = (IOS / "YMCAuraAudio.m").read_text()
    art = (IOS / "YMCAuraArtwork.m").read_text()
    state = (IOS / "YMCLabState.m").read_text()
    assert '@[@"Обзор",@"Вид",@"Тексты",@"Данные"]' in menu
    assert "gAuraButtons = @[artButton,cloudButton]" in menu
    for route, key, button, card, action in (
        ("Обзор", "soundcloud", "cloudButton", "quickCard", "YMCAuraSearchURL("),
        ("Вид", "cover", "artButton", "appearanceCard", "YMCOpenCoverSettings(gRoot, done)")):
        assert f'{button}.accessibilityIdentifier = @"ymc.menu.{key}"' in menu
        pages = menu.split("gMenuSections=@[", 1)[1].split("];", 1)[0].strip().splitlines()
        assert card in pages[["Обзор", "Вид", "Тексты", "Данные"].index(route)]
        definition = re.search(r"UIView \*" + card + r"=GlassGroup\((.*)\);", menu).group(1)
        if card == "appearanceCard":
            assert definition == "appearanceRows" and "appearanceRows insertObject:artButton" in menu
        else:
            assert button in definition
        assert action in menu.split("- (void)openAura:", 1)[1].split("- (void)lyricsSource:", 1)[0]
        print(f"PASS static route: {route} -> {key}")
    assert "Своя обложка меню" in menu and "Живая обложка" not in menu
    assert "ymc.menu.eq" not in menu and "YMCOpenFileEqualizer(gRoot" not in menu
    assert "action:@selector(openAura:)" in menu and "gAuraObserver=nil" in menu
    assert "choice != 1" in menu and "gDialogActionSerial != serial" in menu
    assert "YSMusic-HeadlineBold" in menu and "Экспериментально: работа на iOS не подтверждена" in menu
    assert "YMCAuraShouldMove(state)" in art and "NSProcessInfoPowerStateDidChangeNotification" in art
    assert "NSDataWritingFileProtectionComplete" in art and "NSURLIsExcludedFromBackupKey" in art
    assert "startAccessingSecurityScopedResource" in art and "stopAccessingSecurityScopedResource" in art
    assert "YMCAuraEQProcess(" in audio and "YMCAuraHeadroom(" in audio and "check.length == frames" in audio
    assert 'initForOpeningContentTypes:types asCopy:NO' in panel and 'initForExportingURLs:@[self.result.file] asCopy:YES' in panel
    assert "self.coverColors=YMCAuraColors(art)" in local and "self.audio.isPlaying" in local
    assert "YMCOpenFileEqualizer(self, source" in local and "swapPausedTrack:" in local
    assert "![identifier isEqual:self.currentID]" in local and "self.eqFile = result" in local
    assert '@"motion":@0' in state and state.count('@"accent",@"motion"') == 2
    for name in ("build.sh", "../lab-preview/build-simulator.sh", "../glass-preview/run-panel.sh"):
        sources = (IOS / name).read_text()
        for module in ("YMCAuraArtwork.m", "YMCAuraAudio.m", "YMCAuraPanel.m"):
            assert sources.count(module) == 1, (name, module)
        for framework in ("ImageIO", "UIKit", "QuartzCore", "AVFoundation", "UniformTypeIdentifiers"):
            assert "-framework " + framework in sources
    build = (IOS / "build.sh").read_text()
    assert "YMCLocalPlayerVC.m" not in build
    modules = "\n".join(f.read_text() for f in IOS.glob("YMCAura*.[mh]"))
    for unwanted in ("AVAudioSession", "MPNowPlayingInfoCenter", "NSURLSession", "UIPasteboard",
                     "method_exchangeImplementations", "NSClassFromString", "dlsym(", "AVAudioEngine",
                     "AVPlayerItem", "installTapOnBus:", "NSURLRequest", "UIAppFonts"):
        assert unwanted not in modules, unwanted
    assert "Copyright © 2026 fuckmmw" in panel
    print("PASS static wiring, guards, attribution and build source lists")
    print("NOT RUN by this script: Apple SDK compilation, UIKit event delivery, document providers, device audio or IPA")

def run(sanitize):
    if not __debug__:
        raise SystemExit("Assertions required; run without -O")
    sets = ["test_aura_core", "test_aura_eq", "test_menu_preset", "test_sheet_flick",
            "test_capsule_geometry", "test-import-state", "test_lab_rules"]
    flags = ["-std=c11", "-O2", "-Wall", "-Wextra", "-Werror", "-I", str(IOS)]
    if sanitize:
        flags += ["-O1", "-fno-omit-frame-pointer", "-fsanitize=address,undefined", "-fno-sanitize-recover=all"]
    with tempfile.TemporaryDirectory(prefix="ymc-local-") as work:
        for name in sets:
            src = IOS / "tests" / (name + ".c")
            target = Path(work) / name
            subprocess.run([os.environ.get("CC", "cc"), *flags, str(src), "-lm", "-o", str(target)], check=True)
            subprocess.run([str(target)], check=True)
    check_routes()

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--sanitize", action="store_true")
    run(parser.parse_args().sanitize)
