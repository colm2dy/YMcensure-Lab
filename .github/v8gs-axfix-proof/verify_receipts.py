#!/usr/bin/env python3
"""Validate combined V8GS three-route simulator receipts only; no native actions."""
from pathlib import Path
import argparse,re
def main():
    cli=argparse.ArgumentParser()
    cli.add_argument('proof',type=Path,help='fresh output of the combined fixture runner')
    args=cli.parse_args();p=args.proof
    nonces=[]
    required=('single 3-option radio selector','default original untouched','actual mounted route/rollback','same V9 lyrics owner','canonical defaults','full original menu')
    for stage,mode,gesture in (('fresh','oled','pass'),('restore','stock','covered-by-fresh'),('large-stock','stock','covered-by-fresh')):
        receipt=(p/(stage+'.txt')).read_text().strip()
        expr=(r'PASS synthetic route host only · mode='+mode+r' · stage='+stage+r' token=([A-Za-z0-9-]{12,80}) · gestureSafety='+gesture+r' · .+')
        m=re.fullmatch(expr,receipt)
        if not m or not all(part in receipt for part in required):
            raise ValueError('Missing/wrong acceptance stage, mode or gestureSafety: '+stage)
        nonces.append(m.group(1))
        print('PASS receipt',stage,mode,'gestureSafety='+gesture)
    if len(nonces)!=3 or len(set(nonces))!=3:
        raise ValueError('Reused launch nonce')
    print('PASS three fresh acceptance receipts; synthetic simulator evidence only, no screenshots or real host proof')
if __name__=='__main__':main()
