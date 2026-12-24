// Page web servie par chaque bol. Elle affiche aussi l'autre bol.
#pragma once
#include <pgmspace.h>
static const char PAGE[] PROGMEM = R"HTML(<!DOCTYPE html>
<html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="apple-mobile-web-app-capable" content="yes"><title>Bols du chat</title>
<style>
:root{color-scheme:light dark;--fond:#f8f3f4;--carte:#fff;--texte:#191919;--gris:#666;--trait:#e8e0e2;--accent:#a03c5e;--sur:#fff;--serie:#257de0}
@media(prefers-color-scheme:dark){:root{--fond:#141112;--carte:#191919;--texte:#efefef;--gris:#9c9c9c;--trait:#383336;--accent:#f2a7bd;--sur:#3a1220;--serie:#338ced}}
*{box-sizing:border-box}body{margin:0;background:var(--fond);color:var(--texte);font:16px/1.45 system-ui,sans-serif}
main{max-width:640px;margin:auto;padding:20px 16px 48px;display:grid;gap:16px}h1{font-size:1.3rem;margin:0}h2{font-size:1.05rem;margin:0 0 6px}
section{background:var(--carte);border-radius:14px;padding:18px;min-width:0}.gris{color:var(--gris)}.petit{font-size:.875rem}p{margin:6px 0}
.grand{font-size:2.8rem;font-weight:650;line-height:1.15;font-variant-numeric:tabular-nums}
.jauge{height:10px;border-radius:5px;background:var(--trait);overflow:hidden;margin:10px 0}.jauge i{display:block;height:100%;background:var(--serie)}
button{font:inherit;font-weight:600;min-height:44px;padding:8px 16px;border-radius:10px;border:1px solid var(--accent);background:none;color:var(--accent);cursor:pointer}button.plein{background:var(--accent);color:var(--sur)}
:focus-visible{outline:3px solid var(--serie);outline-offset:2px}label{display:block;margin:12px 0}
input,select{font:inherit;width:100%;min-height:44px;padding:8px 10px;border:1px solid var(--gris);border-radius:8px;background:var(--carte);color:var(--texte);margin-top:4px}
.g{position:relative;margin-top:14px}svg{display:block;width:100%}svg text{fill:var(--gris);font-size:12px}
.b{position:absolute;top:0;pointer-events:none;background:var(--texte);color:var(--fond);border-radius:8px;padding:6px 10px;font-size:.875rem;white-space:nowrap}[hidden]{display:none!important}
table{width:100%;border-collapse:collapse;font-variant-numeric:tabular-nums}td,th{text-align:left;padding:7px 4px;border-bottom:1px solid var(--trait);font-weight:400}th{color:var(--gris)}td:last-child,th:last-child{text-align:right;white-space:nowrap}
summary{cursor:pointer;min-height:32px}#msg{position:sticky;bottom:12px;background:var(--texte);color:var(--fond);border-radius:10px;padding:12px 16px}
</style></head><body><main><h1>Bols du chat</h1><div id="bols" style="display:grid;gap:16px"></div>
<section><h2>Journal</h2><table id="ev"></table></section>
<section><details id="reg"><summary><b>Réglages de ce bol</b></summary><form id="fr">
<label>Ce bol contient<select name="type"><option value="croquettes">Croquettes</option><option value="eau">Eau</option></select></label>
<label>Ration de croquettes par jour (g)<input name="objectif" type="number" min="5" max="150" step="0.5" required></label>
<label>Alerte quand il reste moins de (ml d'eau)<input name="seuilBas" type="number" min="0" max="300" required></label>
<label>Rappel pour changer l'eau<select name="rappel"><option value="-1">Jamais</option></select></label>
<label>Sujet ntfy pour les alertes (facultatif)<input name="ntfy" maxlength="64" pattern="[A-Za-z0-9_\-]*"></label>
<label>Adresse de l'autre bol (vide : automatique)<input name="autre" maxlength="64" placeholder="192.168.1.20"></label>
<button class="plein">Enregistrer</button></form></details></section>
<section><details id="mise"><summary><b>Mise en service de ce bol</b></summary>
<p>1. Posez le bol vide et faites la tare.</p><button id="tare">Tare</button>
<p style="margin-top:16px">2. Ajoutez un poids connu dans le bol, puis étalonnez. Mesure : <b id="brut"></b></p>
<label>Poids connu (g)<input id="pk" type="number" value="200" min="50" max="1000"></label><button id="etal">Étalonner</button>
<form id="fw"><label>Wi-Fi (2,4 GHz)<input name="ssid" maxlength="32" required></label><label>Mot de passe<input name="mdp" type="password" maxlength="64"></label><button>Enregistrer et redémarrer</button></form></details></section>
<div id="msg" role="status" hidden></div></main><script>
const $=i=>document.getElementById(i),n=(x,d=0)=>Number(x).toLocaleString('fr-FR',{maximumFractionDigits:d});let moi,reg,lui,tm;const cartes={},jours={};
const eau=x=>x.type=='eau',u=x=>eau(x)?'ml':'g',q=(x,v)=>n(v,eau(x)?0:1)+' '+u(x);
function dire(t){$('msg').textContent=t;$('msg').hidden=false;clearTimeout(tm);tm=setTimeout(()=>$('msg').hidden=true,5000)}
const lire=(b,p)=>fetch(b+'/api/'+p,{signal:AbortSignal.timeout(4000)});
async function post(p,d={},ok){try{const r=await fetch('/api/'+p,{method:'POST',headers:{'X-Bol':'1'},body:new URLSearchParams(d)}),j=await r.json();if(!r.ok)return dire(j.erreur||'Refusé');dire(j.redemarrage?'Redémarrage en cours.':ok);if(!j.redemarrage){moi=j;voir('moi',j)}}catch(_){dire('Le bol ne répond pas.')}}
function voir(k,x){let c=cartes[k];if(!c){c=cartes[k]=document.createElement('section');c.innerHTML='<h2></h2><div class="gris"></div><div class="grand"></div><div class="jauge"><i></i></div><p class="a"></p><p class="c" hidden></p><button class="k" hidden>J\'ai changé l\'eau</button><p class="gris petit d"></p><div class="g"></div><details><summary>Voir les chiffres</summary><table></table></details>';$('bols').append(c);c.querySelector('.k').onclick=()=>post('change',{},'Changement noté.')}
 const f=s=>c.querySelector(s);f('h2').textContent=eau(x)?'Eau':'Croquettes';f('.gris').textContent=eau(x)?"Bu aujourd'hui":"Mangé aujourd'hui";f('.grand').textContent=q(x,x.pris);
 f('.jauge').hidden=eau(x);f('.jauge i').style.width=Math.min(100,100*x.pris/x.objectif)+'%';
 const s={balance:'La balance ne répond pas.',demarrage:'Pesée en cours…',visite:'Votre chat est au bol.',absent:'Bol retiré.',repos:'Dans le bol : '+q(x,x.contenu)}[x.etat];
 const rest=x.objectif-x.ajoute;f('.a').textContent=!x.etalonne?'Balance à étalonner (voir Mise en service).':s+(eau(x)?'':rest>=.5?`. Encore ${q(x,rest)} à donner aujourd'hui.`:rest>-3?'. Ration du jour donnée.':`. Ration dépassée de ${q(x,-rest)}.`);
 f('.c').hidden=!eau(x);f('.k').hidden=!eau(x)||x.changee||k!='moi';if(eau(x)){const h=x.changeLe&&new Date(x.changeLe*1000);f('.c').innerHTML='<b></b>';f('b').textContent=x.changee?"✓ Eau changée aujourd'hui à "+h.toLocaleTimeString('fr-FR',{hour:'2-digit',minute:'2-digit'}):"Eau à changer aujourd'hui"+(h?' (dernière fois : '+h.toLocaleDateString('fr-FR',{weekday:'long',day:'numeric',month:'long'})+')':'')}
 f('.d').textContent=x.dernierPris?'Dernier passage : '+new Date(x.dernierPris*1000).toLocaleString('fr-FR',{weekday:'short',hour:'2-digit',minute:'2-digit'}):'';
 if(k=='moi')$('brut').textContent=x.etalonne?n(x.brut,1)+' g':'non étalonnée'}
const csv=t=>t.trim().split('\n').filter(Boolean).map(l=>l.split(','));
function table(t,l){t.replaceChildren(...l.map((r,i)=>{const tr=document.createElement('tr');tr.append(...r.map(c=>{const d=document.createElement(i?'td':'th');d.textContent=c;return d}));return tr}))}
const jm=d=>String(d).slice(6)+'/'+String(d).slice(4,6);
function graphe(k,x,t){const j=csv(t).map(([d,a,p])=>({d:jm(d),a:+a,p:+p}));if(x.date)j.push({d:jm(x.date),a:x.ajoute,p:x.pris,auj:1});const l=j.slice(-14),c=cartes[k],g=c.querySelector('.g');
 table(c.querySelector('table'),[['Jour','Donné',eau(x)?'Bu':'Mangé'],...l.slice().reverse().map(y=>[y.d,q(x,y.a),q(x,y.p)])]);if(!l.length)return;
 const W=g.clientWidth,H=170,B=22,G=32,T=18,o=eau(x)?0:x.objectif,mx=Math.max(o*1.1,20,...l.map(y=>y.p)),pas=[10,20,50,100,200].find(p=>mx/p<=4)||400,ht=Math.ceil(mx/pas)*pas,y=v=>T+(H-B-T)*(1-v/ht),w=(W-G)/l.length,L=Math.min(24,w-2);
 let s=`<svg viewBox="0 0 ${W} ${H}" height="${H}" role="img" aria-label="Quantité par jour, chiffres dans le tableau">`;
 for(let v=0;v<=ht;v+=pas)s+=`<line x1="${G}" x2="${W}" y1="${y(v)}" y2="${y(v)}" stroke="var(--trait)"/><text x="0" y="${y(v)+4}">${v}</text>`;
 l.forEach((z,i)=>{const X=G+w*i+(w-L)/2,Y=y(z.p),h=y(0)-Y,r=Math.min(4,h);if(h>0)s+=`<path d="M${X} ${y(0)}V${Y+r}q0-${r} ${r}-${r}h${L-2*r}q${r} 0 ${r} ${r}V${y(0)}z" fill="var(--serie)"/>`;
  if((l.length-1-i)%Math.ceil(44/w)==0)s+=`<text x="${X+L/2}" y="${H-5}" text-anchor="middle">${z.auj?'auj.':z.d}</text>`;s+=`<rect data-i="${i}" x="${G+w*i}" y="0" width="${w}" height="${H-B}" fill="transparent"/>`});
 if(o)s+=`<line x1="${G}" x2="${W}" y1="${y(o)}" y2="${y(o)}" stroke="var(--gris)" stroke-width="1.5" stroke-dasharray="6 4" pointer-events="none"/><text x="${W}" y="11" text-anchor="end">- - Ration ${n(o,1)} g</text>`;
 g.innerHTML=s+'</svg><div class="b" hidden></div>';const b=g.querySelector('.b');g.querySelectorAll('rect').forEach(r=>{r.onpointerenter=()=>{const z=l[r.dataset.i];b.textContent=`${z.d} : ${q(x,z.p)} ${eau(x)?'bus':'mangés'}, ${q(x,z.a)} donnés`;b.hidden=false;b.style.left=Math.max(0,Math.min(W-b.offsetWidth,G+w*(+r.dataset.i+.5)-b.offsetWidth/2))+'px'};r.onpointerleave=()=>b.hidden=true})}
const mots=x=>({pris:eau(x)?'Bu':'Mangé',ajout:eau(x)?'Eau ajoutée':'Croquettes ajoutées',vide:eau(x)?'Eau vidée':'Croquettes retirées',change:'Eau changée',retire:eau(x)?"Bol d'eau retiré":'Bol de croquettes retiré'});
async function etats(){if(document.hidden)return;try{moi=await(await lire('','etat')).json();voir('moi',moi)}catch(_){dire('Ce bol ne répond pas.');return}
 if(!lui){const a=reg&&reg.autre||(eau(moi)?'croquettes.local':'eau.local');lui='http://'+a}
 try{const x=await(await lire(lui,'etat')).json();if(x.type!=moi.type||reg.autre){voir('lui',x);cartes.lui.x=x}}catch(_){}}
async function histo(){const l=[];for(const[k,b,x]of[['moi','',moi],['lui',lui,cartes.lui&&cartes.lui.x]]){if(!x||b==null)continue;try{const[a,e]=await Promise.all(['jours','evenements'].map(p=>lire(b,p).then(r=>r.text())));graphe(k,x,a);
  csv(e).slice(-15).forEach(([t,y,g])=>l.push([+t,mots(x)[y]||y,+g?q(x,g):'']))}catch(_){}}
 l.sort((a,b)=>b[0]-a[0]);table($('ev'),[['Quand','Quoi',''],...l.slice(0,15).map(([t,a,b])=>[new Date(t*1000).toLocaleString('fr-FR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'}),a,b])])}
$('fr').onsubmit=v=>{v.preventDefault();reg.autre=$('fr').autre.value.trim();lui=null;post('reglages',Object.fromEntries(new FormData($('fr'))),'Réglages enregistrés.')};
$('fw').onsubmit=v=>{v.preventDefault();post('wifi',Object.fromEntries(new FormData($('fw'))))};
$('tare').onclick=()=>post('tare',{},'Tare faite.');$('etal').onclick=()=>post('etalonner',{g:$('pk').value},'Balance étalonnée.');
(async()=>{try{reg=await(await lire('','reglages')).json()}catch(_){reg={}}await etats();if(moi){const f=$('fr');f.type.value=moi.type;f.objectif.value=moi.objectif;f.seuilBas.value=reg.seuilBas;for(let h=0;h<24;h++)f.rappel.add(new Option(h+' h',h));f.rappel.value=reg.rappel??18;f.ntfy.value=reg.ntfy||'';f.autre.value=reg.autre||'';$('fw').ssid.value=reg.ssid||'';if(!moi.etalonne)$('mise').open=true}
 await histo();setInterval(etats,4000);setInterval(histo,60000);onresize=histo})();
</script></body></html>
)HTML";
