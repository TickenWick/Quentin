// Logique du distributeur, sans dépendance à l'ESP32 : testée sur PC (voir test/).
#pragma once
#include <algorithm>
#include <cmath>
#include <cstdint>

namespace croq {

constexpr int MAX_REPAS = 8;
constexpr int RETARD_MAX_MIN = 120;  // un repas en retard de plus de 2 h est abandonné

struct Reglages {
  float objectif = 55.0f;       // g par jour
  int nb = 4;                   // repas par jour
  int minutes[MAX_REPAS] = {7 * 60, 12 * 60, 18 * 60, 23 * 60};
  float plafondGamelle = 40.0f; // au-dessus, on ne ressert pas
  bool actif = false;           // activé par l'utilisateur après l'étalonnage
  float portion() const { return nb > 0 ? objectif / nb : 0; }
};

struct Jour {
  int32_t date = 0;    // aaaammjj, heure locale
  float servi = 0;     // g versés aujourd'hui
  float mange = 0;     // g mangés aujourd'hui
  float hors = 0;      // g des repas passés avant l'activation : jamais rattrapés
  uint32_t faits = 0;  // un bit par repas traité
};

inline bool reglagesValides(const Reglages &r) {
  if (!(r.objectif >= 5 && r.objectif <= 150)) return false;
  if (!(r.plafondGamelle >= 10 && r.plafondGamelle <= 200)) return false;
  if (r.nb < 1 || r.nb > MAX_REPAS) return false;
  for (int i = 0; i < r.nb; i++) {
    if (r.minutes[i] < 0 || r.minutes[i] >= 1440) return false;
    if (i && r.minutes[i] <= r.minutes[i - 1]) return false;  // triées, sans doublon
  }
  return true;
}

inline float budgetRestant(const Reglages &r, const Jour &j) {
  return std::max(0.0f, r.objectif - j.servi - j.hors);
}

// Repas à servir maintenant, ou -1. Marque comme traités les repas trop en retard.
inline int repasDu(const Reglages &r, Jour &j, int minute) {
  for (int i = 0; i < r.nb; i++) {
    if ((j.faits >> i & 1) || minute < r.minutes[i]) continue;
    if (minute - r.minutes[i] <= RETARD_MAX_MIN) return i;
    j.faits |= 1u << i;
  }
  return -1;
}

// Le reste du jour est réparti sur les repas restants : l'écart d'un repas est
// corrigé au suivant et le total du jour vise l'objectif, sans portion énorme.
inline float portionRepas(const Reglages &r, const Jour &j) {
  int restants = 0;
  for (int i = 0; i < r.nb; i++) restants += !(j.faits >> i & 1);
  if (!restants) return 0;
  return std::min(budgetRestant(r, j) / restants, 1.5f * r.portion());
}

// À l'activation (ou si les horaires changent), les repas déjà passés sont perdus.
inline void ignorerRepasPasses(const Reglages &r, Jour &j, int minute) {
  int passes = 0;
  j.faits = 0;
  for (int i = 0; i < r.nb; i++)
    if (r.minutes[i] <= minute) { j.faits |= 1u << i; passes++; }
  j.hors = std::max(0.0f, passes * r.portion() - j.servi);
}

// ---------------------------------------------------------------- Dosage
// Avance la roue par petits mouvements et pèse entre chaque. S'arrête sur le
// poids versé, avec une limite indépendante sur le nombre de tours.
class Dosage {
 public:
  enum Etat { EN_COURS, FINI, ECHEC };

  void commencer(float cibleG, float gParTour, bool appris) {
    cible = cibleG; gpt = gParTour; confiance = appris;
    livre = tours = toursVides = mesureG = mesureT = 0;
    debourrages = 0; reculer = false;
    toursMax = 3.0f * cible / gpt + 4.0f;
    etat = cible > 0.3f ? EN_COURS : FINI;
  }

  // Prochain mouvement en tours (négatif = marche arrière pour débloquer).
  float mouvement() const {
    if (etat != EN_COURS) return 0;
    if (reculer) return -0.25f;
    float t = 0.6f * (cible - livre) / gpt;
    return std::min(std::max(t, PAS_MIN), confiance ? PAS_MAX : PAS_MIN);
  }

