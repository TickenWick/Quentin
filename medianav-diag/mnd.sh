#!/bin/sh
# mnd - micro diagnostic / reparation rootfs i.MX6 (mmcblk0p3)
# ASCII pur, sans antislash ni double chevron : transferable par Tera Term.
# "diag" n'ecrit rien sur l'eMMC. Toute ecriture demande de taper OUI.

DEV=${DEV:-/dev/mmcblk0p3}   # partition a examiner
M=${M:-/dev/p3}              # point de montage
D=${D:-/}                    # racine saine servant de donneur (p2 par defaut)
W=${W:-/dev/mnd}             # prefixe des fichiers de travail (en RAM)
U=${U:-dbus.socket dbus windowmanager weston statusbar homescreen appcamera boot-done minimal-boot-done hmiinputmanager}
P=${DEV##*/}
D=${D%/}
NB=0
MOUNTED=

ok()   { echo "[OK] $*"; }
bad()  { echo "[!!] $*"; NB=$((NB+1)); }
info() { echo "[..] $*"; }
die()  { echo "[XX] $*"; finish; exit 1; }
have() { command -v "$1" > /dev/null 2>&1; }
finish() { [ -n "$MOUNTED" ] && umount "$M" && MOUNTED=; return 0; }

confirm() {
  echo "ATTENTION : $*"
  echo "Taper OUI en majuscules pour continuer :"
  read -r rep
  [ "$rep" = OUI ] || die "Annule, rien n'a ete ecrit."
}

prep() {
  for h in dd readlink wc cp cat rm; do
    have $h || die "commande $h absente de ce shell : diagnostic impossible"
  done
  [ -r /proc/mounts ] || mount -t proc proc /proc || die "/proc impossible a monter"
  [ -d /sys/class/block ] || mount -t sysfs sysfs /sys || die "/sys impossible a monter"
  [ -b "$DEV" ] || die "$DEV absent : l'eMMC ou sa table de partitions n'est pas vue"
  read -r s < "/sys/class/block/$P/size" || die "taille de $DEV illisible"
  N=$((s/8))                 # nombre de blocs de 4 Kio
  H=
  for h in md5sum sha1sum cksum; do have $h && H=$h && break; done
}

# Point de montage actuel de $DEV dans MP, options dans MO
where() {
  MP=; MO=
  while read -r a b c d e; do
    [ "$a" = "$DEV" ] && MP=$b && MO=$d
  done < /proc/mounts
  [ -n "$MP" ]
}

# Refus d'ecrire en brut sur la partition racine active ou montee
rawsafe() {
  read -r cl < /proc/cmdline
  case " $cl " in *" root=$DEV "*) die "$DEV est la racine active, demarrer sur p2";; esac
  where && die "$DEV est monte sur $MP : faire d'abord umount $MP"
  [ -n "$H" ] || die "ni md5sum, ni sha1sum, ni cksum : verification impossible"
}

use_mount() {   # $1 = ro ou rw
  if where; then
    M=$MP
    [ "$1" = ro ] && return 0
    case ",$MO," in *,rw,*) return 0;; esac
    die "$DEV est monte en lecture seule sur $M : faire umount $M puis relancer"
  fi
  [ -d "$M" ] || mkdir "$M" || die "impossible de creer $M"
  o=$1; [ "$1" = ro ] && o=ro,noload   # noload : ne rejoue pas le journal
  mount -t ext4 -o "$o" "$DEV" "$M" || return 1
  MOUNTED=1
}

flushc() { sync; echo 3 > /proc/sys/vm/drop_caches; }
rd() { dd if="$DEV" bs=4096 skip="$1" count="$2" 2> /dev/null; }
size() { set -- $(wc -c < "$1"); echo "$1"; }

