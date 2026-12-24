// g++ -std=c++17 -Wall -Wextra -I../src test_bol.cpp -o t && ./t
#include "bol.h"
#include <cstdio>
static int ko = 0;
#define OK(c) do { if (!(c)) { printf("ECHEC l.%d : %s\n", __LINE__, #c); ko++; } } while (0)
struct Banc {
  Bol b; uint32_t t = 0; float pris = 0, ajout = 0, vide = 0; int retires = 0;
  void run(float m, bool stable, int s) {
    for (int k = 0; k < s * 10; k++) {
      t += 100;
      Evenement e = b.maj(t, m, stable);
      if (e.type == Evenement::PRIS) pris += e.g;
      if (e.type == Evenement::AJOUT) ajout += e.g;
      if (e.type == Evenement::VIDE) vide += e.g;
      if (e.type == Evenement::RETIRE) retires++;
    }
  }
};
static bool proche(float a, float b) { return std::fabs(a - b) < 0.2f; }
int main() {
  { Banc c; c.run(0, true, 6); OK(c.b.etat == Bol::REPOS);
    c.run(14, true, 13); OK(proche(c.ajout, 14));                                   // versé sur place
    c.run(70, false, 30); c.run(6, true, 13); OK(proche(c.pris, 8));                // le chat mange
    c.run(-260, true, 4); OK(c.retires == 1); c.run(20, true, 9); OK(proche(c.ajout, 28)); OK(proche(c.pris, 8));  // rempli en main
    c.run(-260, true, 4); c.run(0, true, 9); OK(proche(c.vide, 20)); OK(proche(c.pris, 8));  // vidé, lavé
    c.run(400, true, 60); OK(c.b.etat == Bol::VISITE); c.run(0, true, 13); OK(proche(c.pris, 8)); OK(proche(c.ajout, 28)); }  // chat appuyé
  { Banc e; e.b.contenuMax = 600; e.run(300, true, 6);
    for (int k = 0; k < 24 * 60; k++) e.run(300 - k * 0.02f, true, 60);             // 29 ml évaporés en 24 h
    OK(e.pris == 0); OK(std::fabs(e.b.ref - 271.2f) < 1);
    e.run(330, false, 20); e.run(250, true, 13); OK(std::fabs(e.pris - 21.2f) < 0.6f); }
  printf(ko ? "%d echec(s)\n" : "tout est bon\n", ko); return ko != 0;
}
