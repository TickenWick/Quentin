#!/bin/sh
# Copie p6 vers p7 et p2 vers p3 pendant que p2 fonctionne normalement.
# Lance par MediaNav-Diag.ps1 -Reparer, apres accord de l'utilisateur.
trap '' HUP
C=${C:-/dev/console}
E=${E:-300}
A=${A:-45}
T=${T:-/dev/cop}
PAIRS=${PAIRS:-/dev/mmcblk0p6:/dev/mmcblk0p7 /dev/mmcblk0p2:/dev/mmcblk0p3}
say() { echo "MND $*" > $C; }
end() { for k in 1 2 3; do say "$*"; sleep 1; done; exit; }
die() { end "ERREUR $*"; }
sum() { dd if=$1 bs=1048576 2> /dev/null | md5sum; }
isroot() { read -r cl < /proc/cmdline; case " $cl " in *" root=$1 "*) return 0;; esac; return 1; }
# $1 = partition, $2 = dst : refus si montee ; sinon refus si montee en ecriture
check() {
  mo=
  isroot $1 && [ "$2" = dst ] && die "$1 est la racine active"
  while read -r m1 m2 m3 m4 m5; do
    if [ $m1 = $1 ]; then
      [ "$2" = dst ] && die "$1 est montee sur $m2"
      mo=$m4
    fi
    isroot $1 && [ $m2 = / ] && mo=$m4
  done < /proc/mounts
  case ",$mo," in *,rw,*) die "$1 est montee en ecriture";; esac
}
count() {
  NF=0; TH=
  if isroot $1; then NF=$(find / -xdev -type f | wc -l); NF=$((NF)); return; fi
  [ -d $T.m ] || mkdir $T.m || die "mkdir"
  mount -t ext4 -o ro,noload $1 $T.m 2> /dev/null || return
  NF=$(find $T.m -xdev -type f | wc -l); NF=$((NF))
  [ -f $T.m/.mnd-theme ] && TH=1
  umount $T.m || die "$1 reste montee"
}
sleep $A
[ -r /proc/mounts ] || die "/proc absent"
todo=
for x in $PAIRS; do
  s=${x%%:*}; d=${x##*:}
  [ -b $s ] && [ -b $d ] || die "$s ou $d absente"
  read -r a < /sys/class/block/${s##*/}/size
  read -r b < /sys/class/block/${d##*/}/size
  [ $a = $b ] && [ $((a%2048)) = 0 ] || die "tailles differentes : $s $d"
  check $s src; check $d dst
  count $s; ns=$NF; count $d; nd=$NF
  say "$s : $ns fichiers, $d : $nd fichiers"
  [ $ns -ge 50 ] || die "$s ne semble pas complete"
  # .mnd-theme : la copie contient notre theme, elle differe donc normalement
  if [ $nd -ge $ns ] && [ -z "$TH" ]; then
    [ "$(sum $s)" = "$(sum $d)" ] || die "$d semble complete mais differe de $s"
  else
    todo="$todo $x"
  fi
done
[ -n "$todo" ] || end "INUTILE tout est deja copie"
say "test de stabilite, sans ecriture"
t=0
read -r u r < /proc/uptime; t0=${u%.*}
while [ $t -lt $E ]; do
  for x in $PAIRS; do dd if=${x%%:*} of=/dev/null bs=1048576 count=100 2> /dev/null || die "lecture impossible"; done
  read -r u r < /proc/uptime; t=$((${u%.*}-t0))
  say "stable depuis $t s sur $E"
  sleep 3
done
for x in $todo; do
  s=${x%%:*}; d=${x##*:}
  check $s src; check $d dst
  say "lecture de $s"
  dd if=$s of=/dev/null bs=1048576 2> /dev/null || die "$s illisible"
  h=$(sum $s)
  read -r a < /sys/class/block/${s##*/}/size
  n=$((a/2048)); i=0
  while [ $i -lt $n ]; do
    c=20; [ $((n-i)) -lt 20 ] && c=$((n-i))
    dd if=$s of=$d bs=1048576 skip=$i seek=$i count=$c conv=notrunc 2> /dev/null || die "ecriture sur $d a $i Mio"
    sync
    i=$((i+c)); say "copie vers $d : $i / $n Mio"
  done
  echo 3 > /proc/sys/vm/drop_caches
  say "verification de $d"
  [ "$(sum $d)" = "$h" ] || die "$d differe de $s"
  say "$d verifiee"
done
end "REUSSI"
