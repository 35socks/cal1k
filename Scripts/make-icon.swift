// Renders the 1024×1024 app icon with CoreGraphics.
// Usage: swift Scripts/make-icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let size = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(colorSpace: cs, components: [r/255, g/255, b/255, a])! }

// Background: very light warm grey, subtle vertical gradient.
let bg = CGGradient(colorsSpace: cs, colors: [rgb(255, 255, 255), rgb(240, 241, 245)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: 1024), end: CGPoint(x: 0, y: 0), options: [])

func pill(_ rect: CGRect, _ color: CGColor) {
    let path = CGPath(roundedRect: rect, cornerWidth: rect.height / 2, cornerHeight: rect.height / 2, transform: nil)
    ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath()
}

// Timeline spine.
let spineX: CGFloat = 266
ctx.setFillColor(rgb(206, 208, 216))
ctx.fill(CGRect(x: spineX - 5, y: 230, width: 10, height: 564))

// Three entries (top to bottom). y is measured from the bottom in CG.
let rows: [(y: CGFloat, w: CGFloat, color: CGColor, current: Bool)] = [
    (664, 330, rgb(10, 132, 255), false),
    (482, 420, rgb(255, 149, 0), true),
    (300, 270, rgb(175, 82, 222), false),
]
for r in rows {
    // Dot on the spine.
    let d: CGFloat = r.current ? 64 : 40
    ctx.setFillColor(r.current ? r.color : rgb(255, 255, 255))
    ctx.fillEllipse(in: CGRect(x: spineX - d/2, y: r.y + 30 - d/2, width: d, height: d))
    if !r.current {
        ctx.setStrokeColor(rgb(186, 189, 199)); ctx.setLineWidth(10)
        ctx.strokeEllipse(in: CGRect(x: spineX - d/2 + 5, y: r.y + 30 - d/2 + 5, width: d - 10, height: d - 10))
    }
    // Entry bar.
    let rect = CGRect(x: 350, y: r.y, width: r.w, height: 60)
    if r.current {
        pill(rect.insetBy(dx: -20, dy: -22), rgb(255, 149, 0, 0.16))
    }
    pill(rect, r.current ? r.color : r.color.copy(alpha: 0.9)!)
}

let image = ctx.makeImage()!
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
CGImageDestinationFinalize(dest)
print("wrote \(out)")
