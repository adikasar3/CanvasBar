// Turns a school logo PNG (transparent background) into CanvasBar's asset
// catalog images. Run through scripts/make_logos.sh rather than directly.
//
//   make_logo <source.png> <id> <assets dir> [--mono LIGHTHEX DARKHEX]
//
// Writes, under <assets dir>:
//   MenuBar-<id>           menu bar icon (light + dark menu bar variants, 1x/2x)
//   MenuBar-<id>-Template  one-color version macOS tints itself
//   Preview-<id>           larger image for the Settings picker (light + dark)
//   Preview-<id>-Template  larger one-color version
//
// Default mode keeps the logo's own colors and lightens its darkest colors
// for dark menu bars so navy or crimson doesn't disappear. --mono redraws a
// one-color logo in the two given colors and treats white as see-through
// (used for the Husky, whose white face should be a cutout).

import AppKit
import CoreGraphics

let args = CommandLine.arguments
guard args.count >= 4 else {
    print("usage: make_logo <source.png> <id> <assets dir> [--mono LIGHTHEX DARKHEX]")
    exit(1)
}
let source = URL(fileURLWithPath: args[1])
let id = args[2]
let assets = URL(fileURLWithPath: args[3])
var mono: (light: (Double, Double, Double), dark: (Double, Double, Double))?
if let i = args.firstIndex(of: "--mono"), args.count > i + 2 {
    func hex(_ s: String) -> (Double, Double, Double) {
        let v = Int(s, radix: 16)!
        return (Double(v >> 16 & 255), Double(v >> 8 & 255), Double(v & 255))
    }
    mono = (hex(args[i + 1]), hex(args[i + 2]))
}

// Point sizes. The menu bar icon fits in 24×15 pt so every school sits at the
// same height as the Husky; wide wordmarks get narrower instead of taller.
let menuBarBox = (w: 24.0, h: 15.0)
let previewBox = (w: 80.0, h: 48.0)

// MARK: Load

guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil)
else { fatalError("Could not read \(source.path)") }
let W = image.width, H = image.height, N = W * H
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                    space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(image, in: CGRect(x: 0, y: 0, width: W, height: H))
let raw = ctx.data!.bindMemory(to: UInt8.self, capacity: N * 4)

var R = [Double](repeating: 0, count: N), G = R, B = R, A = R
for p in 0..<N {
    let a = Double(raw[p * 4 + 3]) / 255
    guard a > 0 else { continue }
    A[p] = a
    R[p] = min(255, Double(raw[p * 4]) / a)
    G[p] = min(255, Double(raw[p * 4 + 1]) / a)
    B[p] = min(255, Double(raw[p * 4 + 2]) / a)
}

// MARK: Coverage

/// How white a pixel is (0 = colored, 1 = white). White parts become cutouts
/// in the one-color versions.
func whiteness(_ p: Int) -> Double {
    max(0, min(1, (min(R[p], G[p], B[p]) - 190) / 60))
}

var colorAlpha = A            // alpha for full-color versions
var maskAlpha = [Double](repeating: 0, count: N)   // alpha for one-color versions
if let mono {
    let inkLum = (mono.light.0 + mono.light.1 + mono.light.2) / 3
    for p in 0..<N where A[p] > 0 {
        let lum = (R[p] + G[p] + B[p]) / 3
        maskAlpha[p] = A[p] * max(0, min(1, (255 - lum) / (255 - inkLum)))
    }
    colorAlpha = maskAlpha
} else {
    for p in 0..<N where A[p] > 0 { maskAlpha[p] = A[p] * (1 - whiteness(p)) }
}

