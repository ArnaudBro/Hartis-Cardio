// SPDX-License-Identifier: LGPL-3.0-only
import AppKit

extension Region {
    var rgb: (UInt8,UInt8,UInt8) {
        switch self {
        case .lm: (255,195,48)
        case .lad: (0,209,221)
        case .cx: (104,225,129)
        case .rca: (105,155,255)
        case .valve: (255,125,79)
        case .left: (255,110,164)
        case .right: (197,134,255)
        case .non: (244,237,106)
        }
    }
    var color: NSColor {
        NSColor(srgbRed:CGFloat(rgb.0)/255, green:CGFloat(rgb.1)/255, blue:CGFloat(rgb.2)/255, alpha:1)
    }
}
@MainActor
func raster(_ p: Plane, _ review: Review, candidates: [Focus] = []) -> NSImage {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:p.width,pixelsHigh:p.height,bitsPerSample:8,
        samplesPerPixel:3,hasAlpha:false,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:p.width*3,bitsPerPixel:24)!
    let b = rep.bitmapData!
    for (i,h) in p.hu.enumerated() {
        let v = UInt8(max(0,min(255,(h+100)*0.51)))
        b[3*i]=v; b[3*i+1]=v; b[3*i+2]=v
    }
    for f in candidates { for i in f.indices { b[3*i+1] /= 2; b[3*i+2] /= 2 } }
    for e in review.entries {
        let c = e.region.rgb
        for i in e.focus.indices { b[3*i]=c.0; b[3*i+1]=c.1; b[3*i+2]=c.2 }
    }
    let image = NSImage(size:NSSize(width:p.width,height:p.height))
    image.addRepresentation(rep)
    return image
}
func imageRect(_ p: Plane, _ rect: NSRect) -> NSRect {
    let w = Double(p.width)*p.dx, h = Double(p.height)*p.dy
    let scale = min(rect.width/w, rect.height/h)
    return NSRect(x:rect.midX-w*scale/2,y:rect.midY-h*scale/2,width:w*scale,height:h*scale)
}

@MainActor final class CalciumCanvas: NSView {
    weak var owner: CalciumWindow?
    var picture: NSImage?
    var start: NSPoint?, end: NSPoint?
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill(); bounds.fill()
        guard let owner, let picture else { return }
        NSGraphicsContext.current?.imageInterpolation = .none
        picture.draw(in:imageRect(owner.plane,bounds),from:.zero,operation:.copy,fraction:1,respectFlipped:true,hints:nil)
        if let a = start, let b = end {
            NSColor.white.setStroke()
            NSBezierPath(rect:NSRect(x:min(a.x,b.x),y:min(a.y,b.y),width:abs(a.x-b.x),height:abs(a.y-b.y))).stroke()
        }
    }
    override func mouseDown(with event:NSEvent) {
        start = convert(event.locationInWindow,from:nil); end = nil
    }
    override func mouseDragged(with event:NSEvent) {
        end = convert(event.locationInWindow,from:nil); needsDisplay = true
    }
    override func mouseUp(with event:NSEvent) {
        defer { start = nil; end = nil; needsDisplay = true }
        guard let owner, let a = start else { return }
        let b = convert(event.locationInWindow,from:nil)
        let p = owner.plane, rect = imageRect(p,bounds)
        guard rect.contains(a) else { return }
        func pixel(_ pt:NSPoint) -> (Int,Int) {
            (max(0,min(p.width-1,Int((pt.x-rect.minX)*Double(p.width)/rect.width))),
             max(0,min(p.height-1,Int((pt.y-rect.minY)*Double(p.height)/rect.height))))
        }
        let (x,y) = pixel(a), (u,v) = pixel(b)
        if hypot(a.x-b.x,a.y-b.y) < 3 { owner.pick(y*p.width+x); return }
        var indices = Set<Int>()
        for r in min(y,v)...max(y,v) {
            for c in min(x,u)...max(x,u) where p.hu[r*p.width+c] >= 130 { indices.insert(r*p.width+c) }
        }
        if !indices.isEmpty { owner.apply(indices) }
    }
}
