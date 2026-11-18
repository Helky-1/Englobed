<#
.SYNOPSIS
  Diagnostique local : bitfield `state.watched` Stremio vs épisodes Cinemeta (même logique qu’EnglobeD).

.DESCRIPTION
  N’envoie tes identifiants qu’à api.strem.io / Cinemeta. Rien n’est uploadé ailleurs.
  Affiche pour une série (défaut MobLand tt31510819) ce que Stremio a en bibliothèque
  et ce que l’app déduirait comme épisodes « vu ».

.EXAMPLE
  .\scripts\dev\diagnose-stremio-watched.ps1
  .\scripts\dev\diagnose-stremio-watched.ps1 -SeriesId tt31510819 -Season 1
  .\scripts\dev\diagnose-stremio-watched.ps1 -AuthKey "xxxx"
#>
[CmdletBinding()]
param(
    [string]$SeriesId = "tt31510819",
    [int]$Season = 1,
    [string]$AuthKey,
    [string]$Email,
    [string]$Password,
    [string]$MetaUrl = "https://v3-cinemeta.strem.io/meta/series/{0}.json",
    [string]$ApiBase = "https://api.strem.io"
)

$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.IO.Compression

function Write-Section([string]$Title) {
    Write-Host ""
    Write-Host ("=== {0} ===" -f $Title) -ForegroundColor Cyan
}

function Invoke-StremioPost([string]$Path, [hashtable]$Body) {
    $uri = "{0}/{1}" -f $ApiBase.TrimEnd('/'), $Path.TrimStart('/')
    $json = ($Body | ConvertTo-Json -Compress -Depth 8)
    $resp = Invoke-RestMethod -Uri $uri -Method Post -Body $json -ContentType "application/json; charset=utf-8"
    if ($null -ne $resp.error -and $resp.error -ne $null) {
        $msg = $resp.error.message
        if (-not $msg) { $msg = ($resp.error | ConvertTo-Json -Compress) }
        throw "Stremio API: $msg"
    }
    if ($null -eq $resp.result) {
        throw "Réponse Stremio sans result ($Path)"
    }
    return $resp.result
}

function Get-AuthKeyInteractive {
    if ($AuthKey) { return $AuthKey.Trim() }

    Write-Host "Auth locale Stremio (rien n’est envoyé à Cursor / au chat)." -ForegroundColor Yellow
    Write-Host "1) Coller un authKey"
    Write-Host "2) Email + mot de passe (POST api.strem.io/api/login uniquement)"
    $choice = Read-Host "Choix [1/2]"
    if ($choice -eq "1") {
        $key = Read-Host "authKey"
        if ([string]::IsNullOrWhiteSpace($key)) { throw "authKey vide" }
        return $key.Trim()
    }

    $mail = if ($Email) { $Email } else { Read-Host "Email Stremio" }
    if ($Password) {
        $pass = $Password
    } else {
        $secure = Read-Host "Mot de passe" -AsSecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
        try {
            $pass = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
        } finally {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
        }
    }
    if ([string]::IsNullOrWhiteSpace($mail) -or [string]::IsNullOrWhiteSpace($pass)) {
        throw "Email / mot de passe requis"
    }

    $result = Invoke-StremioPost -Path "api/login" -Body @{
        email    = $mail.Trim()
        password = $pass
    }
    if (-not $result.authKey) { throw "Login OK mais authKey manquant" }
    Write-Host ("Connecté : {0}" -f ($(if ($result.user.email) { $result.user.email } else { $mail }))) -ForegroundColor Green
    return [string]$result.authKey
}

function Inflate-Zlib([byte[]]$Compressed) {
    if ($Compressed.Length -lt 6) { throw "blob zlib trop court" }
    $rawLen = $Compressed.Length - 6
    $raw = New-Object byte[] $rawLen
    [Array]::Copy($Compressed, 2, $raw, 0, $rawLen)
    $ms = New-Object System.IO.MemoryStream(,$raw)
    $ds = New-Object System.IO.Compression.DeflateStream($ms, [System.IO.Compression.CompressionMode]::Decompress)
    $out = New-Object System.IO.MemoryStream
    try {
        $ds.CopyTo($out)
    } finally {
        $ds.Dispose()
        $ms.Dispose()
    }
    return $out.ToArray()
}

