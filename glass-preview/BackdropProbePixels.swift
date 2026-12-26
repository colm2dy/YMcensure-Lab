// Real simctl full-window PNGs from one synthetic backdrop capture process.
// Only fixed interior sample regions; no user data, opacity estimation or
// assertion about the closed-source application's rendering.
import AppKit
import ImageIO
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

// The archived Simulator PNG was explicitly sRGB RGBA8 and its encoded
// channel values matched the authored palette. NSColor conversion of an
// NSBitmapImageRep color object shifted those already-sRGB code values.
// Accept only the observed unambiguous sRGB PNG representation; do not
// reinterpret an unknown profile, widen color tolerances, or convert twice.
struct SRGBPNGEncoding {
    let width: Int
    let height: Int
    let intent: Int
}
private let pngCRCTable: [UInt32] = (0..<256).map { value in
    var c = UInt32(value)
    for _ in 0..<8 { c = (c & 1) != 0 ? (0xedb88320 ^ (c >> 1)) : (c >> 1) }
    return c
}
func explicitSRGBPNG(_ data: Data) throws -> SRGBPNGEncoding {
    try check(data.count >= 33 && data.count <= 64 * 1024 * 1024, "Invalid PNG size")
    let bytes = [UInt8](data)
    try check(Array(bytes.prefix(8)) == [137,80,78,71,13,10,26,10], "Invalid PNG signature")
    func u32(_ i: Int) -> UInt32 {
        (UInt32(bytes[i]) << 24) | (UInt32(bytes[i+1]) << 16) | (UInt32(bytes[i+2]) << 8) | UInt32(bytes[i+3])
    }
    var offset = 8, width = 0, height = 0
    var intent: Int? = nil
    var sawHeader = false, sawIDAT = false, endedIDAT = false, sawEnd = false
    while offset < bytes.count {
        try check(bytes.count - offset >= 12, "Truncated PNG chunk")
        let count = Int(u32(offset))
        try check(count <= bytes.count - offset - 12, "Truncated PNG data")
        let typeBytes = bytes[(offset+4)..<(offset+8)]
        guard let kind = String(bytes: typeBytes, encoding: .ascii) else { throw CheckError.failure("Invalid PNG chunk type") }
        var crc: UInt32 = 0xffffffff
        for b in bytes[(offset+4)..<(offset+8+count)] {
            crc = pngCRCTable[Int((crc ^ UInt32(b)) & 0xff)] ^ (crc >> 8)
        }
        try check((crc ^ 0xffffffff) == u32(offset+8+count), "PNG chunk CRC mismatch")
        let start = offset+8
        try check(sawHeader || kind == "IHDR", "IHDR must be first")
        if sawIDAT && kind != "IDAT" { endedIDAT = true }
        switch kind {
        case "IHDR":
            try check(!sawHeader && count == 13, "Invalid or duplicate IHDR")
            width = Int(u32(start)); height = Int(u32(start+4))
            try check(width > 0 && height > 0 && width <= 8192 && height <= 8192 &&
                      Array(bytes[(start+8)..<(start+13)]) == [8,6,0,0,0],
                      "Only non-interlaced RGBA8 PNG supported")
            sawHeader = true
        case "sRGB":
            try check(!sawIDAT && intent == nil && count == 1, "Invalid or duplicate sRGB chunk")
            try check(bytes[start] <= 3, "Invalid sRGB rendering intent")
            intent = Int(bytes[start])
        case "iCCP", "cICP", "gAMA", "cHRM", "sBIT", "PLTE", "tRNS":
            throw CheckError.failure("Ambiguous/unsupported PNG color encoding: " + kind)
        case "IDAT":
            try check(intent != nil && !endedIDAT, "Missing explicit sRGB or non-consecutive IDAT")
            sawIDAT = true
        case "IEND":
            try check(sawIDAT && count == 0 && offset+12 == bytes.count, "Invalid IEND")
            sawEnd = true
        case "eXIf", "tEXt", "zTXt", "iTXt", "pHYs", "tIME":
            // Known non-color ancillary metadata; orientation checked by ImageIO.
            break
        default:
            throw CheckError.failure("Unsupported PNG chunk: " + kind)
        }
        offset += count+12
    }
    guard sawHeader && sawIDAT && sawEnd, let srgbIntent = intent else {
        throw CheckError.failure("Incomplete PNG or missing explicit sRGB chunk")
    }
    return SRGBPNGEncoding(width: width, height: height, intent: srgbIntent)
}
func rawSRGBBitmap(_ data: Data) throws -> (SRGBPNGEncoding, NSBitmapImageRep) {
    let encoding = try explicitSRGBPNG(data)
    // The sample grid is in encoded top-left coordinates. Reject other
    // orientation metadata rather than rotating or guessing coordinates.
    guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) == 1,
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
        throw CheckError.failure("Unreadable PNG metadata")
    }
    if let orientation = properties[kCGImagePropertyOrientation as String] {
        try check((orientation as? NSNumber)?.intValue == 1, "Unsupported PNG orientation")
    }
    guard let bitmap = NSBitmapImageRep(data: data) else { throw CheckError.failure("Unreadable PNG bitmap") }
    let allowedFormat: NSBitmapImageRep.Format = [.alphaFirst, .alphaNonpremultiplied]
    try check(bitmap.pixelsWide == encoding.width && bitmap.pixelsHigh == encoding.height &&
              bitmap.bitsPerSample == 8 && bitmap.bitsPerPixel == 32 && bitmap.samplesPerPixel == 4 &&
              bitmap.hasAlpha && !bitmap.isPlanar && bitmap.colorSpace.colorSpaceModel == .rgb &&
              bitmap.bitmapFormat.subtracting(allowedFormat).isEmpty, "Unexpected decoded RGBA8 bitmap layout")
    return (encoding, bitmap)
}
func rawSRGBPixel(_ bitmap: NSBitmapImageRep, _ x: Int, _ y: Int) throws -> [Double] {
    try check(x >= 0 && x < bitmap.pixelsWide && y >= 0 && y < bitmap.pixelsHigh,
              "Sample outside decoded bitmap")
    var values = [Int](repeating: -1, count: 4)
    values.withUnsafeMutableBufferPointer { p in bitmap.getPixel(p.baseAddress!, atX: x, y: y) }
    try check(values.allSatisfy { $0 >= 0 && $0 <= 255 }, "Invalid raw integer RGBA components")
    // AppKit's documented raw component order follows its bitmapFormat.
    // The source is RGBA and only fully opaque samples are admissible, so
    // neither premultiplication nor color-object conversion is needed.
    let alphaFirst = bitmap.bitmapFormat.contains(.alphaFirst)
    try check(values[alphaFirst ? 0 : 3] == 255, "Sample is not fully opaque")
    return (alphaFirst ? Array(values[1...3]) : Array(values[0...2])).map(Double.init)
}
struct Capture {
    let marker: Marker
    let bitmap: NSBitmapImageRep
    let encoding: SRGBPNGEncoding
}

