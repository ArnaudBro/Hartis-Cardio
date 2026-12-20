// SPDX-License-Identifier: LGPL-3.0-only
import AppKit

extension Exam {
    @MainActor func export(to url: URL, asPDF:Bool, synthetic:Bool = false) throws {
        guard complete else { throw CalciumError("Revue incomplète.") }
        if !asPDF {
            var out = "Type;Coupe;Territoire;Pixels;Surface_mm2;Pic_UH;Facteur;Agatston_UA;Volume_mm3;Revue\n"
            for (i,s) in reviews.enumerated() {
                if s.entries.isEmpty { out += "Vide;\(i+1);;;;;;0;0;Oui\n" }
                for e in s.entries {
                    let f = e.focus
                    out += "Foyer;\(i+1);\(e.region.rawValue);\(f.indices.count);\(f.area);\(f.peak);\(f.factor);\(f.score);\(f.area*planes[i].thickness);Oui\n"
                }
            }
            for aortic in [false,true] where scope.includes(aortic) {
                let t = amount{$0.aortic == aortic}
                out += "Total;;" + (aortic ? "Valve aortique" : "Coronaires") + ";;;;;\(t.score);\(t.volume);Oui\n"
            }
            try Data(out.utf8).write(to:url,options:.atomic)
            return
        }
        let data = NSMutableData()
        var box = CGRect(x:0,y:0,width:595,height:842)
        guard let consumer = CGDataConsumer(data:data), let ctx = CGContext(consumer:consumer,mediaBox:&box,nil) else {
            throw CalciumError("Impossible de créer le PDF.")
        }
        let ink = NSColor(srgbRed:0.07,green:0.15,blue:0.23,alpha:1)
        let teal = NSColor(srgbRed:0,green:0.39,blue:0.41,alpha:1)
        let series = reviews.indices.filter{!reviews[$0].entries.isEmpty}
        let number = 1 + (series.count+3)/4
        func text(_ s:String,_ x:Int,_ y:Int,_ size:CGFloat = 11,_ bold:Bool = false,_ color:NSColor? = nil) {
            (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:NSFont.monospacedDigitSystemFont(ofSize:size,weight:bold ? .semibold : .regular),.foregroundColor:color ?? ink])
        }
        func start(_ n:Int) {
            ctx.beginPDFPage(nil)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:false)
            text("HARTIS   /   CALCIUM",42,787,14,true,teal)
            text(synthetic ? "FANTÔME SYNTHÉTIQUE" : "RECHERCHE UNIQUEMENT",395,789,11,true)
            text("Prototype non validé pour le diagnostic  ·  Attribution manuelle",42,26,10)
            text("\(n) / \(number)",512,26,10)
        }
        func finish() { NSGraphicsContext.restoreGraphicsState(); ctx.endPDFPage() }
        start(1)
        text("Quantification calcique",42,730,25,true)
        text("\(planes.count) coupes revues   ·   \(series.count) avec sélection   ·   " + Date().formatted(date:.numeric,time:.shortened),42,700)
        text(scope.rawValue,42,678,12,true,teal)
        text("Territoire",42,648,12,true); text("Foyers 2D",250,648,12,true)
        text("Agatston (UA)",339,648,12,true); text("Volume (mm³)",453,648,12,true)
        func line(_ title:String,_ t:Amount,_ y:Int,_ bold:Bool) {
            let color = bold ? teal : ink
            text(title,42,y,12,bold,color); text(String(t.count),250,y,12,bold,color)
            text(String(format:"%.2f",t.score),339,y,12,bold,color)
            text(String(format:"%.2f",t.volume),453,y,12,bold,color)
        }
        for (i,r) in Region.allCases.enumerated() {
            guard scope.includes(r.aortic) else { continue }
            line(r == .valve ? "Valve sans détail par cuspide" : r.rawValue,amount{$0 == r},610-i*29-(i>=4 ? 61 : 0),false)
        }
        if scope.includes(false) { line("Total coronaire",amount{!$0.aortic},486,true) } else { text("Coronaires non évaluées",42,486,12,true) }
        if scope.includes(true) { line("Total valvulaire aortique",amount{$0.aortic},307,true) } else { text("Valve non évaluée",42,307,12,true) }
        text("Méthode et limites",42,248,15,true)
        let p = planes[0]
        let notes = [synthetic ? "Test sur objets numériques. Aucune acquisition clinique, aucun patient." : "Protocole déclaré par l’utilisateur : CT sans injection, ECG, 120 kVp, coupes de 3 mm.",
                     String(format:"Espacement des pixels %.4f × %.4f mm. Seuil ≥ 130 UH, aire ≥ 1 mm², 8 voisins.",p.dx,p.dy),
                     "Agatston par coupe = aire × facteur de densité. Pics de 130 / 200 / 300 / 400 UH → 1 / 2 / 3 / 4.",
                     "Volume brut = somme des aires sélectionnées × épaisseur. Sans interpolation.",
                     "Les foyers non attribués sont exclus. Un même foyer sur deux coupes compte deux fois",
                     "dans le nombre de foyers 2D. Les deux scores sont indépendants.",
                     "Aucun identifiant patient ajouté. Les images doivent rester confidentielles."]
        for (i,s) in notes.enumerated() { text(s,42,217-19*i,10) }
        finish()
        for k in stride(from:0,to:series.count,by:4) {
            start(2+k/4)
            text("Coupes annotées",42,735,20,true)
            for (j,r) in Region.allCases.enumerated() {
                let x = 42 + (j%4)*129, y = 706 - (j/4)*19
                r.color.setFill(); NSRect(x:x,y:y+2,width:10,height:10).fill()
                text(r.rawValue,x+14,y,10)
            }
            for j in 0..<min(4,series.count-k) {
                let i = series[k+j], p = planes[i], s = reviews[i]
                let x = 42 + (j%2)*262, y = 406 - (j/2)*303
                let rect = NSRect(x:x,y:y,width:243,height:243)
                NSColor.black.setFill(); rect.fill()
                raster(p,s).draw(in:imageRect(p,rect),from:.zero,operation:.copy,fraction:1)
                text("Coupe \(i+1)   ·   \(s.entries.count) foyer(s)",x,y-21,11,true)
                let c = s.entries.filter{!$0.region.aortic}.reduce(0){$0+$1.focus.score}
                let a = s.entries.filter{$0.region.aortic}.reduce(0){$0+$1.focus.score}
                let labels = [scope.includes(false) ? String(format:"Coronaires %.2f UA",c) : nil,
                              scope.includes(true) ? String(format:"Valve %.2f UA",a) : nil]
                text(labels.compactMap{$0}.joined(separator:"   ·   "),x,y-37,10)
            }
            finish()
        }
        ctx.closePDF()
        try (data as Data).write(to:url,options:.atomic)
    }
}
