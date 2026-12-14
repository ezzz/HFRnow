SwiftHFR - Compatible iOS 26+
=========================
Application iOS (iPhone et iPad) pour le forum hardware.fr, réécrite en Swift et SwiftUI :o


Roadmap
-------------------------

<table>
  <tr>
    <th>Version</th><th>Type</th><th>Sortie</th>
  </tr>
<tr>
    <td>1.0</td><td>Première bêta</td><td>TBD</td>
  </tr>
</table>

0) La proposition
-------------------------

* **Un moteur réécrit en Swift natif**, à la place de l'Objective-C du legacy.
* **iOS 26 au minimum** (`Packages/HFRKit/Package.swift`), contre iOS 17.0 pour le legacy (`IPHONEOS_DEPLOYMENT_TARGET = 17.0`, cible `SuperHFRplus`, `SuperHFRplus.xcodeproj/project.pbxproj:6085` @ `87fe0d1c`).
* **Sécurité** : aucun secret dans le dépôt (analyse gitleaks à chaque push, protection des pushs de GitHub) ; une seule dépendance tierce, [SwiftSoup](https://github.com/scinfu/SwiftSoup), confinée au module `HFRParsing` ([ADR 0002](docs/adr/0002-swiftsoup-html-parser.md)), et aucune autre sans ADR.

1) Moteur (engine rewrite)
-------------------------

Auteur : [francoisgn](https://github.com/francoisgn)

![Le moteur HFRKit : cinq modules sous l'app SwiftUI, et l'oracle legacy qui valide les parseurs](docs/diagrams/engine.svg)

* **Cinq modules aux frontières imposées** : `HFRModels`, `HFRParsing`, `HFRNetwork`, `HFRStorage`, `HFRClient`. `Package.swift` interdit à `HFRParsing`, `HFRNetwork` et `HFRStorage` de dépendre l'un de l'autre ; les flux à plusieurs étapes sont composés dans `HFRClient`.
* **Des parseurs purs** : HTML en entrée, modèles en sortie, sans état global ni accès réseau.
* **Un moteur sans interface** : rien dans `HFRKit` n'importe SwiftUI, UIKit ou WebKit, il compile et se teste sous Linux.
* **async/await** partout, sans GCD ni closures de complétion.
* **Tests différentiels contre l'oracle legacy** : les parseurs doivent reproduire la sortie de l'app legacy sur de vraies pages anonymisées ([ADR 0004](docs/adr/0004-legacy-app-as-oracle.md)).

Pour aller plus loin : [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

2) Interface : adaptation 1:1 du legacy
-------------------------

L'app reproduit le legacy @ `87fe0d1c` à l'identique : mêmes écrans, mêmes polices et marges, mêmes menus, mêmes gestes, mêmes réglages, un seul rendu. Une partie de l'interface est réécrite en SwiftUI, car l'Objective-C et le Swift du legacy sont entremêlés et ne peuvent pas être repris tels quels.

![De la référence legacy aux vues SwiftUI : lire, reproduire, un seul rendu](docs/diagrams/ui-parity.svg)

Pour aller plus loin : [docs/UI-PARITY.md](docs/UI-PARITY.md).

Crédits
-------------------------

* [FLKone](https://github.com/FLKone/SuperHFRplus) (HFR+ et SuperHFR+) et [ezzz](https://github.com/ezzz/HFRnow) (HFRnow) : les apps dont SwiftHFR est le successeur, voir [CREDITS.md](CREDITS.md)
* [SwiftSoup](https://github.com/scinfu/SwiftSoup)
* Icônes/Picto [icons8](https://icons8.com/)

Le code est sous licence [PolyForm Noncommercial 1.0.0](LICENSE) : libre d'usage, de modification et de partage pour tout usage non commercial. La [documentation du protocole HFR](docs/HFR-PROTOCOL.md) et les fixtures sont sous [CC BY 4.0](LICENSE-docs.md).
Projet communautaire indépendant, non affilié à Hardware.fr.
