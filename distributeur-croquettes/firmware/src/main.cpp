// Distributeur de croquettes connecté : 4 repas par jour, dosés à la pesée.
#include <Arduino.h>
#include <HTTPClient.h>
#include <LittleFS.h>
#include <Preferences.h>
#include <U8g2lib.h>
#include <WebServer.h>
#include <WiFi.h>
#include <Wire.h>
#include <esp_sntp.h>
#include <sys/time.h>
#include <time.h>

#include "config.h"
#include "logique.h"
#include "page.h"

using namespace croq;

static Preferences prefs;
static WebServer web(80);
static U8G2_SSD1306_128X64_NONAME_F_HW_I2C ecran(U8G2_R0, U8X8_PIN_NONE);

static Reglages reg;
static Jour jour;
static Gamelle gamelle;
static float gParTour = 15;
static bool gptAppris = false, sensInverse = false;
static float echelle = 0;  // points HX711 par gramme ; 0 = non étalonné
static int32_t zero = 0;
static String ssid, motDePasse, sujetNtfy;
static String alerte;            // vide = tout va bien
static uint32_t dernierMange = 0;
static bool heureValide = false, rtcPresent = false, apActif = false;
static bool alerteJeune = false, alertePleine = false, alerteHeure = false;
static bool doseEnCours = false;
static float demandeManuelle = 0;
static int echecs = 0;           // services ratés de suite : au 2e, on arrête

// ------------------------------------------------------------- Balance
static portMUX_TYPE verrou = portMUX_INITIALIZER_UNLOCKED;
constexpr int N_MES = 10;
static int32_t brut[N_MES];
static int nBrut = 0, iBrut = 0;
static uint32_t derniereMesure = 0;

static bool lireHX711() {
  if (digitalRead(PIN_HX_DT) != LOW) return false;
  uint32_t v = 0;
  portENTER_CRITICAL(&verrou);  // SCK haut plus de 60 µs endormirait le HX711
  for (int i = 0; i < 25; i++) {
    digitalWrite(PIN_HX_SCK, HIGH);
    delayMicroseconds(1);
    if (i < 24) v = v << 1 | (digitalRead(PIN_HX_DT) ? 1u : 0u);
    digitalWrite(PIN_HX_SCK, LOW);
    delayMicroseconds(1);
  }
  portEXIT_CRITICAL(&verrou);
  if (v & 0x800000u) v |= 0xFF000000u;
  int32_t s = (int32_t)v;
  if (s == 0x7FFFFF || s == -0x800000) return false;  // saturé ou débranché
  brut[iBrut] = s;
  iBrut = (iBrut + 1) % N_MES;
  if (nBrut < N_MES) nBrut++;
  derniereMesure = millis();
  return true;
}
static bool balanceOK() { return nBrut == N_MES && millis() - derniereMesure < 3000; }
static int32_t medianeBrute(int32_t *ecart = nullptr) {
  int32_t t[N_MES];
  std::copy(brut, brut + N_MES, t);
  std::sort(t, t + N_MES);
  if (ecart) *ecart = t[N_MES - 2] - t[1];  // sans les deux extrêmes
  return (t[N_MES / 2 - 1] + t[N_MES / 2]) / 2;
}
static float poids(bool *stable = nullptr) {
  if (echelle == 0) { if (stable) *stable = false; return 0; }
  int32_t e;
  float g = (medianeBrute(&e) - zero) / echelle;
  if (stable) *stable = e / std::fabs(echelle) < 0.6f;
  return g;
}

// ------------------------------------------------------------- Journal
static int32_t dateLocale(int *minute = nullptr) {
  time_t t = time(nullptr);
  struct tm l;
  localtime_r(&t, &l);
  if (minute) *minute = l.tm_hour * 60 + l.tm_min;
  return (l.tm_year + 1900) * 10000 + (l.tm_mon + 1) * 100 + l.tm_mday;
}
static void ajouterLigne(const char *chemin, const String &ligne) {
  if (LittleFS.exists(chemin)) {
    File f = LittleFS.open(chemin, "r");
    size_t n = f.size();
    f.close();
    if (n > 60000) {  // on garde une génération précédente
      String vieux = String(chemin) + ".1";
      LittleFS.remove(vieux);
      LittleFS.rename(chemin, vieux);
    }
  }
  File f = LittleFS.open(chemin, "a");
  if (f) { f.print(ligne); f.print('\n'); f.close(); }
}
static void evenement(const char *type, float g) {
  ajouterLigne("/evenements.csv", String((uint32_t)time(nullptr)) + "," + type + "," + String(g, 1));
}
static void sauverJour() { prefs.putBytes("jour", &jour, sizeof jour); }

