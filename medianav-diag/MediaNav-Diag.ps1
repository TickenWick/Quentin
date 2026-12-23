# Diagnostic Media Nav par le port série. Avec les options de lecture, n'écrit rien sur l'eMMC
# (-Theme, -SansTheme, -VolumeFixe et -SansVolumeFixe écrivent aussi, uniquement sur p3 et p7.)
# (-TestP2, -CarPlay, -Volume, -Volume4, -Interface et -Bilan démarrent l'appareil normalement, et il écrit alors ses propres données).
# Compatible Windows PowerShell 5.1 (fourni avec Windows 10 et 11).
param([string]$Port, [int]$Vitesse = 115200, [string]$Mode, [string]$Dossier = $PSScriptRoot,
      [switch]$TestP2, [switch]$Reparer, [switch]$CarPlay, [switch]$Volume, [switch]$Volume4, [switch]$Interface, [switch]$Bilan, [switch]$Theme, [switch]$SansTheme, [switch]$VolumeFixe, [switch]$SansVolumeFixe, [int]$Minutes = 25, [int]$Apres = 60, [string]$Accord, [int]$Duree = 120, [int]$Endurance = 300, [int]$Silence = 180)
$ErrorActionPreference = 'Stop'
$script:tampon = ''
$journal = New-Object Text.StringBuilder

function Lire {
    $t = $serie.ReadExisting()
    if ($t) { $script:tampon += $t; [void]$journal.Append($t) }
    return $t
}

# Attend un texte ; le délai repart à chaque réception
function Attendre([string]$motif, [int]$secondes, [bool]$afficher = $false) {
    $fin = (Get-Date).AddSeconds($secondes)
    while ((Get-Date) -lt $fin) {
        $t = Lire
        if ($t) {
            $fin = (Get-Date).AddSeconds($secondes)
            if ($afficher) { Write-Host -NoNewline $t }
        }
        if ($script:tampon.Contains($motif)) { return $true }
        if (-not $t) { Start-Sleep -Milliseconds 5 }
    }
    return $false
}

# Les guillemets vides distinguent la réponse de l'écho de la commande
function Commande([string]$cmd, [int]$secondes, [bool]$afficher = $false) {
    $script:tampon = ''
    $serie.Write($cmd + "; echo MND''FIN`n")
    if (-not (Attendre 'MNDFIN' $secondes $afficher)) { throw "Plus de réponse de l'appareil." }
    return $script:tampon
}

function Envoyer([string[]]$lignes, [string]$cible) {
    $script:tampon = ''
    $serie.Write("cat > $cible`n")
    Start-Sleep -Milliseconds 300
    [void](Lire)
    $n = 0
    $muettes = 0
    foreach ($l in $lignes) {
        $script:tampon = ''
        $serie.Write($l + "`n")
        # l'écho de la ligne sert de contrôle de flux
        $fin = (Get-Date).AddSeconds(2)
        while (-not $script:tampon.Contains("`n") -and (Get-Date) -lt $fin) {
            if (-not (Lire)) { Start-Sleep -Milliseconds 1 }
        }
        if ($script:tampon.Contains("`n")) { $muettes = 0 } else { $muettes++ }
        if ($muettes -ge 4) { throw "L'autoradio s'est tu pendant l'envoi : il s'est probablement éteint. Rien n'a été écrit dans sa mémoire." }
        $n++
        if ($n % 25 -eq 0) { Write-Progress -Activity 'Envoi du script' -PercentComplete (100 * $n / $lignes.Count) }
    }
    $serie.Write([string][char]4)
    Write-Progress -Activity 'Envoi du script' -Completed
    Start-Sleep -Milliseconds 100
}

