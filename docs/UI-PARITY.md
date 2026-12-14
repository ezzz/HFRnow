# Interface : adaptation 1:1 du legacy

![De la référence legacy aux vues SwiftUI](diagrams/ui-parity.svg)

Source du schéma : [ui-parity.excalidraw](diagrams/ui-parity.excalidraw).

## Le principe

La première bêta est l'app legacy à l'identique (décision de ezzz, 2026-12-13, [#1911](https://github.com/ezzz/HFRnow/issues/1911)) : mêmes écrans, mêmes polices, mêmes marges, mêmes menus, mêmes gestes, mêmes réglages, un seul rendu. Tout écart d'interface a été retiré par PR, et `scripts/parity_guard.json` fait échouer la CI si un élément retiré revient ([AGENTS.md](../AGENTS.md) §3, règle 10).

## La référence

`legacy/duo-inner-cover` @ `87fe0d1c` ([AGENTS.md](../AGENTS.md) §2). Elle se lit sans être extraite :

```sh
git show 87fe0d1c:<chemin>
git grep -n <motif> 87fe0d1c
```

Quand un comportement est incertain, on lit le code legacy et on cite le fichier et la ligne ; on ne devine pas.

## Pourquoi une partie de l'interface est réécrite

À `87fe0d1c`, le legacy mêle l'Objective-C et le Swift : 185 fichiers `.m` et 41 fichiers `.swift` sous `Classes/`, `SuperHFRplus/` et `HFRswift/`. Les contrôleurs Objective-C importent le code Swift (`#import "HFRswift-Swift.h"`) et le Swift passe par un bridging header (`SuperHFRplus/SuperHFRplus-Bridging-Header.h`). Cette interface ne peut pas être reprise telle quelle dans une app 100 % Swift : les écrans sont donc réécrits en SwiftUI, au-dessus de `HFRKit` ([ARCHITECTURE](ARCHITECTURE.md)), pour produire le même rendu.

## Comment chaque écran reste fidèle

- Chaque vue ou modèle de vue qui porte du code legacy commence par un commentaire `// Port of <fichier legacy> (<symbole>) @ 87fe0d1c. Differences: …` ([AGENTS.md](../AGENTS.md) §4, directive H.2). Il donne le point de départ de chaque contrôle de parité.
- Le tableau [GAP-LEGACY-VS-SWIFT](migration/GAP-LEGACY-VS-SWIFT.md) liste les fonctions une à une, avec la référence legacy.
- Les vérifications à la main sur appareil gardent leurs captures d'écran dans `docs/assets/checks/`.
