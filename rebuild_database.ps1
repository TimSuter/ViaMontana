<#
.SYNOPSIS
    Rebuilds the ViaMontana hiking graph, hut-to-hut routes database, and PT access routes.

.EXAMPLE
    .\rebuild_database.ps1
    .\rebuild_database.ps1 -Clean
    .\rebuild_database.ps1 -Clean -SimplifyToleranceM 10 -RebuildGraph
#>
[CmdletBinding()]
param(
    [double]$SimplifyToleranceM = 20.0,
    [double]$MinHours = 1.0,
    [double]$MaxHours = 18.0,
    [string]$InclusionCsv = "hut_inclusion.csv",
    [switch]$RebuildGraph,
    [switch]$Clean
)

$ErrorActionPreference = "Stop"
$RepoRoot = $PSScriptRoot
$Python = Join-Path $RepoRoot ".venv\Scripts\python.exe"

if (-not (Test-Path $Python)) {
    throw "Virtual environment Python not found at '$Python'."
}

$powerHelper = Add-Type -MemberDefinition @'
[DllImport("kernel32.dll", CharSet = CharSet.Auto, SetLastError = true)]
public static extern uint SetThreadExecutionState(uint esFlags);
'@ -Name "ViaMontanaPowerState" -Namespace "Win32" -PassThru

$ES_CONTINUOUS = [uint32]2147483648          # 0x80000000
$ES_CONTINUOUS_SYSTEM = [uint32]2147483649   # 0x80000001 (ES_CONTINUOUS | ES_SYSTEM_REQUIRED)

function Invoke-Step {
    param(
        [string]$Label,
        [string[]]$Arguments
    )

    Write-Host ""
    Write-Host "============================================================" -ForegroundColor Cyan
    Write-Host $Label -ForegroundColor Cyan
    Write-Host "Command: .venv\Scripts\python.exe $($Arguments -join ' ')" -ForegroundColor DarkGray
    Write-Host "============================================================" -ForegroundColor Cyan

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $Python @Arguments
    $exitCode = $LASTEXITCODE
    $sw.Stop()

    if ($exitCode -ne 0) {
        throw "Step failed with exit code $exitCode after $($sw.Elapsed.ToString('hh\:mm\:ss')): $Label"
    }

    Write-Host "Completed in $($sw.Elapsed.ToString('hh\:mm\:ss'))." -ForegroundColor Green
}

$totalSw = [System.Diagnostics.Stopwatch]::StartNew()
$currentProcess = [System.Diagnostics.Process]::GetCurrentProcess()
$originalPriority = $currentProcess.PriorityClass
$awakeActive = $false

Push-Location $RepoRoot
try {
    # Prevent Windows from sleeping while still allowing the screen to lock/turn off.
    if ($powerHelper::SetThreadExecutionState($ES_CONTINUOUS_SYSTEM) -ne 0) {
        $awakeActive = $true
        Write-Host "System sleep inhibited for the duration of this rebuild." -ForegroundColor DarkGray
    }
    try {
        $currentProcess.PriorityClass = [System.Diagnostics.ProcessPriorityClass]::AboveNormal
        Write-Host "Process priority set to AboveNormal (inherited by Python steps)." -ForegroundColor DarkGray
    }
    catch {
        Write-Host "Could not raise process priority; continuing with default priority." -ForegroundColor DarkYellow
    }

    $targetDb = Join-Path $RepoRoot "data\viamontana.sqlite"
    $backupDb = Join-Path $RepoRoot "data\viamontana.sqlite.bak"
    $buildDb = if ($Clean) { Join-Path $RepoRoot "data\viamontana.sqlite.new" } else { $targetDb }

    if ($Clean -and (Test-Path $buildDb)) {
        Remove-Item -LiteralPath $buildDb -Force
    }

    $fillArgs = @(
        "fill_hiking_route_database.py",
        "--inclusion-csv", $InclusionCsv,
        "--database", $buildDb,
        "--min-hours", $MinHours,
        "--max-hours", $MaxHours,
        "--simplify-tolerance-m", $SimplifyToleranceM
    )
    if ($RebuildGraph) {
        $fillArgs += "--rebuild-graph"
    }

    Invoke-Step -Label "Step 1/3: Rebuild graph & fill hut-to-hut routes DB" -Arguments $fillArgs

    Invoke-Step -Label "Step 2/3: Compute public-transport access candidates" -Arguments @(
        "-m", "research.compute_pt_access_candidates"
    )

    Invoke-Step -Label "Step 3/3: Export public-transport access routes into SQLite" -Arguments @(
        "-m", "research.export_pt_access_routes",
        "--database", $buildDb,
        "--simplify-tolerance-m", $SimplifyToleranceM
    )

    if ($Clean) {
        if (Test-Path $targetDb) {
            Move-Item -LiteralPath $targetDb -Destination $backupDb -Force
            Write-Host "Backed up previous database to $backupDb" -ForegroundColor DarkGray
        }
        Move-Item -LiteralPath $buildDb -Destination $targetDb -Force
        Write-Host "Activated clean database at $targetDb" -ForegroundColor Green
    }

    $totalSw.Stop()
    Write-Host ""
    Write-Host "All 3 rebuild steps succeeded in $($totalSw.Elapsed.ToString('hh\:mm\:ss'))." -ForegroundColor Green
}
finally {
    if ($awakeActive) {
        [void]$powerHelper::SetThreadExecutionState($ES_CONTINUOUS)
    }
    try {
        $currentProcess.PriorityClass = $originalPriority
    }
    catch {}
    Pop-Location
}