func load(_ stage: String, _ folder: URL, pngName: String? = nil) throws -> Capture {
    let prefix = folder.appendingPathComponent("backdrop-" + stage)
    let marker = try JSONDecoder().decode(Marker.self, from: Data(contentsOf: prefix.appendingPathExtension("json")))
    try check(marker.stage == stage && marker.probeRunning == (stage == "on"), "Stage metadata mismatch")
    let png = pngName.map { folder.appendingPathComponent($0) } ?? prefix.appendingPathExtension("png")
    let (encoding, bitmap) = try rawSRGBBitmap(Data(contentsOf: png))
    return Capture(marker: marker, bitmap: bitmap, encoding: encoding)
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
// AppKit getPixel returns raw components at top-left coordinates. The
// on-disk sRGB tag and decoded RGBA8 layout were checked in rawSRGBBitmap.
func samples(_ capture: Capture, _ region: CGRect) throws -> [[Double]] {
    var result: [[Double]] = []
    for p in try sampleCoordinates(capture, region) {
        result.append(try rawSRGBPixel(capture.bitmap, p[0], p[1]))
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
                              "priorBitsPerSample": prior.bitmap.bitsPerSample, "currentBitsPerSample": current.bitmap.bitsPerSample,
                              "inputEncoding": "PNG explicit sRGB RGBA8, raw opaque samples",
                              "priorSRGBIntent": prior.encoding.intent, "currentSRGBIntent": current.encoding.intent,
                              "priorBitmapFormat": prior.bitmap.bitmapFormat.rawValue, "currentBitmapFormat": current.bitmap.bitmapFormat.rawValue] as [String: Any]
        try check(sameGeometry(prior.marker,current.marker) && prior.encoding.intent == current.encoding.intent && prior.bitmap.pixelsWide == current.bitmap.pixelsWide &&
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

// Independent 3x2 RGBA8 PNG fixtures authored as PNG chunks/zlib bytes,
// not via AppKit or a rendered image. They pin exact nonneutral RGB values,
// black, asymmetric rows, explicit sRGB, opaque alpha, and refused encodings.
// The self-test is a decoder regression only, never a Simulator screenshot.
func rawPNGSelfTest() throws {
    let opaque = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAAXNSR0IArs4c6QAAACNJREFUeJxjcJBU+//gmsN/BgaG/wyRVT3/j+9I+y+YfPI/AJg0DPHMtbtCAAAAAElFTkSuQmCC")!
    let translucent = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAAXNSR0IArs4c6QAAACNJREFUeJxjcJBU+//gmsN/BgaG/wyRVT3/j+9I+y+YfLIBAJe1DHJ66xudAAAAAElFTkSuQmCC")!
    let untagged = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAI0lEQVR4nGNwkFT7/+Caw38GBob/DJFVPf+P70j7L5h88j8AmDQM8cy1u0IAAAAASUVORK5CYII=")!
    let gamma = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAAAAXNSR0IArs4c6QAAAARnQU1BAAGGoDHoll8AAAAjSURBVHicY3CQVPv/4JrDfwYGhv8MkVU9/4/vSPsvmHzyPwCYNAzxzLW7QgAAAABJRU5ErkJggg==")!
    let icc = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAMAAAACCAYAAACddGYaAAABd2lDQ1BUZXN0IHByb2ZpbGUAAHicdZE9S8NQFIaftoqiLR10kOLQoYpDC6IgjloHlyKlVrDqksZ+CG0NSYoUV8HFQXAQXfwa/Ae6Cq4KgqAIIs6Ofi0i8dym0CJ6w815eO99DydvwJso6WWrbQLKFdtMTcfD85mFcMcLfkIE6CWg6ZYxmUwm+Hd93uFR9Tamev1/78/VvZyzdPB0Co/phmkLyzQk1mxD8ZZwr17UloUPhaOmDCh8pfSsy8+KCy6/KzbTqSnwqp7hQgtnW1gvmmXhIeFIuVTVG/OoL/HnKnOzUkOy+7FIMU2cMFmqrFDCJia1Ipn97Ruu+2ZYFY8ub4MapjgKFMUbFbUqXXNS86Ln5ClRU7n/ztPKj4643f1xaH9ynLcB6NiB723H+TpynO9j8D3CRaXpX5Wcxj9E325qkQMIbsDZZVPL7sL5JvQ9GJqp1SWfbG8+D6+nEMhAzw10LbpZNc45uYf0uvyia9jbh0G5H1z6AfCXaAJofRiTAAAAI0lEQVR4nGNwkFT7/+Caw38GBob/DJFVPf+P70j7L5h88j8AmDQM8cy1u0IAAAAASUVORK5CYII=")!
    let (encoding, bitmap) = try rawSRGBBitmap(opaque)
    try check(encoding.width == 3 && encoding.height == 2 && encoding.intent == 0, "Known PNG encoding not preserved")
    let expected: [[[Double]]] = [[[64,25,38],[224,214,64],[0,0,0]],[[89,122,140],[199,184,102],[17,99,201]]]
    for y in 0..<2 {
        for x in 0..<3 {
            let actual = try rawSRGBPixel(bitmap,x,y)
            try check(actual == expected[y][x], "Raw tagged-sRGB self-test channel/order mismatch")
        }
    }
    let (_, partial) = try rawSRGBBitmap(translucent)
    func mustReject(_ label: String, _ operation: () throws -> Void) throws {
        do { try operation() }
        catch { return }
        throw CheckError.failure("Self-test admitted " + label)
    }
    try mustReject("nonopaque alpha") { _ = try rawSRGBPixel(partial,2,1) }
    try mustReject("untagged RGB") { _ = try rawSRGBBitmap(untagged) }
    try mustReject("competing gamma") { _ = try rawSRGBBitmap(gamma) }
    try mustReject("ICC-only PNG") { _ = try rawSRGBBitmap(icc) }
    var corrupted = [UInt8](opaque)
    corrupted[41] ^= 1 // change sRGB intent without its CRC
    try mustReject("invalid CRC") { _ = try rawSRGBBitmap(Data(corrupted)) }
    try emitJSON(["result":"PASS raw tagged-sRGB PNG reader self-test",
                  "knownOpaqueRGB":expected,"rejected":["nonopaque alpha","untagged","competing gamma","ICC","CRC"],
                  "scope":"Byte-authored independent decoder fixture, not screenshot or product proof."])
}

func main() throws {
    try check(CommandLine.arguments.count == 2, "Usage: BackdropProbePixels <screen folder>")
    let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    let before = try load("off-before", folder), on = try load("on", folder), after = try load("off-after", folder)
    try check(sameGeometry(before.marker, on.marker) && sameGeometry(before.marker, after.marker) && before.encoding.intent == on.encoding.intent && before.encoding.intent == after.encoding.intent,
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
        "sampleEncoding": "PNG explicit sRGB RGBA8; raw opaque component code values",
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
    if args.count == 2 && args[1] == "--self-test" { try rawPNGSelfTest(); exit(0) }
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