// L'envoi réseau attend que rien ne tourne : il peut bloquer quelques secondes.
static String aNotifier;
static void alerter(const String &m) {
  alerte = m;
  Serial.println(m);
  evenement("alerte", 0);
  aNotifier = m;
}
static void envoyerNotification() {
  if (aNotifier.isEmpty() || WiFi.status() != WL_CONNECTED) return;
  String m = aNotifier;
  aNotifier = "";
  if (sujetNtfy.isEmpty()) return;
  HTTPClient h;
  h.setConnectTimeout(3000);
  h.setTimeout(3000);
  if (h.begin("http://ntfy.sh/" + sujetNtfy)) { h.POST(m); h.end(); }
}

// ------------------------------------------------------------- Horloge
static uint8_t bcd(int v) { return v / 10 << 4 | v % 10; }
static int deBcd(uint8_t v) { return (v >> 4) * 10 + (v & 15); }
static void lireRTC() {
  Wire.beginTransmission(0x68);
  Wire.write(0x0F);
  if (Wire.endTransmission() != 0) return;
  rtcPresent = true;
  if (Wire.requestFrom(0x68, 1) != 1) return;
  if (Wire.read() & 0x80) return;  // pile vide : heure perdue
  Wire.beginTransmission(0x68);
  Wire.write(0x00);
  Wire.endTransmission();
  if (Wire.requestFrom(0x68, 7) != 7) return;
  uint8_t r[7];
  for (auto &x : r) x = Wire.read();
  timeval tv{};
  tv.tv_sec = versUnix(2000 + deBcd(r[6]), deBcd(r[5] & 0x1F), deBcd(r[4]), deBcd(r[2] & 0x3F), deBcd(r[1]), deBcd(r[0] & 0x7F));
  if (tv.tv_sec < 1760000000) return;
  settimeofday(&tv, nullptr);
  heureValide = true;
}
static void ecrireRTC() {
  if (!rtcPresent) return;
  time_t t = time(nullptr);
  struct tm u;
  gmtime_r(&t, &u);
  const uint8_t r[] = {bcd(u.tm_sec), bcd(u.tm_min), bcd(u.tm_hour), (uint8_t)(u.tm_wday + 1),
                       bcd(u.tm_mday), bcd(u.tm_mon + 1), bcd(u.tm_year - 100)};
  Wire.beginTransmission(0x68);
  Wire.write(0x00);
  Wire.write(r, sizeof r);
  Wire.endTransmission();
  Wire.beginTransmission(0x68);
  Wire.write(0x0F);
  Wire.write(0x00);  // efface « heure perdue »
  Wire.endTransmission();
}
static volatile bool ntpRecu = false;
static void surNTP(timeval *) { ntpRecu = true; }

// ------------------------------------------------------------- Moteur
static void tourner(float tours) {
  long n = lroundf(std::fabs(tours) * PAS_PAR_TOUR);
  digitalWrite(PIN_DIR, (tours > 0) != sensInverse ? HIGH : LOW);
  digitalWrite(PIN_EN, LOW);
  delay(5);
  const float vMax = TOURS_PAR_MIN / 60 * PAS_PAR_TOUR, v0 = vMax / 5;
  const long rampe = 80;
  for (long i = 0; i < n; i++) {
    float k = std::min(1.0f, std::min(i, n - 1 - i) / (float)rampe);
    uint32_t us = 1e6f / (v0 + (vMax - v0) * k);
    digitalWrite(PIN_STEP, HIGH);
    delayMicroseconds(3);
    digitalWrite(PIN_STEP, LOW);
    delayMicroseconds(us - 3);
  }
  digitalWrite(PIN_EN, HIGH);  // moteur libre : silencieux et froid
}
static void bip(int ms) {
  digitalWrite(PIN_BUZZER, BUZZER_ACTIF_HAUT);
  delay(ms);
  digitalWrite(PIN_BUZZER, !BUZZER_ACTIF_HAUT);
}

