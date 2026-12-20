// SPDX-License-Identifier: LGPL-3.0-only
import AppKit
import IsiXPluginKit

public final class Hartis: IsiXPlugin {
    private var host: IsiXPluginContext?
    public init() {}
    public func activate(with context: IsiXPluginContext) throws {
        host = context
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
    public func deactivate() { host = nil }
}