# Script compressé puis écrit en échappements printf : peu de lignes, car chaque ligne coûte
# un aller-retour et l'appareil s'éteint si son système normal ne démarre pas vite.
function Compacter([byte[]]$donnees) {
    $m = New-Object IO.MemoryStream
    $g = New-Object IO.Compression.GZipStream $m, ([IO.Compression.CompressionMode]::Compress)
    $g.Write($donnees, 0, $donnees.Length)
    $g.Dispose()
    $l = New-Object Text.StringBuilder
    foreach ($o in $m.ToArray()) {
        if (($o -ge 48 -and $o -le 57) -or ($o -ge 65 -and $o -le 90) -or ($o -ge 97 -and $o -le 122)) { [void]$l.Append([char]$o) }
        else { [void]$l.Append('\' + [Convert]::ToString([int]$o, 8).PadLeft(3, '0')) }
        if ($l.Length -ge 1000) { $l.ToString(); [void]$l.Clear() }
    }
    if ($l.Length -gt 0) { $l.ToString() }
}

$script:invite = '(=>|U-Boot[^\r\n]{0,20}[>#])\s*$'

function Taper([string]$cmd) {
    # U-Boot n'a pas de contrôle de flux : envoi caractère par caractère
    foreach ($c in $cmd.ToCharArray()) { $serie.Write([string]$c); Start-Sleep -Milliseconds 2 }
    [void](Lire)
    $script:tampon = ''
    $serie.Write("`r")
}

function AttendreInvite([int]$secondes) {
    $fin = (Get-Date).AddSeconds($secondes)
    while ((Get-Date) -lt $fin) {
        [void](Lire)
        if ($script:tampon -match $invite) { return $true }
        Start-Sleep -Milliseconds 20
    }
    return $false
}

function ShellPret {
    try { [void](Commande 'true' 3); return $true } catch { return $false }
}

# Invite inconnue : la même ligne courte répétée à chaque Entrée
function ApprendreInvite {
    $l = $script:tampon.Replace("`r", '').Split("`n")
    if ($l.Count -lt 8) { return $false }
    $d = $l[-1]
    if ($d.Trim().Length -lt 1 -or $d.Length -gt 40) { return $false }
    for ($k = 2; $k -le 6; $k++) { if ($l[-$k] -ne $d) { return $false } }
    $script:invite = [regex]::Escape($d.TrimEnd()) + '\s*$'
    return $true
}

# Laisse passer les réponses aux Entrée déjà envoyées
function Vider {
    $calme = Get-Date
    while (((Get-Date) - $calme).TotalMilliseconds -lt 700) {
        if (Lire) { $calme = Get-Date } else { Start-Sleep -Milliseconds 20 }
    }
}

# Entrée maintenue dès avant l'allumage, et aucune autre touche
function ArreterUBoot {
    for ($essai = 1; $essai -le 3; $essai++) {
        $script:tampon = ''
        $vu = $false
        $rate = $false
        $fin = (Get-Date).AddMinutes(5)
        while (-not $rate -and (Get-Date) -lt $fin) {
            $serie.Write("`r")
            Start-Sleep -Milliseconds 15
            [void](Lire)
            if (-not $vu -and $script:tampon -match 'U-Boot|autoboot') { $vu = $true; Write-Host 'Allumage détecté.' }
            if ($vu -and ($script:tampon -match $invite -or (ApprendreInvite))) { Vider; return }
            if ($script:tampon -match 'Starting kernel|Booting Linux') { $rate = $true }
            if ($script:tampon.Length -gt 20000) { $script:tampon = $script:tampon.Substring(10000) }
        }
        if (-not $rate) {
            if ($vu) { throw "U-Boot n'a pas pu être arrêté." }
            throw "Aucun allumage détecté en 5 minutes. Vérifie le câble série et l'alimentation."
        }
        if ($essai -lt 3) {
            Write-Host ">>> Raté (essai $essai sur 3). Coupe encore l'alimentation 5 secondes, puis rallume. <<<" -ForegroundColor Yellow
        }
    }
    Write-Host 'Enregistrement du démarrage pendant 30 secondes...'
    $fin = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $fin) { [void](Lire); Start-Sleep -Milliseconds 20 }
    throw "U-Boot n'a pas pu être arrêté après 3 essais."
}

# Démarrage temporaire sur p2 : aucun saveenv, rien n'est enregistré
function DemarrerP2([string]$racine = '/dev/mmcblk0p2 rootwait ro init=/bin/sh') {
    $serie.Write([string][char]3)
    [void](AttendreInvite 2)
    Taper 'printenv'          # lecture seule : montre quel système est choisi au démarrage
    Vider
    $script:env_uboot = $script:tampon
    Taper 'fatls mmc ${mmcdev}:${mmcpart}'
    Vider
    $script:env_uboot += $script:tampon
    foreach ($c in "setenv mmcroot `"$racine`"", 'mmc dev ${mmcdev}', 'mmc rescan',
                   'run loadimage', 'setenv zImagesize ${filesize}', 'run loadkeybin', 'run loadfdt',
                   'run memargs', 'run pstoreargs', 'run mmcargs') {
        Taper $c
        if (-not (AttendreInvite 30)) { throw "U-Boot ne répond plus après : $c" }
    }
    Taper 'bootz 0x12000000 - 0x18000000'
    if ($TestP2) { return }
    $fin = (Get-Date).AddSeconds(90)
    while ((Get-Date) -lt $fin) {
        if (AttendreInvite 4) { throw "U-Boot a refusé de démarrer p2 : $($script:tampon.Trim())" }
        $serie.Write("`n")
        if (ShellPret) { return }
    }
    throw "p2 n'a pas démarré. Éteins l'autoradio, puis relance ce programme."
}

function EntreeAppuyee {
    $oui = $false
    try { while ([Console]::KeyAvailable) { if ([Console]::ReadKey($true).Key -eq 'Enter') { $oui = $true } } } catch { }
    return $oui
}

# Lit le port jusqu'à la condition ; faux si le délai est dépassé
function Suivre([scriptblock]$condition, [int]$secondes) {
    $fin = (Get-Date).AddSeconds($secondes)
    while ((Get-Date) -lt $fin) {
        if (-not (Lire)) { Start-Sleep -Milliseconds 20 }
        if ($script:tampon -match 'U-Boot 20\d\d') {
            if ($act -and $journal.ToString() -notmatch 'MND etape : (prep|inst)') { throw "L'autoradio s'est éteint ou a redémarré trop tôt. Rien n'a été modifié : relance ce programme." }
            throw "L'autoradio a redémarré pendant l'opération. Relance ce programme."
        }
        if (& $condition) { return $true }
        if ($script:tampon.Length -gt 20000) { $script:tampon = $script:tampon.Substring(10000) }
    }
    return $false
}

$script:env_uboot = ''
$serie = $null
$code = 1
try {
    if ($TestP2) { Write-Host '=== Test de démarrage sur p2 (temporaire) ===' -ForegroundColor Cyan }
    elseif ($Reparer) { Write-Host '=== Réparation : copie du système sain (p2, p6) vers p3 et p7 ===' -ForegroundColor Cyan }
    elseif ($CarPlay) { Write-Host '=== Enregistrement d''une coupure CarPlay ===' -ForegroundColor Cyan }
    elseif ($Volume) { Write-Host '=== Recherche du réglage de volume (lecture seule) ===' -ForegroundColor Cyan }
    elseif ($Volume4) { Write-Host '=== Contrôle du volume au démarrage (n''installe rien) ===' -ForegroundColor Cyan }
    elseif ($Interface) { Write-Host '=== Copie de l''interface sur une clé USB ===' -ForegroundColor Cyan }
    elseif ($Bilan) { Write-Host '=== Bilan CarPlay et GPS sur une clé USB (lecture seule) ===' -ForegroundColor Cyan }
    elseif ($Theme) { Write-Host '=== Installation du nouveau thème ===' -ForegroundColor Cyan }
    elseif ($SansTheme) { Write-Host '=== Retour à l''interface d''origine ===' -ForegroundColor Cyan }
    elseif ($VolumeFixe) { Write-Host '=== Volume 4 à chaque démarrage : installation ===' -ForegroundColor Cyan }
    elseif ($SansVolumeFixe) { Write-Host '=== Volume 4 à chaque démarrage : retrait ===' -ForegroundColor Cyan }
    else { Write-Host '=== Diagnostic Media Nav (lecture seule) ===' -ForegroundColor Cyan }
    $nom = 'mnd.sh'
    if ($Reparer) { $nom = 'copie.sh' }
    if ($CarPlay) { $nom = 'carplay.sh' }
    if ($Volume) { $nom = 'volume.sh' }
    if ($Volume4) { $nom = 'controle-volume.sh' }
    if ($Interface) { $nom = 'interface.sh' }
    if ($Bilan) { $nom = 'bilan.sh' }
    $act = ''
    if ($Theme) { $act = 'poser' }
    if ($SansTheme) { $act = 'retirer' }
    if ($VolumeFixe) { $act = 'volume' }
    if ($SansVolumeFixe) { $act = 'sansvolume' }
    if ($act) { $nom = 'poser.sh' }
    $source = Join-Path $PSScriptRoot $nom
    if (-not (Test-Path $source)) { throw "$nom doit être dans le même dossier que ce programme (extraire tout le ZIP)." }
    $texte = [IO.File]::ReadAllText($source).Replace("`r`n", "`n")
    $octets = [Text.Encoding]::ASCII.GetBytes($texte)
    $md5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash($octets)).Replace('-', '').ToLower()

    $lignes_script = @(Compacter $octets)

    if (-not $Port) {
        $ports = [IO.Ports.SerialPort]::GetPortNames()
        if ($ports.Count -eq 0) { throw 'Aucun port série trouvé : branche le câble USB-série sur le PC.' }
        if ($ports.Count -eq 1) { $Port = $ports[0] }
        elseif ($ports -contains 'COM4') { $Port = 'COM4' }
        else { $Port = Read-Host "Plusieurs ports ($($ports -join ', ')). Lequel utiliser" }
    }
    Write-Host "Port utilisé : $Port"
    $option = ''
    if ($Mode -eq 'rapide') { $option = ' rapide' }

    if ($Reparer) {
        Write-Host 'p3 et p7 (système en panne) vont être REMPLACÉES par une copie de p2 et p6.' -ForegroundColor Yellow
        Write-Host 'p2 et p6 ne sont pas modifiées. Il ne faudra couper ni le courant ni le PC.' -ForegroundColor Yellow
        if (-not $Accord) { $Accord = Read-Host 'Tape OUI pour réparer' }
        if ($Accord -cne 'OUI') { throw "Réparation annulée : rien n'a été écrit." }
    }

    $somme = ''
    if ($Theme) {
        $archive = Join-Path $PSScriptRoot 'theme.tar.gz'
        if (-not (Test-Path $archive)) { throw 'theme.tar.gz doit être dans le même dossier que ce programme (extraire tout le ZIP).' }
        $somme = (Get-FileHash -Algorithm MD5 $archive).Hash.ToLower()
        Write-Host 'Avant de continuer, copie le fichier theme.tar.gz sur une clé USB (pas dans un dossier).' -ForegroundColor Yellow
    }
    if ($act) {
        Write-Host 'Seul le système principal sera modifié. La copie de secours reste intacte.' -ForegroundColor Yellow
        if (-not $Accord) { $Accord = Read-Host 'Tape OUI pour continuer' }
        if ($Accord -cne 'OUI') { throw "Annulé : rien n'a été écrit." }
    }

    $serie = New-Object IO.Ports.SerialPort $Port, $Vitesse, 'None', 8, 'One'
    $serie.WriteTimeout = 5000
    try { $serie.Open() } catch { throw "Impossible d'ouvrir $Port : fermer Tera Term et vérifier le câble. ($($_.Exception.Message))" }

    # comme Tera Term ; certains adaptateurs ne gèrent pas ces signaux
    try { $serie.DtrEnable = $true; $serie.RtsEnable = $true } catch { }
    Write-Host "Recherche de l'autoradio..."
    $serie.Write([string][char]3)
    if ($TestP2) {
        if (-not (AttendreInvite 2)) {
            Write-Host ''
            Write-Host ">>> Retire toute clé USB, coupe l'alimentation de l'autoradio 5 secondes, puis rallume-le. <<<" -ForegroundColor Yellow
            ArreterUBoot
        }
        Write-Host "Démarrage normal sur p2. REGARDE L'ÉCRAN DE L'AUTORADIO." -ForegroundColor Yellow
        DemarrerP2 '/dev/mmcblk0p2 rootwait ro'
        $fin = (Get-Date).AddSeconds($Duree)
        while ((Get-Date) -lt $fin) {
            $reste = [int]($fin - (Get-Date)).TotalSeconds
            Write-Progress -Activity 'Enregistrement du démarrage' -Status "$reste secondes"
            for ($k = 0; $k -lt 50; $k++) { [void](Lire); Start-Sleep -Milliseconds 20 }
            if ($script:tampon.Length -gt 20000) { $script:tampon = $script:tampon.Substring(10000) }
        }
        Write-Progress -Activity 'Enregistrement du démarrage' -Completed
        $fichier = Join-Path $Dossier ('test-p2-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
        [IO.File]::WriteAllText($fichier, $journal.ToString())
        if ($journal.ToString() -notmatch 'root=/dev/mmcblk0p2') { Write-Host "Attention : démarrage sur p2 non confirmé." -ForegroundColor Red }
        Write-Host "TERMINÉ. Envoie ce fichier : $fichier" -ForegroundColor Cyan
        Write-Host "Dis aussi ce que montre l'écran de l'autoradio (photo si possible)."
        if ($env:OS -eq 'Windows_NT') { Start-Process explorer.exe "/select,`"$fichier`"" }
        $code = 0
        return
    }
    if (AttendreInvite 2) {
        DemarrerP2
    } elseif (-not (ShellPret)) {
        Write-Host ''
        Write-Host ">>> Coupe l'alimentation de l'autoradio, attends 5 secondes, puis rallume-le. <<<" -ForegroundColor Yellow
        Write-Host "    Ensuite, ne touche plus à rien."
        ArreterUBoot
        Write-Host 'Démarrage en mode diagnostic...'
        DemarrerP2
    }
    [void](Commande 'mount -t proc proc /proc 2> /dev/null' 15)
    if ((Commande 'cat /proc/cmdline' 15) -notmatch 'root=/dev/mmcblk0p2') {
        throw "L'autoradio n'a pas démarré sur p2. Éteins-le, puis relance ce programme."
    }

    $bon = $false
    for ($essai = 1; $essai -le 3 -and -not $bon; $essai++) {
        Write-Host "Envoi du script (essai $essai sur 3)..."
        Envoyer $lignes_script '/dev/mnd.z'
        [void](Commande "while read -r l; do printf `"`$l`"; done < /dev/mnd.z | gzip -dc > /dev/$nom" 10)
        $bon = (Commande "md5sum /dev/$nom" 10).Contains($md5)
    }
    if (-not $bon) { throw 'Transfert non conforme (ou md5sum absent) : rien n''a été lancé.' }
    Write-Host 'Transfert vérifié.' -ForegroundColor Green

    if ($Reparer) {
        # Le système normal doit tourner : sans lui, l'appareil se coupe tout seul après un délai fixe
        $script:tampon = ''
        $serie.Write("umount /proc; E=$Endurance sh /dev/copie.sh < /dev/null > /dev/null 2>&1 & exec /sbin/init.early`n")
        Write-Host "L'autoradio démarre normalement. S'il demande le code antivol, saisis-le."
        Write-Host "Puis ne touche plus à rien : contrôles, test de $([int]($Endurance / 60)) minutes, copie, vérification."
        $dernier = Get-Date
        $reste = ''
        $ecriture = $false
        while ($true) {
            $t = Lire
            if ($t) {
                $reste += $t
                $lignes = $reste.Replace("`r", '').Split("`n")
                $reste = $lignes[-1]
                for ($k = 0; $k -lt $lignes.Count - 1; $k++) {
                    $l = $lignes[$k]
                    if ($l -match 'U-Boot 20\d\d') { throw "L'autoradio a redémarré pendant l'opération. p2 et p6 ne sont pas modifiées : relance Reparer.bat." }
                    if ($l -notmatch 'MND (.+)$') { continue }
                    $msg = $Matches[1]
                    $dernier = Get-Date
                    if ($msg -match '^lecture de') { $ecriture = $true }
                    if ($msg -match '^REUSSI') {
                        Write-Host "RÉPARATION TERMINÉE ET VÉRIFIÉE. Coupe l'alimentation 5 secondes, puis rallume." -ForegroundColor Green
                        Write-Host "L'autoradio doit démarrer tout seul, sans ce programme."
                        $code = 0
                        return
                    }
                    if ($msg -match '^INUTILE') {
                        Write-Host "Les copies sont déjà faites. Coupe l'alimentation 5 secondes, puis rallume." -ForegroundColor Green
                        $code = 0
                        return
                    }
                    if ($msg -match '^ERREUR (.+)') {
                        $detail = $Matches[1]
                        if ($ecriture) { throw "$detail. La copie peut être incomplète, mais p2 et p6 ne sont pas modifiées." }
                        throw "$detail. Rien n'a été écrit sur p3 et p7."
                    }
                    Write-Host "  $msg"
                }
            } else { Start-Sleep -Milliseconds 20 }
            if (((Get-Date) - $dernier).TotalSeconds -gt $Silence) {
                if ($ecriture) { throw "Plus de nouvelles de l'autoradio pendant la copie. p2 et p6 ne sont pas modifiées : relance Reparer.bat." }
                throw "Plus de nouvelles de l'autoradio. Rien n'a été écrit sur p3 et p7."
            }
        }
    }
    if ($CarPlay) {
        $script:tampon = ''
        $serie.Write("umount /proc; sh /dev/carplay.sh < /dev/null > /dev/null 2>&1 & exec /sbin/init.early`n")
        Write-Host "L'autoradio démarre normalement. Attends le message vert (1 à 3 minutes)."
        $fin = (Get-Date).AddMinutes(5)
        $pret = $false
        $marque = $false
        while ((Get-Date) -lt $fin) {
            if (-not (Lire)) { Start-Sleep -Milliseconds 20 }
            if ($script:tampon -match 'U-Boot 20\d\d') { throw "L'autoradio a redémarré pendant l'enregistrement." }
            if (-not $pret -and $script:tampon.Contains('MND PRET')) {
                $pret = $true
                $fin = (Get-Date).AddMinutes($Minutes)
                Write-Host 'PRÊT. Branche l''iPhone en façade et lance CarPlay.' -ForegroundColor Green
                Write-Host 'Dès que CarPlay coupe, appuie sur Entrée ICI, sur le PC.' -ForegroundColor Yellow
            }
            if ($script:tampon.Length -gt 20000) { $script:tampon = $script:tampon.Substring(10000) }
            if ($pret -and -not $marque) {
                if (EntreeAppuyee) {
                    $marque = $true
                    [void]$journal.Append("`n##### COUPURE SIGNALÉE $(Get-Date -Format HH:mm:ss) #####`n")
                    Write-Host "Coupure notée. Encore $Apres secondes, ne touche à rien."
                    $fin = (Get-Date).AddSeconds($Apres)
                }
            }
        }
        if (-not $pret) { throw "L'enregistrement n'a pas démarré." }
        if (-not $marque) { Write-Host 'Aucune coupure signalée pendant le test.' }
        Write-Host 'TERMINÉ. Tu peux couper l''alimentation, puis rallumer.' -ForegroundColor Green
        $code = 0
        return
    }
    if ($Interface -or $Bilan) {
        $script:tampon = ''
        $serie.Write("umount /proc; sh /dev/$nom < /dev/null > /dev/null 2>&1 & exec /sbin/init.early`n")
        Write-Host "L'autoradio démarre normalement. S'il demande le code antivol, saisis-le."
        Write-Host 'Attends la consigne avant de brancher la clé USB.'
        if (-not (Suivre { $script:tampon -match 'MND (PRET|ERREUR [^\r\n]+)[\r\n]' } 300)) { throw "La copie n'a pas démarré." }
        if ($script:tampon -match 'MND ERREUR ([^\r\n]+)') { throw "$($Matches[1])." }
        Write-Host 'Branche maintenant la clé USB en façade, puis ne touche plus à rien.' -ForegroundColor Yellow
        $script:vus = @{}
        $fini = Suivre {
            foreach ($m in [regex]::Matches($script:tampon, 'MND ((?:cle|copie) [^\r\n]+)[\r\n]')) {
                $l = $m.Groups[1].Value
                if (-not $script:vus[$l]) { $script:vus[$l] = $true; Write-Host "  $l" }
            }
            $script:tampon -match 'MND (FINI|ERREUR [^\r\n]+)[\r\n]'
        } 1200
        if ($script:tampon -match 'MND ERREUR ([^\r\n]+)') { throw "$($Matches[1])." }
        if (-not $fini) { throw 'La copie ne s''est pas terminée en 20 minutes.' }
        Write-Host 'TERMINÉ. Retire la clé et branche-la sur le PC.' -ForegroundColor Green
        if ($Bilan) { Write-Host 'Envoie tous les fichiers du dossier medianav-bilan.' }
        else { Write-Host 'Envoie d''abord 0-liste.txt et 1-textes.tar.gz (dossier medianav-interface).' }
        $code = 0
        return
    }
    if ($act) {
        $script:tampon = ''
        $serie.Write("umount /proc; ACT=$act H=$somme sh /dev/poser.sh < /dev/null > /dev/null 2>&1 & exec /sbin/init.early`n")
        Write-Host "L'autoradio démarre normalement. S'il demande le code antivol, saisis-le."
        if ($Theme) { Write-Host 'Attends la consigne avant de brancher la clé USB.' }
        if (-not (Suivre { $script:tampon -match 'MND (PRET|ERREUR [^\r\n]+)[\r\n]' } 300)) { throw "Le programme n'a pas démarré sur l'autoradio. Rien n'a été écrit." }
        if ($script:tampon -match 'MND ERREUR ([^\r\n]+)') { throw "$($Matches[1])." }
        if ($Theme) { Write-Host 'Branche maintenant la clé USB en façade.' -ForegroundColor Yellow }
        Write-Host 'Ne coupe pas le courant avant le message vert.' -ForegroundColor Yellow
        $script:vus = @{}
        $fini = Suivre {
            foreach ($m in [regex]::Matches($script:tampon, 'MND etape : ([^\r\n]+)[\r\n]')) {
                $l = $m.Groups[1].Value
                if (-not $script:vus[$l]) { $script:vus[$l] = $true; Write-Host "  $l" }
            }
            $script:tampon -match 'MND (REUSSI|INUTILE|ERREUR [^\r\n]+)[\r\n]'
        } 900
        if ($script:tampon -match 'MND ERREUR ([^\r\n]+)') { throw "$($Matches[1]). La copie de secours est intacte." }
        if (-not $fini) { throw 'Pas de réponse finale en 15 minutes. La copie de secours est intacte.' }
        if ($script:tampon -match 'MND INUTILE') { Write-Host 'L''interface d''origine est déjà en place.' -ForegroundColor Green }
        else { Write-Host 'TERMINÉ ET VÉRIFIÉ.' -ForegroundColor Green }
        if ($Theme) { Write-Host 'Retire la clé USB.' -ForegroundColor Green }
        Write-Host 'Coupe l''alimentation 5 secondes, puis rallume.' -ForegroundColor Green
        $code = 0
        return
    }
    if ($Volume -or $Volume4) {
        $script:tampon = ''
        $serie.Write("umount /proc; sh /dev/$nom < /dev/null > /dev/null 2>&1 & exec /sbin/init.early`n")
        Write-Host "L'autoradio démarre normalement. S'il demande le code antivol, saisis-le."
        Write-Host 'Attends la première consigne (2 à 5 minutes), sans toucher au volume.'
        if (-not (Suivre { $script:tampon -match 'MND (PRET|ERREUR [^\r\n]+)[\r\n]' } 480)) { throw "Le programme n'a pas démarré sur l'autoradio." }
        if ($script:tampon -match 'MND ERREUR ([^\r\n]+)') { throw "$($Matches[1])." }
        $etapes = 'Lance la radio FM, puis mets le volume à 5', 'Mets le volume à 12', 'Mets le volume à 7'
        if ($Volume4) {
            $etapes = @('Écoute la radio FM. Monte le volume d''UN cran et retiens le chiffre affiché')
        }
        [void](EntreeAppuyee)
        for ($k = 0; $k -lt $etapes.Count; $k++) {
            [void]$journal.Append("`n##### DÉBUT ÉTAPE $($k + 1) : $($etapes[$k]) #####`n")
            Write-Host ''
            Write-Host "ÉTAPE $($k + 1) sur $($etapes.Count) : $($etapes[$k])." -ForegroundColor Yellow
            Write-Host 'Puis appuie sur Entrée ICI, sur le PC.'
            if (-not (Suivre { EntreeAppuyee } 300)) { throw "Pas de réponse à l'étape $($k + 1)." }
            Write-Host 'Enregistrement, ne touche à rien pendant 10 secondes...'
            if ($Volume4) {
                if (-not (Suivre { $script:tampon -match 'MND COMPLET[\r\n]' } 60)) { Write-Host 'Enregistrement incomplet, envoie quand même le fichier.' -ForegroundColor Yellow }
            } else { [void](Suivre { $false } 10) }
            [void]$journal.Append("`n##### FIN ÉTAPE $($k + 1) #####`n")
        }
        Write-Host ''
        Write-Host 'TERMINÉ. Tu peux couper l''alimentation, puis rallumer.' -ForegroundColor Green
        $code = 0
        return
    }
    [void](Commande 'umount /dev/p3 2> /dev/null' 15)
    $rapport = Commande "sh /dev/mnd.sh diag$option" 300 $true
    if ($script:env_uboot) { $rapport += "`n--- printenv`n" + $script:env_uboot }
    [void](Commande 'mkdir /dev/p3 2> /dev/null; mount -t ext4 -o ro,noload /dev/mmcblk0p3 /dev/p3' 20)
    foreach ($c in 'df', 'ls -la /', 'ls -la /dev/p3', 'ls -la /app /app/bin /app/sbin', 'ls -la /dev/p3/app /dev/p3/app/bin /dev/p3/app/sbin',
                   'cat /dev/p3/etc/version', 'cat /proc/version', 'cat /proc/cmdline', 'cat /proc/partitions', 'cat /proc/mounts', 'cat /etc/issue /etc/version',
                   'ls -l /usr/bin/openvt /usr/bin/openvt.kbd /usr/bin/weston') {
        $rapport += "`n--- $c`n" + (Commande $c 20)
    }
    [void](Commande 'umount /dev/p3' 20)

    $fichier = Join-Path $Dossier ('rapport-medianav-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
    $rapport = $rapport.Replace("`r", '')
    [IO.File]::WriteAllText($fichier, $rapport)
    Write-Host ''
    if ($rapport -notmatch '== BILAN') {
        Write-Host "Le diagnostic s'est arrêté avant la fin : voir la ligne [XX] ci-dessus." -ForegroundColor Red
    } else {
        $nb = [regex]::Matches($rapport, '(?m)^\[!!\]').Count
        $couleur = 'Green'
        if ($nb -gt 0) { $couleur = 'Yellow' }
        Write-Host "$nb problème(s) relevé(s)." -ForegroundColor $couleur
        $code = 0
    }
    Write-Host "TERMINÉ. Envoie ce fichier : $fichier" -ForegroundColor Cyan
    if ($env:OS -eq 'Windows_NT') { Start-Process explorer.exe "/select,`"$fichier`"" }
} catch {
    Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($serie -and $serie.IsOpen) { $serie.Close() }
    if (($code -ne 0 -or $Reparer -or $CarPlay -or $Volume -or $Volume4) -and $journal.Length -gt 0) {
        $trace = Join-Path $Dossier ('journal-serie-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
        [IO.File]::WriteAllText($trace, $journal.ToString())
        Write-Host "Envoie ce fichier : $trace" -ForegroundColor Cyan
    }
}
exit $code
