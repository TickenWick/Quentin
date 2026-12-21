#!/bin/sh
# Enregistre ce que fait l'autoradio pendant une coupure CarPlay.
# Lecture seule : tout sort sur la console serie, rien n'est ecrit sur l'eMMC.
trap '' HUP
C=${C:-/dev/console}
A=${A:-40}
R=${R:-/etc/version}
SVC=${SVC:-/lib/systemd/system}
say() { echo "MND $*" > $C; }
show() { say "--- $1"; head -c 6000 "$1" > $C 2> /dev/null; echo > $C; }
state() {
  for u in /sys/bus/usb/devices/*/idVendor; do
    [ -r "$u" ] || continue
    d=${u%/*}; read -r v < "$u"; read -r p < "$d/idProduct"
    echo "usb ${d##*/} $v:$p"
  done
  for q in /proc/[0-9]*; do
    n=; read -r n 2> /dev/null < "$q/comm"
    case "$n" in *[Pp]roj*|*[Cc]ar[Pp]lay*|*iap*|*iAP*|*IAP*|*mdns*|*airplay*|*AirPlay*) echo "proc ${q##*/} $n";; esac
  done
}
sleep $A
say "PARTIE1"
say "--- versions"
for f in /etc/version /etc/version.txt /app/version.txt; do [ -r $f ] && head -c 500 $f > $C; done
say "--- fichiers ajoutes apres la fabrication du systeme"
for d in / /app; do
  find $d -xdev -type f -newer $R 2> /dev/null | head -n 150 | while read -r f; do ls -l "$f" > $C; done
done
for f in $SVC/projection.service $SVC/main_session.service; do
  [ -r $f ] || continue
  show $f
  for w in $(grep '^Exec' $f | tr '=' ' '); do
    case $w in /*) [ -f $w ] && [ "$(head -c 2 $w)" = '#!' ] && show $w;; esac
  done
done
say "--- processus"
ps > $C 2>&1
say "--- memoire"
head -n 5 /proc/meminfo > $C
say "PRET"
if command -v journalctl > /dev/null 2>&1; then
  journalctl -f -n 200 -o short-monotonic > $C 2>&1 &
else
  say "journalctl absent"
fi
old=
while :; do
  new=$(state)
  if [ "$new" != "$old" ]; then
    read -r up x < /proc/uptime
    say "ETAT a $up s"
    echo "$new" > $C
    old=$new
  fi
  sleep 1
done
