# Diagnostic Media Nav par le port série. Sans -Reparer, n'écrit rien sur l'eMMC
# (-TestP2 démarre l'appareil normalement, qui écrit alors ses propres données).
# Compatible Windows PowerShell 5.1 (fourni avec Windows 10 et 11).
param([string]$Port, [int]$Vitesse = 115200, [string]$Mode, [string]$Dossier = $PSScriptRoot,
      [switch]$TestP2, [switch]$Reparer, [string]$Accord, [int]$Duree = 120, [int]$Endurance = 300)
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

function Envoyer([string[]]$lignes) {
    $script:tampon = ''
    $serie.Write("cat > /dev/mnd.sh`n")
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
    Start-Sleep -Milliseconds 500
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

$script:env_uboot = ''
$serie = $null
$code = 1
try {
    if ($TestP2) { Write-Host '=== Test de démarrage sur p2 (temporaire) ===' -ForegroundColor Cyan }
    elseif ($Reparer) { Write-Host '=== Réparation : copie du système sain (p2, p6) vers p3 et p7 ===' -ForegroundColor Cyan }
    else { Write-Host '=== Diagnostic Media Nav (lecture seule) ===' -ForegroundColor Cyan }
    $source = Join-Path $PSScriptRoot 'mnd.sh'
    if (-not (Test-Path $source)) { throw 'mnd.sh doit être dans le même dossier que ce programme (extraire tout le ZIP).' }
    $texte = [IO.File]::ReadAllText($source).Replace("`r`n", "`n")
    $octets = [Text.Encoding]::ASCII.GetBytes($texte)
    $md5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash($octets)).Replace('-', '').ToLower()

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
        Envoyer ($texte.TrimEnd("`n").Split("`n"))
        $bon = (Commande 'md5sum /dev/mnd.sh' 10).Contains($md5)
    }
    if (-not $bon) { throw 'Transfert non conforme (ou md5sum absent) : rien n''a été lancé.' }
    Write-Host 'Transfert vérifié.' -ForegroundColor Green

    if ($Reparer) {
        Write-Host 'Contrôles avant réparation (rien n''est écrit)...'
        $v = Commande 'sh /dev/mnd.sh clone verif' 900 $true
        Write-Host ''
        if ($v -match 'CLONE-INUTILE') {
            Write-Host "Les copies sont déjà faites. Coupe l'alimentation 5 secondes, puis rallume." -ForegroundColor Green
            $code = 0
            return
        }
        if ($v -notmatch 'CLONE-POSSIBLE') { throw "Contrôle refusé : rien n'a été écrit." }
        Write-Host ''
        Write-Host 'p3 et p7 (système en panne) vont être REMPLACÉES par une copie de p2 et p6.' -ForegroundColor Yellow
        Write-Host 'p2 et p6 ne sont pas modifiées. Ne coupe ni le courant ni le PC pendant la copie.' -ForegroundColor Yellow
        Write-Host ''
        Write-Host "Test de stabilité de $([int]($Endurance / 60)) minutes, en lecture seule. Ne touche à rien..."
        $debut = Get-Date
        while (((Get-Date) - $debut).TotalSeconds -lt $Endurance) {
            foreach ($x in 'mmcblk0p2', 'mmcblk0p6') {
                try { $l = Commande "dd if=/dev/$x of=/dev/null bs=1048576 count=200 && echo LU''OK" 25 }
                catch { throw "L'autoradio s'est éteint après $([int]((Get-Date) - $debut).TotalSeconds) secondes de test. Rien n'a été écrit. Vérifie l'alimentation avant de réessayer." }
                if ($l -notmatch 'LUOK') { throw "Lecture de $x impossible. Rien n'a été écrit." }
            }
            Write-Progress -Activity 'Test de stabilité' -Status "$([int]((Get-Date) - $debut).TotalSeconds) / $Endurance secondes"
            Start-Sleep -Seconds 1
        }
        Write-Progress -Activity 'Test de stabilité' -Completed
        Write-Host 'Alimentation stable.' -ForegroundColor Green
        if (-not $Accord) { $Accord = Read-Host 'Tape OUI pour réparer' }
        if ($Accord -cne 'OUI') { throw "Réparation annulée : rien n'a été écrit." }
        $v = Commande 'echo OUI | sh /dev/mnd.sh clone' 900 $true
        Write-Host ''
        if ($v -notmatch 'CLONE-REUSSI') { throw 'La copie a échoué. p2 et p6 sont intactes : Test-P2.bat fonctionne toujours.' }
        Write-Host "RÉPARATION TERMINÉE ET VÉRIFIÉE. Coupe l'alimentation 5 secondes, puis rallume." -ForegroundColor Green
        Write-Host "L'autoradio doit démarrer tout seul, sans ce programme."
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
    if (($code -ne 0 -or $Reparer) -and $journal.Length -gt 0) {
        $trace = Join-Path $Dossier ('journal-serie-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
        [IO.File]::WriteAllText($trace, $journal.ToString())
        Write-Host "Envoie ce fichier : $trace" -ForegroundColor Cyan
    }
}
exit $code
