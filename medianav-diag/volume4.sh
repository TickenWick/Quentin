#!/bin/sh
# Essai temporaire : met la radio au volume voulu apres le demarrage, une seule fois.
# N'installe rien ; tout s'oublie en coupant l'alimentation, sauf le dernier volume
# que l'autoradio retient lui-meme, comme avec le bouton.
trap '' HUP
C=${C:-/dev/console}
N=${N:-4}
W=${W:-120}
AM=org.genivi.audiomanager
OB=/org/genivi/audiomanager/commandinterface
IF=org.genivi.audiomanager.commandinterface
say() { echo "MND $*" > $C; }
am() { m=$1; shift; dbus-send --system --print-reply --reply-timeout=3000 --dest=$AM $OB $IF.$m "$@" 2>&1; }
command -v dbus-send > /dev/null 2>&1 || { sleep 30; say "ERREUR dbus-send absent"; exit; }
k=0
until am GetListMainSources | grep -q '^method return'; do
  sleep 1; k=$((k+1))
  [ $k -lt $W ] || { say "ERREUR le service audio ne repond pas"; exit; }
done
read -r up x < /proc/uptime
say "service audio pret a $up s"
dbus-monitor --system "interface='$IF'" > $C 2> /dev/null &
sleep 1
r=$(am SetVolumeSource uint16:513 int16:$N)
say "reponse : $(echo $r)"
sleep 20
say "--- sources"
am GetListMainSources > $C
say "--- sorties"
am GetListMainSinks > $C
say "PRET"
