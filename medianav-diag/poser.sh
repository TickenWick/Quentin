#!/bin/sh
# Pose (ACT=poser) ou retire (ACT=retirer) le theme sur p3 et p7, installe
# (ACT=volume) ou retire (ACT=sansvolume) le volume de demarrage sur p3, pendant que
# p2 et p6 fonctionnent. p2 et p6 ne sont pas modifiees et servent d'original.
trap '' HUP
C=${C:-/dev/console}
A=${A:-45}
ACT=${ACT:-poser}
H=${H:-}
S3=${S3:-/dev/mmcblk0p3}
S7=${S7:-/dev/mmcblk0p7}
O=${O:-}
U=${U:-/dev/sd[a-z][0-9] /dev/sd[a-z]}
M=${M:-/dev/cle}
T=${T:-/dev/theme.d}
say() { echo "MND $*" > $C; }
end() { for k in 1 2 3; do say "$*"; sleep 1; done; exit; }
fin() { cd /; rm -rf $T/r/.mnd $T/r/app/.mnd 2> /dev/null; sync; umount $T/r/app 2> /dev/null; umount $T/r 2> /dev/null; [ "$pt" = $M ] && umount $M 2> /dev/null; }
die() { fin; end "ERREUR $*"; }
libre() { while read -r m1 m2 m3; do [ "$m1" = "$1" ] && die "$1 est montee sur $m2"; done < /proc/mounts; }
trouve() {
  for q in $U; do
    [ -b "$q" ] || continue
    pt=$(while read -r a b c; do [ "$a" = "$q" ] && { echo "$b"; break; }; done < /proc/mounts)
    if [ -z "$pt" ] && [ $1 -gt 10 ]; then
      mkdir -p $M
      for t in vfat exfat ext4; do mount -t $t -o ro "$q" $M 2> /dev/null && { pt=$M; break; }; done
    fi
    [ -n "$pt" ] && [ -f "$pt/theme.tar.gz" ] && return 0
    [ "$pt" = $M ] && umount $M
    pt=
  done
  return 1
}
sleep $A
pt=
R=$T/r
if [ -z "$O" ]; then
  read -r cl < /proc/cmdline
  case " $cl " in *" root=/dev/mmcblk0p2 "*) ;; *) die "la racine active n'est pas p2";; esac
  grep -q '^/dev/mmcblk0p6 /app ' /proc/mounts || die "p6 n'est pas montee sur /app"
fi
for p in $S3 $S7; do [ -b $p ] || die "$p absente"; libre $p; done
mkdir -p $R || die "mkdir"
say "PRET"
if [ $ACT = poser ]; then
  n=0
  until trouve $n; do
    sleep 1; n=$((n+1))
    [ $n -lt 300 ] || die "theme.tar.gz introuvable sur la cle USB"
  done
  say "etape : cle trouvee"
  h=$(md5sum < "$pt/theme.tar.gz"); h=${h%% *}
  [ "$h" = "$H" ] || die "theme.tar.gz est abime sur la cle, recopie-le"
  gzip -dc "$pt/theme.tar.gz" | tar -xf - -C $T avant.md5 apres.md5 || die "lecture du theme"
  nf=$(wc -l < $T/apres.md5); nf=$((nf))
  [ $nf -gt 1000 ] && [ $nf = $(($(wc -l < $T/avant.md5))) ] || die "theme incomplet"
  say "etape : controle des images d'origine"
  cd "$O/" && md5sum -c $T/avant.md5 > /dev/null 2>&1 || die "les images d'origine ne sont pas celles attendues"
  cd /
fi
mount -t ext4 $S3 $R || die "p3 ne se monte pas"
[ -d $R/app ] && [ -x $R/sbin/init.early ] || die "p3 ne semble pas complete"
mount -t ext4 $S7 $R/app || die "p7 ne se monte pas"
[ -d $R/app/share ] || die "p7 ne semble pas complete"
W=$R/etc/systemd/system
V=volume-demarrage
case $ACT in
  volume)
    say "etape : installation du reglage"
    echo theme > $R/.mnd-theme && mkdir -p $W/multi-user.target.wants || die "ecriture impossible"
    cat > $R/etc/$V.sh << 'FINSCRIPT' || die "ecriture impossible"
