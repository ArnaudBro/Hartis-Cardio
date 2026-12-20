# Hartis Cardio · Phase 0

Extension de recherche pour IsiX 6.1.8 sur Apple Silicon. Le menu des filtres d’image donne accès à « Hartis Cardio — Vérifier la coupe ». La commande lit les dimensions, l’espacement et les extrema de la coupe courante. Elle ne pose aucun diagnostic et ne produit aucun score. Ne pas déposer d’examen dans Git.

## Test de chargement depuis la racine du dépôt

Définir SDK avec le chemin du répertoire décompressé IsiXPluginKit-SDK-6.1.8 de la version officielle.

```sh
python3 Hartis/build.py "$SDK"
codesign --verify --strict build/Hartis/HartisCardio.isixplugin
swiftc -swift-version 6 -F "$SDK" -Xlinker -rpath -Xlinker "/Applications/IsiX DICOM Viewer.app/Contents/Frameworks" Hartis/check.swift -o build/check
build/check "$PWD/build/Hartis/HartisCardio.isixplugin"
```

Le test instancie la classe principale avec le framework installé. Vérifier séparément l’activation dans IsiX sur le volume produit par tools/generate-ct-phantom-fixture.py, puis les reconstructions MPR, CPR et 3D. La compilation de l’application complète utilise make et Xcode, voir le README amont.
