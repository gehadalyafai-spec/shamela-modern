param(
 [Parameter(Position=0)][string]$Scope = '30100',
 [Parameter(Position=1)][string]$Root = ''
)
$ErrorActionPreference = 'Stop'
if ($Scope -cne 'all' -and $Scope -notmatch '^[1-9][0-9]{0,8}$') { throw 'Use a positive book ID or all.' }
if (-not $Root) { $Root = $env:SHAMELA_ROOT }
if (-not $Root) { $Root = 'D:\shamela' }
$Root = (Resolve-Path -LiteralPath $Root).Path
$java = Join-Path $Root 'app\win\64\jre\2\bin\java.exe'
$jar = Join-Path $Root 'app\lucene\2\lucene-core-10.4.0.jar'
$index = Join-Path $Root 'database\store\page'
if (-not (Test-Path -LiteralPath $java -PathType Leaf)) { throw "Java not found: $java" }
if (-not (Test-Path -LiteralPath $jar -PathType Leaf)) { throw "Lucene 10.4.0 not found: $jar" }
if (-not (Test-Path -LiteralPath $index -PathType Container)) { throw "Index not found: $index" }
$reportDir = Join-Path $PSScriptRoot 'audit-reports'
[void][IO.Directory]::CreateDirectory($reportDir)
$report = Join-Path $reportDir ("index-{0}-{1}.tsv" -f $Scope,[Guid]::NewGuid().ToString('N'))
$temp = Join-Path ([IO.Path]::GetTempPath()) ('shamela-audit-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
try {
 $packed = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'bridge\IndexAudit.class.gz.b64')).Trim()
 $compressed = [Convert]::FromBase64String($packed)
 $inputStream = New-Object IO.MemoryStream(,$compressed)
 try {
  $gzip = New-Object IO.Compression.GZipStream($inputStream,[IO.Compression.CompressionMode]::Decompress)
  try {
   $output = New-Object IO.MemoryStream
   try { $gzip.CopyTo($output); $bytes = $output.ToArray() } finally { $output.Dispose() }
  } finally { $gzip.Dispose() }
 } finally { $inputStream.Dispose() }
 if ($bytes.Length -ne 10518) { throw 'Unexpected helper size' }
 [IO.File]::WriteAllBytes((Join-Path $temp 'IndexAudit.class'),$bytes)
 $classpath = $temp + ';' + (Split-Path -Parent $jar) + '\*'
 & $java '-Xmx512m' '-cp' $classpath IndexAudit '--self-test'
 if ($LASTEXITCODE -ne 0) { throw 'Self-test failed' }
 Write-Host "Scanning scope: $Scope (read-only). Close the original Shamela during its updates."
 & $java '-Xmx512m' '-cp' $classpath IndexAudit $index $report $Scope
 if ($LASTEXITCODE -ne 0) { throw 'Index audit failed; do not use an incomplete report.' }
 if (-not (Test-Path -LiteralPath $report -PathType Leaf)) { throw 'Report not produced' }
 if ((Get-Content -LiteralPath $report -Tail 1) -ne '# complete=true') { throw 'Incomplete report' }
 Get-Content -LiteralPath $report -TotalCount 8
 Get-Content -LiteralPath $report -Tail 2
 Write-Host "Report: $report"
} finally {
 Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