// Drop tiny stray marks like ® and ™ (blobs under 0.5% of the artwork).
do {
    var seen = [Bool](repeating: false, count: N)
    var blobs: [[Int]] = []
    var total = 0
    for start in 0..<N where colorAlpha[start] > 0.1 && !seen[start] {
        var stack = [start], members: [Int] = []
        seen[start] = true
        while let p = stack.popLast() {
            members.append(p)
            let x = p % W, y = p / W
            if x > 0, !seen[p - 1], colorAlpha[p - 1] > 0.1 { seen[p - 1] = true; stack.append(p - 1) }
            if x < W - 1, !seen[p + 1], colorAlpha[p + 1] > 0.1 { seen[p + 1] = true; stack.append(p + 1) }
            if y > 0, !seen[p - W], colorAlpha[p - W] > 0.1 { seen[p - W] = true; stack.append(p - W) }
            if y < H - 1, !seen[p + W], colorAlpha[p + W] > 0.1 { seen[p + W] = true; stack.append(p + W) }
        }
        total += members.count
        blobs.append(members)
    }
    for blob in blobs where Double(blob.count) < Double(total) * 0.005 {
        var minX = W, maxX = 0, minY = H, maxY = 0
        for p in blob { minX = min(minX, p % W); maxX = max(maxX, p % W); minY = min(minY, p / W); maxY = max(maxY, p / W) }
        for y in max(0, minY - 3)...min(H - 1, maxY + 3) {
            for x in max(0, minX - 3)...min(W - 1, maxX + 3) {
                let p = y * W + x
                if colorAlpha[p] <= 0.1 || blob.contains(p) { colorAlpha[p] = 0; maskAlpha[p] = 0 }
            }
        }
        print("  removed a small mark at \(minX),\(minY)")
    }
}

// Trim to the artwork.
var minX = W, maxX = 0, minY = H, maxY = 0
for p in 0..<N where colorAlpha[p] > 0.02 || maskAlpha[p] > 0.02 {
    minX = min(minX, p % W); maxX = max(maxX, p % W); minY = min(minY, p / W); maxY = max(maxY, p / W)
}
let cropW = maxX - minX + 1, cropH = maxY - minY + 1

// MARK: Colors

/// Relative luminance (WCAG), 0...1.
func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
    func lin(_ c: Double) -> Double { let s = c / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
}

/// Brightens dark colors until they're readable on a dark menu bar, keeping
/// their hue and most of their saturation (navy becomes blue, crimson becomes
/// a clear red) rather than fading them toward gray.
func hsl(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
    let r = r / 255, g = g / 255, b = b / 255
    let mx = max(r, g, b), mn = min(r, g, b), l = (mx + mn) / 2
    guard mx != mn else { return (0, 0, l) }
    let d = mx - mn
    let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
    var h: Double
    if mx == r { h = (g - b) / d + (g < b ? 6 : 0) } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
    h /= 6
    return (h, s, l)
}

func rgb(_ h: Double, _ s: Double, _ l: Double) -> (Double, Double, Double) {
    guard s > 0 else { return (l * 255, l * 255, l * 255) }
    func hue(_ p: Double, _ q: Double, _ t: Double) -> Double {
        var t = t
        if t < 0 { t += 1 }
        if t > 1 { t -= 1 }
        if t < 1.0 / 6 { return p + (q - p) * 6 * t }
        if t < 1.0 / 2 { return q }
        if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
        return p
    }
    let q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q
    return (hue(p, q, h + 1.0 / 3) * 255, hue(p, q, h) * 255, hue(p, q, h - 1.0 / 3) * 255)
}

var lightenCache: [Int: (Double, Double, Double)] = [:]
func lightened(_ r: Double, _ g: Double, _ b: Double) -> (Double, Double, Double) {
    let target = 0.22
    let key = ((Int(r) >> 2) << 12) | ((Int(g) >> 2) << 6) | (Int(b) >> 2)
    if let hit = lightenCache[key] { return hit }
    var result = (r, g, b)
    if luminance(r, g, b) < target {
        let (h, s0, l0) = hsl(r, g, b)
        let s = min(s0, 0.8)
        var lo = l0, hi = 0.95
        for _ in 0..<16 {
            let mid = (lo + hi) / 2
            let c = rgb(h, s, mid)
            if luminance(c.0, c.1, c.2) < target { lo = mid } else { hi = mid }
        }
        result = rgb(h, s, hi)
    }
    lightenCache[key] = result
    return result
}

enum Variant { case light, dark, template }

