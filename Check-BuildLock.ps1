param(
    [Parameter(Mandatory=$true)][string]$Root,
    [Parameter(Mandatory=$true)][ValidateSet('Debug','Release')][string]$Configuration
)
$ErrorActionPreference = 'Stop'
try {
    foreach ($runner in @('desktop\build\windows\x64\runner','desktop\build\windows\runner')) {
        $target = [IO.Path]::GetFullPath((Join-Path $Root "$runner\$Configuration\shamela_modern.exe"))
        if (-not [IO.File]::Exists($target)) { continue }
        # Open without truncating or writing any data. Close immediately.
        try {
            $handle = [IO.File]::Open($target,[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::None)
            $handle.Dispose()
        } catch {
            Write-Host "Cannot write the existing executable: $target"
            Write-Host "Reason: $($_.Exception.Message)"
            foreach ($process in @(Get-Process -Name shamela_modern -ErrorAction SilentlyContinue)) {
                try {
                    if ($process.Path -eq $target) { Write-Host "Running application PID: $($process.Id)" }
                } catch { }
            }
            Write-Host 'Save your work and close the application, then retry. No process has been stopped.'
            exit 1
        }
    }
    exit 0
} catch {
    Write-Host "Unable to check build target: $($_.Exception.Message)"
    exit 1
}
