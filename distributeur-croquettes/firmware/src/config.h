// Câblage et constantes matérielles. Tout le reste se règle dans la page web.
#pragma once

constexpr int PIN_HX_DT = 34;
constexpr int PIN_HX_SCK = 32;
constexpr int PIN_STEP = 26;
constexpr int PIN_DIR = 27;
constexpr int PIN_EN = 25;      // actif à l'état bas, 10 kΩ vers 3,3 V
constexpr int PIN_SDA = 21;
constexpr int PIN_SCL = 22;
constexpr int PIN_BOUTON = 33;  // vers GND
constexpr int PIN_BUZZER = 14;  // module à buzzer actif
constexpr bool BUZZER_ACTIF_HAUT = true;

constexpr int PAS_PAR_TOUR = 200 * 8;  // MS1 et MS2 à GND : 1/8 de pas
constexpr float TOURS_PAR_MIN = 20.0f;

constexpr const char *FUSEAU = "CET-1CEST,M3.5.0,M10.5.0/3";  // France, Belgique, Suisse
constexpr const char *MDP_AP = "croquettes";                   // Wi-Fi de configuration