  // delta : variation pesée. fiable = false si le chat touche la gamelle.
  void resultat(float t, float delta, bool fiable) {
    if (etat != EN_COURS) return;
    if (t < 0) { reculer = false; return; }
    tours += t;
    // Sans pesée fiable, on suppose que la roue a versé : jamais de surdose.
    float g = fiable ? std::max(0.0f, delta) : t * gpt;
    livre += g;
    if (fiable) {
      mesureG += g; mesureT += t;
      float estime = std::min(std::max(mesureG / mesureT, 2.0f), 200.0f);
      // Une estimation à la hausse est prise tout de suite, à la baisse plus tard.
      if (mesureG > 1.0f && (mesureT >= 0.5f || estime > gpt)) gpt = estime;
      if (mesureT >= 0.5f && mesureG > 1.0f) confiance = true;
      if (g < 0.15f) {
        toursVides += t;
        if (toursVides >= 1.0f) {
          toursVides = 0;
          if (++debourrages > 3) { etat = ECHEC; return; }
          reculer = true;
        }
      } else {
        toursVides = 0;
      }
    }
    if (cible - livre <= std::max(0.3f, 0.5f * PAS_MIN * gpt)) etat = FINI;
    else if (tours >= toursMax) etat = ECHEC;
  }

  Etat etat = FINI;
  float cible = 0, livre = 0, gpt = 15;
  bool confiance = false;

 private:
  static constexpr float PAS_MIN = 1.0f / 16;
  static constexpr float PAS_MAX = 0.25f;
  float tours = 0, toursMax = 0, toursVides = 0, mesureG = 0, mesureT = 0;
  int debourrages = 0;
  bool reculer = false;
};

// ---------------------------------------------------------------- Gamelle
// Compare le poids stable avant et après chaque passage du chat. La dérive
// lente du capteur (température) est absorbée et ne compte pas comme un repas.
class Gamelle {
 public:
  enum Etat { DEMARRAGE, REPOS, VISITE, ABSENTE };
  enum Type { RIEN, MANGE, AJOUT, RETIREE, REMISE };
  struct Evenement { Type type = RIEN; float g = 0; };

  static constexpr float SEUIL_ABSENTE = -40.0f;  // tare faite gamelle vide posée
  static constexpr float AJOUT_MAX = 60.0f;       // au-delà : le chat s'appuie

  // m : médiane récente (g) ; stable : dispersion faible ; t en ms.
  Evenement maj(uint32_t t, float m, bool stable) {
    if (!stable || std::fabs(m - dernier) > 0.6f) depuis = t;
    dernier = m;
    uint32_t calme = t - depuis;
    Evenement e;
    switch (etat) {
      case DEMARRAGE:
        if (calme >= 5000) {
          if (m < SEUIL_ABSENTE) etat = ABSENTE;
          else if (m <= 250) { ref = m; etat = REPOS; }
        }
        break;
      case REPOS:
        if (!stable || std::fabs(m - ref) > 0.8f) etat = VISITE;
        else ref += 0.01f * (m - ref);
        break;
      case VISITE:
        if (m < SEUIL_ABSENTE && calme >= 2000) { etat = ABSENTE; e.type = RETIREE; }
        else if (m >= SEUIL_ABSENTE && calme >= 15000) {
          float d = ref - m;
          if (d < -AJOUT_MAX) break;  // charge étrangère : on attend son départ
          if (d >= 0.3f) { e.type = MANGE; e.g = std::min(d, std::max(ref, 0.0f)); }
          else if (d <= -1.0f) { e.type = AJOUT; e.g = -d; }
          if (e.type == MANGE && e.g < 0.3f) e = Evenement();
          ref = m; etat = REPOS;
        }
        break;
      case ABSENTE:
        if (m >= SEUIL_ABSENTE && m <= 250 && calme >= 15000) { ref = m; etat = REPOS; e.type = REMISE; }
        break;
    }
    return e;
  }

  void recaler(float m, uint32_t t) { ref = dernier = m; depuis = t; etat = REPOS; }
  void redemarrer(uint32_t t) { etat = DEMARRAGE; depuis = t; }
  float contenu() const { return std::max(0.0f, ref); }

  Etat etat = DEMARRAGE;
  float ref = 0;

 private:
  float dernier = 0;
  uint32_t depuis = 0;
};

// ---------------------------------------------------------------- Temps
// Date civile (UTC) vers secondes Unix ; l'ESP32 n'a pas timegm().
inline int64_t versUnix(int a, int m, int j, int h, int mi, int s) {
  a -= m <= 2;
  int64_t era = a / 400;
  int yoe = a - era * 400;
  int doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + j - 1;
  int doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
  return (era * 146097 + doe - 719468) * 86400LL + h * 3600 + mi * 60 + s;
}

}  // namespace croq
