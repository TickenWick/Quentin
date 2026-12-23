#!/bin/sh
# Copie sur une cle USB les journaux internes (/log_emmc), l'habillage du GPS
# (/navi, sans cartes, licences ni favoris) et les images manquantes du theme.
# N'ecrit que sur la cle.
trap '' HUP
C=${C:-/dev/console}
A=${A:-40}
L=${L:-/log_emmc}
N=${N:-/navi}
P=${P:-/app/share}
J=${J:-/app/bin}
U=${U:-/dev/sd[a-z][0-9] /dev/sd[a-z]}
M=${M:-/dev/cle}
T=${T:-/dev/bilan.tmp}
MO=${MO:-20}
say() { echo "MND $*" > $C; }
end() { for k in 1 2 3; do say "$*"; sleep 1; done; exit; }
die() { cd /; rm -rf $T; sync; [ "$pt" = $M ] && umount $M 2> /dev/null; end "ERREUR $*"; }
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
somme() { s=$(md5sum); echo "${s%% *}"; }
pose() { # $1 = fichier fini, sur la cle : coupe en morceaux s'il est trop gros a envoyer
  t=$(wc -c < "$D/$1") || die "lecture de $1"
  if [ $((t)) -gt $((MO*1048576)) ]; then
    i=0; l=
    while [ $((i*MO*1048576)) -lt $((t)) ]; do
      m="$D/$1.p$((i+10))"
      dd if="$D/$1" of="$m" bs=1048576 skip=$((i*MO)) count=$MO 2> /dev/null || die "ecriture de $1 (cle pleine ?)"
      l="$l $1.p$((i+10))"; i=$((i+1))
    done
    [ "$(cd "$D" && cat $l | somme)" = "$(somme < "$D/$1")" ] || die "$1 mal coupe"
    rm -f "$D/$1"
  fi
  say "copie : $1, $((t/1024)) Ko"
}
z() { # $1 = archive, $2 = dossier de depart, suite = fichiers ou dossiers
  a=$1; d=$2; shift 2
  tar -cf - -C "$d" "$@" 2> /dev/null | gzip -1 > "$D/$a" || die "ecriture de $a (cle pleine ?)"
  nf=$(cd "$d" && find "$@" ! -type d | wc -l)
  na=$(gzip -dc "$D/$a" 2> /dev/null | tar -tf - 2> /dev/null | grep -vc '/$')
  [ $((nf)) = $((na)) ] || die "$a incomplete : $((na)) fichiers sur $((nf)) (cle pleine ?)"
  pose "$a"
}
pt=
sleep $A
command -v tar > /dev/null && command -v gzip > /dev/null || die "tar ou gzip absent"
say "PRET"
n=0
until trouve $n; do
  sleep 1; n=$((n+1))
  [ $n -lt 300 ] || die "aucune cle USB lisible (il faut du FAT32)"
done
say "cle trouvee"
D="$pt/medianav-bilan"
mkdir -p "$D" 2> /dev/null || { mount -o remount,rw "$pt" 2> /dev/null; mkdir -p "$D"; } || die "cle protegee en ecriture"
rm -f "$D"/*
{ date; cat /proc/uptime; df; for d in $L $N; do find $d -type f -exec ls -l {} +; done; } > "$D/0-liste.txt" 2> /dev/null
[ -s "$D/0-liste.txt" ] || die "ecriture de la liste"
# journaux : copies d'abord en memoire, par 4, car le dernier grossit encore
rm -rf $T; mkdir -p $T
g=1; k=0
for f in $L/*.dlt; do
  [ -f "$f" ] || continue
  cp -p "$f" $T/ || die "copie de $f"
  k=$((k+1))
  if [ $k = 4 ]; then z 1-journaux-$g.tar.gz $T .; rm -f $T/*; k=0; g=$((g+1)); fi
done
[ $k = 0 ] || z 1-journaux-$g.tar.gz $T .
rm -rf $T
[ -d $J/com.lge.bavn.appprojection ] && z 2-carplay.tar.gz $J com.lge.bavn.appprojection
if cd $N; then
  find . -type f | grep -viE '/(content|license|licence|save|userdata)/|[.](fbl|fpa|fda|fsp|ftr|hnr|poi|ph|spc|tmc|dem|3dc|3dl|lyc)$|[[:space:]]' > $T.nav
  set -- $(cat $T.nav); rm -f $T.nav
  [ $# = 0 ] || z 3-gps.tar.gz $N "$@"
else
  say "copie : dossier du GPS absent"
fi
cd /
[ -d $P/popupmanager/res/images/MI ] && z 4-messages.tar.gz $P popupmanager/res/images/MI
[ -d $P/com.lge.bavn.appcompassecoscore/img/MI ] && z 5-eco.tar.gz $P com.lge.bavn.appcompassecoscore/img/MI
sync
umount "$pt" 2> /dev/null
end "FINI"
