# Distributeur de croquettes connecté

55 g par jour en 4 repas (7 h, 12 h, 18 h, 23 h), dosés à la pesée. La balance sous la gamelle
enregistre ce qui est servi et ce que le chat mange.

Modèle 3D, liste d'achats et montage pas à pas : <https://claude.ai/artifact/QzxcTLzRhsYoo6uqg9XHNG>
(page privée de son propriétaire).

## Câblage

| ESP32 (DevKitC 38 broches) | Vers |
|---|---|
| GPIO34 | HX711 DT |
| GPIO32 | HX711 SCK |
| GPIO26 | TMC2209 STEP |
| GPIO27 | TMC2209 DIR |
| GPIO25 | TMC2209 EN, avec 10 kΩ vers 3,3 V |
| GPIO21 | SDA du DS3231 et de l'écran SSD1306 |
| GPIO22 | SCL du DS3231 et de l'écran SSD1306 |
| GPIO33 | bouton, l'autre fil à GND |
| GPIO14 | entrée du module buzzer actif |
| 3,3 V | HX711, TMC2209 VIO, DS3231, SSD1306, buzzer |
| 5V | sortie du LM2596 réglée sur 5,0 V **avant** de brancher l'ESP32 |

- Alimentation 12 V 3 A, puis fusible 2 A, puis TMC2209 VM et entrée du LM2596.
- Condensateur 100 µF 35 V entre VM et GND, contre le TMC2209, dans le bon sens.
- TMC2209 : MS1 et MS2 à GND. Toutes les masses sont reliées.
- Débranchez le 12 V avant de brancher l'USB, et ne touchez jamais au moteur sous tension.

## Programmer l'ESP32

Avec [PlatformIO](https://platformio.org/install), carte branchée en USB :

```sh
cd distributeur-croquettes/firmware
pio run -t upload
```

## Mise en service

1. Connectez-vous au Wi-Fi `Croquettes` (mot de passe `croquettes`), ouvrez `http://192.168.4.1`.
2. Dans *Mise en service*, posez la gamelle vide et faites la tare. Ajoutez un poids connu (100 g), étalonnez.
3. Réservoir vide, testez le sens du moteur, inversez au besoin.
4. Remplissez, faites tourner jusqu'à l'arrivée des croquettes, videz la gamelle.
5. Indiquez votre Wi-Fi. L'écran affiche ensuite l'adresse de la page.
6. Vérifiez les réglages, puis cochez *Distribution automatique*.

Pour les alertes sur le téléphone, installez l'application ntfy, choisissez un nom de sujet
difficile à deviner et saisissez-le dans les réglages. Toute personne qui le connaît peut lire les alertes.

## Fonctionnement

- L'écart d'un repas est corrigé au suivant : la somme servie vise la ration du jour.
- Un repas attend que le chat ait quitté la gamelle. Au-delà de 2 h, il est abandonné et réparti ensuite.
- Sans Wi-Fi, l'horloge DS3231 garde l'heure et les repas continuent.
- Vis bloquée : marche arrière et nouvel essai. Portion incomplète : alerte. Deux échecs de suite :
  arrêt jusqu'à l'acquittement, dans la page ou par un appui de 2 s sur le bouton.
- Appui de 2 s sans alerte : une portion, prise sur la ration du jour.
- Rien mangé depuis 24 h : alerte.

Test de la logique sur PC, depuis `firmware/` :
`g++ -std=c++17 -Isrc test/test_logique.cpp -o /tmp/t && /tmp/t`
