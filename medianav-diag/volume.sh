#!/bin/sh
# Cherche ou l'autoradio enregistre son volume. N'ecrit rien sur l'eMMC :
# les copies de comparaison sont dans /dev (RAM), tout sort sur la console serie.
trap '' HUP
C=${C:-/dev/console}
A=${A:-40}
O=${O:-/dev/vol.old}
if [ -z "$D" ]; then
  D=/rw_data
  while read -r a b c; do
    if [ "$a" = /dev/mmcblk0p8 ] || [ "$a" = /dev/mmcblk0p9 ] || [ "$a" = /dev/mmcblk0p10 ]; then D="$D $b"; fi
  done < /proc/mounts
fi
B=${B:-/app /etc /usr/bin /usr/lib/systemd /lib/systemd/system}
NL='
'
say() { echo "MND $*" > $C; }
texte() { tr -c '[:print:]' "[$NL*]" < "$1" | grep -iE "$2" | cut -c1-160 | sort -u | head -n "$3" > $C; }
sleep $A
say "PARTIE1"
say "dossiers surveilles : $D"
df > $C 2>&1
mkdir -p $O
# deux reperes d'ecart : les dates sont a la seconde pres
touch /dev/vol.t0
for d in $D; do
  find $d -xdev -type f -size -1024k 2> /dev/null | while read -r f; do
    mkdir -p "$O${f%/*}"; cp "$f" "$O$f" 2> /dev/null
  done
done
say "--- reglages qui parlent de volume"
find $B $D -xdev -type f -size -200k 2> /dev/null | grep -E '[.](conf|cfg|xml|json|ini|txt|service|sh|qml)$' |
  while read -r f; do grep -qi 'volume' "$f" 2> /dev/null && echo "$f"; done > /dev/vol.lst
head -n 80 /dev/vol.lst > $C
grep -E '[.](conf|cfg|xml|json|ini|txt)$' /dev/vol.lst | head -n 25 | while read -r f; do
  say "--- $f"; grep -inE 'volume' "$f" | cut -c1-200 | head -n 25 > $C
done
for f in /app/bin/evotech.conf /app/bin/playerengine_global.conf; do
  [ -r $f ] && { say "--- $f"; head -c 2000 $f > $C; echo > $C; }
done
for f in /app/bin/libvehiclemanager-patch.so /app/bin/com.lge.bavn.settings/libSettings-patch.so /app/bin/vehiclemanager $(find /app/bin /usr/bin -name 'AudioManager' -type f 2> /dev/null); do
  [ -r $f ] && { say "--- textes de $f"; texte $f 'volume|evotech' 60; }
done
if command -v dbus-send > /dev/null 2>&1; then
  say "--- dbus"
  dbus-send --system --print-reply --reply-timeout=3000 --dest=org.freedesktop.DBus / org.freedesktop.DBus.ListNames 2>&1 | grep -E 'com|org' > $C
fi
if command -v dbus-monitor > /dev/null 2>&1; then
  dbus-monitor --system 2> /dev/null | grep -i -A 5 'volume' > $C &
else
  say "dbus-monitor absent"
fi
touch /dev/vol.t1; sleep 2
say "PRET"
while :; do
  touch /dev/vol.t2
  for d in $D; do find $d -xdev -type f -newer /dev/vol.t0 2> /dev/null; done | while read -r f; do
    if [ -f "$O$f" ]; then
      r=$(cmp -l "$O$f" "$f" 2>&1 | head -n 24)
      [ -n "$r" ] || continue
      say "CHANGE $f"
      echo "$r" > $C
    else
      say "NOUVEAU $f"
    fi
    if [ "$(wc -c < "$f")" -lt 1048576 ]; then mkdir -p "$O${f%/*}"; cp "$f" "$O$f"; fi
  done
  mv /dev/vol.t1 /dev/vol.t0
  mv /dev/vol.t2 /dev/vol.t1
  sleep 2
done
