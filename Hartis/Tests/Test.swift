// SPDX-License-Identifier: LGPL-3.0-only
import AppKit
import PDFKit

@main struct Tests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let root = URL(fileURLWithPath:CommandLine.arguments[1])
        let planes = try JSONDecoder().decode([Plane].self,from:Data(contentsOf:root.appendingPathComponent("planes.json")))
        let initial = try Exam(planes)
        precondition(planes.count == 8)
        for (i,p) in planes.enumerated() {
            let f = p.detect()
            precondition(f.count == 2 && f[0].area == 4 && f[1].area == 1)
            precondition(f[0].factor == i%4+1 && f[1].factor == 4)
        }
        let reversed = try Exam(Array(planes.reversed()))
        precondition(reversed.planes.count == 8)
        func invalid(_ p:[Plane]) { precondition((try? Exam(p)) == nil) }
        invalid([]); invalid([planes[0]]); invalid([planes[0],planes[0]])
        invalid([planes[0],planes[2]]); invalid([planes[0],planes[1],planes[0]])
        func small(_ h:[Float], _ dz:Double=3, _ dx:Double=0.5) -> Plane {
            Plane(width:4,height:3,dx:dx,dy:1,thickness:dz,origin:[0,0,0],axes:[1,0,0,0,1,0],hu:h)
        }
        let h:[Float] = [130,0,0,0,0,399.9,0,0,0,0,0,0]
        precondition(small(h).detect().first?.score == 3)
        precondition(small([0,0,0,200,200,0,0,0,0,0,0,0]).detect().isEmpty)
        precondition(small([129.99,130,0,0,0,0,0,0,0,0,0,0]).detect().isEmpty)
        func shifted(_ p:Plane) -> Plane {
            Plane(width:4,height:3,dx:p.dx,dy:p.dy,thickness:p.thickness,origin:[0,0,3],axes:p.axes,hu:p.hu)
        }
        for p in [small(h,1),small(h,3,0),small([Float.nan]+Array(h.dropFirst())),small([])] { invalid([p,shifted(p)]) }
        print("PASS thresholds, geometry, 8-connectivity, minimum area, rejection")
        let win = CalciumWindow(initial)
        let first = 41*128+33, second = 80*128+80
        let pdf = root.appendingPathComponent("test.pdf"), csv = root.appendingPathComponent("test.csv")
        precondition(!win.pdf.isEnabled && !win.csv.isEnabled)
        do { try initial.export(to:pdf,asPDF:true); fatalError("unreviewed export") } catch is CalciumError {}
        win.loadSlice(3); win.pick(first)
        precondition(win.exam.amount{_ in true}.score == 16)
        win.selected = nil; win.apply([first])
        precondition(win.exam.amount{_ in true}.score == 3.75)
        win.undoEdit(); win.selected = .valve; win.pick(first)
        precondition(win.exam.amount{!$0.aortic}.score == 0 && win.exam.amount{$0.aortic}.score == 16)
        win.selected = nil; win.pick(first)
        precondition(win.exam.amount{_ in true}.score == 0)
        win.loadSlice(0)
        for i in 0..<8 {
            precondition(win.index == i)
            win.choose(win.buttons[i]); win.pick(first)
            win.choose(win.buttons[4]); win.pick(second)
            win.confirm()
        }
        let c = win.exam.amount{!$0.aortic}, a = win.exam.amount{$0.aortic}
        precondition(c.score == 40 && c.volume == 48 && c.count == 4)
        precondition(a.score == 72 && a.volume == 72 && a.count == 12)
        precondition(win.pdf.isEnabled && win.csv.isEnabled)
        print("PASS review, reassignment, undo, correction, CAC 40/48, AVC 72/72")
        win.showWindow(nil)
        win.window!.display()
        let view = win.window!.contentView!
        view.layoutSubtreeIfNeeded()
        let preview = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:preview)
        let flat = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:980,pixelsHigh:722,bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:flat)
        NSColor(white:0.14,alpha:1).setFill()
        view.bounds.fill()
        let snapshot = NSImage(size:view.bounds.size)
        snapshot.addRepresentation(preview)
        snapshot.draw(in:view.bounds,from:.zero,operation:.sourceOver,fraction:1)
        NSGraphicsContext.restoreGraphicsState()
        try flat.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("window.png"))
        win.window!.orderOut(nil)
        try win.exam.export(to:pdf,asPDF:true,synthetic:true)
        try win.exam.export(to:csv,asPDF:false)
        let doc = PDFDocument(url:pdf)!
        precondition(doc.pageCount == 3 && doc.string!.contains("Total coronaire") && doc.string!.contains("Total valvulaire"))
        for i in 0..<3 {
            let image = doc.page(at:i)!.thumbnail(of:NSSize(width:595,height:842),for:.mediaBox)
            let bitmap = NSBitmapImageRep(data:image.tiffRepresentation!)!
            try bitmap.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent("page-\(i).png"))
        }
        let rows = try String(contentsOf:csv,encoding:.utf8).split(separator:"\n")
        precondition(rows.count == 19 && rows.allSatisfy{$0.split(separator:";",omittingEmptySubsequences:false).count == 10})
        win.selected = nil; win.pick(second)
        precondition(!win.exam.complete && !win.pdf.isEnabled)
        for scope in [Scope.cac,.avc] {
            var single = try Exam(planes,scope:scope)
            single.edit(slice:0,pixels:Set(planes[0].detect()[0].indices),region:scope == .cac ? .valve : .lm)
            precondition(single.reviews[0].entries.isEmpty)
            for i in single.reviews.indices { single.reviews[i].checked = true }
            let target = root.appendingPathComponent(scope.rawValue+".pdf")
            try single.export(to:target,asPDF:true,synthetic:true)
            let content = PDFDocument(url:target)!.string!
            precondition(content.contains(scope == .cac ? "Valve non évaluée" : "Coronaires non évaluées"))
        }
        print("PASS separate scopes and zero scores")
        print("PASS report, CSV, invalidation after editing")
    }
}