// ------------------------------------------------------------- Écran
static void centrer(int y, const String &s) {
  ecran.drawUTF8(std::max(0, (128 - (int)ecran.getUTF8Width(s.c_str())) / 2), y, s.c_str());
}
static String hhmm(int m) {
  char b[6];
  snprintf(b, sizeof b, "%02d:%02d", m / 60, m % 60);
  return b;
}
static String prochainRepas() {
  if (!reg.actif) return "";
  for (int i = 0; i < reg.nb; i++)
    if (!(jour.faits >> i & 1)) return hhmm(reg.minutes[i]);
  return hhmm(reg.minutes[0]);
}
static void dessiner() {
  ecran.clearBuffer();
  int m = 0;
  if (heureValide) dateLocale(&m);
  ecran.setFont(u8g2_font_6x12_tf);
  ecran.drawUTF8(0, 10, heureValide ? hhmm(m).c_str() : "--:--");
  String ip = apActif ? String("192.168.4.1") : WiFi.status() == WL_CONNECTED ? WiFi.localIP().toString() : String("hors ligne");
  ecran.drawUTF8(128 - ecran.getUTF8Width(ip.c_str()), 10, ip.c_str());
  if (doseEnCours) {
    centrer(40, "Service...");
  } else if (!alerte.isEmpty()) {
    centrer(30, "! ALERTE !");
    centrer(46, "voir la page web");
  } else if (echelle == 0) {
    centrer(38, "Balance à étalonner");
  } else {
    ecran.setFont(u8g2_font_helvB18_tf);
    centrer(38, gamelle.etat == Gamelle::ABSENTE ? String("--") : String(gamelle.contenu(), 1) + " g");
    ecran.setFont(u8g2_font_6x12_tf);
  }
  centrer(62, "mangé " + String(jour.mange, 0) + "/" + String(reg.objectif, 0) + " g" + (reg.actif ? " > " + prochainRepas() : String("")));
  ecran.sendBuffer();
}

// ------------------------------------------------------------- Service
// Attend après un mouvement, puis remplit la fenêtre de mesures. Le web répond toujours.
static float peser(bool &fiable) {
  uint32_t t0 = millis();
  while (millis() - t0 < 500) { web.handleClient(); lireHX711(); delay(2); }
  nBrut = 0;
  t0 = millis();
  while (nBrut < N_MES && millis() - t0 < 2500) { web.handleClient(); lireHX711(); delay(2); }
  if (nBrut < N_MES) { fiable = false; return NAN; }
  return poids(&fiable);
}

static void servir(float cible, const char *type) {
  doseEnCours = true;
  dessiner();
  bool ok;
  float avant = peser(ok);
  Dosage d;
  const float depart = gamelle.contenu();
  bool capteurMort = std::isnan(avant), pretAuDepart = ok && avant > -5;
  const char *echec = nullptr;
  if (capteurMort || !pretAuDepart) {
    doseEnCours = false;  // le repas reste dû et sera retenté
    return;
  }
  // Marqué avant de verser : une coupure de courant ne fait jamais servir deux fois.
  bip(120);
  delay(80);
  bip(120);
  d.commencer(cible, gParTour, gptAppris);
  while (d.etat == Dosage::EN_COURS) {
    float t = d.mouvement();
    tourner(t);
    float apres = peser(ok);
    if (std::isnan(apres)) { echec = "Balance muette pendant le service : distribution arrêtée."; }
    if (!echec && ok && apres < Gamelle::SEUIL_ABSENTE) echec = "Gamelle retirée pendant le service : distribution arrêtée.";
    float verse = d.livre;
    d.resultat(t, echec ? 0 : apres - avant, ok && !echec);
    jour.servi += d.livre - verse;
    sauverJour();
    if (echec) break;
    avant = apres;
  }
  gParTour = d.gpt;
  gptAppris = d.confiance;
  prefs.putFloat("gpt", gParTour);
  prefs.putBool("appris", gptAppris);
  if (d.livre > 0) evenement(type, d.livre);
  if (d.etat == Dosage::ECHEC) echec = "Croquettes bloquées ou réservoir vide : portion incomplète.";

  // Ce qui a disparu pendant le service a été mangé.
  if (!echec && ok) {
    float parti = depart + d.livre - avant;
    if (parti >= 0.5f && parti <= depart + d.livre) {
      jour.mange += parti;
      alerteJeune = false;
      dernierMange = time(nullptr);
      prefs.putUInt("mangeLe", dernierMange);
      evenement("mange", parti);
      sauverJour();
    }
    gamelle.recaler(avant, millis());
  } else {
    gamelle.redemarrer(millis());
  }
  if (echec) {
    echecs++;
    alerter(String(echec) + (echecs >= 2 ? " Repas suspendus jusqu'à acquittement." : " Nouvel essai au prochain repas."));
  } else {
    echecs = 0;
    alerte = "";
  }
  doseEnCours = false;
}

