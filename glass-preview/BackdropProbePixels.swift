// Real simctl full-window PNGs from one synthetic backdrop capture process.
// Only fixed interior sample regions; no user data, opacity estimation or
// assertion about the closed-source application's rendering.
import AppKit
import Foundation

struct Marker: Decodable {
    let stage: String
    let probeRunning: Bool
    let viewport: [Double]
    let rootRect: [Double]
    let backgroundRect: [Double]
    let artworkRect: [Double]
    let buttonRects: [[Double]]
    let buttonIDs: [String]
    let style: Int
    let contrast: Int
    let displayScale: Double
    let contentSize: String
}

enum CheckError: Error, CustomStringConvertible {
    case failure(String)
    var description: String {
        switch self { case .failure(let message): return message }
    }
}

func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckError.failure(message) }
}

func rect(_ v: [Double]) throws -> CGRect {
    try check(v.count == 4 && v.allSatisfy(\.isFinite) && v[2] > 0 && v[3] > 0, "Invalid marker rect")
    return CGRect(x: CGFloat(v[0]), y: CGFloat(v[1]), width: CGFloat(v[2]), height: CGFloat(v[3]))
}

struct Capture {
    let marker: Marker
    let bitmap: NSBitmapImageRep
}

func load(_ stage: String, _ folder: URL, pngName: String? = nil) throws -> Capture {
    let prefix = folder.appendingPathComponent("backdrop-" + stage)
    let marker = try JSONDecoder().decode(Marker.self, from: Data(contentsOf: prefix.appendingPathExtension("json")))
    try check(marker.stage == stage && marker.probeRunning == (stage == "on"), "Stage metadata mismatch")
    let png = pngName.map { folder.appendingPathComponent($0) } ?? prefix.appendingPathExtension("png")
    guard let bitmap = NSBitmapImageRep(data: try Data(contentsOf: png)) else {
        throw CheckError.failure("Missing/unreadable real screenshot " + stage)
    }
    return Capture(marker: marker, bitmap: bitmap)
}

func sameGeometry(_ a: Marker, _ b: Marker) -> Bool {
    a.viewport == b.viewport && a.rootRect == b.rootRect && a.backgroundRect == b.backgroundRect &&
    a.artworkRect == b.artworkRect && a.buttonRects == b.buttonRects && a.buttonIDs == b.buttonIDs &&
    a.style == b.style && a.contrast == b.contrast && a.displayScale == b.displayScale && a.contentSize == b.contentSize
}

// Same 7x7 interior grid as before. Report the actual sampled bitmap
// coordinates so a failed retained screenshot can be investigated.
func sampleCoordinates(_ capture: Capture, _ region: CGRect) throws -> [[Int]] {
    let marker = capture.marker
    let viewport = try rect(marker.viewport)
    let scaleX = Double(capture.bitmap.pixelsWide) / Double(viewport.width)
    let scaleY = Double(capture.bitmap.pixelsHigh) / Double(viewport.height)
    try check(abs(scaleX - scaleY) < 0.05 && abs(scaleX-marker.displayScale) < 0.05 &&
              abs(scaleY-marker.displayScale) < 0.05, "Viewport/image scale or orientation mismatch")
    try check(viewport.contains(region), "Sample region outside viewport")
    var result: [[Int]] = []
    for y in 1...7 {
        for x in 1...7 {
            let px = Int((Double(region.minX + region.width * CGFloat(x) / 8 - viewport.minX) * scaleX).rounded(.down))
            let py = Int((Double(region.minY + region.height * CGFloat(y) / 8 - viewport.minY) * scaleY).rounded(.down))
            try check(px >= 0 && py >= 0 && px < capture.bitmap.pixelsWide && py < capture.bitmap.pixelsHigh, "Sample outside bitmap")
            result.append([px, py])
        }
    }
    return result
}
// NSBitmapImageRep uses top-left bitmap coordinates for colorAt(x:y:).
func samples(_ capture: Capture, _ region: CGRect) throws -> [[Double]] {
    var result: [[Double]] = []
    for p in try sampleCoordinates(capture, region) {
        guard let c = capture.bitmap.colorAt(x: p[0], y: p[1])?.usingColorSpace(.sRGB),
              c.alphaComponent >= 0.99 else { throw CheckError.failure("Invalid sample pixel") }
        let channels = [Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent)]
        try check(channels.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 }, "Invalid sRGB components")
        result.append(channels.map { $0 * 255 })
    }
    return result
}

