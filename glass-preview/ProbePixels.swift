// Read actual simulator screenshot pixels (top-left bitmap coordinates),
// not the presence/type of a UIGlassEffect object.
import Foundation
import AppKit

// Older ObjC marker captures may box a C comparison as numeric 0/1.
// Accept both JSON booleans and those two numeric values, reject others.
@propertyWrapper struct ProbeBool: Decodable {
    let wrappedValue: Bool
    init(from decoder: Decoder) throws {
        let c=try decoder.singleValueContainer()
        if let value=try? c.decode(Bool.self){wrappedValue=value;return}
        let number=try c.decode(Int.self)
        guard number==0||number==1 else {
            throw DecodingError.dataCorruptedError(in:c,debugDescription:"Expected Bool or 0/1")
        }
        wrappedValue=number==1
    }
}
struct Marker: Decodable {
    @ProbeBool var compatibility: Bool
    let backdrop: String
    let style: String
    let surface: String
    let viewport: [Double]
    let rect: [Double]
    @ProbeBool var reduceTransparency: Bool
    let accessibilityContrast: Int
    @ProbeBool var highAccessibilityContrast: Bool
    @ProbeBool var separateWindow: Bool
    let overlayWindowLevel: Double
    let hostWindowLevel: Double
    let rootAlpha: Double
    let windowAlpha: Double
    @ProbeBool var rootOpaque: Bool
    @ProbeBool var windowOpaque: Bool
    let rootBackgroundAlpha: Double
    let windowBackgroundAlpha: Double
    let scrimAlpha: Double
    let scrimBackgroundAlpha: Double
    let material: String
    let materialAlpha: Double
    @ProbeBool var materialOpaque: Bool
    let materialContentBackgroundAlpha: Double
}
struct Region {
    let x: Double, y: Double, w: Double, h: Double
}
struct Measurement {
    let marker: Marker
    let lens: [Double]
    let outside: [Double]
}
enum ProbeError: Error { case invalid(String) }