# ---------- eMMC et secteurs ----------
health() {
  echo "== Sante eMMC"
  k=${P%p[0-9]*}; x=/sys/block/$k/device; seen=
  for f in name date life_time pre_eol_info; do
    [ -r "$x/$f" ] || continue
    read -r v < "$x/$f"; seen=1; info "$f = $v"
    case $f:$v in
      life_time:*0x0[9abAB]*) bad "eMMC usee a 80% ou plus";;
      pre_eol_info:0x02*|pre_eol_info:0x03*) bad "reserve de blocs de l'eMMC presque epuisee";;
    esac
  done
  [ -n "$seen" ] || info "le noyau ne publie pas ces informations"
  have dmesg || return 0
  dmesg > "$W.dmesg"
  n=0
  while read -r l; do
    case $l in *"I/O error"*|*"EXT4-fs error"*|*"error -110"*|*"error -84"*|*"JBD2"*rror*)
      n=$((n+1)); [ $n -le 15 ] && echo "     $l";; esac
  done < "$W.dmesg"
  [ $n -eq 0 ] && ok "aucune erreur disque dans dmesg" || bad "$n erreurs disque dans dmesg"
}

scan() {
  echo "== Lecture complete de $DEV ($((N/256)) Mio)"
  flushc
  i=0
  {
    while [ $i -lt $N ]; do
      c=256; [ $((N-i)) -lt 256 ] && c=$((N-i))
      if ! rd $i $c > /dev/null; then
        j=$i
        while [ $j -lt $((i+c)) ]; do
          rd $j 1 > /dev/null || { echo $j; echo "     bloc illisible : $j" >&2; }
          j=$((j+1))
        done
      fi
      i=$((i+c))
      [ $((i%32768)) -eq 0 ] && echo "     $((i/256)) Mio lus" >&2
    done
  } > "$W.$P.bad"
  nbad=0
  while read -r b; do nbad=$((nbad+1)); done < "$W.$P.bad"
  [ $nbad -eq 0 ] && ok "tous les secteurs sont lisibles" || bad "$nbad blocs de 4 Kio illisibles (liste : $W.$P.bad)"
}

fsck_ro() {
  echo "== Systeme de fichiers"
  have e2fsck || { info "e2fsck absent, controle saute"; return; }
  where && { info "$DEV est monte, controle saute (umount $MP pour l'avoir)"; return; }
  e2fsck -f -n "$DEV" > "$W.fsck" 2>&1
  r=$?
  if [ $r -eq 0 ]; then ok "ext4 coherent"; return; fi
  bad "e2fsck signale des erreurs (code $r) :"
  n=0
  while read -r l; do n=$((n+1)); [ $n -le 20 ] && echo "     $l"; done < "$W.fsck"
}

# ---------- fichiers de p3 ----------
# Resout un chemin et ses liens DANS p3 ; resultat dans R
rp() {
  local todo cur c n l
  todo=$1; cur=; n=0
  while [ -n "$todo" ]; do
    c=${todo%%/*}
    case $todo in */*) todo=${todo#*/};; *) todo=;; esac
    case $c in ''|.) continue;; ..) cur=${cur%/*}; continue;; esac
    if [ -L "$M$cur/$c" ]; then
      n=$((n+1)); [ $n -gt 20 ] && return 1
      l=$(readlink "$M$cur/$c") || return 1
      case $l in /*) cur=;; esac
      todo=$l/$todo
    else
      cur=$cur/$c
    fi
  done
  R=$cur
  [ -e "$M$cur" ]
}

iself() { [ "$(dd if="$1" bs=1 skip=1 count=3 2> /dev/null)" = ELF ]; }

# Bibliotheques en defaut : lignes "lib nom" ou "err texte"
libs() {
  ld=
  for f in "$M"/lib/ld-linux*.so.*; do [ -e "$f" ] && ld=/lib/${f##*/}; done
  [ -n "$ld" ] || { echo "err chargeur ld-linux absent ou casse dans /lib"; return; }
  have chroot || { echo "err commande chroot absente, bibliotheques non verifiees"; return; }
  LD_LIBRARY_PATH=$LP chroot "$M" "$ld" --list "$1" 2>&1 | while read -r l; do
    case $l in
      *"version "*"not found"*) echo "err $l";;
      *"=> not found"*) echo "lib ${l%% *}";;
      *"error while loading shared libraries: "*)
        l=${l#*shared libraries: }
        case $l in "$1":*) echo "err $l";; *) l=${l%%:*}; echo "lib ${l##*/}";; esac;;
      *"cannot execute"*|*"not a dynamic"*|*"cannot run"*|*"ailed to"*) echo "err $l";;
    esac
  done
}

