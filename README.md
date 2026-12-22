# Mots fléchés modernes

Jeu de mots fléchés en français avec plus de 1 000 expressions, en français ou anglicismes courants et mots d'argot des années 80 à aujourd'hui.
Les grilles sont générées automatiquement. Tout tient dans `index.html` : ouvre-le dans Safari sur iPhone.

- Définitions dans les cases, avec flèches droites et coudées
- Taille : petite (6 × 8), moyenne (8 × 10), grande (10 × 13)
- Menu de départ pour choisir taille, niveau et époques (et reprendre la partie en cours)
- Niveau : facile (mots connus, erreurs signalées en direct), moyen, difficile (mots pointus en priorité) ; aucune lettre n'est jamais pré-remplie
- Filtre par époque (80s, 90s, 2000s, 2010s, 2020s)
- Clavier AZERTY intégré : la grille entière reste toujours visible (clavier physique accepté sur ordinateur)
- Rotation des expressions : celles déjà sorties passent après celles jamais vues (historique gardé sur l'appareil)
- Vérifier, indice, révéler un mot, solution, chrono ; partie sauvegardée dans le navigateur

Pour ajouter des mots : une ligne `Réponse|Définition|Époque` dans la constante `RAW` (époque : 8, 9, 0, 1 ou 2).
Pour réserver un mot aux niveaux moyen et difficile, ajoute sa réponse dans `HARD`.

## Installer sur iPhone

Une fois le site en ligne (GitHub Pages), ouvre l'adresse dans Safari, puis Partager → « Sur l'écran d'accueil ». Le jeu s'ouvre alors en plein écran avec sa propre icône et fonctionne même sans connexion.

# Roue libre (dossier `roue-libre/`)

Jeu de course 3D sans fin où l'on dirige un pneu fou, inspiré de l'application mobile Freewheelin' (2012), disparue des magasins.
Code, graphismes et sons sont entièrement refaits ; rien ne vient du jeu d'origine. Adresse une fois en ligne : `/roue-libre/`.

- Contre la montre : chaque portique-horloge redonne du temps, le but est d'aller le plus loin possible
- Pensé pour iPhone à l'horizontale : incliner pour diriger (comme l'original), ou glisser le doigt ; toucher pour sauter ; en l'air, balayer pour une figure, vers le bas pour écraser un totem
- Clavier (pour les essais sur ordinateur) : flèches, espace, X
- Écrous, turbo (cube vert), pompe (pneu géant qui écrase tout), anneaux dorés à traverser en l'air, totems à éviter et murs de totems à sauter
- Tremplins, trous, virages et passages étroits ; difficulté croissante, record gardé sur l'appareil

Les réglages (vitesse, gravité, saut, chrono) sont en haut de `jeu.js`. En local, il faut un petit serveur : `python3 -m http.server`.
Le moteur 3D est three.js r160 (licence MIT), fourni dans `three.module.min.js`.