func deltas(_ a: [[Double]], _ b: [[Double]]) throws -> [Double] {
    try check(a.count == 49 && b.count == 49, "Incomplete sample grid")
    return zip(a, b).map { pair in zip(pair.0, pair.1).map { channel in abs(channel.0 - channel.1) }.max()! }
}

func median(_ a: [Double]) -> Double { a.sorted()[a.count / 2] }

// The off baseline must actually sample the authored opaque surfaces.
// At least the required number of points must match each known fill
// within four sRGB code values; remaining points may be blended edges
// or the black SF glyph, but never a color outside the authored palette's
// per-channel range (plus the same tolerance). Every point is still
// compared to the exact same point in both subsequent captures.
func calibratedBaseline(_ values: [[Double]], palette: [[Double]], minimumAnchors: [Int], label: String) throws -> [Int] {
    try check(values.count == 49 && palette.count == minimumAnchors.count &&
              !palette.isEmpty && palette.allSatisfy { $0.count == 3 }, "Invalid calibrated palette")
    let codes = palette.map { $0.map { $0 * 255 } }
    let tolerance = 4.0
    var counts = Array(repeating: 0, count: codes.count)
    for pixel in values {
        try check(pixel.count == 3, "Incomplete calibrated pixel")
        for i in codes.indices {
            if zip(pixel, codes[i]).allSatisfy({ abs($0.0 - $0.1) <= tolerance }) { counts[i] += 1 }
        }
        for channel in 0..<3 {
            let componentValues = codes.map { $0[channel] }
            try check(pixel[channel] >= componentValues.min()! - tolerance &&
                      pixel[channel] <= componentValues.max()! + tolerance,
                      "Off baseline sampled a color outside the authored palette: " + label)
        }
    }
    for i in counts.indices {
        try check(counts[i] >= minimumAnchors[i], "Insufficient authored opaque fill samples: " + label + " palette index " + String(i))
    }
    return counts
}

let expectedRootRGB = [0.25 * 255, 0.10 * 255, 0.15 * 255]
let authoredArt = [[0.35, 0.48, 0.55], [0.78, 0.72, 0.40]]
let authoredButton = [[0.88, 0.84, 0.25], [0.0, 0.0, 0.0]]

func calibratedPassive(_ values: [[Double]], _ index: Int, _ label: String) throws -> [Int] {
    if index == 0 {
        let anchors = try calibratedBaseline(values, palette: authoredArt, minimumAnchors: [25, 8], label: label)
        try check(anchors.reduce(0, +) >= 37, "Off artwork has too few opaque authored-fill samples")
        return anchors
    }
    return try calibratedBaseline(values, palette: authoredButton, minimumAnchors: [20, 0], label: label)
}

func verifiedRegions(_ marker: Marker) throws -> (CGRect, [CGRect]) {
    try check(marker.displayScale.isFinite && marker.displayScale > 0 && marker.buttonIDs ==
              ["big_player_component_prev_button", "big_player_component_play_pause_button", "big_player_component_next_button"] &&
              marker.buttonRects.count == 3, "Missing expected native fixture controls")
    let viewport = try rect(marker.viewport), root = try rect(marker.rootRect)
    try check(viewport.height > viewport.width && viewport.contains(root) && root.width >= viewport.width * 0.95 && root.height >= viewport.height * 0.95,
              "Capture root not near full window")
    let bg = try rect(marker.backgroundRect)
    let passive = try ([marker.artworkRect] + marker.buttonRects).map(rect)
    try check(root.contains(bg) && passive.allSatisfy { root.contains($0) && !$0.intersects(bg) },
              "Background sample is not disjoint from original opaque content")
    return (bg, passive)
}

func emitJSON(_ report: [String: Any]) throws {
    let json = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    print(String(data: json, encoding: .utf8)!)
}

func channelSummary(_ pixels: [[Double]]) -> [String: Any] {
    var mins = [Double](), maxs = [Double](), medians = [Double]()
    for channel in 0..<3 {
        let values = pixels.map { $0[channel] }
        mins.append(values.min()!); maxs.append(values.max()!); medians.append(median(values))
    }
    return ["minRGB": mins, "maxRGB": maxs, "medianRGB": medians]
}