chkbin() {
  local b; b=$1
  rp "$b" || { bad "$2 : $b absent (ou lien casse vers $R)"; return; }
  [ -s "$M$R" ] || { bad "$2 : $b est vide"; return; }
  [ -x "$M$R" ] || bad "$2 : $b n'est pas executable"
  if iself "$M$R"; then
    have chroot || { info "$2 : $b present, bibliotheques non verifiables ici"; return; }
    libs "$R" > "$W.libs"
    if [ -s "$W.libs" ]; then
      bad "$2 : $b ne peut pas demarrer :"
      while read -r l; do echo "     $l"; done < "$W.libs"
    else
      ok "$2 : $b et ses bibliotheques"
    fi
  else
    read -r l < "$M$R"
    case $l in
      "#!"*) l=${l#??}; l=${l# }; l=${l%% *}
        rp "$l" && ok "$2 : $b (script)" || bad "$2 : interpreteur $l absent";;
      *) bad "$2 : $b n'est ni un programme ni un script";;
    esac
  fi
}

# Trouve l'unite $1 ; F = fichier. Code 1 = absente, 2 = masquee
unit() {
  case $1 in *.*) u=$1;; *) u=$1.service;; esac
  for x in /etc/systemd/system /lib/systemd/system /usr/lib/systemd/system; do
    [ -L "$M$x/$u" ] && [ "$(readlink "$M$x/$u")" = /dev/null ] && return 2
    if rp "$x/$u"; then F=$M$R; return 0; fi
  done
  return 1
}

