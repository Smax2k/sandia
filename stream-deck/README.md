# Stream Deck « Sandia »

Plugin Stream Deck personnel qui pilote la chaleur de l'écran réglée dans
**Sandia** via son canal de contrôle local (`127.0.0.1:47820`).

| Action | Contrôle | Réglages |
| --- | --- | --- |
| `fr.jbahu.sandia.warmth` | molette : règle le filtre actif de Sandia (jour ou nuit), ±5 % par cran, dans le sens du curseur de l'app : plus chaud vers la gauche, plus froid vers la droite ; appui ou toucher : activer / désactiver Sandia | `{ "label": "…" }` (optionnel) |

Le bandeau tactile affiche `Sandia · Jour` ou `Sandia · Nuit`, le pourcentage de
filtre et une barre colorée qui se vide quand le filtre monte, comme le curseur de l'app ; il se resynchronise toutes les 5 s et au passage
jour/nuit. Si Sandia est fermé, la première rotation le lance en arrière-plan.

## Canal local Sandia

- `GET /state` → `{ enabled, mode, phase, reduction, kelvin, dayReduction, nightReduction, darkroom, paused }`
- `POST /adjust` `{ "deltaPercent": 5 }` → déplace le filtre actif et renvoie l'état
- `POST /toggle` `{ "enabled": true }` (corps optionnel) → active/désactive et renvoie l'état

Chaque requête porte l'en-tête `X-Sandia-Token`, lu dans
`~/Library/Application Support/Sandia/control-token` (généré par l'app, chmod
600). Le serveur n'écoute que sur `127.0.0.1`.

## Construire et installer

```sh
cd stream-deck
npm install --include=dev
npm run build && npm test
ln -sfn "$PWD/fr.jbahu.sandia.sdPlugin" \
  "$HOME/Library/Application Support/com.elgato.StreamDeck/Plugins/fr.jbahu.sandia.sdPlugin"
# Relancer Stream Deck pour charger le nouveau plugin.
```

Après un build, si Stream Deck ne recharge pas le processus :

```sh
pkill -TERM -f "sandia/stream-deck/fr.jbahu.sandia.sdPlugin/bin/plugin.js"
# Stream Deck le relance seul en ~2 s.
```

Icônes : `imgs/sandia.png` et `sandia@2x.png` (288×288), dérivées de
`references/icone-molette-sandia-v5.png` généré par IMGEN, recadré au plus près
du dessin (730×730 à 262,260) puis redimensionné avec `image_transform`. Les brouillons et références de style restent dans
`references/` ; ils ne sont pas chargés par le plugin.

## Page 2 : dossier « Captures »

Le dossier Stream Deck posé sur la page 2 (touche `col 1, ligne 1`) regroupe
les trois raccourcis Apple qui étaient sur la molette « Déclencheur d'action »,
remplacée par la molette Sandia (`fr.jbahu.sandia.warmth`, `col 1`) :

- `icons/captures/01-dossier.png` — bouton du dossier ;
- `icons/captures/02-capture-dossier.png` — Capture d'écran vers un dossier ;
- `icons/captures/03-capture-presse-papier.png` — Capture vers le presse-papier ;
- `icons/captures/04-extraire-texte.png` — Extraire du texte d'une image.

Les sources 1254×1254 générées par IMGEN sont dans
`references/captures-v1/` ; les fichiers 288×288 de `icons/captures/` sont les
versions redimensionnées par `image_transform`.

## Page 2 : icônes des autres molettes

- Molette `col 0` (« Luminosité », luminosité des touches du Stream Deck) :
  `icons/page2/luminosite-stream-deck.png` — pavé de touches avec un soleil.
- Molette `col 3` (« Bureaux », raccourci qui passe d'un bureau macOS à
  l'autre) : `icons/page2/bureaux.png` — un écran avec deux chevrons ‹ ›, trait
  épais (source `references/page2-v2/bureaux-a.png`) ; la première version, deux
  écrans côte à côte, était trop large et illisible une fois réduite.

Sources 1254×1254 générées par IMGEN dans `references/page2-v1/`, recadrées au
plus près du dessin puis réduites en 288×288 par `image_transform`, posées avec `action_set_icon` du MCP Stream Deck.

Sur une molette, l'icône est affichée en tout petit dans le bandeau : une icône
de molette doit remplir son carré, sans la marge noire des icônes de touches.