function Parse-WatchedBitfield([string]$Raw) {
    if ([string]::IsNullOrWhiteSpace($Raw)) { return $null }
    $parts = $Raw.Split(':')
    if ($parts.Count -lt 3) { throw "watched invalide (< 3 segments): $Raw" }
    $dataPart = $parts[-1]
    $length = [int]$parts[-2]
    $anchor = ($parts[0..($parts.Count - 3)] -join ':')
    $compressed = [Convert]::FromBase64String($dataPart)
    $inflated = Inflate-Zlib $compressed
    $bitList = New-Object System.Collections.Generic.List[bool]
    foreach ($byte in $inflated) {
        for ($b = 0; $b -lt 8; $b++) {
            [void]$bitList.Add( ((($byte -shr $b) -band 1) -eq 1) )
        }
    }
    if ($length -gt 0 -and $bitList.Count -gt $length) {
        $trimmed = New-Object System.Collections.Generic.List[bool]
        for ($i = 0; $i -lt $length; $i++) { [void]$trimmed.Add($bitList[$i]) }
        $bitList = $trimmed
    }
    return [pscustomobject]@{
        AnchorVideoID = $anchor
        AnchorLength  = $length
        Bits          = $bitList.ToArray()
        Raw           = $Raw
    }
}

function Get-SeasonEpisode([string]$VideoId) {
    $parts = $VideoId.Split(':')
    if ($parts.Count -lt 2) { return $null }
    $ep = 0; $se = 0
    if (-not [int]::TryParse($parts[-1], [ref]$ep)) { return $null }
    if (-not [int]::TryParse($parts[-2], [ref]$se)) { return $null }
    return [pscustomobject]@{ Season = $se; Episode = $ep }
}

function Resolve-AnchorIndex([string]$AnchorVideoID, [string[]]$EpisodeIDs) {
    $exact = [Array]::IndexOf($EpisodeIDs, $AnchorVideoID)
    if ($exact -ge 0) { return $exact }
    $needle = Get-SeasonEpisode $AnchorVideoID
    if (-not $needle) { return -1 }
    for ($i = 0; $i -lt $EpisodeIDs.Count; $i++) {
        $se = Get-SeasonEpisode $EpisodeIDs[$i]
        if ($se -and $se.Season -eq $needle.Season -and $se.Episode -eq $needle.Episode) {
            return $i
        }
    }
    return -1
}

function Realign-Watched([object]$Parsed, [string[]]$EpisodeIDs) {
    $out = New-Object bool[] $EpisodeIDs.Count
    if (-not $Parsed -or $Parsed.AnchorLength -le 0) { return ,$out }
    $anchorIdx = Resolve-AnchorIndex $Parsed.AnchorVideoID $EpisodeIDs
    if ($anchorIdx -lt 0) { return ,$out }
    $offset = $Parsed.AnchorLength - $anchorIdx - 1
    for ($i = 0; $i -lt $EpisodeIDs.Count; $i++) {
        $prev = $i + $offset
        if ($prev -ge 0 -and $prev -lt $Parsed.Bits.Count) {
            $out[$i] = [bool]$Parsed.Bits[$prev]
        }
    }
    return ,$out
}

# --- main ---
Write-Section "Auth"
$key = Get-AuthKeyInteractive

Write-Section "Bibliothèque (datastoreGet)"
$library = Invoke-StremioPost -Path "api/datastoreGet" -Body @{
    authKey    = $key
    collection = "libraryItem"
    all        = $true
    ids        = @()
}
Write-Host ("Entrées bibliothèque : {0}" -f $library.Count)

$item = $library | Where-Object { $_._id -eq $SeriesId } | Select-Object -First 1
if (-not $item) {
    $guess = $library | Where-Object {
        $_.name -and ($_.name -match 'mobland' -or $_.name -match 'MobLand')
    } | Select-Object -First 5
    Write-Host "Série $SeriesId introuvable dans libraryItem." -ForegroundColor Red
    if ($guess) {
        Write-Host "Correspondances nom MobLand :"
        $guess | ForEach-Object { Write-Host ("  {0}  type={1}  name={2}" -f $_._id, $_.type, $_.name) }
    } else {
        Write-Host "Séries récentes (aperçu) :"
        $library |
            Where-Object { $_.type -eq 'series' -and -not $_.removed } |
            Sort-Object { $_.state.lastWatched } -Descending |
            Select-Object -First 15 |
            ForEach-Object { Write-Host ("  {0}  {1}" -f $_._id, $_.name) }
    }
    throw "Passe -SeriesId <id> avec l’id listé ci-dessus."
}

