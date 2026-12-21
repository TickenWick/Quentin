# Diagnostic Media Nav par le port série. Ne répare rien et n'écrit rien sur l'eMMC.
# Compatible Windows PowerShell 5.1 (fourni avec Windows 10 et 11).
param([string]$Port, [int]$Vitesse = 115200, [string]$Mode, [string]$Dossier = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
$script:tampon = ''

function Lire {
    $t = $serie.ReadExisting()
    if ($t) { $script:tampon += $t }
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
    foreach ($l in $lignes) {
        $script:tampon = ''
        $serie.Write($l + "`n")
        # l'écho de la ligne sert de contrôle de flux
        $fin = (Get-Date).AddSeconds(2)
        while (-not $script:tampon.Contains("`n") -and (Get-Date) -lt $fin) {
            if (-not (Lire)) { Start-Sleep -Milliseconds 1 }
        }
        $n++
        if ($n % 25 -eq 0) { Write-Progress -Activity 'Envoi du script' -PercentComplete (100 * $n / $lignes.Count) }
    }
    $serie.Write([string][char]4)
    Write-Progress -Activity 'Envoi du script' -Completed
    Start-Sleep -Milliseconds 500
}

$serie = $null
$code = 1
try {
    Write-Host '=== Diagnostic Media Nav (lecture seule) ===' -ForegroundColor Cyan
    $source = Join-Path $PSScriptRoot 'mnd.sh'
    if (-not (Test-Path $source)) { throw 'mnd.sh doit être dans le même dossier que ce programme (extraire tout le ZIP).' }
    $texte = [IO.File]::ReadAllText($source).Replace("`r`n", "`n")
    $octets = [Text.Encoding]::ASCII.GetBytes($texte)
    $md5 = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash($octets)).Replace('-', '').ToLower()

    if (-not $Port) {
        $ports = [IO.Ports.SerialPort]::GetPortNames()
        Write-Host "Ports détectés : $($ports -join ', ')"
        $Port = Read-Host 'Port à utiliser [COM4]'
        if (-not $Port) { $Port = 'COM4' }
    }
    if (-not $Mode) {
        $r = Read-Host '1 = complet, avec lecture de tous les secteurs ; 2 = rapide [1]'
        if ($r -eq '2') { $Mode = 'rapide' } else { $Mode = 'complet' }
    }
    $option = ''
    if ($Mode -eq 'rapide') { $option = ' rapide' }

    $serie = New-Object IO.Ports.SerialPort $Port, $Vitesse, 'None', 8, 'One'
    $serie.WriteTimeout = 5000
    try { $serie.Open() } catch { throw "Impossible d'ouvrir $Port : fermer Tera Term et vérifier le câble. ($($_.Exception.Message))" }

    Write-Host 'Recherche du shell de p2...'
    $serie.Write("`n")
    Start-Sleep -Milliseconds 500
    [void](Lire)
    try { [void](Commande 'true' 5) }
    catch { throw "L'appareil ne répond pas. Il doit être démarré sur p2 avec init=/bin/sh et afficher une invite #." }

    $bon = $false
    for ($essai = 1; $essai -le 3 -and -not $bon; $essai++) {
        Write-Host "Envoi du script (essai $essai sur 3)..."
        Envoyer ($texte.TrimEnd("`n").Split("`n"))
        $bon = (Commande 'md5sum /dev/mnd.sh' 10).Contains($md5)
    }
    if (-not $bon) { throw 'Transfert non conforme (ou md5sum absent) : rien n''a été lancé.' }
    Write-Host 'Transfert vérifié.' -ForegroundColor Green

    [void](Commande 'umount /dev/p3 2> /dev/null' 15)
    $rapport = Commande "sh /dev/mnd.sh diag$option" 300 $true
    foreach ($c in 'cat /proc/cmdline', 'cat /proc/partitions', 'cat /proc/mounts', 'cat /etc/issue /etc/version',
                   'ls -l /usr/bin/openvt /usr/bin/openvt.kbd /usr/bin/weston') {
        $rapport += "`n--- $c`n" + (Commande $c 20)
    }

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
    Write-Host "Rapport : $fichier"
} catch {
    Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
} finally {
    if ($serie -and $serie.IsOpen) { $serie.Close() }
}
exit $code
