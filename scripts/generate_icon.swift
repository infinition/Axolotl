import AppKit

let side = 1024
let sideF = CGFloat(side)
guard let bitmap = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: side,
    pixelsHigh: side,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Could not allocate bitmap")
}
bitmap.size = NSSize(width: sideF, height: sideF)

guard let graphicsContext = NSGraphicsContext(bitmapImageRep: bitmap) else {
    fatalError("No drawing context")
}
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphicsContext
let context = graphicsContext.cgContext
context.setAllowsAntialiasing(true)

let bounds = CGRect(x: 0, y: 0, width: sideF, height: sideF)
let outer = NSBezierPath(roundedRect: bounds.insetBy(dx: 24, dy: 24), xRadius: 224, yRadius: 224)

// Deep obsidian gradient backdrop
context.saveGState()
outer.addClip()
let bgColors = [
    NSColor(calibratedRed: 0.055, green: 0.062, blue: 0.088, alpha: 1).cgColor,
    NSColor(calibratedRed: 0.095, green: 0.072, blue: 0.125, alpha: 1).cgColor
] as CFArray
if let bgGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0, 1]) {
    context.drawLinearGradient(bgGradient, start: CGPoint(x: 0, y: sideF), end: CGPoint(x: sideF, y: 0), options: [])
}

// Soft ambient halo glow behind the droplet notch
let glowColors = [
    NSColor(calibratedRed: 0.96, green: 0.48, blue: 0.64, alpha: 0.36).cgColor,
    NSColor(calibratedRed: 0.36, green: 0.80, blue: 0.96, alpha: 0.16).cgColor,
    NSColor.clear.cgColor
] as CFArray
if let glowGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0, 0.55, 1]) {
    context.drawRadialGradient(
        glowGradient,
        startCenter: CGPoint(x: 512, y: 540),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 540),
        endRadius: 440,
        options: [.drawsBeforeStartLocation]
    )
}
context.restoreGState()

// Subtle outer bezel stroke
NSColor(calibratedRed: 1, green: 1, blue: 1, alpha: 0.14).setStroke()
outer.lineWidth = 6
outer.stroke()

// Stylised liquid notch silhouette descending seamlessly from top bezel
context.saveGState()
outer.addClip()
let notchOutline = NSBezierPath()
notchOutline.move(to: NSPoint(x: 162, y: 1000))
notchOutline.curve(to: NSPoint(x: 248, y: 904), controlPoint1: NSPoint(x: 222, y: 1000), controlPoint2: NSPoint(x: 248, y: 966))
notchOutline.line(to: NSPoint(x: 248, y: 690))
notchOutline.curve(to: NSPoint(x: 344, y: 594), controlPoint1: NSPoint(x: 248, y: 626), controlPoint2: NSPoint(x: 280, y: 594))
notchOutline.curve(to: NSPoint(x: 680, y: 594), controlPoint1: NSPoint(x: 452, y: 568), controlPoint2: NSPoint(x: 572, y: 568))
notchOutline.curve(to: NSPoint(x: 776, y: 690), controlPoint1: NSPoint(x: 744, y: 594), controlPoint2: NSPoint(x: 776, y: 626))
notchOutline.line(to: NSPoint(x: 776, y: 904))
notchOutline.curve(to: NSPoint(x: 862, y: 1000), controlPoint1: NSPoint(x: 776, y: 966), controlPoint2: NSPoint(x: 802, y: 1000))

let notchFill = notchOutline.copy() as! NSBezierPath
notchFill.line(to: NSPoint(x: 862, y: 1024))
notchFill.line(to: NSPoint(x: 162, y: 1024))
notchFill.close()

NSColor(calibratedRed: 0.02, green: 0.025, blue: 0.035, alpha: 0.98).setFill()
notchFill.fill()

NSColor(calibratedRed: 0.96, green: 0.48, blue: 0.64, alpha: 0.85).setStroke()
notchOutline.lineWidth = 8
notchOutline.lineCapStyle = .round
notchOutline.stroke()
context.restoreGState()

