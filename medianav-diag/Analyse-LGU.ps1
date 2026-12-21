# Analyse un fichier .lgu sur place et écrit un petit rapport. Le fichier n'est pas modifié.
param([string]$Fichier, [string]$Dossier = $PSScriptRoot)
$ErrorActionPreference = 'Stop'
$flux = $null
try {
    if (-not $Fichier) {
        # sans argument : le plus gros .lgu du dossier
        $f = Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object { $_.Extension -eq '.lgu' } | Sort-Object Length -Descending | Select-Object -First 1
        if ($f) { $Fichier = $f.FullName; Write-Host "Fichier analysé : $($f.Name)" }
    }
    if (-not $Fichier) { $Fichier = (Read-Host 'Glisse le fichier .lgu ici puis appuie sur Entrée').Trim('"', ' ') }
    if (-not (Test-Path -LiteralPath $Fichier -PathType Leaf)) { throw "Fichier introuvable : $Fichier" }
    $info = Get-Item -LiteralPath $Fichier
    $latin = [Text.Encoding]::GetEncoding(28591)
    $r = New-Object Collections.Generic.List[string]
    $flux = [IO.File]::Open($info.FullName, 'Open', 'Read', 'Read')
    $taille = $flux.Length

    function Morceau([long]$pos, [int]$n) {
        [void]$flux.Seek($pos, 'Begin')
        $b = New-Object byte[] ([Math]::Min([long]$n, $taille - $pos))
        $lu = 0
        while ($lu -lt $b.Length) { $k = $flux.Read($b, $lu, $b.Length - $lu); if ($k -le 0) { break }; $lu += $k }
        return ,$b
    }
    function Hexa([long]$pos, [int]$n) {
        $b = Morceau $pos $n
        for ($i = 0; $i -lt $b.Length; $i += 16) {
            $m = $b[$i..([Math]::Min($i + 15, $b.Length - 1))]
            $h = ($m | ForEach-Object { $_.ToString('x2') }) -join ' '
            $a = -join ($m | ForEach-Object { if ($_ -ge 32 -and $_ -lt 127) { [char]$_ } else { '.' } })
            $r.Add(('{0:x10}  {1,-47}  {2}' -f ($pos + $i), $h, $a))
        }
    }
    function Entropie([long]$pos) {
        $b = Morceau $pos 16384
        $c = New-Object int[] 256
        foreach ($x in $b) { $c[$x]++ }
        $e = 0.0
        foreach ($x in $c) { if ($x) { $p = $x / $b.Length; $e -= $p * [Math]::Log($p, 2) } }
        return $e
    }

    $r.Add("Nom : $($info.Name)")
    $r.Add("Taille : $taille octets")
    Write-Host 'Calcul de l''empreinte...'
    $r.Add("SHA256 : $((Get-FileHash -LiteralPath $info.FullName -Algorithm SHA256).Hash)")
    $r.Add('--- Fichiers du même dossier')
    foreach ($f in (Get-ChildItem -LiteralPath $info.DirectoryName -File | Select-Object -First 50)) { $r.Add("$($f.Length)  $($f.Name)") }

    $r.Add('--- Entropie (8 = chiffré ou compressé)')
    $l = ''
    for ($i = 0; $i -lt 32; $i++) { $l += '{0:n2} ' -f (Entropie ([long]($taille * $i / 32))) }
    $r.Add($l)

    $sig = [ordered]@{
        LGU = 'LGU0'; RAR = "Rar!$([char]0x1a)$([char]7)"; ZIP = "PK$([char]3)$([char]4)"
        XZ = "$([char]0xfd)7zXZ$([char]0)"; BZIP2 = 'BZh91AY&SY'; SQUASHFS = 'hsqs'; UBI = 'UBI#'
        TAR = 'ustar'; ANDROID = 'ANDROID!'; ELF = "$([char]0x7f)ELF"
        UIMAGE = "$([char]0x27)$([char]5)$([char]0x19)V"; SPARSE = ":$([char]0xff)&$([char]0xed)"
    }
    $nb = @{}; $ou = @{}
    foreach ($k in $sig.Keys) { $nb[$k] = 0; $ou[$k] = New-Object Collections.Generic.List[long] }
    $bloc = 4MB
    for ([long]$pos = 0; $pos -lt $taille; $pos += $bloc) {
        Write-Progress -Activity 'Analyse' -PercentComplete ([int](100 * $pos / $taille))
        $t = $latin.GetString((Morceau $pos ($bloc + 15)))   # 15 octets de recouvrement
        foreach ($k in $sig.Keys) {
            $i = $t.IndexOf($sig[$k], [StringComparison]::Ordinal)
            while ($i -ge 0 -and $i -lt $bloc) {
                $nb[$k]++
                if ($ou[$k].Count -lt 20) { $ou[$k].Add($pos + $i) }
                $i = $t.IndexOf($sig[$k], $i + 1, [StringComparison]::Ordinal)
            }
        }
    }
    Write-Progress -Activity 'Analyse' -Completed
    $r.Add('--- Signatures trouvées')
    foreach ($k in $sig.Keys) { if ($nb[$k]) { $r.Add("$k : $($nb[$k]) fois, positions $($ou[$k] -join ', ')") } }

    $r.Add('--- Début du fichier'); Hexa 0 4096
    foreach ($p in $ou['LGU']) { if ($p -ge 4096) { $r.Add("--- En-tête LGU en $p"); Hexa $p 1088 } }
    $r.Add('--- Fin du fichier'); Hexa ([Math]::Max([long]0, $taille - 256)) 256

    $sortie = Join-Path $Dossier ('rapport-lgu-{0:yyyyMMdd-HHmmss}.txt' -f (Get-Date))
    [IO.File]::WriteAllLines($sortie, $r)
    Write-Host "TERMINÉ. Envoie ce fichier : $sortie" -ForegroundColor Cyan
    if ($env:OS -eq 'Windows_NT') { Start-Process explorer.exe "/select,`"$sortie`"" }
} catch {
    Write-Host "ERREUR : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally {
    if ($flux) { $flux.Close() }
}
