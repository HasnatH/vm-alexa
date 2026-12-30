import AppKit

let size = 1024
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: size,
    pixelsHigh: size,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Could not create the icon bitmap\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
let bounds = NSRect(x: 0, y: 0, width: size, height: size)
NSColor.clear.setFill()
bounds.fill()

NSColor(calibratedRed: 0.00, green: 0.62, blue: 0.86, alpha: 1).setFill()
NSBezierPath(ovalIn: bounds.insetBy(dx: 8, dy: 8)).fill()

let ring = NSBezierPath()
ring.appendArc(
    withCenter: NSPoint(x: bounds.midX, y: bounds.midY),
    radius: CGFloat(size) * 0.30,
    startAngle: 330,
    endAngle: 30,
    clockwise: true
)
ring.lineWidth = CGFloat(size) * 0.11
ring.lineCapStyle = .round
NSColor(calibratedRed: 0.82, green: 0.96, blue: 1.0, alpha: 1).setStroke()
ring.stroke()
NSGraphicsContext.restoreGraphicsState()

guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fputs("Could not encode the icon\n", stderr)
    exit(1)
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try png.write(to: output)