static void gererRepas() {
  if (!reg.actif || !heureValide || echecs >= 2) {
    // Deux échecs de suite : moteur suspendu jusqu'à l'acquittement de l'alerte.
    demandeManuelle = 0;
    return;
  }
  int minute;
  dateLocale(&minute);
  uint32_t avant = jour.faits;
  int i = repasDu(reg, jour, minute);
  if (jour.faits != avant) { sauverJour(); evenement("manque", 0); }
  if (!balanceOK() || gamelle.etat != Gamelle::REPOS) return;  // le chat mange : on patiente

  if (i >= 0) {
    if (gamelle.contenu() >= reg.plafondGamelle) {
      if (!alertePleine) { alertePleine = true; evenement("pleine", gamelle.contenu()); aNotifier = "Gamelle encore pleine : repas suspendu."; }
      return;
    }
    alertePleine = false;
    float p = std::min(portionRepas(reg, jour), reg.plafondGamelle - gamelle.contenu());
    float serviAvant = jour.servi;
    jour.faits |= 1u << i;
    sauverJour();
    if (p > 0.3f) {
      servir(p, "servi");
      if (jour.servi == serviAvant && alerte.isEmpty()) { jour.faits &= ~(1u << i); sauverJour(); }
    }
  } else if (demandeManuelle > 0) {
    float p = std::min(demandeManuelle, std::min(budgetRestant(reg, jour), reg.plafondGamelle - gamelle.contenu()));
    demandeManuelle = 0;
    if (p > 0.3f) servir(p, "manuel");
    else bip(500);
  }
}

static void nouveauJour() {
  if (!heureValide) return;
  int32_t d = dateLocale();
  if (d == jour.date) return;
  if (d < jour.date) {  // horloge corrigée en arrière : on garde les repas déjà servis
    jour.date = d;
    sauverJour();
    return;
  }
  if (jour.date) ajouterLigne("/jours.csv", String(jour.date) + "," + String(jour.servi, 1) + "," + String(jour.mange, 1));
  bool premier = jour.date == 0;
  jour = Jour();
  jour.date = d;
  if (premier) { int m; dateLocale(&m); ignorerRepasPasses(reg, jour, m); }
  sauverJour();
}

