# mnd : diagnostic et réparation du rootfs (`mmcblk0p3`)

Un seul script shell, à lancer depuis p2 (`init=/bin/sh`). `diag` et `scan`
n'écrivent rien sur l'eMMC ; toute écriture sur p3 demande de taper `OUI`.

## Le plus simple : le programme Windows

1. Mettre `MediaNav-Diag.bat`, `MediaNav-Diag.ps1` et `mnd.sh` dans un même dossier.
2. Brancher le câble série et **fermer Tera Term**.
3. Double-cliquer sur `MediaNav-Diag.bat`, puis éteindre et rallumer l'autoradio
   quand le programme le demande.

Il arrête U-Boot et démarre sur p2 tout seul (réglage temporaire, sans `saveenv`).
Il envoie `mnd.sh` par le port série, vérifie le transfert, lance `diag` et
enregistre `rapport-medianav-DATE.txt` dans le dossier. Il ne répare rien.
Les étapes ci-dessous servent à faire la même chose à la main, puis à réparer.

## Essayer le système de p2

`Test-P2.bat` démarre l'appareil normalement sur p2, pour une seule fois : aucun
`saveenv`, le démarrage suivant revient sur p3. Il crée `test-p2-DATE.txt`.

## Réparer en recopiant le système sain

`Reparer.bat` recopie p6 vers p7 (applications) puis p2 vers p3 (système), après
contrôles et accord (`OUI`), et compare chaque copie à sa source. Il ne modifie
ni p2, ni p6, ni la configuration U-Boot. La copie (`copie.sh`) tourne pendant que
p2 fonctionne normalement : dans un simple shell, l'appareil se coupe tout seul.
Elle commence par 5 minutes de lecture sans écriture. À utiliser seulement si `Test-P2.bat`
affiche le menu normalement. En cas d'échec, `Test-P2.bat` fonctionne toujours.

## Analyser un fichier `.lgu`

Glisser le fichier sur `Analyse-LGU.bat` (avec `Analyse-LGU.ps1` à côté). Il
crée un petit `rapport-lgu-DATE.txt` sans modifier ni envoyer le fichier.

## 1. Transférer le script

**Clé USB (FAT32)**, si p2 la reconnaît :

```
mkdir /dev/usb
mount -t vfat /dev/sda1 /dev/usb
cp /dev/usb/mnd.sh /dev/mnd.sh
```

**Ou Tera Term** : dans *Setup > Serial port*, régler *Transmit delay* à
1 ms/char et 20 ms/line. Taper `cat > /dev/mnd.sh`, envoyer le fichier avec
*File > Send file* (sans *Binary*), puis faire Entrée si besoin et Ctrl+D.

Dans les deux cas, contrôler le transfert :

```
cksum /dev/mnd.sh
```

Résultat attendu : `2866717977 18587`. Sinon, recommencer le transfert. `/dev` est en RAM :
le script est à renvoyer après chaque redémarrage.

## 2. Diagnostiquer

Activer *File > Log* dans Tera Term, puis :

```
umount /dev/p3
sh /dev/mnd.sh diag
```

