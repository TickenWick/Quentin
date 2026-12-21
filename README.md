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

Guide pas à pas pour les débutants : https://tickenwick.github.io/mots-fleches/installer.html
