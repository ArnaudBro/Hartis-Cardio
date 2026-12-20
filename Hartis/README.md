# Hartis Calcium 0.2.0

Extension de recherche pour IsiX 6.1.8 sur Mac Apple Silicon. Le lecteur reste en lecture seule. La commande de contrôle de coupe de la phase 0 est conservée. Aucune validation clinique, aucune conclusion diagnostique.

## Utilisation

1. Dans le visualiseur 2D, ouvrir une série CT axiale complète et native, sans injection, à 120 kVp, synchronisée ECG, avec des coupes contiguës de 3 mm. Vérifier ces paramètres à la console. L’extension ne peut pas confirmer le contraste, la tension ni la synchronisation. Ne pas utiliser sur un coroscanner injecté ou une reconstruction interpolée.
2. Choisir **Extensions → Filtres d’image → Hartis Calcium — Coronaires et valve aortique**. Choisir les coronaires, la valve ou les deux. La fenêtre travaille sur une copie de la série initiale. La fermer avant de changer de série.
3. Choisir un territoire puis cliquer sur un foyer rouge. Un rectangle tracé par glissement affecte tous les pixels admissibles qu’il contient, même sur plusieurs foyers. Un clic sur une attribution la réaffecte. **Effacer** retire les pixels sélectionnés. **Annuler l’édition** remonte jusqu’à 100 modifications. Les foyers restés rouges sont exclus.
4. Identifier manuellement les coronaires ou les feuillets aortiques. Pour la valve, utiliser soit la catégorie générale pour les dépôts non ventilés, soit les cuspides. Le total valvulaire regroupe les quatre lignes. Exclure les calcifications voisines, notamment paroi aortique, ostia coronaires, mitrale et chambre de chasse. Ne pas valider une attribution incertaine.
5. Valider chaque coupe, même vide. Toute modification impose une nouvelle revue de la coupe concernée. Un territoire évalué sans sélection produit un zéro. Un territoire hors périmètre reste non évalué. Exporter le PDF illustré ou le CSV avant fermeture. Pas de sauvegarde des annotations à la fermeture. Le PDF inclut des images, le protéger comme l’examen source. Aucun transfert réseau dans le plugin.

## Méthode et limites

- Le SDK fournit les pixels en unités de modalité. Aucun second réétalonnage. Fenêtre de lecture fixe de −100 à 400 UH, sans changement des pixels mesurés.
- Seuil inclusif de 130 UH. Choix de cette implémentation à vérifier contre la station de référence : connexité 2D à huit voisins et aire minimale de 1 mm² après attribution. La correction recalcule les composantes, les aires, les pics et les facteurs par territoire. Les fragments sous le minimum sont retirés.
- Agatston en UA par foyer et par coupe égal à la surface en mm² multipliée par 1, 2, 3 ou 4 à partir de 130, 200, 300 ou 400 UH. Volume brut en mm³ égal à l’aire multipliée par l’épaisseur. Aucune interpolation. Les comptages sont des composantes par coupe, pas des plaques 3D.
- Une phase, 2 à 512 coupes, 100 millions de pixels au maximum. Contrôles de dimensions, axe, positions, espacement et épaisseur d’après les valeurs fournies par IsiX. Ils ne garantissent pas la couverture anatomique, l’absence d’artefacts ni la qualité du protocole. Les numéros de coupe suivent l’ordre du visualiseur.
- Méthodes de référence : [pondération coronaire](https://pmc.ncbi.nlm.nih.gov/articles/PMC3955514/) et [sélection valvulaire sur acquisition native](https://pmc.ncbi.nlm.nih.gov/articles/PMC11051576/). Aucun seuil d’interprétation clinique n’est intégré.

## Compilation et essais

Depuis la racine du dépôt sous macOS avec Xcode configuré et le [SDK 6.1.8](https://github.com/ThalesMMS/IsiX-DICOM-Viewer-macOS/releases/tag/v6.1.8) décompressé, définir SDK sur le dossier contenant IsiXPluginKit.framework. Utiliser Python avec numpy et pydicom 3. Les tests graphiques nécessitent une session macOS ouverte.

```sh
python3 Hartis/build.py "$SDK"
codesign --verify --strict build/Hartis/HartisCardio.isixplugin
bash Hartis/Tests/run.sh
# Après compilation Debug du visualiseur avec make
bash Hartis/Tests/host.sh
```

Le test principal produit dans build/Hartis un fantôme de 8 coupes, un PDF de 3 pages et un CSV. Les affectations programmées sont artificielles. Chaque grand carré mesure 4 mm² et les pics suivent les quatre classes deux fois. Les quatre premiers vont aux coronaires, les quatre derniers à la valve. Chaque coupe ajoute 1 mm² de facteur 4 à la valve. Les contrôles attendent 40 UA et 48 mm³ pour les coronaires, 72 UA et 72 mm³ pour la valve. Des essais négatifs couvrent les doublons, les intervalles incohérents, les épaisseurs incompatibles, les petites surfaces et les exports incomplets. Le test d’hôte active le plugin compilé avec le simulateur IsiX, vérifie la commande et ouvre la fenêtre sur une série synthétique. Il ne valide pas l’usage clinique ni une lecture de bout en bout sur un examen réel.

Pour la copie de développement lancée par script/build_and_run.sh, installer le paquet compilé dans le sous-dossier `Isolated Plugins/User/Library/Application Support/IsiX/Plugins/` de la base de test, application fermée. Ne jamais intégrer des données de patient au dépôt.