func pixel(_ p: Int, _ variant: Variant) -> (Double, Double, Double, Double) {
    switch variant {
    case .template:
        return (0, 0, 0, maskAlpha[p])
    case .light:
        if let mono { return (mono.light.0, mono.light.1, mono.light.2, colorAlpha[p]) }
        return (R[p], G[p], B[p], colorAlpha[p])
    case .dark:
        if let mono { return (mono.dark.0, mono.dark.1, mono.dark.2, colorAlpha[p]) }
        let c = lightened(R[p], G[p], B[p])
        return (c.0, c.1, c.2, colorAlpha[p])
    }
}

// MARK: Render

func cropImage(_ variant: Variant) -> CGImage {
    let c = CGContext(data: nil, width: cropW, height: cropH, bitsPerComponent: 8, bytesPerRow: cropW * 4,
                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let d = c.data!.bindMemory(to: UInt8.self, capacity: cropW * cropH * 4)
    for y in 0..<cropH {
        for x in 0..<cropW {
            let (r, g, b, a) = pixel((y + minY) * W + (x + minX), variant)
            let i = (y * cropW + x) * 4
            d[i] = UInt8(r * a); d[i + 1] = UInt8(g * a); d[i + 2] = UInt8(b * a); d[i + 3] = UInt8(255 * a)
        }
    }
    return c.makeImage()!
}

func writePNG(_ img: CGImage, box: (w: Double, h: Double), scale: Int, to url: URL) {
    let fit = min(box.w / Double(cropW), box.h / Double(cropH))
    let outW = max(1, Int((Double(cropW) * fit * Double(scale)).rounded()))
    let outH = max(1, Int((Double(cropH) * fit * Double(scale)).rounded()))
    let c = CGContext(data: nil, width: outW, height: outH, bitsPerComponent: 8, bytesPerRow: 0,
                      space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(img, in: CGRect(x: 0, y: 0, width: outW, height: outH))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

struct Entry { let file: String; let scale: Int; let dark: Bool }

func writeImageSet(_ name: String, entries: [Entry], template: Bool) {
    let dir = assets.appendingPathComponent("\(name).imageset")
    let images = entries.map { e -> String in
        let appearance = e.dark ? #""appearances" : [ { "appearance" : "luminosity", "value" : "dark" } ], "# : ""
        return #"    { \#(appearance)"filename" : "\#(e.file)", "idiom" : "mac", "scale" : "\#(e.scale)x" }"#
    }.joined(separator: ",\n")
    let json = """
    {
      "images" : [
    \(images)
      ],
      "info" : { "author" : "xcode", "version" : 1 },
      "properties" : { "template-rendering-intent" : "\(template ? "template" : "original")" }
    }

    """
    try! json.write(to: dir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

let light = cropImage(.light), dark = cropImage(.dark), template = cropImage(.template)

func makeSet(_ name: String, box: (w: Double, h: Double), scales: [Int], variants: [(CGImage, String, Bool)], template isTemplate: Bool) {
    let dir = assets.appendingPathComponent("\(name).imageset")
    try? FileManager.default.removeItem(at: dir)
    try! FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var entries: [Entry] = []
    for (img, suffix, isDark) in variants {
        for s in scales {
            let file = "\(name)\(suffix)\(s == 1 ? "" : "@\(s)x").png"
            writePNG(img, box: box, scale: s, to: dir.appendingPathComponent(file))
            entries.append(Entry(file: file, scale: s, dark: isDark))
        }
    }
    writeImageSet(name, entries: entries, template: isTemplate)
}

makeSet("MenuBar-\(id)", box: menuBarBox, scales: [1, 2],
        variants: [(light, "", false), (dark, "-dark", true)], template: false)
makeSet("MenuBar-\(id)-Template", box: menuBarBox, scales: [1, 2],
        variants: [(template, "", false)], template: true)
makeSet("Preview-\(id)", box: previewBox, scales: [2],
        variants: [(light, "", false), (dark, "-dark", true)], template: false)
makeSet("Preview-\(id)-Template", box: previewBox, scales: [2],
        variants: [(template, "", false)], template: true)

let fit = min(menuBarBox.w / Double(cropW), menuBarBox.h / Double(cropH))
print("  \(id): menu bar size \(Int((Double(cropW) * fit).rounded()))×\(Int((Double(cropH) * fit).rounded())) pt")
