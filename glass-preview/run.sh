#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# Clear prior backdrop artifacts before any build/runtime or test failure
# can expose them as fresh evidence in an always-uploaded summary.
mkdir -p build/screens
# Original baseline captures must also never be stale on a failed run.
rm -f build/screens/before.png build/screens/after.png
for stage in off-before on off-after; do
    rm -f "build/screens/backdrop-$stage.png" "build/screens/backdrop-$stage.json" "build/screens/backdrop-$stage-not-settled.json"
    for attempt in 1 2 3; do
        rm -f "build/screens/backdrop-$stage-attempt-$attempt-prior.png" "build/screens/backdrop-$stage-attempt-$attempt-current.png" "build/screens/backdrop-$stage-attempt-$attempt-samples.json"
    done
done
rm -f "build/screens/backdrop-pixel-report.json" "build/screens/backdrop-not-covered.json" "build/screens/backdrop-reader-self-test.json"
for xcode in /Applications/Xcode_26*.app; do
  [[ ! -d "$xcode/Contents/Developer" ]] || export DEVELOPER_DIR="$xcode/Contents/Developer"
done
xcodebuild -version
# Resolve the selected Xcode's simulator tool once, outside capture deadlines.
simctl=$(xcrun --find simctl)
[[ -x "$simctl" ]]
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
out="$PWD/build/YMcensureGlassPreview.app"
mkdir -p "$out" build/screens
cp Info.plist "$out/Info.plist"
xcrun --sdk iphonesimulator clang -arch "$(uname -m)" -isysroot "$sdk" -mios-simulator-version-min=15.0 -fobjc-arc -Wall -DYMC_GLASS_TESTING=1 -framework UIKit -framework Foundation -framework QuartzCore -framework CoreGraphics GlassMain.m ../ios-tweak/YMCNativeGlass.m ../ios-tweak/YMCTheme.m -o "$out/YMcensureGlassPreview"
codesign --force --sign - "$out"
udid=$("$simctl" list devices available -j | python3 -c 'import json,sys; d=json.load(sys.stdin)["devices"]; vs=sorted((k for k in d if ".iOS-" in k),key=lambda k:tuple(map(int,k.split(".iOS-")[1].split("-"))),reverse=True); picks=[x for k in vs for x in d[k] if x.get("isAvailable") and "iPhone" in x["name"]]; assert picks; print(next((x for x in picks if "17 Pro" in x["name"]),picks[0])["udid"])')
"$simctl" boot "$udid" || true
"$simctl" bootstatus "$udid" -b
"$simctl" status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 --cellularMode active --cellularBars 4 --batteryState discharging --batteryLevel 100
bundle=com.ymcensure.glass.preview
"$simctl" install "$udid" "$out"
container=$("$simctl" get_app_container "$udid" "$bundle" data)
for name in before after; do
    "$simctl" terminate "$udid" "$bundle" || true
    rm -f "$container/Documents/glass-test-passed"
    "$simctl" launch "$udid" "$bundle" "--$name"
    for i in {1..20}; do [[ -f "$container/Documents/glass-test-passed" ]] && break; sleep 1; done
    if [[ ! -f "$container/Documents/glass-test-passed" ]]; then
        "$simctl" spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
        echo "Glass preview assertions did not complete"
        exit 1
    fi
    cat "$container/Documents/glass-test-passed"
    sleep 2
    "$simctl" io "$udid" screenshot "build/screens/$name.png"
    if [[ ! -s "build/screens/$name.png" ]]; then
        echo "Original host $name screenshot is missing or empty"
        exit 1
    fi
done

# One further SAME-process capture on iOS 26+: a synthetic ordinary host
# with the existing opt-in backdrop probe's test admission, no real app data.
# Always discard old synthetic evidence, even when the runtime gate skips
# this capture on a later invocation in the same workspace.
for stage in off-before on off-after; do
    rm -f "$container/Documents/backdrop-$stage.ready.json" "$container/Documents/backdrop-$stage.ack"