# Programmes de l'unite dans B, son LD_LIBRARY_PATH dans LP
# read sans -r : recolle volontairement les lignes prolongees
progs() {
  B=; LP=
  set -f
  while read l; do
    case $l in
      Environment=*LD_LIBRARY_PATH=*) LP=${l#*LD_LIBRARY_PATH=}; LP=${LP%%'"'*}; LP=${LP%% *};;
      ExecStart=*|ExecStartPre=*)
        n=0
        for w in ${l#*=}; do
          n=$((n+1))
          while :; do case $w in [-@+!:]*) w=${w#?};; *) break;; esac; done
          case $w in
            /dev/*) ;;
            /*) case $n:$w in 1:*|*/bin/*|*/sbin/*) B="$B $w";; esac;;
          esac
        done;;
    esac
  done < "$F"
  set +f
}

stub() {   # openvt remplace par un bouchon ?
  rp /bin/true || return 1
  t=$R
  rp /usr/bin/openvt || return 1
  case $t in *busybox*) return 1;; esac
  [ -n "$H" ] && [ "$($H < "$M$t")" = "$($H < "$M$R")" ]
}

services() {
  echo "== Services"
  for s in $U; do
    unit "$s"
    case $? in
      1) bad "$s : fichier d'unite introuvable"; continue;;
      2) info "$s : masque volontairement"; continue;;
    esac
    [ -s "$F" ] || { bad "$s : fichier d'unite vide"; continue; }
    progs
    [ -n "$B" ] || info "$s : aucun programme a verifier"
    for p in $B; do chkbin "$p" "$s"; done
  done
  stub && bad "openvt est une copie de /bin/true : weston n'est jamais lance par lui, d'ou une boucle probable"
  return 0
}

dbus() {
  echo "== D-Bus"
  rp /var/run; r=$?
  [ -L "$M/var" ] && r=0 && R=/run && info "/var est sur une autre partition"
  case $R in
    /run) [ $r -eq 0 ] && ok "/var/run mene a /run" || bad "/run absent";;
    *) [ -L "$M/var/run" ] && [ $r -eq 0 ] && info "/var/run mene a $R" || bad "/var/run devrait etre un lien vers /run (ici : $R)";;
  esac
  for f in /etc/dbus-1/system.conf /etc/passwd /etc/group /etc/machine-id; do
    rp $f && [ -s "$M$R" ] && ok "$f" || bad "$f absent ou vide"
  done
  f=
  [ -r "$M/etc/passwd" ] && while read -r l; do
    case $l in messagebus:*) f=1;; esac
  done < "$M/etc/passwd"
  [ -n "$f" ] || bad "utilisateur messagebus absent de /etc/passwd"
}

mounts() {
  echo "== Partitions attendues par p3"
  [ -r "$M/etc/fstab" ] || { bad "/etc/fstab absent"; return; }
  while read -r a b c; do
    case $a in ''|"#"*) continue;; esac
    info "fstab : $a sur $b"
    case $a in /dev/root) ;; /dev/*) [ -b "$a" ] || bad "$a n'existe pas";; esac
  done < "$M/etc/fstab"
  for f in "$M"/etc/systemd/system/*.mount "$M"/lib/systemd/system/app*.mount; do
    [ -f "$f" ] && info "unite de montage : ${f#$M}"
  done
  if [ -d "$M/app" ]; then
    set -- "$M"/app/*
    [ -e "$1" ] || bad "/app est vide sur p3 : contenu perdu, ou partition separee non montee ?"
  else
    bad "/app absent sur p3"
  fi
}

compare() {
  echo "== Comparaison avec le donneur ${D:-/}"
  have find || { info "find absent, comparaison sautee"; return; }
  nm=0
  for d in bin sbin lib usr app; do
    [ -d "$D/$d" ] && find "$D/$d/" ! -type d
  done > "$W.all"
  while read -r f; do
    f=${f#$D}
    [ -e "$M$f" ] || [ -L "$M$f" ] || echo "$f"
  done < "$W.all" > "$W.missing"
  while read -r f; do nm=$((nm+1)); [ $nm -le 25 ] && echo "     $f"; done < "$W.missing"
  [ $nm -eq 0 ] && ok "rien ne manque" || bad "$nm fichiers du donneur manquent sur p3 (liste : $W.missing)"
  info "un ecart est normal si p2 et p3 ne sont pas la meme version"
  ne=0
  for d in bin sbin lib usr app; do
    [ -d "$M/$d" ] && find "$M/$d/" -type f -size 0
  done > "$W.all"
  while read -r f; do
    case $f in *.so*|*/bin/*|*/sbin/*|*.service) ne=$((ne+1)); [ $ne -le 25 ] && echo "     vide : ${f#$M}";; esac
  done < "$W.all"
  [ $ne -eq 0 ] || bad "$ne programmes ou bibliotheques vides"
}

unreadable() {
  echo "== Fichiers touches par les secteurs illisibles"
  have find || { info "find absent"; return; }
  find "$M/" -xdev -type f > "$W.all"
  while read -r f; do
    cat "$f" > /dev/null 2>&1 || bad "illisible : ${f#$M}"
  done < "$W.all"
}

diag() {
  health
  [ "$1" = rapide ] && nbad=0 && info "lecture des secteurs sautee" || scan
  fsck_ro
  use_mount ro || die "montage de $DEV impossible : voir dmesg, puis backup et fsck"
  mounts; dbus; services; compare
  [ $nbad -gt 0 ] && unreadable
  echo
  echo "== BILAN : $NB probleme(s)"
  if [ $nbad -gt 0 ]; then
    echo "Secteurs defaillants : 1) backup  2) sectors  3) fsck  4) diag"
  elif [ $NB -gt 0 ]; then
    echo "Aucun secteur illisible constate : probleme de fichiers. 1) backup  2) fsck  3) fix  4) diag"
  fi
  if [ "${nm:-0}" -gt 50 ]; then
    echo "Beaucoup de fichiers manquent : preferer une image propre (flash)."
  fi
}

# ---------- reparations ----------
backup() {   # $1 = dossier d'une cle USB montee
  where && case ",$MO," in *,rw,*) die "$DEV est monte en ecriture : faire umount $MP";; esac
  t=
  while read -r a b c d; do [ "$b" = "$1" ] && t=$c && [ "$a" = "$DEV" ] && t=; done < /proc/mounts
  case $t in ''|*tmpfs|rootfs) die "$1 n'est pas une cle montee (ex : mount /dev/sda1 /dev/usb)";; esac
  i=0; k=0
  while [ $i -lt $N ]; do       # morceaux de 1 Gio : compatibles FAT32
    c=262144; [ $((N-i)) -lt $c ] && c=$((N-i))
    o=$1/$P.$k
    [ -e "$o" ] && die "$o existe deja, je n'ecrase pas une sauvegarde"
    echo "     ecriture de $o"
    dd if="$DEV" of="$o" bs=4096 skip=$i count=$c conv=noerror,sync 2> /dev/null
    sync
    [ "$(size "$o")" = $((c*4096)) ] || die "$o incomplet : cle pleine ou defectueuse ?"
    i=$((i+c)); k=$((k+1))
  done
  ok "sauvegarde terminee : $k morceau(x). Les blocs illisibles y sont remplis de zeros."
}

sectors() {   # $1 = rien, "zero", ou image de CETTE partition
  rawsafe
  [ -e "$W.$P.bad" ] || scan
  [ -s "$W.$P.bad" ] || { ok "aucun bloc a reparer"; return; }
  case $1 in ''|zero) ;; *) [ -f "$1" ] || die "$1 introuvable";; esac
  confirm "reecriture des blocs illisibles de $DEV. Faire backup avant."
  z=0; e=0; g=0
  while read -r b; do
    src=; t=0
    while [ $t -lt 5 ]; do      # une relecture reussit parfois
      flushc; t=$((t+1))
      rd $b 1 > "$W.blk" && [ "$(size "$W.blk")" = 4096 ] && src=relu && break
    done
    if [ -z "$src" ]; then
      case $1 in
        '') echo "     bloc $b : irrecuperable, laisse tel quel"; e=$((e+1)); continue;;
        zero) dd if=/dev/zero of="$W.blk" bs=4096 count=1 2> /dev/null; src=zero;;
        *) dd if="$1" of="$W.blk" bs=4096 skip=$b count=1 2> /dev/null; src=image
           [ "$(size "$W.blk")" = 4096 ] || { echo "     bloc $b : hors de l'image"; e=$((e+1)); continue; };;
      esac
    fi
    dd if="$W.blk" of="$DEV" bs=4096 seek=$b conv=notrunc 2> /dev/null
    flushc
    if rd $b 1 > "$W.chk" && [ "$($H < "$W.blk")" = "$($H < "$W.chk")" ]; then
      echo "     bloc $b : repare ($src)"; g=$((g+1))
      [ $src = zero ] && z=$((z+1))
    else
      echo "     bloc $b : ECHEC d'ecriture"; e=$((e+1))
    fi
  done < "$W.$P.bad"
  rm -f "$W.$P.bad"
  echo "Bilan : $g repare(s) dont $z mis a zero, $e non repare(s)."
  [ $z -gt 0 ] && echo "Le contenu des blocs a zero est perdu : fichiers concernes a remplacer."
  [ $e -gt 0 ] && [ -z "$1" ] && echo "Pour le reste : sectors IMAGE, ou sectors zero en dernier recours."
  echo "Ensuite : fsck, puis diag."
}

dofsck() {
  rawsafe
  have e2fsck || die "e2fsck absent de p2"
  confirm "e2fsck va corriger $DEV et peut supprimer des fichiers abimes. Faire backup avant."
  e2fsck -f -y "$DEV"
  r=$?
  [ $r -le 2 ] && ok "termine (code $r)" || bad "erreurs non corrigees (code $r)"
}

put() {   # copie $1 (donneur) vers $2 (p3), sans jamais ecraser un fichier non vide
  if rp "$2"; then
    [ -s "$M$R" ] && [ -z "$3" ] && { info "$2 existe deja, non remplace"; return 1; }
  elif [ -L "$M$2" ]; then
    rm -f "$M$2"                # lien casse
  fi
  rp "${2%/*}" || { bad "dossier ${2%/*} absent sur p3"; return 1; }
  x=$R/${2##*/}
  [ -L "$M$x" ] && rm -f "$M$x"
  cp "$1" "$M$x" && chmod 755 "$M$x" && echo "     copie : $x" && C=$((C+1))
}

