// BetterDock · Run from the repository root with swift Scripts/MakeIcon.swift Assets/AppIcon.png
import AppKit

let canvas = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                             bytesPerRow: 0, bitsPerPixel: 0)!
let graphics = NSGraphicsContext(bitmapImageRep: canvas)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphics
let context = graphics.cgContext

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func glow(_ center: CGPoint, _ radius: CGFloat, _ color: NSColor) {
    NSGradient(colors: [color, color.withAlphaComponent(0)])!
        .draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
}

func edge(_ path: NSBezierPath, width: CGFloat, color: NSColor) {
    path.lineWidth = width
    path.lineJoinStyle = .round
    path.lineCapStyle = .round
    color.setStroke()
    path.stroke()
}

func lifted(_ draw: () -> Void) {
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: rgb(0x10093A, 0.32).cgColor)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    draw()
    context.endTransparencyLayer()
    context.restoreGState()
}

// The same grid and corners as the other icons in the family.
func tile(_ colors: [Int], light: Int) {
    let square = CGRect(x: 100, y: 100, width: 824, height: 824)
    let outline = NSBezierPath(roundedRect: square, xRadius: 185, yRadius: 185)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -11), blur: 20, color: rgb(0x08112D, 0.26).cgColor)
    rgb(colors[0]).setFill()
    outline.fill()
    context.restoreGState()
    outline.addClip()
    NSGradient(colors: colors.map { rgb($0) })!.draw(in: outline, angle: 270)
    glow(CGPoint(x: 160, y: 210), 580, rgb(light, 0.43))
    glow(CGPoint(x: 800, y: 785), 640, rgb(0xA3AFFF, 0.14))
    edge(outline, width: 7, color: rgb(0xFFFFFF, 0.12))
}

tile([0x3B1406, 0xA33208, 0xF0650F, 0xFFB43A], light: 0xFFE08A)
glow(CGPoint(x: 512, y: 640), 300, rgb(0xFFD06A, 0.40))

// One window above the bar, the way a preview opens.
lifted {
    let pane = NSBezierPath(roundedRect: CGRect(x: 332, y: 530, width: 360, height: 240), xRadius: 46, yRadius: 46)
    NSGradient(colors: [rgb(0xFFFFFF, 0.42), rgb(0xFFFFFF, 0.24)])!.draw(in: pane, angle: 270)
    edge(pane, width: 36, color: .white)
    NSColor.white.setFill()
    for i in 0..<3 {
        NSBezierPath(ovalIn: CGRect(x: 376 + CGFloat(i) * 42, y: 694, width: 25, height: 25)).fill()
    }
}

// The Dock: three apps, the middle one is the one being pointed at.
lifted {
    let bar = NSBezierPath(roundedRect: CGRect(x: 204, y: 246, width: 616, height: 212), xRadius: 74, yRadius: 74)
    NSGradient(colors: [rgb(0xFFFFFF, 0.36), rgb(0xFFFFFF, 0.20)])!.draw(in: bar, angle: 270)
    edge(bar, width: 36, color: .white)
    NSColor.white.setFill()
    for x in [264, 648] {
        NSBezierPath(roundedRect: CGRect(x: x, y: 298, width: 112, height: 112), xRadius: 30, yRadius: 30).fill()
    }
    let active = NSBezierPath(roundedRect: CGRect(x: 456, y: 298, width: 112, height: 112), xRadius: 30, yRadius: 30)
    NSGradient(colors: [rgb(0xFFF08A), rgb(0xFFC928)])!.draw(in: active, angle: 270)
}

NSGraphicsContext.restoreGraphicsState()
let output = CommandLine.arguments.dropFirst().first ?? "Assets/AppIcon.png"
try canvas.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output), options: .atomic)
