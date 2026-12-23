// Page web servie par le distributeur.
#pragma once
#include <pgmspace.h>
static const char PAGE[] PROGMEM = R"HTML(<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Croquettes</title>
<style>
:root{color-scheme:light dark;--fond:#f4f6f3;--carte:#fff;--texte:#191919;--gris:#666;--trait:#e2e5e0;--accent:#3f6b4f;--sur:#fff;--serie:#257de0;--alerte:#b3261e;--fa:#fdecea}
@media(prefers-color-scheme:dark){:root{--fond:#111311;--carte:#191919;--texte:#efefef;--gris:#9c9c9c;--trait:#333733;--accent:#9fcbae;--sur:#10231a;--serie:#338ced;--alerte:#ffb4ab;--fa:#3b1512}}
*{box-sizing:border-box}body{margin:0;background:var(--fond);color:var(--texte);font:16px/1.45 system-ui,sans-serif}
main{max-width:640px;margin:auto;padding:20px 16px 48px;display:grid;gap:16px}
h1{font-size:1.3rem;margin:0}h2{font-size:1.05rem;margin:0 0 12px}
section{background:var(--carte);border-radius:14px;padding:18px;min-width:0}
.tete{display:flex;justify-content:space-between;align-items:baseline;gap:12px}.gris{color:var(--gris)}.petit{font-size:.875rem}
.grand{font-size:3rem;font-weight:650;line-height:1.1;font-variant-numeric:tabular-nums}
.jauge{height:12px;border-radius:6px;background:var(--trait);overflow:hidden;margin:12px 0 6px}.jauge i{display:block;height:100%;background:var(--serie);width:0}
.repas{display:flex;flex-wrap:wrap;gap:8px;margin:14px 0}.repas span{border:1px solid var(--trait);border-radius:8px;padding:6px 10px}
button{font:inherit;font-weight:600;min-height:44px;padding:8px 16px;border-radius:10px;border:1px solid var(--accent);background:none;color:var(--accent);cursor:pointer}
button.plein{background:var(--accent);color:var(--sur)}button:disabled{opacity:.5;cursor:default}
:focus-visible{outline:3px solid var(--serie);outline-offset:2px}
label{display:block;margin:12px 0}input{font:inherit;width:100%;min-height:44px;padding:8px 10px;border:1px solid var(--gris);border-radius:8px;background:var(--carte);color:var(--texte);margin-top:4px}
label.coche{display:flex;gap:10px;align-items:center}label.coche input{width:22px;min-height:22px;margin:0}
.ligne{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
#alerte{background:var(--fa);color:var(--alerte)}#alerte p{margin:0 0 10px}
#msg{position:sticky;bottom:12px;background:var(--texte);color:var(--fond);border-radius:10px;padding:12px 16px}[hidden]{display:none!important}
#graphe{position:relative}svg{display:block;width:100%}svg text{fill:var(--gris);font-size:12px}
#bulle{position:absolute;top:0;pointer-events:none;background:var(--texte);color:var(--fond);border-radius:8px;padding:6px 10px;font-size:.875rem;white-space:nowrap}
table{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums}td,th{text-align:left;padding:7px 4px;border-bottom:1px solid var(--trait);font-weight:400}th{color:var(--gris)}td:last-child,th:last-child{text-align:right}
summary{cursor:pointer;min-height:32px}ol{padding-left:20px}
</style></head><body><main>
<div class="tete"><h1>Croquettes</h1><span id="heure" class="gris"></span></div>
<section id="alerte" role="alert" hidden><p></p><button id="acq">C'est réglé</button></section>
<section>
 <div class="gris">Mangé aujourd'hui</div>
 <div class="grand"><span id="mange">–</span> g</div>
 <div class="jauge"><i id="jauge"></i></div>
 <div class="petit gris" id="resume"></div>
 <div class="repas" id="repas"></div>
 <p id="gam"></p>
 <button class="plein" id="servir">Servir une portion</button>
 <p class="petit gris">La portion est prise sur la ration du jour.</p>
</section>
<section><h2>Mangé par jour, 14 derniers jours</h2><div id="graphe"></div>
 <details><summary>Voir les chiffres</summary><table id="tj"></table></details></section>
<section><h2>Journal</h2><table id="ev"></table></section>
<section><h2>Réglages</h2><form id="fr">
 <label class="coche"><input type="checkbox" name="actif"> Distribution automatique</label>
 <label>Ration par jour (g)<input name="objectif" type="number" min="5" max="150" step="0.5" required></label>
 <label>Heures des repas, séparées par des virgules<input name="repas" required placeholder="7:00, 12:00, 18:00, 23:00"></label>
 <p class="petit gris" id="parrepas"></p>
 <label>Ne pas resservir au-delà de (g dans la gamelle)<input name="plafond" type="number" min="10" max="200" required></label>
 <label>Sujet ntfy pour les alertes sur le téléphone (facultatif)<input name="ntfy" maxlength="64" pattern="[A-Za-z0-9_\-]*"></label>
 <button class="plein">Enregistrer</button></form></section>
<section><details id="mise"><summary><b>Mise en service</b></summary>
 <h2>Balance</h2>
 <ol><li>Posez la gamelle vide, puis faites la tare.</li><li>Ajoutez un poids connu dedans, puis étalonnez.</li></ol>
 <p>Mesure : <b id="brut"></b></p>
 <div class="ligne"><button id="tare">Tare</button></div>
 <label>Poids connu (g)<input id="pk" type="number" value="100" min="50" max="500"></label><button id="etal">Étalonner</button>
 <h2 style="margin-top:22px">Moteur</h2>
 <p class="petit gris">Réservoir vide, vérifiez que la vis pousse vers la goulotte. Une fois rempli, faites tourner jusqu'à l'arrivée des croquettes, puis videz la gamelle.</p>
 <div class="ligne"><button id="tour">Tourner 1 tour</button><label class="coche"><input type="checkbox" id="inv"> Inverser le sens</label></div>
 <h2 style="margin-top:22px">Wi-Fi</h2><form id="fw"><label>Réseau (2,4 GHz)<input name="ssid" maxlength="32" required></label>
 <label>Mot de passe<input name="mdp" type="password" maxlength="64"></label><button>Enregistrer et redémarrer</button></form>
</details></section>
<div id="msg" role="status" hidden></div>
</main><script>
const $=i=>document.getElementById(i),n=(x,d=1)=>Number(x).toLocaleString('fr-FR',{maximumFractionDigits:d}),
hm=m=>String(m/60|0).padStart(2,'0')+':'+String(m%60).padStart(2,'0');let e,rempli=false,tm;
function dire(t){$('msg').textContent=t;$('msg').hidden=false;clearTimeout(tm);tm=setTimeout(()=>$('msg').hidden=true,5000)}
async function post(u,d={},ok){try{const r=await fetch('/api/'+u,{method:'POST',headers:{'X-Croquettes':'1'},body:new URLSearchParams(d)}),j=await r.json();
 if(!r.ok)return dire(j.erreur||'Refusé');if(!j.redemarrage)voir(j);if(ok)dire(ok);return j}catch(_){dire('Le distributeur ne répond pas.')}}
function voir(x){e=x;$('heure').textContent=x.heure?hm(x.minute):'heure inconnue';
 $('alerte').hidden=!x.alerte;$('alerte').firstElementChild.textContent=x.alerte;
 $('mange').textContent=n(x.mange);$('jauge').style.width=Math.min(100,100*x.mange/x.objectif)+'%';
 $('resume').textContent=`${n(x.servi)} g servis sur ${n(x.objectif)} g`;
 $('repas').replaceChildren(...x.repas.map((m,i)=>{const s=document.createElement('span');s.textContent=hm(m)+(x.faits>>i&1?' ✓':'');return s}));
 $('gam').textContent=x.service?'Service en cours…':!x.etalonne?'Balance à étalonner (voir Mise en service).':
  ({balance:'La balance ne répond pas.',demarrage:'Pesée en cours…',repos:`Dans la gamelle : ${n(x.gamelle)} g`,visite:'Votre chat est à la gamelle.',absente:'Gamelle retirée.'})[x.etat]+(x.actif?'':' Distribution automatique arrêtée.');
 $('servir').disabled=x.service||!x.actif;$('brut').textContent=x.etalonne?n(x.brut)+' g':'non étalonnée';
 if(!rempli){rempli=true;const f=$('fr');f.actif.checked=x.actif;f.objectif.value=x.objectif;f.plafond.value=x.plafond;f.ntfy.value=x.ntfy;f.repas.value=x.repas.map(hm).join(', ');$('inv').checked=x.inverse;$('fw').ssid.value=x.ssid;if(!x.etalonne)$('mise').open=true;par()}}
function heures(){const l=$('fr').repas.value.split(/[,;]/).map(s=>s.trim()).filter(Boolean);
 const m=l.map(s=>{const k=s.match(/^(\d{1,2})[:h](\d{2})?$/);return k&&+k[1]<24&&+(k[2]||0)<60?k[1]*60+ +(k[2]||0):NaN});return m.length&&m.every(v=>v>=0)?m:null}
function par(){const h=heures(),o=+$('fr').objectif.value;$('parrepas').textContent=h?`Soit ${n(o/h.length,2)} g par repas.`:'Format attendu : 7:00, 12:00'}
$('fr').oninput=par;
$('fr').onsubmit=v=>{v.preventDefault();const h=heures(),f=$('fr');if(!h)return dire('Heures illisibles. Exemple : 7:00, 12:00');
 post('reglages',{actif:f.actif.checked?1:0,objectif:f.objectif.value,plafond:f.plafond.value,ntfy:f.ntfy.value,repas:h.join(',')},'Réglages enregistrés.')};
$('fw').onsubmit=v=>{v.preventDefault();post('wifi',{ssid:$('fw').ssid.value,mdp:$('fw').mdp.value},'Redémarrage. Reconnectez-vous à votre Wi-Fi.')};
$('servir').onclick=()=>post('servir',{g:e.objectif/e.repas.length},'Portion demandée.');
$('acq').onclick=()=>post('acquitter');$('tare').onclick=()=>post('tare',{},'Tare faite.');
$('etal').onclick=()=>post('etalonner',{g:$('pk').value},'Balance étalonnée.');
$('tour').onclick=()=>post('moteur',{tours:1});$('inv').onchange=()=>post('moteur',{inverse:$('inv').checked?1:0});
const noms={servi:'Servi',manuel:'Servi à la demande',mange:'Mangé',ajout:'Ajouté à la main',retiree:'Gamelle retirée',manque:'Repas manqué',pleine:'Gamelle pleine, repas suspendu',alerte:'Alerte',jeune:"Rien mangé depuis 24 h"};
function lignes(t,tete,l){t.replaceChildren(...[tete,...l].map((r,i)=>{const tr=document.createElement('tr');tr.append(...r.map(c=>{const d=document.createElement(i?'td':'th');d.textContent=c;return d}));return tr}))}
const csv=t=>t.trim().split('\n').filter(Boolean).map(l=>l.split(','));
async function histo(){try{const[a,b]=await Promise.all(['jours','evenements'].map(u=>fetch('/api/'+u).then(r=>r.text())));
 const j=csv(a).map(([d,s,m])=>({d:d.slice(6)+'/'+d.slice(4,6),s:+s,m:+m}));if(e&&e.date){const d=String(e.date);j.push({d:d.slice(6)+'/'+d.slice(4,6),s:e.servi,m:e.mange,auj:1})}
 dessin(j.slice(-14));lignes($('tj'),['Jour','Servi','Mangé'],j.slice(-14).reverse().map(x=>[x.d,n(x.s)+' g',n(x.m)+' g']));
 const l=csv(b).slice(-12).reverse();lignes($('ev'),['Quand','Quoi',''],l.map(([t,k,g])=>[new Date(t*1000).toLocaleString('fr-FR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}),noms[k]||k,+g?n(g)+' g':'']))
 }catch(_){}}
function dessin(j){const g=$('graphe'),W=g.clientWidth,H=190,B=22,G=28,T=18;if(!j.length){g.textContent='Pas encore de données.';return}
 const max=Math.max(e.objectif*1.1,...j.map(x=>x.m)),pas=max>120?40:20,ht=Math.ceil(max/pas)*pas,y=v=>T+(H-B-T)*(1-v/ht),c=(W-G)/j.length,L=Math.min(24,c-2);
 let s=`<svg viewBox="0 0 ${W} ${H}" height="${H}" role="img" aria-label="Grammes mangés par jour, chiffres dans le tableau">`;
 for(let v=0;v<=ht;v+=pas)s+=`<line x1="${G}" x2="${W}" y1="${y(v)}" y2="${y(v)}" stroke="var(--trait)"/><text x="0" y="${y(v)+4}">${v}</text>`;
 j.forEach((x,i)=>{const X=G+c*i+(c-L)/2,Y=y(x.m),h=y(0)-Y,r=Math.min(4,h);if(h>0)s+=`<path d="M${X} ${y(0)}V${Y+r}q0-${r} ${r}-${r}h${L-2*r}q${r} 0 ${r} ${r}V${y(0)}z" fill="var(--serie)"/>`;
  if((j.length-1-i)%Math.ceil(44/c)==0)s+=`<text x="${X+L/2}" y="${H-5}" text-anchor="middle">${x.auj?'auj.':x.d}</text>`;
  s+=`<rect data-i="${i}" x="${G+c*i}" y="0" width="${c}" height="${H-B}" fill="transparent"/>`});
 const o=y(e.objectif);s+=`<line x1="${G}" x2="${W}" y1="${o}" y2="${o}" stroke="var(--gris)" stroke-width="1.5" stroke-dasharray="6 4" pointer-events="none"/><text x="${W}" y="11" text-anchor="end">- - Ration ${n(e.objectif)} g</text></svg><div id="bulle" hidden></div>`;
 g.innerHTML=s;const b=$('bulle');g.querySelectorAll('rect').forEach(r=>{r.onpointerenter=()=>{const x=j[r.dataset.i];b.textContent=`${x.d} : ${n(x.m)} g mangés, ${n(x.s)} g servis`;b.hidden=false;
  b.style.left=Math.max(0,Math.min(W-b.offsetWidth,G+c*(+r.dataset.i+.5)-b.offsetWidth/2))+'px'};r.onpointerleave=()=>b.hidden=true})}
async function maj(){if(document.hidden)return;try{voir(await(await fetch('/api/etat')).json())}catch(_){$('heure').textContent='hors ligne'}}
maj().then(histo);setInterval(maj,3000);setInterval(histo,60000);onresize=histo;
</script></body></html>
)HTML";