$state = $item.state
Write-Host ("_id          : {0}" -f $item._id)
Write-Host ("name         : {0}" -f $item.name)
Write-Host ("type         : {0}" -f $item.type)
Write-Host ("removed      : {0}" -f $item.removed)
Write-Host ("_mtime       : {0}" -f $item._mtime)
Write-Host ("video_id     : {0}" -f $state.video_id)
Write-Host ("flaggedWatched: {0}" -f $state.flaggedWatched)
Write-Host ("timesWatched : {0}" -f $state.timesWatched)
Write-Host ("timeOffset   : {0}" -f $state.timeOffset)
Write-Host ("duration     : {0}" -f $state.duration)
$watchedRaw = [string]$state.watched
if ([string]::IsNullOrWhiteSpace($watchedRaw) -or $watchedRaw -eq 'null') {
    Write-Host "state.watched : (vide / null)" -ForegroundColor Yellow
    Write-Host "→ Sur Stremio les coches épisode viennent de la bitfield. Sans elle, EnglobeD ne peut pas cocher S1." -ForegroundColor Yellow
    $parsed = $null
} else {
    Write-Host ("state.watched : {0}" -f $watchedRaw)
    try {
        $parsed = Parse-WatchedBitfield $watchedRaw
        Write-Host ("parse OK — ancre={0}  longueur={1}  bits={2}" -f `
            $parsed.AnchorVideoID, $parsed.AnchorLength, $parsed.Bits.Count) -ForegroundColor Green
    } catch {
        Write-Host ("parse ÉCHEC : {0}" -f $_.Exception.Message) -ForegroundColor Red
        $parsed = $null
    }
}

Write-Section ("Meta Cinemeta ({0})" -f $SeriesId)
$metaUri = $MetaUrl -f $SeriesId
$metaResp = Invoke-RestMethod -Uri $metaUri -Method Get
$videos = @($metaResp.meta.videos)
if (-not $videos -or $videos.Count -eq 0) { throw "Cinemeta : aucun video pour $SeriesId" }

$sorted = $videos | Sort-Object { [int]$_.season }, { [int]$_.episode }
$episodeIDs = @($sorted | ForEach-Object { [string]$_.id })
Write-Host ("Épisodes Cinemeta : {0}" -f $episodeIDs.Count)

$flags = Realign-Watched -Parsed $parsed -EpisodeIDs $episodeIDs
$anchorIdx = if ($parsed) { Resolve-AnchorIndex $parsed.AnchorVideoID $episodeIDs } else { -1 }
if ($parsed) {
    if ($anchorIdx -ge 0) {
        Write-Host ("Ancre trouvée index={0} id={1}" -f $anchorIdx, $episodeIDs[$anchorIdx]) -ForegroundColor Green
        if ($episodeIDs[$anchorIdx] -ne $parsed.AnchorVideoID) {
            Write-Host ("  (match S/E, id meta différent de l’ancre raw)" ) -ForegroundColor Yellow
        }
    } else {
        Write-Host ("Ancre INTROUVABLE dans Cinemeta : {0}" -f $parsed.AnchorVideoID) -ForegroundColor Red
        Write-Host "→ realign = tout false (bug historique / meta mismatch)." -ForegroundColor Red
    }
}

Write-Section ("Saison {0} — ce que l’app afficherait" -f $Season)
$rows = @()
for ($i = 0; $i -lt $sorted.Count; $i++) {
    $v = $sorted[$i]
    if ([int]$v.season -ne $Season) { continue }
    $played = [bool]$flags[$i]
    # Fallback lecteur : épisode courant terminé
    if (-not $played -and $state.video_id -eq $v.id) {
        $dur = [double]$state.duration
        $off = [double]$state.timeOffset
        if ([int]$state.flaggedWatched -gt 0 -or ($dur -gt 0 -and $off -ge $dur * 0.9)) {
            $played = $true
        }
    }
    $mark = if ($played) { "VU" } else { "—" }
    $title = if ($v.title) { $v.title } else { "" }
    $rows += [pscustomobject]@{
        Index = $i
        Id    = $v.id
        S     = [int]$v.season
        E     = [int]$v.episode
        App   = $mark
        Title = $title
    }
}

if ($rows.Count -eq 0) {
    Write-Host "Aucun épisode pour la saison $Season." -ForegroundColor Yellow
} else {
    $rows | Format-Table -AutoSize
    $vu = @($rows | Where-Object { $_.App -eq 'VU' }).Count
    Write-Host ("Résumé S{0} : {1}/{2} marqués VU par la logique app" -f $Season, $vu, $rows.Count)
}

Write-Section "Verdict"
if (-not $parsed) {
    Write-Host "FAIL data : pas de bitfield watched exploitable sur ce libraryItem." -ForegroundColor Red
} elseif ($anchorIdx -lt 0) {
    Write-Host "FAIL align : bitfield présente mais ancre absente des ids Cinemeta." -ForegroundColor Red
} elseif ((@($rows | Where-Object { $_.App -eq 'VU' }).Count) -eq 0 -and $rows.Count -gt 0) {
    Write-Host "FAIL affichage : bitfield parsée mais 0 épisode VU sur S$Season (bits/offset ?)." -ForegroundColor Red
    Write-Host ("  bits bruts (prefix) : {0}" -f (($parsed.Bits | ForEach-Object { if ($_) { '1' } else { '0' } }) -join ''))
} else {
    Write-Host "OK côté cloud/decode : des épisodes S$Season ressortent VU." -ForegroundColor Green
    Write-Host "Si l’app TV ne les montre pas : cache local / rebuild avec le correctif merge+clear." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "Astuce : copie tout le bloc ci-dessus (sans authKey) dans le chat pour analyse." -ForegroundColor DarkGray