fix() {
  use_mount rw || die "montage en ecriture impossible : faire fsck"
  [ -n "$D" ] || info "donneur : p2. Verifier que p2 et p3 sont de versions proches."
  confirm "copie des fichiers manquants (services listes) de ${D:-/} vers p3."
  C=0
  if rp /var/run; then :; elif [ -L "$M/var/run" ] || [ ! -e "$M/var/run" ]; then
    [ -d "$M/run" ] || mkdir "$M/run"
    rm -f "$M/var/run"; ln -s ../run "$M/var/run" && echo "     lien /var/run recree" && C=$((C+1))
  fi
  if stub || ! rp /usr/bin/openvt; then
    v=
    for f in /usr/bin/openvt.kbd /usr/bin/openvt /bin/openvt; do
      [ -s "$D$f" ] && [ "$($H < "$D$f")" != "$($H < "$D/bin/true")" ] && v=$D$f && break
    done
    [ -n "$v" ] && put "$v" /usr/bin/openvt force || bad "pas de vrai openvt chez le donneur"
  fi
  for s in $U; do
    unit "$s" || continue
    progs
    for p in $B; do
      if ! rp "$p" || [ ! -s "$M$R" ]; then
        [ -s "$D$p" ] && put "$D$p" "$p" || { bad "$s : $p introuvable chez le donneur"; continue; }
      fi
      t=0
      while [ $t -lt 30 ]; do   # une bibliotheque copiee peut en demander d'autres
        t=$((t+1)); was=$C
        rp "$p" && iself "$M$R" || break
        libs "$R" > "$W.libs"
        while read -r y l; do
          [ "$y" = lib ] || { bad "$s : $l"; continue; }
          v=
          for d in /lib /usr/lib; do [ -s "$D$d/$l" ] && v=$d && break; done
          [ -n "$v" ] && put "$D$v/$l" "$v/$l" || bad "$s : $l non copiee"
        done < "$W.libs"
        [ $C -eq $was ] && break
      done
    done
  done
  sync
  ok "$C correction(s). Relancer diag avant de redemarrer."
}

