#!/bin/sh
# Copie les fichiers de l'interface sur une cle USB. N'ecrit que sur la cle.
trap '' HUP
C=${C:-/dev/console}
A=${A:-40}
P=${P:-/app/share}
K=${K:-/usr/lib/qt5/qml}
J=${J:-/app/bin}
U=${U:-/dev/sd[a-z][0-9] /dev/sd[a-z]}
M=/dev/cle
T=${T:-/dev/interface.tmp}
say() { echo "MND $*" > $C; }
end() { for k in 1 2 3; do say "$*"; sleep 1; done; exit; }
die() { end "ERREUR $*"; }
trouve() {
  for q in $U; do
    [ -b "$q" ] || continue
    pt=$(while read -r a b c; do [ "$a" = "$q" ] && { echo "$b"; break; }; done < /proc/mounts)
    [ -n "$pt" ] && return 0
    if [ $1 -gt 10 ]; then
      mkdir -p $M
      for t in vfat exfat ext4; do mount -t $t "$q" $M 2> /dev/null && { pt=$M; return 0; }; done
    fi
  done
  return 1
}
sleep $A
[ -d $P ] || die "$P absent"
command -v tar > /dev/null && command -v gzip > /dev/null || die "tar ou gzip absent"
say "PRET"
n=0; pt=
until trouve $n; do
  sleep 1; n=$((n+1))
  [ $n -lt 300 ] || die "aucune cle USB lisible (il faut du FAT32)"
done
say "cle trouvee : $pt"
D="$pt/medianav-interface"
mkdir -p "$D" 2> /dev/null || { mount -o remount,rw "$pt" 2> /dev/null; mkdir -p "$D"; } || die "cle protegee en ecriture"
z() { # $1 = archive, $2 = dossier de depart, $3 = dossier a copier
  nf=$(find "$2/$3" -type f | wc -l)
  tar -cf - -C "$2" "$3" 2> /dev/null | gzip -1 > "$D/$1.tmp" || die "ecriture de $1 (cle pleine ?)"
  na=$(gzip -dc "$D/$1.tmp" 2> /dev/null | tar -tf - 2> /dev/null | grep -vc '/$')
  [ $((nf)) = $((na)) ] || die "$1 incomplete : $((na)) fichiers sur $((nf)) (cle pleine ?)"
  mv "$D/$1.tmp" "$D/$1" || die "ecriture de $1"
  say "copie : $1, $((na)) fichiers, $(wc -c < "$D/$1") octets"
}
cd / || die "racine"
find $P $K $J -type f -exec ls -l {} + > "$D/0-liste.txt" 2> /dev/null || die "ecriture de la liste"
rm -rf $T; mkdir -p $T/textes
find $P $K $J -type f -size -500k | grep -E '[.](qml|js|json|conf|qmldir)$|/qmldir$' | while read -r f; do
  mkdir -p "$T/textes${f%/*}"; cp "$f" "$T/textes$f"
done
z 1-textes.tar.gz $T textes
rm -rf $T
for d in $P/* $K/*; do
  [ -d "$d" ] || continue
  l=$(find "$d" -type f | grep -iE '[.](png|jpg|jpeg|svg|gif|bmp)$' | head -n 1)
  [ -n "$l" ] || continue
  z "images-${d##*/}.tar.gz" "${d%/*}" "${d##*/}"
done
cd "$D" && md5sum *.gz > md5.txt
cd /; sync
umount "$pt" 2> /dev/null
end "FINI"
