// Genera l'icona dell'app (1024×1024) e tutte le dimensioni dell'AppIcon.
//
// Uso (dalla cartella del progetto):
//   swift scripts/genera-icona.swift
//
import AppKit
let S = 1024
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8, samplesPerPixel: 4,
                           hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let c = { (r: CGFloat, g: CGFloat, b: CGFloat) in NSColor(srgbRed: r/255, green: g/255, blue: b/255, alpha: 1) }

// Sfondo "squircle" in due toni, divisi da una linea morbida (richiamo al Finder)
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let shape = NSBezierPath(roundedRect: tile, xRadius: 186, yRadius: 186)
NSGraphicsContext.saveGraphicsState()
shape.addClip()
NSGradient(colors: [c(120, 205, 255), c(64, 160, 250)])!.draw(in: tile, angle: -90)
let right = NSBezierPath()
right.move(to: NSPoint(x: 560, y: 924))
right.curve(to: NSPoint(x: 470, y: 100), controlPoint1: NSPoint(x: 470, y: 640), controlPoint2: NSPoint(x: 560, y: 380))
right.line(to: NSPoint(x: 924, y: 100)); right.line(to: NSPoint(x: 924, y: 924)); right.close()
right.addClip()
NSGradient(colors: [c(40, 120, 235), c(18, 78, 200)])!.draw(in: tile, angle: -90)
NSGraphicsContext.restoreGraphicsState()

// Ombra della cartella
let shadow = NSShadow(); shadow.shadowColor = NSColor(white: 0, alpha: 0.28)
shadow.shadowBlurRadius = 30; shadow.shadowOffset = NSSize(width: 0, height: -14)

// Cartella bianca
let back = NSBezierPath()
back.move(to: NSPoint(x: 232, y: 330))
back.line(to: NSPoint(x: 232, y: 690))
back.curve(to: NSPoint(x: 272, y: 730), controlPoint1: NSPoint(x: 232, y: 712), controlPoint2: NSPoint(x: 250, y: 730))
back.line(to: NSPoint(x: 420, y: 730))
back.curve(to: NSPoint(x: 462, y: 712), controlPoint1: NSPoint(x: 438, y: 730), controlPoint2: NSPoint(x: 450, y: 722))
back.line(to: NSPoint(x: 494, y: 684))
back.line(to: NSPoint(x: 752, y: 684))
back.curve(to: NSPoint(x: 792, y: 644), controlPoint1: NSPoint(x: 774, y: 684), controlPoint2: NSPoint(x: 792, y: 666))
back.line(to: NSPoint(x: 792, y: 330)); back.close()
NSGraphicsContext.saveGraphicsState(); shadow.set(); c(222, 236, 252).setFill(); back.fill(); NSGraphicsContext.restoreGraphicsState()
let front = NSBezierPath(roundedRect: NSRect(x: 232, y: 290, width: 560, height: 362), xRadius: 40, yRadius: 40)
NSGraphicsContext.saveGraphicsState(); shadow.set(); NSColor.white.setFill(); front.fill(); NSGraphicsContext.restoreGraphicsState()

// Prompt SSH sulla cartella
let navy = c(22, 58, 130)
let chevron = NSBezierPath(); chevron.lineWidth = 46; chevron.lineCapStyle = .round; chevron.lineJoinStyle = .round
chevron.move(to: NSPoint(x: 330, y: 560)); chevron.line(to: NSPoint(x: 430, y: 471)); chevron.line(to: NSPoint(x: 330, y: 382))
navy.setStroke(); chevron.stroke()
let cursor = NSBezierPath(roundedRect: NSRect(x: 470, y: 360, width: 200, height: 46), xRadius: 23, yRadius: 23)
c(40, 190, 120).setFill(); cursor.fill()

NSGraphicsContext.restoreGraphicsState()
let master = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("FinderSSH-icon-1024.png")
try! rep.representation(using: .png, properties: [:])!.write(to: master)

// Dimensioni richieste da Assets.xcassets/AppIcon.appiconset
let set = "FinderSSH/Assets.xcassets/AppIcon.appiconset"
for size in [16, 32, 128, 256, 512] {
    for (scale, suffix) in [(1, ""), (2, "@2x")] {
        let px = size * scale
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
        p.arguments = ["-z", "\(px)", "\(px)", master.path, "--out", "\(set)/icon_\(size)\(suffix).png"]
        p.standardOutput = FileHandle.nullDevice
        try! p.run(); p.waitUntilExit()
    }
}
print("Icona aggiornata in \(set)")