// ------------------------------------------------------------- Web
static String json(const String &s) {
  String r = "\"";
  for (size_t i = 0; i < s.length(); i++) {
    char c = s[i];
    if (c == '"' || c == '\\') { r += '\\'; r += c; }
    else if ((uint8_t)c < 32) r += ' ';
    else r += c;
  }
  return r + "\"";
}
static String etatJson() {
  static const char *noms[] = {"demarrage", "repos", "visite", "absente"};
  String r = "{\"heure\":" + String(heureValide ? (uint32_t)time(nullptr) : 0);
  int m = 0;
  if (heureValide) dateLocale(&m);
  r += ",\"minute\":" + String(m);
  r += ",\"date\":" + String(jour.date);
  r += ",\"gamelle\":" + String(gamelle.contenu(), 1);
  r += ",\"brut\":" + String(balanceOK() ? poids() : 0.0f, 1);
  r += ",\"etat\":" + json(!balanceOK() ? "balance" : noms[gamelle.etat]);
  r += ",\"service\":" + String(doseEnCours ? "true" : "false");
  r += ",\"servi\":" + String(jour.servi, 1) + ",\"mange\":" + String(jour.mange, 1);
  r += ",\"budget\":" + String(budgetRestant(reg, jour), 1);
  r += ",\"objectif\":" + String(reg.objectif, 1) + ",\"plafond\":" + String(reg.plafondGamelle, 0);
  r += ",\"actif\":" + String(reg.actif ? "true" : "false");
  r += ",\"etalonne\":" + String(echelle != 0 ? "true" : "false");
  r += ",\"inverse\":" + String(sensInverse ? "true" : "false");
  r += ",\"gParTour\":" + String(gParTour, 1) + ",\"faits\":" + String(jour.faits);
  r += ",\"dernierMange\":" + String(dernierMange);
  r += ",\"alerte\":" + json(alerte) + ",\"ntfy\":" + json(sujetNtfy) + ",\"ssid\":" + json(ssid);
  r += ",\"repas\":[";
  for (int i = 0; i < reg.nb; i++) r += (i ? "," : "") + String(reg.minutes[i]);
  return r + "]}";
}
static void repondre(const String &erreur = "") {
  if (erreur.isEmpty()) web.send(200, "application/json", etatJson());
  else web.send(400, "application/json", "{\"erreur\":" + json(erreur) + "}");
}
// L'en-tête maison empêche un autre site web ouvert chez vous d'envoyer des ordres.
static void action(const char *chemin, void (*f)()) {
  web.on(chemin, HTTP_POST, [f]() {
    if (web.header("X-Croquettes") != "1") { web.send(403, "text/plain", "refus"); return; }
    if (doseEnCours) { repondre("Service en cours, réessayez dans un instant."); return; }
    f();
  });
}
static void envoyerCsv(const char *chemin) {
  web.setContentLength(CONTENT_LENGTH_UNKNOWN);
  web.send(200, "text/csv; charset=utf-8", "");
  for (const String &c : {String(chemin) + ".1", String(chemin)}) {
    if (!LittleFS.exists(c)) continue;
    File f = LittleFS.open(c, "r");
    char b[513];
    while (size_t n = f.readBytes(b, 512)) web.sendContent(b, n);
    f.close();
  }
  web.sendContent("");
}
static void sauverReglages() { prefs.putBytes("reg", &reg, sizeof reg); }