// Minimalist axolotl gill fronds flanking the liquid capsule
func drawFrond(from start: CGPoint, to end: CGPoint, color: NSColor, width: CGFloat) {
    let path = NSBezierPath()
    path.move(to: start)
    path.line(to: end)
    path.lineCapStyle = .round
    path.lineWidth = width
    color.setStroke()
    path.stroke()
}

let coral = NSColor(calibratedRed: 0.96, green: 0.48, blue: 0.64, alpha: 0.95)
let cyan = NSColor(calibratedRed: 0.40, green: 0.84, blue: 0.98, alpha: 0.92)

// Left fronds
drawFrond(from: CGPoint(x: 248, y: 772), to: CGPoint(x: 146, y: 826), color: coral, width: 22)
drawFrond(from: CGPoint(x: 244, y: 718), to: CGPoint(x: 124, y: 734), color: coral, width: 22)
drawFrond(from: CGPoint(x: 256, y: 662), to: CGPoint(x: 158, y: 632), color: cyan, width: 20)

// Right fronds
drawFrond(from: CGPoint(x: 776, y: 772), to: CGPoint(x: 878, y: 826), color: coral, width: 22)
drawFrond(from: CGPoint(x: 780, y: 718), to: CGPoint(x: 900, y: 734), color: coral, width: 22)
drawFrond(from: CGPoint(x: 768, y: 662), to: CGPoint(x: 866, y: 632), color: cyan, width: 20)

// Glowing eyes inside the liquid notch
let leftEye = NSBezierPath(ovalIn: CGRect(x: 384, y: 706, width: 42, height: 42))
let rightEye = NSBezierPath(ovalIn: CGRect(x: 598, y: 706, width: 42, height: 42))
NSColor.white.withAlphaComponent(0.95).setFill()
leftEye.fill()
rightEye.fill()

// Gentle smile curve
let smile = NSBezierPath()
smile.move(to: NSPoint(x: 458, y: 676))
smile.curve(to: NSPoint(x: 566, y: 676), controlPoint1: NSPoint(x: 490, y: 644), controlPoint2: NSPoint(x: 534, y: 644))
smile.lineCapStyle = .round
smile.lineWidth = 14
cyan.setStroke()
smile.stroke()

// Liquid droplet detaching below the notch
let drop = NSBezierPath()
drop.move(to: NSPoint(x: 512, y: 472))
drop.curve(to: NSPoint(x: 616, y: 318), controlPoint1: NSPoint(x: 568, y: 416), controlPoint2: NSPoint(x: 616, y: 374))
drop.curve(to: NSPoint(x: 512, y: 212), controlPoint1: NSPoint(x: 616, y: 256), controlPoint2: NSPoint(x: 570, y: 212))
drop.curve(to: NSPoint(x: 408, y: 318), controlPoint1: NSPoint(x: 454, y: 212), controlPoint2: NSPoint(x: 408, y: 256))
drop.curve(to: NSPoint(x: 512, y: 472), controlPoint1: NSPoint(x: 408, y: 374), controlPoint2: NSPoint(x: 456, y: 416))
drop.close()

context.saveGState()
drop.addClip()
let dropColors = [
    NSColor(calibratedRed: 0.40, green: 0.84, blue: 0.98, alpha: 0.95).cgColor,
    NSColor(calibratedRed: 0.96, green: 0.48, blue: 0.64, alpha: 0.95).cgColor
] as CFArray
if let dropGradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: dropColors, locations: [0, 1]) {
    context.drawLinearGradient(dropGradient, start: CGPoint(x: 408, y: 472), end: CGPoint(x: 616, y: 212), options: [])
}
context.restoreGState()

// Specular highlight inside the droplet
let glint = NSBezierPath(ovalIn: CGRect(x: 456, y: 310, width: 32, height: 52))
NSColor.white.withAlphaComponent(0.32).setFill()
glint.fill()

NSGraphicsContext.restoreGraphicsState()
guard let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("Could not encode PNG")
}
try png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
