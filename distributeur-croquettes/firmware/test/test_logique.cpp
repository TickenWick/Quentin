// g++ -std=c++17 -Wall -Wextra -I../src test_logique.cpp -o t && ./t
#include "logique.h"
#include <cstdio>
#include <random>
using namespace croq;
static int ko = 0;
#define OK(c) do { if (!(c)) { printf("ECHEC l.%d : %s\n", __LINE__, #c); ko++; } } while (0)
std::mt19937 rng(1);
float alea(float a, float b) { return std::uniform_real_distribution<float>(a, b)(rng); }

struct Roue {  // roue irrégulière, trémie finie, bourrage possible
  float vrai, stock = 2000; bool coincee = false; int reculs = 0;
  float tourner(float t) {
    if (t < 0) { reculs++; if (reculs >= 2) coincee = false; return 0; }
    if (coincee) return 0;
    float g = std::min(stock, t * vrai * alea(0.4f, 1.6f));
    g = std::round(g / 0.35f) * 0.35f;  // croquettes entières
    stock -= g; return g;
  }
};
struct Res { float reel; Dosage d; };
Res doser(Roue &r, float cible, float gpt, bool appris, float pChat = 0) {
  Res x{0, {}}; x.d.commencer(cible, gpt, appris);
  for (int i = 0; x.d.etat == Dosage::EN_COURS; i++) {
    if (i > 2000) { OK(!"boucle infinie"); break; }
    float t = x.d.mouvement(), g = r.tourner(t); x.reel += g;
    bool chat = alea(0, 1) < pChat;
    x.d.resultat(t, g + (chat ? alea(-20, 20) : alea(-.05f, .05f)), !chat);
  }
  return x;
}

int main() {
  { // Journée complète : 55 g en 4 fois
    float pire = 0, pirePortion = 0;
    for (int n = 0; n < 2000; n++) {
      Reglages r; r.actif = true; Jour j; Roue roue{alea(15, 60)}; float gpt = 15; bool app = false; float reel = 0;
      for (int m = 0; m < 1440; m++) { int i = repasDu(r, j, m); if (i < 0) continue;
        float p = portionRepas(r, j); j.faits |= 1u << i; auto x = doser(roue, p, gpt, app);
        OK(x.d.etat == Dosage::FINI); j.servi += x.d.livre; reel += x.reel; gpt = x.d.gpt; app = x.d.confiance;
        pirePortion = std::max(pirePortion, std::fabs(x.reel - p)); }
      OK(j.faits == 15); pire = std::max(pire, std::fabs(reel - 55)); }
    printf("jour : ecart max %.1f g ; portion : ecart max %.1f g\n", pire, pirePortion);
    OK(pire < 4); OK(pirePortion < 6);
  }
  { Roue r{30}; r.stock = 5; auto x = doser(r, 13.75f, 30, true); OK(x.d.etat == Dosage::ECHEC); OK(std::fabs(x.d.livre - 5) < 2); }
  { Roue r{30}; r.coincee = true; auto x = doser(r, 13.75f, 30, true); OK(x.d.etat == Dosage::FINI); OK(r.reculs == 2); }
  { float m = 0; for (int n = 0; n < 2000; n++) { Roue r{30}; m = std::max(m, doser(r, 13.75f, 30, true, 1).reel); }
    printf("chat toujours sur la gamelle : portion max %.1f g\n", m); OK(m < 23); }
  { // Rattrapage limité, budget jamais dépassé
    Reglages r; Jour j; OK(repasDu(r, j, 18 * 60 + 5) == 2); OK(j.faits == 3); OK(std::fabs(portionRepas(r, j) - 20.625f) < .01f);
    j.servi = 55; OK(portionRepas(r, j) == 0); j.servi = 60; OK(budgetRestant(r, j) == 0); }
  { Reglages r; Jour j; ignorerRepasPasses(r, j, 15 * 60); OK(j.faits == 3); OK(std::fabs(portionRepas(r, j) - 13.75f) < .01f); }
  { Reglages r; OK(reglagesValides(r)); r.minutes[1] = r.minutes[0]; OK(!reglagesValides(r)); r = Reglages(); r.objectif = NAN; OK(!reglagesValides(r)); }
  { // Gamelle : visite, dérive, retrait, appui
    Gamelle g; uint32_t t = 0; float mange = 0; int ret = 0, rem = 0, aj = 0;
    auto run = [&](float m, bool s, int ms) { for (int k = 0; k < ms; k += 100) { t += 100; auto e = g.maj(t, m, s);
      mange += e.type == Gamelle::MANGE ? e.g : 0; ret += e.type == Gamelle::RETIREE; rem += e.type == Gamelle::REMISE; aj += e.type == Gamelle::AJOUT; } };
    run(14, true, 6000); OK(g.etat == Gamelle::REPOS);
    run(80, false, 30000); run(6, true, 16000); OK(std::fabs(mange - 8) < .1f);
    for (int k = 0; k < 1000; k++) run(6 - k * .003f, true, 1000);
    OK(std::fabs(mange - 8) < .1f);              // 3 g de dérive : pas un repas
    run(-150, true, 5000); OK(ret == 1); run(0, true, 16000); OK(rem == 1); OK(std::fabs(mange - 8) < .1f);
    run(300, true, 60000); OK(g.etat == Gamelle::VISITE); run(0, true, 16000); OK(std::fabs(mange - 8) < .1f && aj == 0);
    run(20, true, 16000); OK(aj == 1);
  }
  OK(versUnix(1970, 1, 1, 0, 0, 0) == 0); OK(versUnix(2026, 12, 23, 21, 54, 0) == 1798062840); OK(versUnix(2028, 2, 29, 0, 0, 0) == 1835395200);
  printf(ko ? "%d echec(s)\n" : "tout est bon\n", ko); return ko != 0;
}
