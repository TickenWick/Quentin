// Balance connectée pour bol de chat. Le même programme sert aux croquettes et à l'eau.
#include <Arduino.h>
#include <ESPmDNS.h>
#include <HTTPClient.h>
#include <LittleFS.h>
#include <Preferences.h>
#include <WebServer.h>
#include <WiFi.h>
#include <esp_sntp.h>
#include <time.h>

#include "bol.h"
#include "page.h"

constexpr int PIN_DT = 3, PIN_SCK = 4;
constexpr const char *FUSEAU = "CET-1CEST,M3.5.0,M10.5.0/3";
constexpr const char *MDP_AP = "croquettes";
// Beaucoup de cartes C3 SuperMini décrochent à pleine puissance. Montez si la portée manque.
constexpr wifi_power_t PUISSANCE_WIFI = WIFI_POWER_8_5dBm;

static Preferences prefs;
static WebServer web(80);
static Bol bol;
static bool eau = false;          // false = croquettes
static float objectif = 55;       // g par jour (croquettes)
static float seuilBas = 50;       // ml (eau)
static float echelle = 0;         // points par gramme ; 0 = non étalonné
static int32_t zero = 0;
static String ssid, motDePasse, ntfy, autre, aNotifier;
struct Jour { int32_t date = 0; float ajoute = 0, pris = 0; };
static Jour jour;
static uint32_t dernierPris = 0;
static uint32_t changeLe = 0;      // dernier changement d'eau
static int rappel = 18;            // heure du rappel de changement d'eau ; -1 = aucun
static int32_t rappelFait = 0;     // date du dernier rappel envoyé
static bool heureValide = false, apActif = false, alerteJeune = false, alerteBas = false;
static volatile bool ntpRecu = false;

// ------------------------------------------------------------- Balance
static portMUX_TYPE verrou = portMUX_INITIALIZER_UNLOCKED;
constexpr int N = 10;
static int32_t brut[N];
static int nBrut = 0, iBrut = 0;
static uint32_t derniereMesure = 0;

static bool lireHX711() {
  if (digitalRead(PIN_DT) != LOW) return false;
  uint32_t v = 0;
  portENTER_CRITICAL(&verrou);  // SCK haut plus de 60 µs endormirait le HX711
  for (int i = 0; i < 25; i++) {
    digitalWrite(PIN_SCK, HIGH);
    delayMicroseconds(1);
    if (i < 24) v = v << 1 | (digitalRead(PIN_DT) ? 1u : 0u);
    digitalWrite(PIN_SCK, LOW);
    delayMicroseconds(1);
  }
  portEXIT_CRITICAL(&verrou);
  if (v & 0x800000u) v |= 0xFF000000u;
  const int32_t s = (int32_t)v;
  if (s == 0x7FFFFF || s == -0x800000) return false;  // saturé ou débranché
  brut[iBrut] = s;
  iBrut = (iBrut + 1) % N;
  if (nBrut < N) nBrut++;
  derniereMesure = millis();
  return true;
}
static bool balanceOK() { return nBrut == N && millis() - derniereMesure < 3000; }
static int32_t mediane(int32_t *ecart = nullptr) {
  int32_t t[N];
  std::copy(brut, brut + N, t);
  std::sort(t, t + N);
  if (ecart) *ecart = t[N - 2] - t[1];
  return (t[N / 2 - 1] + t[N / 2]) / 2;
}
static float poids(bool *stable = nullptr) {
  int32_t e;
  const int32_t m = mediane(&e);
  if (echelle == 0) return 0;
  if (stable) *stable = e / std::fabs(echelle) < 0.8f;
  return (m - zero) / echelle;
}

