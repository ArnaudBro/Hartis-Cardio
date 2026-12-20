// SPDX-License-Identifier: LGPL-3.0-only
import AppKit
import UniformTypeIdentifiers

@MainActor final class CalciumWindow: NSWindowController, NSWindowDelegate {
    var exam: Exam
    var index = 0
    var plane: Plane { exam.planes[index] }
    var candidates: [Focus] = []
    var history: [(Int, Review)] = []
    var buttons: [NSButton] = []
    var rows: [NSTextField] = []
    var onClose: (() -> Void)?
    let canvas = CalciumCanvas(frame:NSRect(x:18,y:105,width:554,height:554))
    let heading = NSTextField(labelWithString:"")
    let info = NSTextField(labelWithString:"")
    let totals = NSTextField(labelWithString:"")
    let progress = NSTextField(labelWithString:"")
    let slider = NSSlider()
    let overlay = NSButton(checkboxWithTitle:"Afficher les candidats en rouge",target:nil,action:nil)
    var selected: Region? = .lm
    var pdf = NSButton(), csv = NSButton(), undoButton = NSButton(), validate = NSButton()
    init(_ data: Exam) {
        exam = data
        selected = data.scope == .avc ? .valve : .lm
        let win = NSWindow(contentRect:NSRect(x:0,y:0,width:980,height:722),
                           styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        super.init(window:win)
        win.title = "Hartis Calcium   ·   Recherche uniquement"
        win.isReleasedWhenClosed = false
        win.appearance = NSAppearance(named:.darkAqua)
        win.delegate = self
        let content = win.contentView!
        func label(_ text:String,_ x:Int,_ y:Int,_ w:Int,_ size:CGFloat = 13,_ field:NSTextField? = nil) {
            let item = field ?? NSTextField(labelWithString:text)
            item.frame = NSRect(x:x,y:y,width:w,height:24)
            item.font = .systemFont(ofSize:size,weight:size>14 ? .semibold : .regular)
            content.addSubview(item)
        }
        @discardableResult func button(_ name:String,_ x:Int,_ y:Int,_ w:Int,_ selector:Selector) -> NSButton {
            let item = NSButton(title:name,target:self,action:selector)
            item.frame = NSRect(x:x,y:y,width:w,height:30)
            content.addSubview(item)
            return item
        }
        label("Hartis Calcium",18,680,200,20)
        label("",210,678,356,14,heading)
        label("RECHERCHE   /   CT sans injection   ·   3 mm",598,679,370,13)
        canvas.owner = self
        content.addSubview(canvas)
        overlay.target = self; overlay.action = #selector(refresh)
        overlay.state = .on; overlay.frame = NSRect(x:18,y:76,width:270,height:24)
        content.addSubview(overlay)
        label("",297,73,280,12,progress)
        button("‹",15,38,44,#selector(back))
        button("›",533,38,44,#selector(next))
        slider.frame = NSRect(x:65,y:40,width:460,height:26)
        slider.minValue = 0; slider.maxValue = Double(data.planes.count-1)
        slider.target = self; slider.action = #selector(slide)
        content.addSubview(slider)
        label("",18,5,950,12,info)
        label("Territoire",600,632,190,16)
        label("Agatston · Volume (mm³)",794,632,180,13)
        for (i,r) in Region.allCases.enumerated() {
            let y = 597-i*34-(i>=4 ? 12 : 0)
            let control = button(r.rawValue,604,y,178,#selector(choose(_:)))
            control.tag = i
            control.isEnabled = data.scope.includes(r.aortic)
            buttons.append(control)
            let dot = NSTextField(labelWithString:"●")
            dot.textColor = r.color; dot.frame = NSRect(x:589,y:y+6,width:18,height:20)
            content.addSubview(dot)
            let line = NSTextField(labelWithString:"")
            label("",800,y,168,13,line)
            rows.append(line)
        }
        buttons.append(button("Effacer",602,304,112,#selector(choose(_:))))
        buttons.last?.tag = 8
        undoButton = button("Annuler l’édition",718,304,150,#selector(undoEdit))
        label("Clic sur un foyer ou glisser pour une zone partielle.",598,272,379,13)
        label("Exclure os, paroi aortique, mitrale et chambre de chasse.",598,249,380,12)
        label("Les foyers non attribués ne comptent pas.",598,226,370,13)
        totals.frame = NSRect(x:602,y:145,width:365,height:71)
        totals.maximumNumberOfLines = 3
        totals.font = .monospacedDigitSystemFont(ofSize:15,weight:.semibold)
        content.addSubview(totals)
        validate = button("Valider la coupe et avancer",597,106,364,#selector(confirm))
        button("Première coupe à revoir",597,74,364,#selector(unchecked))
        pdf = button("Rapport PDF",597,37,181,#selector(exportFile(_:)))
        csv = button("Détails CSV",781,37,180,#selector(exportFile(_:)))
        win.center()
        loadSlice(0)
    }
    required init?(coder:NSCoder) { fatalError() }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        guard exam.reviews.contains(where:{$0.checked || !$0.entries.isEmpty}) else { return true }
        let alert = NSAlert()
        alert.messageText = "Fermer cette analyse ?"
        alert.informativeText = "Les annotations ne seront pas conservées. Les rapports déjà exportés restent disponibles."
        alert.addButton(withTitle:"Continuer la revue"); alert.addButton(withTitle:"Fermer")
        return alert.runModal() == .alertSecondButtonReturn
    }
    func windowWillClose(_ notification: Notification) { onClose?() }
    func loadSlice(_ i:Int) {
        index = max(0,min(i,exam.planes.count-1))
        slider.integerValue = index
        candidates = plane.detect()
        info.stringValue = "Seuil ≥ 130 UH   ·   Surface ≥ 1 mm²   ·   \(candidates.count) candidats   ·   Vérifier chaque coupe avant export."
        refresh()
    }
    @objc func refresh() {
        let review = exam.reviews[index]
        canvas.picture = raster(plane,review,candidates:overlay.state == .on ? candidates : [])
        canvas.needsDisplay = true
        heading.stringValue = "Coupe \(index+1) / \(exam.planes.count)    ·    " + (review.checked ? "Revue" : "À vérifier")
        progress.stringValue = "\(exam.reviews.filter(\.checked).count) / \(exam.planes.count) revues   ·   \(review.entries.count) foyers retenus ici"
        for (i,r) in Region.allCases.enumerated() {
            let v = exam.amount{$0 == r}
            rows[i].stringValue = !exam.scope.includes(r.aortic) ? "Non évalué" : String(format:"%8.2f   ·   %8.2f",v.score,v.volume)
        }
        for b in buttons {
            let chosen = b.tag == (selected.flatMap{Region.allCases.firstIndex(of:$0)} ?? 8)
            b.bezelColor = chosen ? .systemBlue : nil
            b.title = (chosen ? "✓ " : "") + (b.tag == 8 ? "Effacer" : Region.allCases[b.tag].rawValue)
        }
        let c = exam.amount{!$0.aortic}, a = exam.amount{$0.aortic}
        totals.stringValue = (exam.complete ? "Revue terminée" : "Totaux provisoires") +
            (exam.scope.includes(false) ? String(format:"\nCoronaires   %.2f UA   ·   %.2f mm³",c.score,c.volume) : "\nCoronaires non évaluées") +
            (exam.scope.includes(true) ? String(format:"\nValve            %.2f UA   ·   %.2f mm³",a.score,a.volume) : "\nValve non évaluée")
        pdf.isEnabled = exam.complete; csv.isEnabled = exam.complete
        undoButton.isEnabled = !history.isEmpty
    }
    @objc func choose(_ sender:NSButton) {
        selected = sender.tag == 8 ? nil : Region.allCases[sender.tag]
        refresh()
    }
    func pick(_ j:Int) {
        if let f = exam.reviews[index].entries.first(where:{$0.focus.indices.contains(j)})?.focus { apply(Set(f.indices)); return }
        let taken = Set(exam.reviews[index].entries.flatMap{$0.focus.indices})
        if let f = plane.detect(excluding:taken).first(where:{$0.indices.contains(j)}) { apply(Set(f.indices)) }
        else { info.stringValue = "Aucun foyer admissible à cet endroit." }
    }
    func remember() {
        history.append((index,exam.reviews[index]))
        if history.count > 100 { history.removeFirst() }
    }
    func apply(_ indices:Set<Int>) {
        remember()
        exam.edit(slice:index,pixels:indices,region:selected)
        let retained = exam.reviews[index].entries.filter{$0.region == selected && !indices.isDisjoint(with:$0.focus.indices)}
        if let f = retained.first?.focus {
            info.stringValue = String(format:"%d foyer(s) modifié(s) · Premier foyer : %.2f mm² · Pic %.1f UH · Facteur %d · %.2f UA",retained.count,f.area,f.peak,f.factor,f.score)
        } else { info.stringValue = selected == nil ? "Zone retirée. Les fragments sous 1 mm² sont exclus." : "Aucun fragment de 1 mm² retenu. Vérifier la sélection ou annuler." }
        refresh()
    }
    @objc func undoEdit() {
        if let (i,r) = history.popLast() { exam.reviews[i] = r; loadSlice(i) }
    }
    @objc func confirm() {
        exam.reviews[index].checked = true
        if let i = exam.reviews.indices.first(where:{$0 > index && !exam.reviews[$0].checked}) { loadSlice(i) }
        else { unchecked() }
    }
    @objc func unchecked() { loadSlice(exam.reviews.firstIndex{!$0.checked} ?? index) }
    @objc func slide() { loadSlice(Int(slider.doubleValue.rounded())) }
    @objc func back() { loadSlice(index-1) }
    @objc func next() { loadSlice(index+1) }
    @objc func exportFile(_ sender:NSButton) {
        guard exam.complete else { return }
        let warning = NSAlert()
        warning.messageText = "Confirmer la revue anatomique"
        warning.informativeText = exam.scope.rawValue + ". Confirmez que les territoires sélectionnés ont été examinés sur toutes les coupes. Tout territoire évalué sans attribution sera compté à zéro."
        warning.addButton(withTitle:"Revoir"); warning.addButton(withTitle:"Exporter")
        guard warning.runModal() == .alertSecondButtonReturn else { return }
        let panel = NSSavePanel()
        let asPDF = sender === pdf
        panel.allowedContentTypes = [asPDF ? .pdf : .commaSeparatedText]
        panel.nameFieldStringValue = "Hartis-Calcium-" + UUID().uuidString.prefix(8) + (asPDF ? ".pdf" : ".csv")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try exam.export(to:url,asPDF:asPDF)
            info.stringValue = "Export enregistré localement. Les images du rapport sont à protéger."
        } catch { NSAlert(error:error).runModal() }
    }
}