#!/bin/sh
# Installe sur p3 par poser.sh : volume N a chaque demarrage.
# Le programme du bouton (AppVCA) lit le volume enregistre vers 24 s : on change
# cette valeur avant lui. Radio et CarPlay partagent la source 513.
N=4
F=${F:-/run/volume-demarrage.log}
bus() { dbus-send --system --print-reply --reply-timeout=3000 "$@" 2>&1 | grep -q '^method return'; }
regle() { bus --dest=com.lge.SettingService /com/lge/SettingService com.lge.SettingService.setData uint32:0 string:ST_AUDIO_SOUND_AUDIO string:$N uint32:0; }
k=0
until regle; do
  sleep 1; k=$((k+1)); [ $k -lt 60 ] || exit 1
done
# secours : si l'ancien volume est quand meme remis, on corrige une fois
AM=org.genivi.audiomanager
dbus-monitor --system "type='method_call',interface='$AM.commandinterface',member='SetVolumeSource'" > $F 2> /dev/null &
p=$!
k=0
until grep -A1 'uint16 513' $F | grep -q '  int16'; do
  sleep 1; k=$((k+1)); [ $k -lt 60 ] || break
done
v=$(grep -A1 'uint16 513' $F | grep '  int16' | head -n 1 | sed 's/.*int16 //')
if [ "$v" != $N ]; then
  sleep 3
  regle
  bus --dest=$AM /org/genivi/audiomanager/commandinterface $AM.commandinterface.SetVolumeSource uint16:513 int16:$N
fi
kill $p
FINSCRIPT
    cat > $W/$V.service << 'FINSERVICE' || die "ecriture impossible"
[Unit]
Description=Volume au demarrage

[Service]
ExecStart=/bin/sh /etc/volume-demarrage.sh

[Install]
WantedBy=multi-user.target
FINSERVICE
    chmod 644 $R/etc/$V.sh $W/$V.service
    ln -sf ../$V.service $W/multi-user.target.wants/$V.service || die "ecriture impossible"
    sync
    [ -s $R/etc/$V.sh ] && [ -s $W/multi-user.target.wants/$V.service ] || die "la relecture differe"
    fin; end "REUSSI";;
  sansvolume)
    rm -f $W/multi-user.target.wants/$V.service $W/$V.service $R/etc/$V.sh || die "ecriture impossible"
    fin; end "REUSSI";;
esac
if [ $ACT = retirer ]; then
  say "etape : recherche des images changees"
  cd "$O/" || die "racine"
  find app/share usr/lib/qt5/qml/Keyboard -type f -name '*.png' | grep '/MI/' | while read -r f; do
    cmp -s "$f" "$R/$f" || echo "$f"
  done > $T/liste
  nf=$(wc -l < $T/liste); nf=$((nf))
  [ $nf -gt 0 ] || { fin; end "INUTILE"; }
else
  sed 's/^[0-9a-f]*  //' $T/apres.md5 > $T/liste
  while read -r f; do [ -f "$R/$f" ] || die "$f absent de p3 ou p7"; done < $T/liste
fi
say "etape : preparation, $nf images"
rm -rf $R/.mnd $R/app/.mnd
echo theme > $R/.mnd-theme && echo theme > $R/app/.mnd-theme && mkdir $R/.mnd $R/app/.mnd || die "ecriture impossible"
if [ $ACT = poser ]; then
  gzip -dc "$pt/theme.tar.gz" | tar -xOf - usr.tar | tar -xf - -C $R/.mnd || die "place insuffisante sur p3"
  gzip -dc "$pt/theme.tar.gz" | tar -xOf - app.tar | tar -xf - -C $R/app/.mnd || die "place insuffisante sur p7"
else
  cd "$O/" || die "racine"
  while read -r f; do
    case $f in app/*) d=$R/app/.mnd;; *) d=$R/.mnd;; esac
    mkdir -p "$d/${f%/*}" && cp "$f" "$d/$f" || die "place insuffisante"
  done < $T/liste
  while read -r f; do md5sum "$f"; done < $T/liste > $T/apres.md5
  cd /
fi
sync
i=0
while read -r f; do
  case $f in app/*) d=$R/app/.mnd;; *) d=$R/.mnd;; esac
  chmod 644 "$d/$f" && mv -f "$d/$f" "$R/$f" || die "ecriture de $f"
  i=$((i+1)); [ $((i%300)) = 0 ] && say "etape : $i images sur $nf"
done < $T/liste
rm -rf $R/.mnd $R/app/.mnd
cd /; sync
umount $R/app && umount $R || die "p3 ou p7 reste occupee"
say "etape : verification"
echo 3 > /proc/sys/vm/drop_caches
mount -t ext4 -o ro $S3 $R && mount -t ext4 -o ro $S7 $R/app || die "relecture impossible"
cd $R && md5sum -c $T/apres.md5 > /dev/null 2>&1 || die "la relecture differe"
fin
end "REUSSI"
