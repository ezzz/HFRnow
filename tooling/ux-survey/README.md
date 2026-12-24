# Questionnaire UX : le formulaire

Service du questionnaire sur la suite de l'app (lot UX-10, #634). Il suit
[`docs/ux/questionnaire/formulaire-spec.md`](../../docs/ux/questionnaire/formulaire-spec.md) ; les textes viennent de
[`questions.md`](../../docs/ux/questionnaire/questions.md) et [`donnees.md`](../../docs/ux/questionnaire/donnees.md).
Un binaire Go (bibliothèque standard, plus deux dépendances tierces épinglées : `modernc.org/sqlite` et `golang.org/x/text` pour la normalisation NFC), un front sans framework ni
étape de build, une base SQLite. Aucun cookie, aucune requête vers un autre domaine, aucune mesure d'audience.

## Tests

```bash
cd tooling/ux-survey
go vet ./... && go test ./...
node --test web/logique.test.mjs
```

Le test de concordance relit `docs/ux/questionnaire/questions.md` : une correction de libellé là-bas fait échouer
`go test` tant que `contenu/questionnaire.json` n'est pas mis à jour.

## Lancer en local

```bash
cd tooling/ux-survey
UX_ORIGINE=http://127.0.0.1:8080 UX_PROXY_DE_CONFIANCE=aucun \
UX_FERMETURE=2026-12-31T23:00:00+01:00 UX_MENTION_MAJ=2026-11-09 \
go run ./cmd/ux-survey serve
```

Puis ouvrir <http://127.0.0.1:8080/>. Les données vont dans `./donnees` (ignoré par git).

## Configuration

| Variable | Défaut | Rôle |
|---|---|---|
| `UX_ADRESSE` | `127.0.0.1:8080` | Adresse d'écoute |
| `UX_DONNEES` | `./donnees` | Base, `cle-ip`, `agregats.json` |
| `UX_ORIGINE` | obligatoire | Origine publique ; un `POST` d'une autre origine est refusé ; HSTS si `https://` |
| `UX_PROXY_DE_CONFIANCE` | obligatoire | IP ou CIDR du proxy (liste séparée par des virgules), ou `aucun` |
| `UX_FERMETURE` | obligatoire | RFC 3339 avec décalage ; la date d'effacement vaut cette date + 2 mois |
| `UX_MENTION_MAJ` | obligatoire | `AAAA-MM-JJ`, date de mise à jour de la mention |
| `UX_SEUIL_STATS` | `10` | Seuil D3 ; moins de 10 est refusé |
| `UX_MAX_PAR_IP` | `3` | Envois acceptés par adresse |
| `UX_CODE_ACCES` | vide | Accès restreint (utilisateur `test`) pour le test à cinq ; aléatoire, 20 caractères au moins ; 10 essais faux par adresse et par dix minutes |
| `UX_PLAFOND_HORAIRE` | `300` | Envois acceptés par heure, tous clients confondus ; au-delà, 503 (un jeton déjà reçu reçoit toujours 409). À régler selon l'affluence attendue le jour de l'annonce ; il peut aussi bloquer le formulaire : surveiller les lignes `refus: plafond-horaire` |

Le service refuse de démarrer si une variable obligatoire manque ou si une valeur entre accolades d'une page reste
après remplacement.

## Déploiement (Docker Compose)

Voir la section 11 de la spécification. Le questionnaire est un projet Compose à part, publié seulement sur la boucle locale.

```bash
cd tooling/ux-survey/deploy
cp ux-survey.env.exemple ux-survey.env   # puis adapter ; jamais versionné
install -d -m 0700 -o 65532 -g 65532 /srv/ux-survey/donnees   # = UX_DOSSIER_DONNEES, obligatoire
docker compose --env-file ux-survey.env up -d --build
ss -ltn | grep 18080                      # doit n'écouter que sur 127.0.0.1
curl -I http://127.0.0.1:18080/healthz
docker compose ps                         # STATUS « healthy » : sonde `ux-survey sante` (l'image n'a ni shell ni curl)
```

**Exposition par Tailscale Funnel** (décision du PO, #706) : Funnel devant le port de boucle locale, par exemple

```bash
tailscale funnel --bg 18080
```

Funnel doit être en **mode proxy HTTP** (`tailscale funnel status` : `proxy http://127.0.0.1:18080`), jamais en mode TCP, où l'en-tête du client passerait tel quel. `UX_ORIGINE` est alors l'URL `*.ts.net` donnée par Funnel. À vérifier sur l'hôte avant l'ouverture (spec §13) : quel
en-tête Funnel transmet avec l'adresse du client, et que deux clients aux IP différentes ont deux compteurs
(étape 3 du §11). Le service ne lit que la dernière adresse de `X-Forwarded-For` ; si Funnel utilise un autre en-tête, il
faudra ajouter `UX_EN_TETE_CLIENT`. `deploy/Caddyfile.exemple` ne sert qu'en secours.

Le journal d'accès de Tailscale ou du proxy pour ce questionnaire doit être coupé, ou sans IP, agent utilisateur ni
référent (R1).

## Exploitation (sur le serveur)

Les commandes s'exécutent dans le conteneur, qui porte déjà l'environnement :

```bash
docker compose exec ux-survey /ux-survey export --format analyse --sortie /donnees/exports/analyse
docker compose exec ux-survey /ux-survey export --format agregats --sortie /donnees/exports/agregats
docker compose exec ux-survey /ux-survey sauvegarder /donnees/sauvegardes/copie.db
docker compose exec ux-survey /ux-survey fermer
docker compose exec ux-survey /ux-survey effacer
```

- `export --format analyse|agregats|pseudos` écrit `<préfixe>-AAAA-MM-JJ.csv` (et `.json`, sauf `pseudos`) en 0600.
  `analyse` : pseudonymisé, textes libres compris, colonne `textes_relus` vide. `agregats` : seul jeu gardé après
  l'effacement. `pseudos` : pour les demandes de droits seulement. Le dossier de sortie doit exister.
- `sauvegarder` : copie cohérente par `VACUUM INTO`, sans `cle-ip`. Seule sauvegarde prise en charge ; ne jamais copier
  le fichier de base pendant que le service tourne.
- `fermer` et `effacer` refusent de s'exécuter avant `UX_FERMETURE` (pour fermer plus tôt, avancer `UX_FERMETURE` et
  redémarrer). Le service les lance aussi seul : fermeture au premier passage horaire après `UX_FERMETURE`, effacement
  à `UX_FERMETURE` + 2 mois. `effacer` est idempotent et ne réécrit jamais `agregats.json`.
