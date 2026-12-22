#!/bin/sh
# Rejoue le reglage installe sur p3 et enregistre toute la messagerie interne.
# N'installe rien ; les enregistrements restent en RAM (/dev).
trap '' HUP
C=${C:-/dev/console}
A=${A:-3}
P=${P:-/dev/mmcblk0p3}
B=${B:-/dev/cv}
SV=${SV:-com.lge.SettingService}
say() { echo "MND $*" > $C; }
die() { for k in 1 2 3; do say "ERREUR $*"; sleep 1; done; exit; }
bus() { d=$1; o=$2; m=$3; shift 3; dbus-send --system --print-reply --reply-timeout=3000 --dest=$d $o $m "$@" 2>&1; }
heure() { read -r up x < /proc/uptime; echo "$up"; }
sleep $A
mkdir -p $B/m
mount -t ext4 -o ro,noload $P $B/m || die "p3 illisible"
ls -l $B/m/etc/volume-demarrage.sh $B/m/etc/systemd/system/volume-demarrage.service $B/m/etc/systemd/system/multi-user.target.wants/ > $B/liste 2>&1
cp $B/m/etc/volume-demarrage.sh $B/vd.sh 2> /dev/null
umount $B/m
[ -s $B/vd.sh ] || die "le reglage du volume n'est pas installe : relance Installer-Volume4.bat"
k=0
until bus org.freedesktop.DBus / org.freedesktop.DBus.ListNames | grep -q '^method return'; do
  sleep 1; k=$((k+1)); [ $k -lt 90 ] || die "messagerie interne muette"
done
dbus-monitor --system > $B/bus 2> /dev/null &
pm=$!
say "debut du reglage a $(heure) s"
F=$B/log sh -x $B/vd.sh > $B/trace 2>&1
say "fin du reglage a $(heure) s, code $?"
say "--- fichiers installes"; cat $B/liste > $C
say "--- deroulement"; head -c 9000 $B/trace > $C
say "--- commandes vues"; head -c 3000 $B/log > $C
say "--- programmes"
for n in $(bus org.freedesktop.DBus / org.freedesktop.DBus.ListNames | sed -n 's/.*string "\(.*\)"/\1/p'); do
  p=$(bus org.freedesktop.DBus / org.freedesktop.DBus.GetConnectionUnixProcessID string:$n | sed -n 's/.*uint32 //p')
  w=$(bus org.freedesktop.DBus / org.freedesktop.DBus.GetNameOwner string:$n | sed -n 's/.*string "\(.*\)"/\1/p')
  read -r c < /proc/$p/comm
  echo "$n $w $p $c"
done > $B/noms 2> /dev/null
cat $B/noms > $C
say "--- interfaces"
for o in $(grep -E "destination=$SV|sender=$SV" $B/bus | sed -n 's/.* path=\([^;]*\);.*/\1/p' | sort -u) / /com/lge/SettingService /com/lge/settingservice; do
  say "objet $o"
  bus $SV $o org.freedesktop.DBus.Introspectable.Introspect | grep -E '<(node|interface|method|signal|arg)' | head -n 80 > $C
done
say "--- ou est range le volume"
find /rw_data /Data /log_emmc -xdev -type f -size -2048k 2> /dev/null | while read -r f; do
  grep -q 'ST_AUDIO_SOUND_AUDIO' "$f" 2> /dev/null && ls -l "$f"
done > $C
say "--- messages du demarrage"
grep -iE -B 3 -A 10 'ST_AUDIO_SOUND_AUDIO|SetVolumeSource|GetSourceVolume' $B/bus | cut -c1-260 | head -c 60000 > $C
l=$(wc -l < $B/bus)
say "PRET"
# apres le cran de volume demande par le PC
k=0
until tail -n +$((l+1)) $B/bus | grep -q '"key":"volume"'; do
  sleep 1; k=$((k+1)); [ $k -lt 600 ] || exit
done
sleep 4
kill $pm
say "--- messages du cran"
tail -n +$((l+1)) $B/bus | grep -iE -B 6 -A 25 'volume|ST_AUDIO' | cut -c1-260 | head -c 45000 > $C
say "COMPLET"
