# Bols connectés

Une balance dans chaque support de bol : ce que le chat mange, et ce qu'il boit.
Les croquettes sont versées à la main ; la page indique ce qu'il reste à donner sur la ration du jour.

Modèle 3D et montage : <https://claude.ai/artifact/PqUHVmCP5SnXL5KcPP89HC> (page privée de son propriétaire).

Chaque support contient une carte ESP32-C3 SuperMini, un module HX711 et un capteur de poids à barre 3 kg,
alimentés par un chargeur USB-C 5 V. Le programme est le même pour l'eau et les croquettes.

## Câblage

| HX711 | ESP32-C3 |
|---|---|
| VCC | 3V3 |
| GND | GND |
| DT | GPIO3 |
| SCK | GPIO4 |

Capteur vers HX711, couleurs habituelles, à vérifier sur la notice : rouge E+, noir E-, blanc A-, vert A+.

## Programmer (une fois par carte)

Avec [PlatformIO](https://platformio.org/install), carte branchée en USB :

```sh
cd bols-connectes/firmware
pio run -t upload
```

## Mise en service (pour chaque bol, l'un après l'autre)

1. Connectez-vous au Wi-Fi `Bol-…` (mot de passe `croquettes`), ouvrez `http://192.168.4.1`.
2. Dans *Réglages*, choisissez Croquettes ou Eau. Si le bol redémarre, reconnectez-vous à son Wi-Fi.
3. Bol vide en place, faites la tare. Ajoutez un poids connu (200 g), étalonnez.
4. Indiquez votre Wi-Fi.
5. Ouvrez `http://croquettes.local` ou `http://eau.local` : chaque page montre les deux bols.

Si l'autre bol n'apparaît pas, saisissez son adresse IP dans les réglages.

## Ce qui est compté

- Mangé ou bu : la baisse de poids entre avant et après un passage du chat.
- Ajouté : toute hausse de 1 g ou plus, versée sur place ou après avoir retiré le bol.
- Bol vidé ou lavé : noté à part, jamais compté comme mangé.
- L'évaporation de l'eau, très lente, est ignorée.
- Alertes par l'application ntfy : rien mangé ou bu depuis 24 h, eau presque vide.
- Rappel quotidien (18 h par défaut, réglable) si l'eau n'a pas été changée dans la journée.
- Eau changée : bol retiré au moins 20 s puis reposé rempli, ou reposé vide puis rempli, ou bouton
  « J'ai changé l'eau ». Compléter le bol en place ne compte pas. Une confirmation est envoyée.

Test sur PC, depuis `firmware/` : `g++ -std=c++17 -Isrc test/test_bol.cpp -o /tmp/t && /tmp/t`