- Droits d'un répondant (R7, R13) : `pseudo --chercher <pseudo>`, `--afficher <id>`, `--limiter <id>`, `--lever-limite <id>`, `--corriger <id> --question L2
  --valeur-json '"texte"'`, `--effacer-question <id> --question L2`, `--effacer-pseudo <id>`, `--effacer <id>`.
- `exports/` (hors `agregats-*`) et `sauvegardes/` sont supprimés par l'effacement ; les copies faites ailleurs (machine
  du PO, destinataires, sauvegardes du VPS) restent à supprimer à la main (liste à cocher du §12).

## Consulter les réponses (page privée du PO)

`ux-survey consulter` sert une page en lecture seule : nombre de réponses, bilan par question, textes libres et détail
de chaque réponse. Ni pseudo (R9), ni réponse « limitée » (R13). Elle tourne dans un conteneur à part, sans redémarrer
le service public :

```bash
# dans ux-survey.env : UX_CONSULTATION_COMPTE=<compte Tailscale du PO>
docker compose --env-file ux-survey.env --profile consultation up -d --no-build --no-deps consultation
docker compose --env-file ux-survey.env --profile consultation ps   # « healthy » ; sans compte, elle redémarre en boucle
tailscale serve --bg --https=8444 http://127.0.0.1:18081
```

Pendant la collecte, l'image `ux-survey:consultation` se construit hors du serveur (compilation gourmande en mémoire et en
processeur, sans borne), puis s'y charge par `docker load` ou se fabrique autour du binaire déjà compilé.

Toujours `tailscale serve`, jamais `tailscale funnel` : la page n'est joignable que depuis le tailnet, et seulement par
le compte indiqué (en-tête `Tailscale-User-Login`, posé par Tailscale). Par Funnel, cet en-tête manque et la page
répond 403. Un appareil étiqueté (`tag:`) n'a pas de compte : il est refusé aussi.

Pour l'arrêter : `docker compose --env-file ux-survey.env --profile consultation rm -sf consultation`, puis
`tailscale serve --https=8444 off`. À faire au plus tard à la date d'effacement ; la page ne garde aucune copie.

## Visuels (#631, #632)

Les visuels vivent dans `docs/ux/questionnaire/visuels/` : les captures de l'app 4.0.3 dans `actuel/` (#911), les
maquettes des propositions dans `scenarios/` (#632). Les deux dossiers sont copiés à plat dans `web/visuels/`, et un
test les veut identiques octet pour octet ; D2 sur Duo reprend la capture iPad. `inventaire.md` donne le texte
alternatif de chacun, repris tel quel dans `contenu/questionnaire.json`. Les cartes de D1
(`scenarios/D1-cartes/`) ne sont pas affichées par le formulaire, qui présente les sections en texte.

## Notes de réalisation

- NFC : `golang.org/x/text/unicode/norm` (version épinglée dans `go.mod`), la bibliothèque standard n'ayant pas de
  normalisation Unicode (décision du PO du 11 novembre 2026).
- `UX_FERMETURE` : le jour est mémorisé à la première réponse ; ensuite avançable, jamais repoussable (le service et les
  commandes refusent de démarrer avec un jour plus tardif ; l'heure du même jour n'est pas comparée).
- Envoi vide : refusé (400), non enregistré, hors du seuil de 10. Adresses IPv6 comptées par /64.
- Une route inconnue répond 404, sauf `GET /api/reponses` qui répond 405 (la route existe en `POST`).
- `export --sortie` et `sauvegarder` n'écrivent que sous `/donnees/exports` et `/donnees/sauvegardes` (les dossiers sont
  créés par la commande, en 0700) ; un autre chemin est refusé, car l'effacement ne le supprimerait pas. `export`
  n'écrase jamais un fichier existant.
- Réponse « limitée » (R13) : `pseudo --limiter <id>` (et `--lever-limite <id>`) l'exclut des statistiques et de tous les exports.
- Le glisser-déposer du tri `D1` (facultatif dans la spec) n'est pas fait : boutons « Monter » et « Descendre » seuls.
- À vérifier à la main pendant le test à cinq : voir le §14 de la spécification.
