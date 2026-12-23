# Coupe en morceaux de 20 Mo les fichiers trop lourds à envoyer. Ne modifie pas les originaux.
# Sans fichier donné : cherche medianav-interface et medianav-bilan sur la clé USB, à côté du programme et dans Téléchargements, Bureau, Documents.
param([string[]]$Fichiers, [string]$Sortie = (Join-Path $PSScriptRoot 'a-envoyer'), [string[]]$Racines, [int]$Mo = 20)
$ErrorActionPreference = 'Stop'
$taille = $Mo * 1MB
try {
    if ($Fichiers) { $liste = @($Fichiers | ForEach-Object { Get-Item -LiteralPath $_ }) }
    else {
        if (-not $Racines) {
            $Racines = @([IO.DriveInfo]::GetDrives() | Where-Object { $_.IsReady } | ForEach-Object { $_.RootDirectory.FullName })
            $Racines += $PSScriptRoot, (Split-Path $PSScriptRoot)
            foreach ($d in 'Downloads', 'Desktop', 'Documents') { $Racines += Join-Path $HOME $d }
        }
        $dossiers = @(foreach ($r in $Racines) { foreach ($n in 'medianav-interface', 'medianav-bilan') { $p = Join-Path $r $n; if (Test-Path -LiteralPath $p) { $p } } }) | Select-Object -Unique
        if (-not $dossiers) { throw 'Dossier medianav-interface ou medianav-bilan introuvable. Branche la clé USB, ou fais glisser le fichier trop lourd sur Decouper.bat.' }
        $liste = @(Get-ChildItem -LiteralPath $dossiers -File | Where-Object { $_.Length -gt $taille })
        if (-not $liste) { Write-Host 'Aucun fichier de plus de 20 Mo : tout peut être envoyé directement.' -ForegroundColor Green; exit 0 }
    }
    [void](New-Item -ItemType Directory -Force $Sortie)
    foreach ($f in $liste) {
        Write-Host "$($f.Name) : $([math]::Ceiling($f.Length / 1MB)) Mo"
        $lu = [IO.File]::OpenRead($f.FullName)
        try {
            $bloc = New-Object byte[] (1MB)
            $k = 10
            while ($lu.Position -lt $lu.Length) {
                $nom = "$($f.Name).p$k"
                $ecrit = [IO.File]::Create((Join-Path $Sortie $nom))
                try {
                    while ($ecrit.Length -lt $taille -and ($n = $lu.Read($bloc, 0, [int][math]::Min($bloc.Length, $taille - $ecrit.Length))) -gt 0) { $ecrit.Write($bloc, 0, $n) }
                } finally { $ecrit.Close() }
                Write-Host "  $nom"
                $k++
            }
        } finally { $lu.Close() }
    }
    Write-Host "TERMINÉ. Envoie tous les fichiers du dossier : $Sortie" -ForegroundColor Green
    if ($env:OS -eq 'Windows_NT') { Start-Process explorer.exe "`"$Sortie`"" }
} catch {
    Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