// A distinct settling check, not a repeat of a failed substantive test:
// exit 75 only if two actual frames differ at the same sample points.
// A stable but wrong source/palette or any malformed input fails closed.
func stageCheck(_ folder: URL, _ stage: String, _ priorName: String, _ currentName: String) throws -> Int32 {
    var report: [String: Any] = ["stage": stage, "priorPNG": priorName, "currentPNG": currentName,
        "scope": "Actual synthetic Simulator window, same-stage 7x7 interior samples.",
        "expectedRootRGBCodeValues": expectedRootRGB, "sourceTolerance": 4, "settledMaxDeltaTolerance": 2]
    var regions: [[String: Any]] = []
    do {
        try check(["off-before","on","off-after"].contains(stage), "Unknown capture stage")
        let prior = try load(stage, folder, pngName: priorName)
        let current = try load(stage, folder, pngName: currentName)
        let m = current.marker
        report["geometry"] = ["viewport": m.viewport, "rootRect": m.rootRect, "displayScale": m.displayScale,
                              "style": m.style, "contrast": m.contrast, "contentSize": m.contentSize,
                              "priorImage": [prior.bitmap.pixelsWide, prior.bitmap.pixelsHigh],
                              "currentImage": [current.bitmap.pixelsWide, current.bitmap.pixelsHigh],
                              "priorBitsPerSample": prior.bitmap.bitsPerSample, "currentBitsPerSample": current.bitmap.bitsPerSample] as [String: Any]
        try check(sameGeometry(prior.marker,current.marker) && prior.bitmap.pixelsWide == current.bitmap.pixelsWide &&
                  prior.bitmap.pixelsHigh == current.bitmap.pixelsHigh, "Stage captures differ in fixture or dimensions")
        let (bg, passive) = try verifiedRegions(m)
        let points = [bg] + passive
        var unsettled = false
        var calibrationFailures: [String] = []
        for (index, region) in points.enumerated() {
            let label = index == 0 ? "background" : (index == 1 ? "synthetic-artwork" : m.buttonIDs[index-2])
            let p = try samples(prior, region), c = try samples(current, region)
            let maxDelta = try deltas(p, c).max()!
            let coords = try sampleCoordinates(current, region)
            if maxDelta > 2 { unsettled = true }
            var detail: [String: Any] = ["region": label,
                "rect": [Double(region.minX), Double(region.minY), Double(region.width), Double(region.height)],
                "firstSamplePixel": coords.first!, "lastSamplePixel": coords.last!,
                "prior": channelSummary(p), "current": channelSummary(c), "sameStageMaxChannelDelta": maxDelta]
            if index == 0 {
                // All 49 actual background samples and both expected/actual
                // errors are useful to distinguish color/geometry/settling
                // on a later retained PNG review; no actual host data.
                detail["priorRGBCodeValues"] = p; detail["currentRGBCodeValues"] = c
                if stage != "on" {
                    let expected = Array(repeating: expectedRootRGB, count: 49)
                    let priorError = try deltas(p, expected).max()!, currentError = try deltas(c, expected).max()!
                    detail["priorKnownSourceMaxDelta"] = priorError
                    detail["currentKnownSourceMaxDelta"] = currentError
                    if priorError > 4 || currentError > 4 { calibrationFailures.append("Off screenshot background is not the known fixture root color") }
                }
            } else {
                let palette = index == 1 ? authoredArt : authoredButton
                detail["expectedPaletteRGBCodeValues"] = palette.map { $0.map { $0 * 255 } }
                do { detail["priorKnownFillAnchors"] = try calibratedPassive(p,index-1,label) }
                catch { calibrationFailures.append("Prior passive calibration: " + String(describing:error)) }
                do { detail["currentKnownFillAnchors"] = try calibratedPassive(c,index-1,label) }
                catch { calibrationFailures.append("Current passive calibration: " + String(describing:error)) }
            }
            regions.append(detail)
        }
        report["regions"] = regions
        report["calibrationFailures"] = calibrationFailures
        if unsettled {
            report["result"] = "UNSETTLED actual frames"
            try emitJSON(report)
            return 75
        }
        if !calibrationFailures.isEmpty {
            report["result"] = "FAIL stable but incorrect source or passive palette"
            try emitJSON(report)
            return 1
        }
        report["result"] = "PASS stable actual stage with calibrated opaque samples"
        try emitJSON(report)
        return 0
    } catch {
        report["result"] = "FAIL stage evidence invalid"
        report["reason"] = String(describing:error)
        report["regions"] = regions
        try emitJSON(report)
        return 1
    }
}

