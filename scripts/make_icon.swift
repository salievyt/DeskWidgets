import AppKit
let size: CGFloat = 1024
let img = NSImage(size: NSSize(width: size, height: size), flipped: false) { r in
    let inset = r.insetBy(dx: 100, dy: 100)
    let path = NSBezierPath(roundedRect: inset, xRadius: 185, yRadius: 185)
    NSGraphicsContext.current?.saveGraphicsState()
    let sh = NSShadow(); sh.shadowBlurRadius = 30; sh.shadowOffset = NSSize(width: 0, height: -12)
    sh.shadowColor = NSColor.black.withAlphaComponent(0.35); sh.set()
    NSGradient(colors: [NSColor(red:0.36,green:0.27,blue:0.95,alpha:1), NSColor(red:0.85,green:0.30,blue:0.70,alpha:1), NSColor(red:1,green:0.60,blue:0.35,alpha:1)])!.draw(in: path, angle: -50)
    NSGraphicsContext.current?.restoreGraphicsState()
    // glass tiles
    let tiles = [NSRect(x:250,y:520,width:240,height:240), NSRect(x:534,y:520,width:240,height:240), NSRect(x:250,y:250,width:524,height:226)]
    for (i,t) in tiles.enumerated() {
        let p = NSBezierPath(roundedRect: t, xRadius: 52, yRadius: 52)
        NSColor.white.withAlphaComponent(i == 1 ? 0.95 : 0.32).setFill(); p.fill()
        NSColor.white.withAlphaComponent(0.6).setStroke(); p.lineWidth = 4; p.stroke()
    }
    let cfg = NSImage.SymbolConfiguration(pointSize: 130, weight: .semibold)
    if let s = NSImage(systemSymbolName: "chevron.left.forwardslash.chevron.right", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let tinted = NSImage(size: s.size, flipped: false) { rr in s.draw(in: rr); NSColor(red:0.55,green:0.28,blue:0.85,alpha:1).set(); rr.fill(using: .sourceAtop); return true }
        tinted.draw(in: NSRect(x: 654 - s.size.width/2, y: 640 - s.size.height/2, width: s.size.width, height: s.size.height))
    }
    return true
}
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