flash() {   # $@ = image complete, ou morceaux de backup dans l'ordre
  rawsafe
  [ $# -gt 0 ] || die "usage : flash IMAGE, ou flash $P.0 $P.1 ..."
  t=0
  for f in "$@"; do
    [ -f "$f" ] || die "$f introuvable"
    z=$(size "$f")
    [ $((z%4096)) -eq 0 ] && [ "$z" -gt 0 ] || die "$f : taille invalide, fichier tronque ou compresse ?"
    t=$((t+z/4096))
  done
  [ $t -le $N ] || die "image plus grande que $DEV"
  g=$(dd if="$1" bs=2 skip=540 count=1 2> /dev/null | { have od && od -An -tx1 || hexdump -C; })
  case $g in *"53 ef"*) ;; *) die "$1 n'est pas une image ext4 brute";; esac
  confirm "TOUT le contenu de $DEV sera remplace ($((t/256)) Mio). Ne pas couper le courant."
  i=0
  for f in "$@"; do
    n=$(($(size "$f")/4096))
    echo "     ecriture de $f"
    dd if="$f" of="$DEV" bs=4096 seek=$i conv=notrunc 2> /dev/null || die "ecriture en echec"
    flushc
    [ "$(rd $i $n | $H)" = "$($H < "$f")" ] || die "relecture differente : eMMC defaillante"
    i=$((i+n))
  done
  rm -f "$W.$P.bad"
  ok "image ecrite et verifiee. Ensuite : fsck, puis diag."
}

# ---------- copie du systeme sain (p2, p6) vers le systeme casse (p3, p7) ----------
PAIRS=${PAIRS:-/dev/mmcblk0p6:/dev/mmcblk0p7 /dev/mmcblk0p2:/dev/mmcblk0p3}

# Nombre de fichiers de la partition $1, dans NF. 0 si elle n'est pas montable.
nfiles() {
  NF=0
  read -r cl < /proc/cmdline
  case " $cl " in *" root=$1 "*) NF=$(find / -xdev -type f | wc -l); NF=$((NF)); return;; esac
  [ -d "$W.m" ] || mkdir "$W.m" || die "impossible de creer $W.m"
  mount -t ext4 -o ro,noload "$1" "$W.m" 2> /dev/null || return
  NF=$(find "$W.m" -xdev -type f | wc -l); NF=$((NF))
  umount "$W.m" || die "$1 reste monte"
}

sum() { dd if="$1" bs=1048576 2> "$W.err" | $H; }

