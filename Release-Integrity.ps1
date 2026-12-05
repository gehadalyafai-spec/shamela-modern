param(
    [Parameter(Mandatory=$true)][ValidateSet('Create','Verify')][string]$Mode,
    [Parameter(Mandatory=$true)][string]$Root
)
$ErrorActionPreference = 'Stop'
try {
    $rootItem = Get-Item -LiteralPath $Root -Force
    if (-not $rootItem.PSIsContainer -or ($rootItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw 'Package root must be a real directory.'
    }
    $base = $rootItem.FullName.TrimEnd([char[]]@('\','/'))
    $manifestPath = Join-Path $base 'release-manifest.json'
    foreach ($required in @('shamela_modern.exe','flutter_windows.dll','release-version.txt','Release-Integrity.ps1','Verify-Release.cmd','Install-Studio.cmd','Launch-Studio.cmd')) {
        if (-not (Test-Path -LiteralPath (Join-Path $base $required) -PathType Leaf)) { throw "Required file missing: $required" }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $base 'data\flutter_assets') -PathType Container)) { throw 'Flutter assets directory missing.' }
    function Get-PackageFiles([string]$Directory) {
        foreach ($item in Get-ChildItem -LiteralPath $Directory -Force) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Reparse point not allowed: $($item.FullName)" }
            if ($item.PSIsContainer) { Get-PackageFiles $item.FullName }
            elseif ($item.FullName -ne $manifestPath) { $item }
        }
    }
    $files = @(Get-PackageFiles $base | Sort-Object FullName)
    if ($files.Count -gt 20000 -or $files.Count -eq 0) { throw 'Unexpected file count.' }
    $version = [IO.File]::ReadAllText((Join-Path $base 'release-version.txt')).Trim()
    if ($version -notmatch '^[0-9]+\.[0-9]+\.[0-9]+$') { throw 'Invalid release version.' }
    $actual = @{}
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($base.Length + 1).Replace('\','/')
        if ($actual.ContainsKey($relative)) { throw "Duplicate file path: $relative" }
        $actual[$relative] = $file
    }
    if (-not @($actual.Keys | Where-Object { $_ -like 'data/flutter_assets/*' }).Count) { throw 'Flutter assets directory is empty.' }
    if ($Mode -eq 'Create') {
        if (Test-Path -LiteralPath $manifestPath) { throw 'Manifest already exists; no replacement.' }
        $entries = @(
            foreach ($key in ($actual.Keys | Sort-Object)) {
                $file = $actual[$key]
                [ordered]@{path=$key;size=$file.Length;sha256=(Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()}
            }
        )
        $json = [ordered]@{schema=1;version=$version;algorithm='SHA256';files=$entries} | ConvertTo-Json -Depth 5
        $bytes = [Text.UTF8Encoding]::new($false).GetBytes($json)
        $stream = [IO.File]::Open($manifestPath,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
        try { $stream.Write($bytes,0,$bytes.Length); $stream.Flush() } finally { $stream.Dispose() }
        Write-Host "Manifest created for $version ($($entries.Count) files)."
    } else {
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) { throw 'Release manifest is missing.' }
        if ((Get-Item -LiteralPath $manifestPath).Length -gt 16MB) { throw 'Release manifest is too large.' }
        $manifest = [IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
        if ($manifest.schema -ne 1 -or $manifest.algorithm -ne 'SHA256' -or $manifest.version -ne $version) { throw 'Manifest format or release version does not match.' }
        $entries = @($manifest.files)
        if ($entries.Count -ne $actual.Count) { throw 'Package file count differs from manifest.' }
        $seen = @{}
        foreach ($entry in $entries) {
            $key = [string]$entry.path
            if ([string]::IsNullOrWhiteSpace($key) -or $seen.ContainsKey($key) -or -not $actual.ContainsKey($key)) { throw "Unexpected or duplicate path: $key" }
            if ([string]$entry.sha256 -notmatch '^[0-9a-fA-F]{64}$') { throw "Invalid SHA256: $key" }
            $seen[$key] = $true
            $file = $actual[$key]
            if ($file.Length -ne [long]$entry.size) { throw "File size mismatch: $key" }
            if ((Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash -ne [string]$entry.sha256) { throw "SHA256 mismatch: $key" }
        }
        Write-Host "Verified $version ($($entries.Count) files). This verifies integrity, not publisher authenticity."
    }
    exit 0
} catch {
    Write-Error $_.Exception.Message -ErrorAction Continue
    exit 1
}
