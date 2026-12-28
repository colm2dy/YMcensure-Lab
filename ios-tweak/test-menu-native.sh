#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 -isysroot "$sdk" -fsyntax-only -fobjc-arc -fblocks -Wno-deprecated-declarations YMCUI.m
echo 'PASS native UIKit syntax (arm64 iOS)'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
python3 - "$tmp/probe.m" <<'PY'
from pathlib import Path
import sys
s=Path('YMCUI.m').read_text()
a=s.index('static NSNumber *MenuPresetNumber')
b=s.index('static NSString *EncodeMenuPreset',a)
Path(sys.argv[1]).write_text('''#import <Foundation/Foundation.h>
#import "YMCMenuPreset.h"
#include <assert.h>
#include <stdio.h>
'''+s[a:b]+'''
int main(void){@autoreleasepool{
    YMCMenuPreset p;
    assert(DecodeMenuPreset(@"{\\"version\\":1,\\"transparency\\":0.65,\\"dock\\":-1,\\"position\\":[0.2,0.8]}",&p));
    assert(fabs(p.transparency-.65)<.00001&&p.dock==-1&&p.hasPosition&&fabs(p.x-.2)<.00001);
    assert(DecodeMenuPreset(@"{\\"version\\":1,\\"transparency\\":0.5,\\"dock\\":0,\\"position\\":null}",&p)&&!p.hasPosition);
    NSArray *bad=@[@"", @"not json",@"[]", @"{}", @"{\\"version\\":2,\\"transparency\\":0.5,\\"dock\\":0,\\"position\\":null}",@"{\\"version\\":1,\\"transparency\\":true,\\"dock\\":0,\\"position\\":null}",@"{\\"version\\":1,\\"transparency\\":1.1,\\"dock\\":0,\\"position\\":null}",@"{\\"version\\":1,\\"transparency\\":0.5,\\"dock\\":1.5,\\"position\\":null}",@"{\\"version\\":1,\\"transparency\\":0.5,\\"dock\\":0,\\"position\\":[0.2,1.1]}",@"{\\"version\\":1,\\"transparency\\":0.5,\\"dock\\":0,\\"position\\":null,\\"token\\":\\"ignored\\"}",@"{\\"version\\":1,\\"transparency\\":0.5,\\"dock\\":0,\\"unknown\\":null}"];
    for(NSString *s in bad)assert(!DecodeMenuPreset(s,&p));
    puts("PASS native appearance preset decoder: accepted presets, rejected malformed/unknown/range/boolean inputs");
    return 0;
}}
''')
PY
xcrun --sdk macosx clang -fobjc-arc -I "$PWD" -framework Foundation "$tmp/probe.m" -o "$tmp/probe"
"$tmp/probe"
