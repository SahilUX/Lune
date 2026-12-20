import AppKit
// Regenerates the app icon from the approved brand artwork.
//
//   swift scripts/app-icon.swift scripts/app-icon.svg Lune/Assets.xcassets/AppIcon.appiconset
//
// scripts/app-icon.svg is public/icons/apps/lune.svg from SahilUX/sahilsaleem.com, byte for byte.
// Don't edit it: the crescent, the pink dot and the S. signature are approved as they are. This
// places that 88x88 artwork on the macOS icon grid (an 824 px tile centred on a 1024 px canvas,
// with the standard drop shadow from 64 px up) and writes every size the asset catalog lists.
//
// The rounded plate stays as drawn, but the art group on it (crescent, dot and S. together) is
// scaled to 0.88 about the centre before rendering. At full size the S. crosses the plate's corner
// arc, and it needs at least 3% of the icon width of clearance. The S. is never moved or resized on
// its own.
let args = CommandLine.arguments
let svg = try! String(contentsOfFile: args[1], encoding: .utf8)
let out = URL(fileURLWithPath: args[2])

// Wraps the contents of the artwork's one <g> in the scale, in memory; the file on disk is untouched.
let open = svg.ranges(of: "<g ")
let close = svg.ranges(of: "</g>")
guard open.count == 1, close.count == 1,
      let openEnd = svg.range(of: ">", range: open[0].upperBound..<svg.endIndex)?.upperBound,
      openEnd <= close[0].lowerBound
else { fatalError("expected exactly one <g> group in the svg") }
let scaled = svg[..<openEnd]
    + #"<g transform="translate(44 44) scale(0.88) translate(-44 -44)">"#
    + svg[openEnd..<close[0].lowerBound]
    + "</g>"
    + svg[close[0].lowerBound...]
guard let art = NSImage(data: Data(scaled.utf8)) else { fatalError("can't read svg") }
func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    ctx.imageInterpolation = .high
    let s = CGFloat(px) / 1024
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    if px >= 64 {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
        shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
        shadow.shadowBlurRadius = 10 * s
        shadow.set()
    }
    art.draw(in: tile, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}
for (pt, scale) in [(16,1),(16,2),(32,1),(32,2),(128,1),(128,2),(256,1),(256,2),(512,1),(512,2)] {
    let name = scale == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
    try! render(pt * scale).write(to: out.appendingPathComponent(name))
}
