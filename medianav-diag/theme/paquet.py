"""Assemble theme.tar.gz : python3 paquet.py ORIGINAUX NOUVEAUX LISTE SORTIE

ORIGINAUX et NOUVEAUX : dossiers com.lge.bavn.* et Keyboard. LISTE : 0-liste.txt.
Les images de popupmanager identiques (nom et taille) a une image connue sont ajoutees ;
theme.sh controle ensuite leur md5 sur l'appareil avant toute ecriture.
"""
import collections, gzip, hashlib, io, os, re, sys, tarfile

src, new, liste, out = sys.argv[1:5]
POP = '/app/share/popupmanager/res/images/MI/'
md5 = lambda b: hashlib.md5(b).hexdigest()
read = lambda p: open(p, 'rb').read()
sizes, known, files = {}, collections.defaultdict(dict), {}
for l in open(liste, errors='replace'):
    m = re.match(r'\S+\s+\d+ \S+\s+\S+\s+(\d+)\s+\S+\s+\S+\s+\S+\s+(/.*\.png)$', l)
    if m:
        sizes[m[2]] = int(m[1])
for r, _, fs in os.walk(new):
    for f in fs:
        rel = os.path.relpath(os.path.join(r, f), new)
        dst = ('usr/lib/qt5/qml/' if rel.startswith('Keyboard/') else 'app/share/') + rel
        a, b = read(os.path.join(src, rel)), read(os.path.join(r, f))
        assert sizes['/' + dst] == len(a), dst
        files[dst] = (a, b)
        known[f, len(a)].setdefault(md5(a), (a, b))
n = 0
for p, s in sizes.items():
    k = known.get((os.path.basename(p), s), {})
    if p.startswith(POP) and len(k) == 1:
        files[p[1:]] = next(iter(k.values())); n += 1
sums = lambda i: ''.join(f'{md5(v[i])}  {k}\n' for k, v in sorted(files.items())).encode()
def tar(t, items):
    for k, b in items:
        i = tarfile.TarInfo(k); i.size = len(b); i.mode = 0o644
        t.addfile(i, io.BytesIO(b))
# un tar par partition : certains tar ne savent pas extraire un seul dossier
def sub(top):
    o = io.BytesIO()
    with tarfile.open(fileobj=o, mode='w', format=tarfile.GNU_FORMAT) as t:
        tar(t, [(k, v[1]) for k, v in sorted(files.items()) if k.startswith(top + '/')])
    return o.getvalue()
with open(out, 'wb') as raw, gzip.GzipFile('', 'wb', 9, raw, 0) as gz, tarfile.open(fileobj=gz, mode='w', format=tarfile.GNU_FORMAT) as t:
    tar(t, [('avant.md5', sums(0)), ('apres.md5', sums(1)), ('usr.tar', sub('usr')), ('app.tar', sub('app'))])
print(len(files), 'images, dont', n, 'pour les messages')