// ------------------------------------------------------------- Journal
static int32_t dateLocale(time_t t = time(nullptr), int *heure = nullptr) {
  struct tm l;
  localtime_r(&t, &l);
  if (heure) *heure = l.tm_hour;
  return (l.tm_year + 1900) * 10000 + (l.tm_mon + 1) * 100 + l.tm_mday;
}
static void ajouterLigne(const char *chemin, const String &ligne) {
  if (LittleFS.exists(chemin)) {
    File f = LittleFS.open(chemin, "r");
    const size_t n = f.size();
    f.close();
    if (n > 60000) {
      const String vieux = String(chemin) + ".1";
      LittleFS.remove(vieux);
      LittleFS.rename(chemin, vieux);
    }
  }
  File f = LittleFS.open(chemin, "a");
  if (f) { f.print(ligne); f.print('\n'); f.close(); }
}
static void noter(const char *type, float g) {
  if (heureValide) ajouterLigne("/evenements.csv", String((uint32_t)time(nullptr)) + "," + type + "," + String(g, 1));
}
static void sauverJour() { prefs.putBytes("jour", &jour, sizeof jour); }
static void nouveauJour() {
  const int32_t d = dateLocale();
  if (d == jour.date) return;
  if (d > jour.date && jour.date) ajouterLigne("/jours.csv", String(jour.date) + "," + String(jour.ajoute, 1) + "," + String(jour.pris, 1));
  if (d > jour.date) jour = Jour();
  jour.date = d;
  sauverJour();
}
static void alerter(const char *m) {
  if (ntfy.isEmpty()) return;
  if (aNotifier.length() > 300) aNotifier = "";
  if (!aNotifier.isEmpty()) aNotifier += "\n";
  aNotifier += m;
}
static void notifier() {
  static uint32_t essai = 0;
  if (aNotifier.isEmpty() || WiFi.status() != WL_CONNECTED) return;
  if (essai && millis() - essai < 60000) return;  // échec récent : nouvel essai chaque minute
  HTTPClient h;
  h.setConnectTimeout(3000);
  h.setTimeout(3000);
  int code = 0;
  if (h.begin("http://ntfy.sh/" + ntfy)) { code = h.POST(aNotifier); h.end(); }
  if (code == 200) { aNotifier = ""; essai = 0; }
  else essai = millis() | 1;
}
static bool eauChangee() { return changeLe && dateLocale(changeLe) == dateLocale(); }
static void noterChangement() {
  if (!heureValide) return;
  changeLe = time(nullptr);
  prefs.putUInt("changeLe", changeLe);
  noter("change", 0);
  alerter("Eau changée. Prochain rappel demain si besoin.");
}
// Changée = bol retiré au moins 20 s puis reposé rempli, ou reposé vide puis rempli
// sur place. Un simple complément versé dans le bol en place ne compte pas.
static void suivreChangement(Bol::Etat avant, const Evenement &e) {
  static uint32_t retireA = 0;
  static bool reposeVide = false;
  if (!eau) return;
  const float plein = seuilBas + 20;
  if (avant != Bol::ABSENT && bol.etat == Bol::ABSENT) retireA = millis();
  if (avant == Bol::ABSENT && bol.etat == Bol::REPOS) {
    const bool longtemps = millis() - retireA >= 26000;  // 20 s + stabilisation
    reposeVide = bol.contenu() < 10;
    if (longtemps && bol.contenu() >= plein) noterChangement();
  } else if (reposeVide && e.type == Evenement::AJOUT && bol.contenu() >= plein) {
    reposeVide = false;
    noterChangement();
  }
}
static void traiter(const Evenement &e) {
  if (e.type == Evenement::RIEN) return;
  if (e.type == Evenement::PRIS) {
    jour.pris += e.g;
    alerteJeune = false;
    if (heureValide) { dernierPris = time(nullptr); prefs.putUInt("prisLe", dernierPris); }
    noter("pris", e.g);
  } else if (e.type == Evenement::AJOUT) {
    jour.ajoute += e.g;
    noter("ajout", e.g);
  } else if (e.type == Evenement::VIDE) {
    noter("vide", e.g);
  } else {
    noter("retire", 0);
  }
  sauverJour();
}
static void surveiller() {
  if (eau && bol.etat == Bol::REPOS) {
    if (bol.contenu() >= seuilBas + 20) alerteBas = false;
    else if (bol.contenu() < seuilBas && !alerteBas) { alerteBas = true; alerter("Le bol d'eau est presque vide."); }
  }
  if (heureValide && dernierPris && !alerteJeune && time(nullptr) - dernierPris > 24 * 3600) {
    alerteJeune = true;
    alerter(eau ? "Rien n'a été bu depuis 24 h." : "Rien n'a été mangé depuis 24 h.");
  }
  if (eau && heureValide && rappel >= 0) {
    int h;
    const int32_t d = dateLocale(time(nullptr), &h);
    if (h >= rappel && rappelFait != d && !eauChangee()) {
      rappelFait = d;
      prefs.putInt("rappelFait", d);
      alerter("Pensez à changer l'eau du chat aujourd'hui.");
    }
  }
}