func main() throws {
    try check(CommandLine.arguments.count == 2, "Usage: BackdropProbePixels <screen folder>")
    let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let before = try load("off-before", folder), on = try load("on", folder), after = try load("off-after", folder)
    try check(sameGeometry(before.marker, on.marker) && sameGeometry(before.marker, after.marker),
              "Viewport/fixture/appearance/controls differ across captures")
    try check(before.bitmap.pixelsWide == on.bitmap.pixelsWide && before.bitmap.pixelsWide == after.bitmap.pixelsWide &&
              before.bitmap.pixelsHigh == on.bitmap.pixelsHigh && before.bitmap.pixelsHigh == after.bitmap.pixelsHigh,
              "Screenshot dimensions changed")
    let marker = before.marker
    let (bg, passive) = try verifiedRegions(marker)
    let b0 = try samples(before, bg), b1 = try samples(on, bg), b2 = try samples(after, bg)
    // Verify the source region really shows the known synthetic SDR color,
    // not wallpaper, status bar, another view, or unrelated artwork.
    let expected = Array(repeating: expectedRootRGB, count: 49)
    let sourceError = try deltas(b0, expected).max()!
    try check(sourceError <= 4, "Off screenshot background is not the known fixture root color")
    let changes = try deltas(b0, b1), reversions = try deltas(b0, b2)
    let changed = changes.filter { $0 >= 3 }.count
    try check(median(changes) >= 4 && changed >= 37, "Probe did not visibly change sampled background")
    try check(reversions.max()! <= 2, "Off-after background did not revert within two code values")
    var passiveSummary: [[String: Any]] = []
    for (index, region) in passive.enumerated() {
        let p0 = try samples(before, region), p1 = try samples(on, region), p2 = try samples(after, region)
        let label = index == 0 ? "synthetic-artwork" : marker.buttonIDs[index-1]
        // Exact authored named-sRGB base + circle colors, or yellow
        // controls with black glyphs. Counts are conservative for the
        // actual portrait 7x7 interior grid. Glyph samples need not land
        // on opaque black, but are bounded by the yellow/black palette.
        let anchors = try calibratedPassive(p0, index, label)
        let d1 = try deltas(p0, p1).max()!, d2 = try deltas(p0, p2).max()!
        try check(d1 <= 2 && d2 <= 2, "Opaque artwork/control sample changed: " + String(index))
        passiveSummary.append(["region": label, "offBaselineKnownFillAnchors": anchors,
                               "onMaxDelta": d1, "offAfterMaxDelta": d2])
    }
    let report: [String: Any] = [
        "result": "PASS actual same-window simulator backdrop off/on/off",
        "scope": "Synthetic plain root; 7x7 interior sRGB samples. Not host app, opacity, or whole-screen proof.",
        "backgroundOffKnownSourceMaxDelta": sourceError,
        "backgroundOnMedianMaxChannelDelta": median(changes),
        "backgroundOnSamplesAtLeastThreeCodeValues": changed,
        "backgroundOffAfterMaxChannelDelta": reversions.max()!,
        "passiveRegions": passiveSummary,
        "width": before.bitmap.pixelsWide, "height": before.bitmap.pixelsHigh
    ]
    try emitJSON(report)
}

do {
    let args = CommandLine.arguments
    if args.count == 6 && args[1] == "--stage-check" {
        exit(try stageCheck(URL(fileURLWithPath: args[2], isDirectory: true), args[3], args[4], args[5]))
    }
    try main()
} catch {
    // The per-stage JSONs already contain sampled actual and expected colors;
    // preserve a nonempty explicit failure result instead of a zero-byte file.
    try? emitJSON(["result": "FAIL backdrop pixel check", "reason": String(describing:error)])
    FileHandle.standardError.write(Data(("Backdrop probe pixel check failed: \(error)\n").utf8))
    exit(1)
}