static void routes() {
  static const char *entetes[] = {"X-Croquettes"};
  web.collectHeaders(entetes, 1);
  web.on("/", HTTP_GET, []() { web.send_P(200, "text/html; charset=utf-8", PAGE); });
  web.on("/api/etat", HTTP_GET, []() { repondre(); });
  web.on("/api/jours", HTTP_GET, []() { envoyerCsv("/jours.csv"); });
  web.on("/api/evenements", HTTP_GET, []() { envoyerCsv("/evenements.csv"); });

  action("/api/servir", []() {
    if (!reg.actif) return repondre("Activez d'abord la distribution.");
    if (!alerte.isEmpty()) return repondre("Acquittez d'abord l'alerte.");
    if (budgetRestant(reg, jour) < 0.5f) return repondre("La ration du jour est déjà servie.");
    demandeManuelle = std::min(reg.portion(), std::max(1.0f, web.arg("g").toFloat()));
    repondre();
  });
  action("/api/acquitter", []() { alerte = ""; echecs = 0; repondre(); });
  action("/api/tare", []() {
    int32_t e;
    if (!balanceOK()) return repondre("La balance ne répond pas : vérifiez le câblage du HX711.");
    int32_t m = medianeBrute(&e);
    if (echelle != 0 && e / std::fabs(echelle) > 0.6f) return repondre("Le poids bouge : réessayez sans toucher la gamelle.");
    zero = m;
    prefs.putInt("zero", zero);
    gamelle.redemarrer(millis());
    repondre();
  });
  action("/api/etalonner", []() {
    float g = web.arg("g").toFloat();
    if (!(g >= 50 && g <= 500)) return repondre("Utilisez un poids connu entre 50 et 500 g.");
    if (!balanceOK()) return repondre("La balance ne répond pas : vérifiez le câblage du HX711.");
    float k = (medianeBrute() - zero) / g;
    if (std::fabs(k) < 100) return repondre("Aucun poids détecté : faites la tare, puis posez le poids.");
    echelle = k;
    prefs.putFloat("echelle", echelle);
    gamelle.redemarrer(millis());
    repondre();
  });
  action("/api/moteur", []() {  // essai du sens et amorçage de la vis
    if (reg.actif) return repondre("Désactivez la distribution pour tester le moteur.");
    if (web.hasArg("inverse")) { sensInverse = web.arg("inverse") == "1"; prefs.putBool("inverse", sensInverse); }
    if (web.hasArg("tours")) tourner(std::min(3.0f, std::max(-3.0f, web.arg("tours").toFloat())));
    gamelle.redemarrer(millis());
    repondre();
  });
  action("/api/reglages", []() {
    Reglages r = reg;
    r.objectif = web.arg("objectif").toFloat();
    r.plafondGamelle = web.arg("plafond").toFloat();
    r.actif = web.arg("actif") == "1";
    r.nb = 0;
    String l = web.arg("repas") + ",";
    for (int p = 0, q; (q = l.indexOf(',', p)) >= 0; p = q + 1) {
      if (q == p) continue;
      if (r.nb == MAX_REPAS) return repondre("8 repas au maximum.");
      r.minutes[r.nb++] = l.substring(p, q).toInt();
    }
    if (r.nb < 1) return repondre("Il faut au moins un repas.");
    std::sort(r.minutes, r.minutes + r.nb);
    if (!reglagesValides(r)) return repondre("Réglages refusés : ration de 5 à 150 g, plafond de 10 à 200 g, horaires tous différents.");
    if (r.actif && echelle == 0) return repondre("Étalonnez la balance avant d'activer la distribution.");
    bool horaires = r.nb != reg.nb || !std::equal(r.minutes, r.minutes + r.nb, reg.minutes);
    if (heureValide && ((r.actif && !reg.actif) || horaires)) {
      int m;
      dateLocale(&m);
      ignorerRepasPasses(r, jour, m);
      sauverJour();
    }
    if (r.actif && !reg.actif && heureValide) {  // point de départ de l'alerte « ne mange plus »
      dernierMange = time(nullptr);
      prefs.putUInt("mangeLe", dernierMange);
    }
    reg = r;
    sauverReglages();
    sujetNtfy = "";
    String s = web.arg("ntfy");
    for (size_t i = 0; i < s.length() && i < 64; i++)
      if (isalnum((uint8_t)s[i]) || s[i] == '-' || s[i] == '_') sujetNtfy += s[i];
    prefs.putString("ntfy", sujetNtfy);
    repondre();
  });
  action("/api/wifi", []() {
    if (web.arg("ssid").isEmpty()) return repondre("Indiquez le nom du réseau.");
    prefs.putString("ssid", web.arg("ssid"));
    prefs.putString("mdp", web.arg("mdp"));
    web.send(200, "application/json", "{\"redemarrage\":true}");
    delay(500);
    ESP.restart();
  });
  web.onNotFound([]() { web.sendHeader("Location", "/"); web.send(302, "text/plain", ""); });
}

static void gererWifi() {
  static uint32_t horsLigne = 0;
  if (WiFi.status() == WL_CONNECTED) {
    horsLigne = 0;
    if (apActif) { WiFi.softAPdisconnect(true); WiFi.mode(WIFI_STA); apActif = false; }
    return;
  }
  if (!horsLigne) horsLigne = millis() | 1;
  if (!apActif && (ssid.isEmpty() || millis() - horsLigne > 180000)) {
    WiFi.mode(ssid.isEmpty() ? WIFI_AP : WIFI_AP_STA);
    WiFi.softAP("Croquettes", MDP_AP);
    apActif = true;
  }
}