# Refus si $1 est montee en ecriture ; $2 = strict : refus si montee du tout
free() {
  read -r cl < /proc/cmdline
  isroot=; case " $cl " in *" root=$1 "*) isroot=1;; esac
  [ -n "$isroot" ] && [ -n "$2" ] && die "$1 est la racine active"
  mo=
  while read -r m1 m2 m3 m4 m5; do
    if [ "$m1" = "$1" ]; then
      [ -n "$2" ] && die "$1 est monte sur $m2"
      mo=$m4
    fi
    [ -n "$isroot" ] && [ "$m2" = / ] && mo=$m4
  done < /proc/mounts
  case ",$mo," in *,rw,*) die "$1 est monte en ecriture, copie impossible";; esac
}

clone() {   # $1 = verif : controles seuls, sans ecriture
  local todo x s d a b c h i n ns nd
  have find || die "find absent"
  [ -n "$H" ] || die "aucun outil de controle"
  todo=
  for x in $PAIRS; do
    s=${x%%:*}; d=${x##*:}
    [ -b "$s" ] && [ -b "$d" ] || die "$s ou $d absent"
    read -r a < "/sys/class/block/${s##*/}/size"
    read -r b < "/sys/class/block/${d##*/}/size"
    [ "$a" = "$b" ] || die "$s et $d n'ont pas la meme taille"
    free "$s"; free "$d" strict
    nfiles "$s"; ns=$NF
    nfiles "$d"; nd=$NF
    info "$s : $ns fichiers, $d : $nd fichiers, $((a/2048)) Mio"
    [ "$ns" -ge 50 ] || die "$s ne semble pas complet : rien n'est copie"
    if [ "$nd" -ge "$ns" ]; then
      [ "$(sum "$s")" = "$(sum "$d")" ] || die "$d semble deja complet mais differe : rien n'est copie"
      ok "$d est deja identique a $s"
    else
      todo="$todo $x"
    fi
  done
  [ -n "$todo" ] || { ok "CLONE-INUTILE : tout est deja copie"; return; }
  [ "$1" = verif ] && { ok "CLONE-POSSIBLE :$todo"; return; }
  confirm "contenu remplace :$todo (source:destination)"
  for x in $todo; do
    s=${x%%:*}; d=${x##*:}
    echo "     lecture de controle de $s"
    dd if="$s" of=/dev/null bs=1048576 2> /dev/null || die "$s illisible : rien n'est ecrit sur $d"
    h=$(sum "$s")
    read -r a < "/sys/class/block/${s##*/}/size"
    n=$((a/2048)); [ $((n*2048)) -eq "$a" ] || die "taille de $s inattendue"
    i=0
    while [ $i -lt $n ]; do
      c=50; [ $((n-i)) -lt 50 ] && c=$((n-i))
      dd if="$s" of="$d" bs=1048576 skip=$i seek=$i count=$c conv=notrunc 2> "$W.err" || die "ecriture en echec sur $d a $i Mio"
      sync
      i=$((i+c)); echo "     $d : $i / $n Mio"
    done
    flushc
    echo "     verification de $d"
    [ "$(sum "$d")" = "$h" ] || die "$d differe de $s apres copie"
    ok "$d est identique a $s"
  done
  ok "CLONE-REUSSI"
}

main() {
  a=$1; [ $# -gt 0 ] && shift
  case $a in
    diag|scan|backup|sectors|fsck|fix|flash|clone) prep;;
    *)
      echo "usage : sh $0 COMMANDE"
      echo "  diag [rapide]        diagnostic complet, sans ecriture"
      echo "  scan                 lecture de tous les secteurs"
      echo "  backup DOSSIER       copie de p3 sur une cle USB montee"
      echo "  sectors [IMG|zero]   reecrit les blocs illisibles"
      echo "  fsck                 repare le systeme de fichiers"
      echo "  fix                  recopie depuis p2 ce qui manque aux services"
      echo "  flash IMG...         reecrit p3 depuis une image propre"
      echo "  clone [verif]        recopie p6 vers p7 et p2 vers p3"
      exit 2;;
  esac
  case $a in fsck) dofsck;; *) $a "$@";; esac
  finish
}

main "$@"
# FIN