// ------------------------------------------------------------- Web
static String json(const String &s) {
  String r = "\"";
  for (size_t i = 0; i < s.length(); i++) {
    const char c = s[i];
    if (c == '"' || c == '\\') { r += '\\'; r += c; }
    else if ((uint8_t)c < 32) r += ' ';
    else r += c;
  }
  return r + "\"";
}
static const char *nom() { return eau ? "eau" : "croquettes"; }
static String etatJson() {
  static const char *noms[] = {"demarrage", "repos", "visite", "absent"};
  String r = "{\"type\":" + json(nom());
  r += ",\"date\":" + String(jour.date);
  r += ",\"contenu\":" + String(bol.contenu(), 1);
  r += ",\"brut\":" + String(balanceOK() ? poids() : 0.0f, 1);
  r += ",\"etat\":" + json(!balanceOK() ? "balance" : noms[bol.etat]);
  r += ",\"ajoute\":" + String(jour.ajoute, 1) + ",\"pris\":" + String(jour.pris, 1);
  r += ",\"objectif\":" + String(objectif, 1);
  r += ",\"dernierPris\":" + String(dernierPris);
  r += ",\"changeLe\":" + String(changeLe) + ",\"changee\":" + String(heureValide && eauChangee() ? "true" : "false");
  r += ",\"etalonne\":" + String(echelle != 0 ? "true" : "false");
  return r + "}";
}
static void repondre(const String &erreur = "") {
  if (erreur.isEmpty()) web.send(200, "application/json", etatJson());
  else web.send(400, "application/json", "{\"erreur\":" + json(erreur) + "}");
}
// L'autre bol a sa propre adresse : sa page doit pouvoir lire ces mesures.
static void lecture() { web.sendHeader("Access-Control-Allow-Origin", "*"); }
static void envoyerCsv(const char *chemin) {
  lecture();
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
// L'en-tête maison empêche un site web ouvert ailleurs d'envoyer des ordres.
static void action(const char *chemin, void (*f)()) {
  web.on(chemin, HTTP_POST, [f]() {
    if (web.header("X-Bol") != "1") web.send(403, "text/plain", "refus");
    else f();
  });
}
static String nettoyer(const String &s, const char *permis) {
  String r;
  for (size_t i = 0; i < s.length() && i < 64; i++)
    if (isalnum((uint8_t)s[i]) || strchr(permis, s[i])) r += s[i];
  return r;
}
static void redemarrer() {
  web.send(200, "application/json", "{\"redemarrage\":true}");
  delay(500);
  ESP.restart();
}
static void routes() {
  static const char *entetes[] = {"X-Bol"};
  web.collectHeaders(entetes, 1);
  web.on("/", HTTP_GET, []() { web.send_P(200, "text/html; charset=utf-8", PAGE); });
  web.on("/api/etat", HTTP_GET, []() { lecture(); repondre(); });
  web.on("/api/jours", HTTP_GET, []() { envoyerCsv("/jours.csv"); });
  web.on("/api/evenements", HTTP_GET, []() { envoyerCsv("/evenements.csv"); });
  web.on("/api/reglages", HTTP_GET, []() {  // privé : pas lisible depuis un autre site
    web.send(200, "application/json", "{\"ntfy\":" + json(ntfy) + ",\"autre\":" + json(autre) + ",\"ssid\":" + json(ssid) +
                                          ",\"seuilBas\":" + String(seuilBas, 0) + ",\"rappel\":" + String(rappel) + "}");
  });
  action("/api/tare", []() {
    int32_t e;
    if (!balanceOK()) return repondre("La balance ne répond pas : vérifiez le câblage du HX711.");
    const int32_t m = mediane(&e);
    if (echelle != 0 && e / std::fabs(echelle) > 0.8f) return repondre("Le poids bouge : réessayez sans toucher le bol.");
    zero = m;
    prefs.putInt("zero", zero);
    bol.redemarrer(millis());
    repondre();
  });
  action("/api/etalonner", []() {
    const float g = web.arg("g").toFloat();
    if (!(g >= 50 && g <= 1000)) return repondre("Utilisez un poids connu entre 50 et 1000 g.");
    if (!balanceOK()) return repondre("La balance ne répond pas : vérifiez le câblage du HX711.");
    const float k = (mediane() - zero) / g;
    if (std::fabs(k) < 100) return repondre("Aucun poids détecté : faites la tare, puis ajoutez le poids.");
    echelle = k;
    prefs.putFloat("echelle", echelle);
    bol.redemarrer(millis());
    repondre();
  });
  action("/api/change", []() {
    if (!eau) return repondre("Ce bol contient des croquettes.");
    if (!heureValide) return repondre("L'heure n'est pas encore connue : vérifiez le Wi-Fi.");
    noterChangement();
    repondre();
  });
  action("/api/reglages", []() {
    const float o = web.arg("objectif").toFloat(), b = web.arg("seuilBas").toFloat();
    if (!(o >= 5 && o <= 150)) return repondre("La ration doit être entre 5 et 150 g.");
    if (!(b >= 0 && b <= 300)) return repondre("Le seuil d'eau doit être entre 0 et 300 ml.");
    const int h = web.arg("rappel").toInt();
    if (h < -1 || h > 23) return repondre("Heure de rappel invalide.");
    objectif = o;
    rappel = h;
    prefs.putInt("rappel", rappel);
    seuilBas = b;
    ntfy = nettoyer(web.arg("ntfy"), "-_");
    autre = nettoyer(web.arg("autre"), "-.");
    prefs.putFloat("objectif", objectif);
    prefs.putFloat("seuilBas", seuilBas);
    prefs.putString("ntfy", ntfy);
    prefs.putString("autre", autre);
    const bool e = web.arg("type") == "eau";
    if (e != eau) { prefs.putBool("eau", e); return redemarrer(); }
    repondre();
  });
  action("/api/wifi", []() {
    if (web.arg("ssid").isEmpty()) return repondre("Indiquez le nom du réseau.");
    prefs.putString("ssid", web.arg("ssid"));
    prefs.putString("mdp", web.arg("mdp"));
    redemarrer();
  });
  web.onNotFound([]() { web.sendHeader("Location", "/"); web.send(302, "text/plain", ""); });
}
static void gererWifi() {
  static uint32_t horsLigne = 0;
  static bool annonce = false;
  if (WiFi.status() == WL_CONNECTED) {
    horsLigne = 0;
    if (apActif) { WiFi.softAPdisconnect(true); WiFi.mode(WIFI_STA); apActif = false; }
    if (!annonce && MDNS.begin(nom())) { MDNS.addService("http", "tcp", 80); annonce = true; }
    return;
  }
  if (!horsLigne) horsLigne = millis() | 1;
  if (!apActif && (ssid.isEmpty() || millis() - horsLigne > 180000)) {
    WiFi.mode(ssid.isEmpty() ? WIFI_AP : WIFI_AP_STA);
    WiFi.softAP(("Bol-" + String((uint32_t)(ESP.getEfuseMac() >> 32) & 0xFFFF)).c_str(), MDP_AP);
    WiFi.setTxPower(PUISSANCE_WIFI);
    apActif = true;
  }
}

// ------------------------------------------------------------- Programme
static void surNTP(struct timeval *) { ntpRecu = true; }

void setup() {
  pinMode(PIN_DT, INPUT);
  pinMode(PIN_SCK, OUTPUT);
  digitalWrite(PIN_SCK, LOW);
  Serial.begin(115200);
  setenv("TZ", FUSEAU, 1);
  tzset();
  prefs.begin("bol");
  eau = prefs.getBool("eau", false);
  objectif = prefs.getFloat("objectif", 55);
  seuilBas = prefs.getFloat("seuilBas", 50);
  echelle = prefs.getFloat("echelle", 0);
  zero = prefs.getInt("zero", 0);
  dernierPris = prefs.getUInt("prisLe", 0);
  changeLe = prefs.getUInt("changeLe", 0);
  rappel = prefs.getInt("rappel", 18);
  rappelFait = prefs.getInt("rappelFait", 0);
  ntfy = prefs.getString("ntfy", "");
  autre = prefs.getString("autre", "");
  ssid = prefs.getString("ssid", "");
  motDePasse = prefs.getString("mdp", "");
  if (prefs.getBytesLength("jour") == sizeof jour) prefs.getBytes("jour", &jour, sizeof jour);
  bol.contenuMax = eau ? 700 : 150;
  if (!LittleFS.begin(true)) Serial.println("LittleFS indisponible");
  WiFi.setHostname(nom());
  if (!ssid.isEmpty()) {
    WiFi.mode(WIFI_STA);
    WiFi.setAutoReconnect(true);
    WiFi.begin(ssid.c_str(), motDePasse.c_str());
    WiFi.setTxPower(PUISSANCE_WIFI);
  }
  gererWifi();
  sntp_set_time_sync_notification_cb(surNTP);
  configTzTime(FUSEAU, "fr.pool.ntp.org", "pool.ntp.org");
  routes();
  web.begin();
}

void loop() {
  web.handleClient();
  if (lireHX711() && nBrut == N && echelle != 0) {
    bool stable = false;
    const float m = poids(&stable);
    const Bol::Etat avant = bol.etat;
    const Evenement e = bol.maj(millis(), m, stable);
    traiter(e);
    suivreChangement(avant, e);
  }
  static uint32_t derniere = 0;
  if (millis() - derniere >= 1000) {
    derniere = millis();
    if (ntpRecu) { ntpRecu = false; heureValide = true; }
    if (heureValide) nouveauJour();
    gererWifi();
    surveiller();
    notifier();
  }
  delay(2);
}