static void gererBouton() {
  static uint32_t appui = 0;
  static bool traite = false;
  if (digitalRead(PIN_BOUTON) == LOW) {
    if (!appui) { appui = millis() | 1; traite = false; }
    // Appui long : une portion, dans la limite de la ration du jour.
    if (!traite && millis() - appui > 2000) {
      traite = true;
      if (alerte.isEmpty()) demandeManuelle = reg.portion();
      else { alerte = ""; echecs = 0; bip(500); }  // réservoir rempli : on acquitte
    }
  } else {
    appui = 0;
  }
}

// ------------------------------------------------------------- Programme
void setup() {
  digitalWrite(PIN_EN, HIGH);
  pinMode(PIN_EN, OUTPUT);
  digitalWrite(PIN_EN, HIGH);
  pinMode(PIN_STEP, OUTPUT);
  pinMode(PIN_DIR, OUTPUT);
  pinMode(PIN_BUZZER, OUTPUT);
  digitalWrite(PIN_BUZZER, !BUZZER_ACTIF_HAUT);
  pinMode(PIN_BOUTON, INPUT_PULLUP);
  pinMode(PIN_HX_DT, INPUT);
  pinMode(PIN_HX_SCK, OUTPUT);
  digitalWrite(PIN_HX_SCK, LOW);
  Serial.begin(115200);
  setenv("TZ", FUSEAU, 1);
  tzset();

  prefs.begin("croq");
  Reglages r;
  if (prefs.getBytesLength("reg") == sizeof r) {
    prefs.getBytes("reg", &r, sizeof r);
    if (reglagesValides(r)) reg = r;
  }
  if (prefs.getBytesLength("jour") == sizeof jour) prefs.getBytes("jour", &jour, sizeof jour);
  gParTour = prefs.getFloat("gpt", 15);
  gptAppris = prefs.getBool("appris", false);
  sensInverse = prefs.getBool("inverse", false);
  echelle = prefs.getFloat("echelle", 0);
  zero = prefs.getInt("zero", 0);
  dernierMange = prefs.getUInt("mangeLe", 0);
  sujetNtfy = prefs.getString("ntfy", "");
  ssid = prefs.getString("ssid", "");
  motDePasse = prefs.getString("mdp", "");
  if (!LittleFS.begin(true)) Serial.println("LittleFS indisponible");

  Wire.begin(PIN_SDA, PIN_SCL);
  ecran.begin();
  lireRTC();
  WiFi.setHostname("croquettes");
  if (!ssid.isEmpty()) {
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.begin(ssid.c_str(), motDePasse.c_str());
  }
  sntp_set_time_sync_notification_cb(surNTP);
  configTzTime(FUSEAU, "fr.pool.ntp.org", "pool.ntp.org");
  gererWifi();
  routes();
  web.begin();
}

void loop() {
  web.handleClient();
  gererBouton();
  if (lireHX711() && nBrut == N_MES && echelle != 0) {
    bool stable;
    float m = poids(&stable);
    Gamelle::Evenement e = gamelle.maj(millis(), m, stable);
    if (e.type == Gamelle::MANGE) {
      jour.mange += e.g;
      dernierMange = time(nullptr);
      prefs.putUInt("mangeLe", dernierMange);
      alerteJeune = false;
      sauverJour();
      evenement("mange", e.g);
    } else if (e.type == Gamelle::AJOUT) {
      evenement("ajout", e.g);
    } else if (e.type == Gamelle::RETIREE) {
      evenement("retiree", 0);
    }
  }
  static uint32_t derniere = 0;
  if (millis() - derniere >= 1000) {
    derniere = millis();
    if (ntpRecu) { ntpRecu = false; heureValide = true; ecrireRTC(); }
    gererWifi();
    nouveauJour();
    if (reg.actif && alerte.isEmpty()) {
      if (!balanceOK() && millis() > 10000) alerter("La balance ne répond plus : repas en attente.");
      if (!heureValide && !alerteHeure && millis() > 120000) { alerteHeure = true; aNotifier = "Heure inconnue : aucun repas ne peut être servi."; }
    }
    if (reg.actif && heureValide && dernierMange && !alerteJeune && time(nullptr) - dernierMange > 24 * 3600) {
      alerteJeune = true;
      evenement("jeune", 0);
      aNotifier = "Rien n'a été mangé depuis 24 h.";
    }
    gererRepas();
    envoyerNotification();
    dessiner();
  }
  delay(2);
}