done
rm -f "$container/Documents/backdrop-complete"
capture_supported=$("$simctl" list devices available -j | python3 -c 'import json,sys; devices=json.load(sys.stdin)["devices"]; udid=sys.argv[1]; print("yes" if any(int(k.split(".iOS-")[1].split("-")[0])>=26 and any(x["udid"]==udid for x in v) for k,v in devices.items() if ".iOS-" in k) else "no")' "$udid")
if [[ "$capture_supported" == yes ]]; then
    # Compile before arming the time-limited visual probe, not while awaiting
    # a stage marker/ack. Same binary handles settling and final assertions.
    # Optimize the full PNG CRC/decode checker without disabling check()/throws.
    xcrun swiftc -O -framework AppKit -framework ImageIO BackdropProbePixels.swift -o build/backdrop-probe-pixels
    build/backdrop-probe-pixels --self-test | tee build/screens/backdrop-reader-self-test.json
    # Keep every report, but don't stream large JSON through the runner while
    # a real fixture state is waiting for its bounded acknowledgment.
    finish_backdrop_capture() {
        local result=$? stage attempt report
        trap - EXIT
        if (( result != 0 )); then "$simctl" terminate "$udid" "$bundle" >/dev/null 2>&1 || true; fi
        for stage in off-before on off-after; do
            for attempt in 1 2 3; do
                report="build/screens/backdrop-$stage-attempt-$attempt-samples.json"
                if [[ -f "$report" ]] && ! cat "$report"; then
                    # Preserve a previous failure, and never turn a logging error into green.
                    if (( result == 0 )); then result=1; fi
                fi
            done
        done
        exit "$result"
    }
    trap finish_backdrop_capture EXIT
    "$simctl" terminate "$udid" "$bundle" || true
    "$simctl" launch "$udid" "$bundle" "--backdrop-capture"
    for stage in off-before on off-after; do
        marker="$container/Documents/backdrop-$stage.ready.json"
        for i in {1..50}; do [[ -s "$marker" ]] && break; sleep .2; done
        if [[ ! -s "$marker" ]]; then
            "$simctl" spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
            echo "Backdrop capture did not reach stage $stage"
            exit 1
        fi
        cp "$marker" "build/screens/backdrop-$stage.json"
        # Like the original before/after screenshots, allow the actual
        # compositor two seconds after readiness. A bounded second-frame
        # check verifies settling; only different successive frames can
        # retry. A stable wrong source/palette fails immediately.
        # Cold simulator screenshot transport can exceed the old host budget
        # before the real probe is armed. Only that baseline gets more time;
        # the armed/restored stages retain their original bounds.
        stage_budget=10
        [[ "$stage" != off-before ]] || stage_budget=20
        stage_started=$SECONDS
        stage_deadline=$((stage_started+stage_budget))
        accepted=no
        for attempt in 1 2 3; do
            if [[ "$attempt" == 1 ]]; then sleep 2; else sleep .4; fi
            if (( SECONDS >= stage_deadline )); then break; fi
            prefix="backdrop-$stage-attempt-$attempt"
            prior="$prefix-prior.png"
            current="$prefix-current.png"
            evidence="build/screens/$prefix-samples.json"
            # Retain ALL real pairs, including the first failed pair.
            "$simctl" io "$udid" screenshot "build/screens/$prior"
            sleep .35
            "$simctl" io "$udid" screenshot "build/screens/$current"
            status=0
            build/backdrop-probe-pixels --stage-check build/screens "$stage" "$prior" "$current" > "$evidence" || status=$?
            echo "Backdrop stage $stage attempt $attempt: analyzer status=$status, host elapsed=$((SECONDS-stage_started))s / ${stage_budget}s"
            if [[ "$status" == 0 ]] && (( SECONDS < stage_deadline )); then
                # Preserve the exact accepted immutable PNG under both names
                # without copying its entire payload inside the deadline.
                ln "build/screens/$current" "build/screens/backdrop-$stage.png"
                accepted=yes
                break
            fi
            if [[ "$status" != 75 ]]; then
                echo "Backdrop stage $stage has stable incorrect/invalid evidence or missed deadline; not retrying"
                break
            fi
            echo "Backdrop stage $stage attempt $attempt still unsettled"
            if (( SECONDS >= stage_deadline )); then break; fi
        done
        if [[ "$accepted" != yes ]] || (( SECONDS >= stage_deadline )); then
            printf '{"result":"FAIL","stage":"%s","reason":"No accepted stable, calibrated actual capture within bounded stage; see retained pairs and sampled colors."}\n' "$stage" > "build/screens/backdrop-$stage-not-settled.json"
            "$simctl" terminate "$udid" "$bundle" || true
            exit 1
        fi
        # Do not advance the actual UIKit fixture until the accepted
        # full-window screenshot has been sampled and retained.
        touch "$container/Documents/backdrop-$stage.ack"
        # Publishing the acknowledgment can itself be delayed on a busy runner.
        if (( SECONDS >= stage_deadline )); then
            rm -f "$container/Documents/backdrop-$stage.ack"
            printf '{"result":"FAIL","stage":"%s","reason":"Acknowledgment publication exceeded bounded stage."}\n' "$stage" > "build/screens/backdrop-$stage-not-settled.json"
            "$simctl" terminate "$udid" "$bundle" || true
            exit 1
        fi
    done
    for i in {1..50}; do [[ -s "$container/Documents/backdrop-complete" ]] && break; sleep .2; done
    if [[ ! -s "$container/Documents/backdrop-complete" ]]; then
        "$simctl" spawn "$udid" log show --last 2m --style compact --predicate 'process == "YMcensureGlassPreview"' | tail -100 || true
        echo "Backdrop capture post-capture assertions did not complete"
        exit 1
    fi
    cat "$container/Documents/backdrop-complete"
    final_status=0
    build/backdrop-probe-pixels build/screens > build/screens/backdrop-pixel-report.json || final_status=$?
    cat build/screens/backdrop-pixel-report.json
    if [[ "$final_status" != 0 ]]; then exit "$final_status"; fi
else
    printf '%s\n' '{"result":"NOT COVERED","reason":"Synthetic backdrop visual probe requires iOS 26 or newer; earlier host regression tests ran."}' > build/screens/backdrop-not-covered.json
    cat build/screens/backdrop-not-covered.json
fi