Le `umount` (erreur sans gravité si p3 n'est pas monté) permet le contrôle ext4.
`diag rapide` saute la lecture des secteurs.

## 3. Réparer

Alimentation stable obligatoire. Toujours commencer par la sauvegarde :

```
sh /dev/mnd.sh backup /dev/usb
```

| Constat | Commandes, dans l'ordre |
|---|---|
| Secteurs illisibles | `sectors`, `fsck`, `diag` |
| Fichiers absents, secteurs sains | `fsck`, `fix`, `diag` |
| Très nombreux fichiers absents | `flash IMAGE`, `fsck`, `diag` |

- `sectors` relit chaque bloc 5 fois et réécrit ceux qui répondent.
  `sectors IMAGE` prend le contenu dans une image **de cette même partition**
  faite avant la panne (pas le `backup` actuel : il contient des zéros à ces
  endroits). `sectors zero` est le dernier recours : le contenu est perdu.
- `fix` recopie depuis p2 les programmes et bibliothèques absents ou vides des
  services listés, recrée `/var/run` et remplace le faux `openvt`. Il n'écrase
  aucun autre fichier non vide. Autre source saine : `D=/dev/sain sh /dev/mnd.sh fix`.
- Revenir en arrière : `flash /dev/usb/mmcblk0p3.0 /dev/usb/mmcblk0p3.1 ...`
  (tous les morceaux, dans l'ordre).

## Limites

- Un script ne répare pas une puce : réécrire un bloc donne à l'eMMC l'occasion
  de le remplacer par un bloc de réserve. Un `ECHEC d'ecriture` ou des blocs
  qui réapparaissent indiquent une eMMC à remplacer.
- Programme Windows testé avec PowerShell 7 sous Linux et un port série simulé.
- Testé sur PC avec des partitions simulées, pas sur un vrai Media Nav.

## Coupures CarPlay

`Test-CarPlay.bat` démarre p2 temporairement et enregistre le journal système, l'état
USB et les processus CarPlay (`carplay.sh`) pendant 25 minutes au plus. Appuyer sur Entrée
sur le PC au moment de la coupure. Le script n'écrit rien sur l'eMMC.

## Volume au démarrage

`Cherche-Volume.bat` démarre p2 temporairement, fait changer le volume à la main et relève
les fichiers et messages qui changent (`volume.sh`). Le script ne modifie aucun réglage.

## Bilan CarPlay et GPS

`Bilan.bat` démarre p2 temporairement et copie sur une clé USB en FAT32, dossier
`medianav-bilan` (`bilan.sh`) : les journaux internes DLT de `/log_emmc`, le programme
CarPlay, l'habillage du GPS (sans cartes, licences ni favoris) et les images du thème
qui manquaient. Seule la clé est écrite. Les fichiers de plus de 20 Mo sont coupés (`.p10`, `.p11`...).
Les journaux peuvent contenir des données du téléphone : ne pas les publier.

## Fichiers trop lourds à envoyer

`Decouper.bat` coupe en morceaux de 20 Mo (`.p10`, `.p11`...), dans `a-envoyer`, les gros fichiers
des dossiers `medianav-interface` et `medianav-bilan`, ou le fichier glissé dessus.

## Copie de l'interface

`Copie-Interface.bat` démarre p2 temporairement et copie les écrans (QML) et les images
sur une clé USB en FAT32, dossier `medianav-interface` (`interface.sh`). Seule la clé est écrite.

Le volume passe par D-Bus : `org.genivi.audiomanager`, méthode `SetVolumeSource`
(source 513 = radio FM, puis le niveau). `Controle-Volume.bat` envoie cette commande une fois
après un démarrage temporaire (`controle-volume.sh`) ; rien n'est installé.

## Thème et volume au démarrage

- `Installer-Theme.bat` / `Retirer-Theme.bat` : pose le thème sombre (2 294 images) sur p3 et p7, ou remet les images d'origine depuis p2 et p6. `theme.tar.gz` doit être à la racine d'une clé USB. Il est fabriqué par `theme/theme.py` puis `theme/paquet.py` et n'est pas dans le dépôt, car il dérive d'images LG/Renault.
- `Installer-Volume4.bat` / `Retirer-Volume4.bat` : service `volume-demarrage` sur p3. Il appelle `com.lge.SettingService.setData(0, ST_AUDIO_SOUND_AUDIO, 4, 0)` avant qu'AppVCA, le programme du bouton, ne lise cette valeur (vers 24 s). `SetVolumeSource` seul ne suffit pas : AppVCA garde sa propre copie. La radio et CarPlay partagent la source 513.
- p2 et p6 ne sont jamais modifiées. Le fichier `.mnd-theme` indique à `Reparer.bat` que p3 et p7 diffèrent normalement de p2 et p6.
- Une mise à jour officielle efface probablement le thème et le réglage du volume.
- `Controle-Volume.bat` : rejoue depuis p2 le réglage installé sur p3 et enregistre la messagerie D-Bus, sans rien installer.