func median(_ values: [Double]) -> Double {
    let sorted = values.sorted()
    return sorted[sorted.count / 2]
}
func sample(_ image: NSBitmapImageRep, _ marker: Marker, _ regions: [Region]) throws -> [Double] {
    guard marker.viewport.count == 2, marker.viewport[0] > 0, marker.viewport[1] > 0 else { throw ProbeError.invalid("Bad viewport") }
    let scaleX = Double(image.pixelsWide) / marker.viewport[0]
    let scaleY = Double(image.pixelsHigh) / marker.viewport[1]
    guard abs(scaleX - scaleY) < 0.05 else { throw ProbeError.invalid("Screenshot scale/orientation mismatch") }
    var red: [Double] = [], green: [Double] = [], blue: [Double] = []
    for region in regions {
        guard region.w > 0, region.h > 0 else { throw ProbeError.invalid("Empty sample region") }
        for y in stride(from: region.y + 0.5, to: region.y + region.h, by: 2.0) {
            for x in stride(from: region.x + 0.5, to: region.x + region.w, by: 2.0) {
                let px = Int(x * scaleX), py = Int(y * scaleY)
                guard px >= 0, py >= 0, px < image.pixelsWide, py < image.pixelsHigh,
                      let c = image.colorAt(x: px, y: py)?.usingColorSpace(.sRGB) else {
                    throw ProbeError.invalid("Unreadable sample pixel")
                }
                red.append(Double(c.redComponent) * 255)
                green.append(Double(c.greenComponent) * 255)
                blue.append(Double(c.blueComponent) * 255)
            }
        }
    }
    guard red.count >= 12 else { throw ProbeError.invalid("Insufficient samples") }
    return [median(red), median(green), median(blue)]
}
func measure(_ folder: URL, _ flag: String, _ style: String, _ surface: String, _ backdrop: String) throws -> Measurement {
    let prefix = "compat-\(flag)-\(style)-\(surface)-\(backdrop)"
    let marker = try JSONDecoder().decode(Marker.self, from: Data(contentsOf: folder.appendingPathComponent(prefix + ".json")))
    guard marker.compatibility == (flag == "true"), marker.style == style, marker.surface == surface, marker.backdrop == backdrop,
          marker.rect.count == 4, marker.viewport.count == 2, marker.separateWindow else {
        throw ProbeError.invalid("Mismatching marker: \(prefix)")
    }
    guard let image = NSBitmapImageRep(data: try Data(contentsOf: folder.appendingPathComponent(prefix + ".png"))) else {
        throw ProbeError.invalid("PNG decode failed: \(prefix)")
    }
    let x = marker.rect[0], y = marker.rect[1], w = marker.rect[2], h = marker.rect[3]
    let vw = marker.viewport[0], vh = marker.viewport[1]
    let lensRegions: [Region]
    let reference: [Region]
    if surface == "sheet" {
        // The production scroll stack has 24pt outer padding. Sample
        // exposed material at 12–20pt from its edges, well below corners,
        // avoiding labels, group cards and the scroll indicator.
        let top = y + max(42, h * 0.25)
        let height = min(h * 0.72, h - 28) + y - top
        lensRegions = [
            Region(x: x + 12, y: top, w: 8, h: height),
            Region(x: x + w - 20, y: top, w: 8, h: height),
        ]
        // Host backdrop above the sheet and clear of its leading capsule.
        reference = [Region(x: vw - 28, y: max(12, y - 24), w: 14, h: 10)]
    } else {
        // Centerline bands in the rounded ends, inside the native edge
        // highlight but away from the status dot (starts at 18pt) and label.
        lensRegions = [
            Region(x: x + 8, y: y + h / 2 - 6, w: 6, h: 12),
            Region(x: x + w - 14, y: y + h / 2 - 6, w: 6, h: 12),
        ]
        reference = [Region(x: vw * 0.72, y: vh * 0.65, w: vw * 0.15, h: vh * 0.10)]
    }
    return Measurement(marker: marker, lens: try sample(image, marker, lensRegions), outside: try sample(image, marker, reference))
}
func distance(_ a: [Double], _ b: [Double]) -> Double {
    return sqrt(zip(a, b).reduce(0) { sum, pair in sum + pow(pair.0 - pair.1, 2) })
}
func chroma(_ a: [Double]) -> [Double] {
    let average = a.reduce(0, +) / Double(a.count)
    return a.map { $0 - average }
}
func roundTo(_ value: Double) -> Double { return (value * 1000).rounded() / 1000 }
guard CommandLine.arguments.count == 2 else { throw ProbeError.invalid("Usage: ProbePixels <folder>|--self-test") }
if CommandLine.arguments[1]=="--self-test" {
    let example="""
    {"compatibility":true,"backdrop":"green","style":"dark","surface":"sheet","viewport":[402,874],"rect":[0,100,402,774],"reduceTransparency":false,"accessibilityContrast":0,"highAccessibilityContrast":0,"separateWindow":1,"overlayWindowLevel":2100,"hostWindowLevel":0,"rootAlpha":1,"windowAlpha":1,"rootOpaque":false,"windowOpaque":0,"rootBackgroundAlpha":0,"windowBackgroundAlpha":0,"scrimAlpha":1,"scrimBackgroundAlpha":0.18,"material":"UIGlassEffect","materialAlpha":1,"materialOpaque":1,"materialContentBackgroundAlpha":0}
    """
    let test=try JSONDecoder().decode(Marker.self,from:Data(example.utf8))
    guard test.compatibility && !test.reduceTransparency && !test.highAccessibilityContrast &&
        test.separateWindow && !test.rootOpaque && !test.windowOpaque && test.materialOpaque else {
        throw ProbeError.invalid("Mixed Bool/number marker decode failed")
    }
    if (try? JSONDecoder().decode(ProbeBool.self,from:Data("2".utf8))) != nil {
        throw ProbeError.invalid("Invalid marker number accepted")
    }
    print("PASS mixed Boolean/numeric marker decode and invalid-value rejection")
    exit(0)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var rows: [[String: Any]] = []
var pairs: [[String: Any]] = []
for style in ["dark", "light"] {
    for surface in ["sheet", "capsule"] {
        var responses: [String: Double] = [:]
        var comparisonMarkers: [String: Marker] = [:]
        for flag in ["false", "true"] {
            let a = try measure(folder, flag, style, surface, "magenta")
            let b = try measure(folder, flag, style, surface, "green")
            let rgbResponse = distance(a.lens, b.lens)
            let refResponse = distance(a.outside, b.outside)
            let chromaResponse = distance(chroma(a.lens), chroma(b.lens))
            let chromaReference = distance(chroma(a.outside), chroma(b.outside))
            let sameRect=zip(a.marker.rect,b.marker.rect).allSatisfy { pair in abs(pair.0-pair.1)<0.5 }
            let valid = !a.marker.reduceTransparency && !b.marker.reduceTransparency &&
                !a.marker.highAccessibilityContrast && !b.marker.highAccessibilityContrast &&
                refResponse >= 50 && chromaReference >= 50 &&
                a.marker.viewport == b.marker.viewport && sameRect &&
                a.marker.accessibilityContrast == b.marker.accessibilityContrast &&
                a.marker.rootAlpha == 1 && b.marker.rootAlpha == 1 && a.marker.windowAlpha == 1 && b.marker.windowAlpha == 1 &&
                a.marker.rootBackgroundAlpha == 0 && b.marker.rootBackgroundAlpha == 0 &&
                a.marker.windowBackgroundAlpha == 0 && b.marker.windowBackgroundAlpha == 0 &&
                a.marker.materialAlpha == 1 && b.marker.materialAlpha == 1
            let normalized = valid ? chromaResponse / chromaReference : -1
            if valid { responses[flag] = normalized; comparisonMarkers[flag]=a.marker }
            rows.append([
                "compatibility": flag == "true", "style": style, "surface": surface,
                "validStimulus": valid, "lensMagentaMedianRGB": a.lens.map(roundTo), "lensGreenMedianRGB": b.lens.map(roundTo),
                "outsideMagentaMedianRGB": a.outside.map(roundTo), "outsideGreenMedianRGB": b.outside.map(roundTo),
                "lensRGBDistance": roundTo(rgbResponse), "outsideRGBDistance": roundTo(refResponse),
                "lensChromaDistance": roundTo(chromaResponse), "outsideChromaDistance": roundTo(chromaReference),
                "normalizedChromaResponse": valid ? roundTo(normalized) as Any : NSNull(),
                "materialClasses": [a.marker.material, b.marker.material],
                "materialAlpha":[a.marker.materialAlpha,b.marker.materialAlpha],
                "materialOpaque":[a.marker.materialOpaque,b.marker.materialOpaque],
                "materialContentBackgroundAlpha":[a.marker.materialContentBackgroundAlpha,b.marker.materialContentBackgroundAlpha],
                "reduceTransparency": [a.marker.reduceTransparency, b.marker.reduceTransparency],
                "rootOpaque": [a.marker.rootOpaque, b.marker.rootOpaque],
                "windowOpaque": [a.marker.windowOpaque, b.marker.windowOpaque],
                "rootBackgroundAlpha": [a.marker.rootBackgroundAlpha,b.marker.rootBackgroundAlpha],
                "windowBackgroundAlpha": [a.marker.windowBackgroundAlpha,b.marker.windowBackgroundAlpha],
                "scrimAlpha": [a.marker.scrimAlpha,b.marker.scrimAlpha],
                "scrimBackgroundAlpha": [a.marker.scrimBackgroundAlpha,b.marker.scrimBackgroundAlpha],
                "accessibilityContrast":[a.marker.accessibilityContrast,b.marker.accessibilityContrast],
                "highAccessibilityContrast":[a.marker.highAccessibilityContrast,b.marker.highAccessibilityContrast],
            ])
        }
        if let native = responses["false"], let compat = responses["true"],
           let off = comparisonMarkers["false"], let on = comparisonMarkers["true"] {
            let sameGeometry = off.viewport == on.viewport &&
                zip(off.rect,on.rect).allSatisfy { pair in abs(pair.0-pair.1)<0.5 }
            let samePolicy = off.reduceTransparency == on.reduceTransparency &&
                off.highAccessibilityContrast == on.highAccessibilityContrast &&
                off.accessibilityContrast == on.accessibilityContrast &&
                off.overlayWindowLevel == on.overlayWindowLevel && off.hostWindowLevel == on.hostWindowLevel
            if sameGeometry && samePolicy {
                pairs.append(["style":style, "surface":surface, "nativeResponse":roundTo(native), "compatibilityResponse":roundTo(compat),
                              "compatibilityToNative": native > 0.01 ? roundTo(compat/native) as Any : NSNull()])
            } else {
                pairs.append(["style":style,"surface":surface,"reason":"Cross-flag geometry, window or accessibility policy incomparable",
                              "nativeResponse":roundTo(native),"compatibilityResponse":roundTo(compat),
                              "nativeRect":off.rect,"compatibilityRect":on.rect])
            }
        } else { pairs.append(["style":style,"surface":surface,"reason":"Invalid stimulus or system accessibility override"]) }
    }
}
let result: [String: Any] = [
    "method":"Median sRGB screenshot pixels; backdrop changed between two colors inside each identical-plist condition. Values are diagnostics, not an opacity percentage or pass/fail claim.",
    "measurements":rows, "comparisons":pairs
]
let json = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted,.sortedKeys])
print(String(data: json, encoding: .utf8)!)
