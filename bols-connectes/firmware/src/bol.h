// Suit le contenu d'un bol posé sur une balance. Sans dépendance à l'ESP32 :
// testé sur PC (voir test/).
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>

struct Evenement {
  enum Type { RIEN, PRIS, AJOUT, RETIRE, VIDE };
  Type type = RIEN;
  float g = 0;
};

// Compare le poids stable avant et après chaque passage du chat. L'évaporation
// et la dérive du capteur, très lentes, sont absorbées et ne comptent pas.
// La tare est faite bol vide posé : un poids très négatif = bol retiré.
class Bol {
 public:
  enum Etat { DEMARRAGE, REPOS, VISITE, ABSENT };
  static constexpr float SEUIL_ABSENT = -60.0f;

  float contenuMax = 150;  // au-delà, le chat s'appuie sur le bol

  // m : médiane récente en g ; stable : faible dispersion ; t en ms
  Evenement maj(uint32_t t, float m, bool stable) {
    if (!stable || std::fabs(m - dernier) > 0.6f) depuis = t;
    dernier = m;
    const uint32_t calme = t - depuis;
    const bool plausible = m >= SEUIL_ABSENT && m <= contenuMax;
    Evenement e;
    switch (etat) {
      case DEMARRAGE:
        if (calme < 5000) break;
        if (m < SEUIL_ABSENT) etat = ABSENT;
        else if (plausible) { ref = m; etat = REPOS; }
        break;
      case REPOS:
        if (!stable || std::fabs(m - ref) > 0.8f) etat = VISITE;
        else ref += 0.01f * (m - ref);
        break;
      case VISITE:
        if (m < SEUIL_ABSENT && calme >= 2000) { etat = ABSENT; e.type = Evenement::RETIRE; }
        else if (plausible && calme >= 12000) {
          const float d = std::max(ref, 0.0f) - std::max(m, 0.0f);
          if (d >= 0.3f) { e.type = Evenement::PRIS; e.g = d; }
          else if (d <= -1.0f) { e.type = Evenement::AJOUT; e.g = -d; }
          ref = m;
          etat = REPOS;
        }
        break;
      case ABSENT:  // rempli, vidé ou lavé à la main : jamais compté comme pris
        if (plausible && calme >= 8000) {
          const float d = std::max(m, 0.0f) - std::max(ref, 0.0f);
          if (d >= 1.0f) { e.type = Evenement::AJOUT; e.g = d; }
          else if (d <= -1.0f) { e.type = Evenement::VIDE; e.g = -d; }
          ref = m;
          etat = REPOS;
        }
        break;
    }
    return e;
  }

  void redemarrer(uint32_t t) { etat = DEMARRAGE; depuis = t; }
  float contenu() const { return std::max(0.0f, ref); }

  Etat etat = DEMARRAGE;
  float ref = 0;

 private:
  float dernier = 0;
  uint32_t depuis = 0;
};
