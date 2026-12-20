// SPDX-License-Identifier: LGPL-3.0-only
import AppKit
import IsiXPluginKit

public final class Hartis: IsiXPlugin {
    private var host: IsiXPluginContext?
    private var analysis: CalciumWindow?
    public init() {}
    public func activate(with context: IsiXPluginContext) throws {
        host = context
        try context.register(IsiXCommand(id:"hartis-calcium",title:"Hartis Calcium — Coronaires et valve aortique",
            placement:.imageFilters,requirement:.viewer)) { [weak self] invocation in
            guard let self, let viewer = invocation.viewer else { throw IsiXPluginError.viewerClosed }
            if let active = self.analysis {
                active.showWindow(nil)
                let warning = NSAlert()
                warning.messageText = "Analyse déjà ouverte"
                warning.informativeText = "Cette analyse reste liée à la série initiale. Fermez-la avant de changer de série."
                warning.runModal()
                return
            }
            do {
                let series = try viewer.series()
                guard series.phaseCount == 1, (2...512).contains(series.sliceCount), series.modality == "CT",
                      let uid = series.seriesInstanceUID, !uid.isEmpty else {
                    throw CalciumError("Sélectionner une série CT unique de 2 à 512 coupes, sans phase multiple.")
                }
                let g0 = try viewer.geometry()
                guard abs(g0.sliceThickness-3)<0.01, (1...2048).contains(g0.columns), (1...2048).contains(g0.rows),
                      g0.columns*g0.rows*series.sliceCount <= 100_000_000 else { throw CalciumError("Épaisseur de 3 mm obligatoire. Limite de 100 millions de pixels.") }
                let confirm = NSAlert()
                confirm.messageText = "Confirmer le protocole de recherche"
                confirm.informativeText = "Série complète de " + String(series.sliceCount) + " coupes natives, sans injection, synchronisée ECG à 120 kVp ? Vérifier ces paramètres à la console. L’extension ne peut pas les confirmer automatiquement. Ne pas utiliser un angioscanner injecté."
                let scope = NSPopUpButton(frame:NSRect(x:0,y:0,width:300,height:30))
                scope.addItems(withTitles:Scope.allCases.map(\.rawValue))
                confirm.accessoryView = scope
                confirm.addButton(withTitle:"Annuler")
                confirm.addButton(withTitle:"Je confirme le protocole")
                guard confirm.runModal() == .alertSecondButtonReturn else { return }
                var stack: [Plane] = []
                for i in 0..<series.sliceCount {
                    let image = try viewer.image(slice:i,phase:0)
                    let g = image.geometry, o = g.imagePosition
                    guard image.attributes.modality == "CT", image.attributes.seriesInstanceUID == uid,
                          let h = image.scalarPixels, g.rows == g0.rows, g.columns == g0.columns else {
                        throw CalciumError("Série hétérogène ou pixels CT indisponibles.")
                    }
                    stack.append(Plane(width:g.columns,height:g.rows,dx:g.columnSpacing,dy:g.rowSpacing,
                        thickness:g.sliceThickness,origin:[o.x,o.y,o.z],axes:g.imageOrientation,hu:h.samples))
                }
                let panel = CalciumWindow(try Exam(stack,scope:Scope.allCases[scope.indexOfSelectedItem]))
                self.analysis = panel
                panel.onClose = { [weak self] in self?.analysis = nil }
                panel.showWindow(nil)
            } catch { NSAlert(error:error).runModal() }
        }
        try context.register(IsiXCommand(id: "hartis-check", title: "Hartis Cardio — Vérifier la coupe",
            placement: .imageFilters, requirement: .viewer)) { invocation in
            guard let viewer = invocation.viewer else { throw IsiXPluginError.viewerClosed }
            let image = try viewer.image()
            let g = image.geometry
            let alert = NSAlert()
            alert.messageText = "Hartis Cardio · Contrôle technique"
            var lines = ["\(g.columns) × \(g.rows) pixels",
                         String(format: "Espacement ligne / colonne : %.3f / %.3f mm", g.rowSpacing, g.columnSpacing)]
            if let pixels = image.scalarPixels?.samples, let low = pixels.min(), let high = pixels.max() {
                lines.append(String(format: "Valeurs de modalité : %.1f à %.1f", low, high))
            } else { lines.append("Pas de données scalaires") }
            lines.append("Prototype de recherche · Aucun score clinique")
            alert.informativeText = lines.joined(separator: "\n")
            alert.runModal()
        }
    }
    public func deactivate() { analysis?.close(); analysis = nil; host = nil }
}
