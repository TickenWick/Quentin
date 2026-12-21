# Skydrift 2027

Jeu d'arcade à une touche pour iPhone : tape l'écran pour propulser un petit drone
entre des pylônes d'énergie, au-dessus d'une ville futuriste au crépuscule.

## Jouer

Le jeu tient dans un seul fichier : `game/index.html` (HTML5 + Canvas, aucune dépendance).

- **Sur ordinateur** : ouvre `game/index.html` dans un navigateur. Espace ou flèche haut pour voler, P pour la pause.
- **Sur iPhone** (optimisé pour 18 Pro Max, 120 Hz, Dynamic Island, vibrations iOS 18+) : héberge le dossier `game/` (par exemple avec GitHub Pages), ouvre la page dans Safari,
  puis Partager → « Sur l'écran d'accueil ». Le jeu se lance alors en plein écran comme une app.

## Gameplay

- Chaque pylône passé = +1 point.
- Passe au centre de l'ouverture pour un **Parfait** ; à partir de 3 parfaits d'affilée, chaque parfait rapporte +1 bonus.
- **Orbe** (jaune) : à collectionner.
- **Bouclier** (bleu) : encaisse un choc.
- **Ralenti** (violet) : ralentit le temps pendant 4,5 s.
- Dès 8 points, certains pylônes (lumière corail) bougent de haut en bas. La vitesse augmente et les ouvertures se resserrent.
- Record et réglage du son sauvegardés sur l'appareil.

## Contenu (v20)

- **Bonus en vol** : bouclier, ralenti, aimant (attire les orbes), mini-drone, orbes x2, turbo (traverse plusieurs poteaux).
- **Seconde chance** : une fois par partie, 15 orbes.
- **Boutique** (payée en orbes) : 8 drones, améliorations de durée des bonus (3 niveaux), boucliers de départ, 4 décors, 4 musiques.
- **Défis du jour** (3 par jour) et **14 succès**, qui rapportent des orbes.
- **Cycle jour / nuit** aléatoire pendant la partie.
- **Obstacles spéciaux** : mines flottantes (15 pts), portes laser (35 pts), portes qui se referment (50 pts).
- **Boss** tous les 25 points : attrape les éclairs pour lui tirer dessus.
- **Classement en ligne** (Supabase, voir `supabase.sql`).
