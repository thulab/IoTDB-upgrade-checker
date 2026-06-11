[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SourceHome,

    [Parameter(Mandatory = $true)]
    [string]$TargetHome,

    [Parameter(Mandatory = $true)]
    [string]$DataBackupDir,

    [Parameter(Mandatory = $true)]
    [string]$ActivationBackupDir,

    [string]$SourceHost = '127.0.0.1',
    [int]$SourcePort = 6667,
    [string]$TargetHost = '127.0.0.1',
    [int]$TargetPort = 6667,
    [string]$SourceUser = 'root',
    [string]$SourcePassword = 'root',
    [string]$TargetUser = 'root',
    [string]$TargetPassword,
    [string]$CountSql = 'select count(*) from root',
    [ValidateSet('tree', 'table')]
    [string]$SqlDialect = 'tree',
    [int]$StartupTimeoutSec = 180,
    [int]$ShutdownTimeoutSec = 60,
    [string]$OutputRoot = (Join-Path $PSScriptRoot 'output'),
    [switch]$KeepTargetRunning
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $PSBoundParameters.ContainsKey('TargetPassword')) {
    $TargetPassword = $SourcePassword
}

function Resolve-NormalizedPath {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path
    )

    return [System.IO.Path]::GetFullPath(
        [System.IO.Path]::Combine((Get-Location).Path, $Path)
    )
}

function Get-TimechoLayout {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Home
    )

    $resolvedHome = Resolve-NormalizedPath -Path $Home
    if (-not (Test-Path -LiteralPath $resolvedHome -PathType Container)) {
        throw "Directory not found: $resolvedHome"
    }

    $modernStart = Join-Path $resolvedHome 'sbin\windows\start-standalone.bat'
    $legacyStart = Join-Path $resolvedHome 'sbin\start-standalone.bat'

    if (Test-Path -LiteralPath $modernStart -PathType Leaf) {
        return [pscustomobject]@{
            Home               = $resolvedHome
            Family             = '2.x'
            StartScript        = $modernStart
            StopScript         = (Join-Path $resolvedHome 'sbin\windows\stop-standalone.bat')
            CliScript          = (Join-Path $resolvedHome 'sbin\windows\start-cli.bat')
            DataDir            = (Join-Path $resolvedHome 'data')
            SupportsSqlDialect = $true
        }
    }

    if (Test-Path -LiteralPath $legacyStart -PathType Leaf) {
        return [pscustomobject]@{
            Home               = $resolvedHome
            Family             = '1.3'
            StartScript        = $legacyStart
            StopScript         = (Join-Path $resolvedHome 'sbin\stop-standalone.bat')
            CliScript          = (Join-Path $resolvedHome 'sbin\start-cli.bat')
            DataDir            = (Join-Path $resolvedHome 'data')
            SupportsSqlDialect = $false
        }
    }

    throw "Unsupported TimechoDB layout: $resolvedHome"
}

function Test-TcpPort {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Host,

        [Parameter(Mandatory = $true)]
        [int]$Port
    )

    $client = New-Object System.Net.Sockets.TcpClient
    try {
        $async = $client.BeginConnect($Host, $Port, $null, $null)
        if (-not $async.AsyncWaitHandle.WaitOne(1000, $false)) {
            return $false
        }

        $client.EndConnect($async)
        return $true
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}

function Invoke-CliCommand {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Layout,

        [Parameter(Mandatory = $true)]
        [string]$Host,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [Parameter(Mandatory = $true)]
        [string]$User,

        [Parameter(Mandatory = $true)]
        [string]$Password,

        [Parameter(Mandatory = $true)]
        [string]$Command,

        [Parameter(Mandatory = $true)]
        [string]$SqlDialect
    )

    if (-not (Test-Path -LiteralPath $Layout.CliScript -PathType Leaf)) {
        throw "CLI script not found: $($Layout.CliScript)"
    }

    $arguments = @(
        '-h', $Host,
        '-p', "$Port",
        '-u', $User,
        '-pw', $Password
    )

    if ($Layout.SupportsSqlDialect) {
        $arguments += @('-sql_dialect', $SqlDialect)
    }

    $arguments += @('-e', $Command)

    $output = & $Layout.CliScript @arguments 2>&1 | Out-String
    $exitCode = if ($null -ne $LASTEXITCODE) { $LASTEXITCODE } else { 0 }

    return [pscustomobject]@{
        ExitCode = $exitCode
        Output   = $output.Trim()
    }
}

function Wait-TimechoReady {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Layout,

        [Parameter(Mandatory = $true)]
        [string]$Host,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [Parameter(Mandatory = $true)]
        [string]$User,

        [Parameter(Mandatory = $true)]
        [string]$Password,

        [Parameter(Mandatory = $true)]
        [string]$SqlDialect,

        [Parameter(Mandatory = $true)]
        [int]$TimeoutSec
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $lastOutput = ''

    while ((Get-Date) -lt $deadline) {
        if (Test-TcpPort -Host $Host -Port $Port) {
            $result = Invoke-CliCommand -Layout $Layout -Host $Host -Port $Port -User $User -Password $Password -Command 'show version' -SqlDialect $SqlDialect
            $lastOutput = $result.Output
            if ($result.ExitCode -eq 0 -and $result.Output -notmatch 'Exception|ERROR|Failed|refused') {
                return
            }
        }

        Start-Sleep -Seconds 5
    }

    throw "Timed out waiting for TimechoDB to start. Last output:`n$lastOutput"
}

function Wait-TimechoStopped {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Host,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [Parameter(Mandatory = $true)]
        [int]$TimeoutSec
    )

    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (-not (Test-TcpPort -Host $Host -Port $Port)) {
            return
        }

        Start-Sleep -Seconds 3
    }

    throw ("Timed out waiting for port {0}:{1} to close." -f $Host, $Port)
}

function Start-Timecho {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Layout
    )

    if (-not (Test-Path -LiteralPath $Layout.StartScript -PathType Leaf)) {
        throw "Start script not found: $($Layout.StartScript)"
    }

    Write-Host "Starting instance: $($Layout.Home)"
    & $Layout.StartScript | Out-Null
}

function Stop-Timecho {
    param(
        [Parameter(Mandatory = $true)]
        [pscustomobject]$Layout,

        [Parameter(Mandatory = $true)]
        [string]$Host,

        [Parameter(Mandatory = $true)]
        [int]$Port,

        [Parameter(Mandatory = $true)]
        [int]$TimeoutSec
    )

    if (-not (Test-Path -LiteralPath $Layout.StopScript -PathType Leaf)) {
        Write-Warning "Stop script not found, skip stop: $($Layout.StopScript)"
        return
    }

    if (-not (Test-TcpPort -Host $Host -Port $Port)) {
        return
    }

    Write-Host "Stopping instance: $($Layout.Home)"
    & $Layout.StopScript | Out-Null
    Wait-TimechoStopped -Host $Host -Port $Port -TimeoutSec $TimeoutSec
}

function Convert-CliOutputToComparableText {
    param(
        [Parameter(Mandatory = $true)]
        [string]$CliOutput
    )

    $comparableLines = New-Object System.Collections.Generic.List[string]

    foreach ($line in ($CliOutput -split "`r?`n")) {
        $trimmed = $line.Trim()
        if ($trimmed -like '|*|') {
            $cells = $trimmed.Trim('|').Split('|') | ForEach-Object { $_.Trim() }
            $comparableLines.Add(($cells -join "`t"))
            continue
        }

        if ($trimmed -like 'Total line number*') {
            $comparableLines.Add($trimmed)
        }
    }

    return ($comparableLines -join [Environment]::NewLine).Trim()
}

function Backup-And-CopyData {
    param(
        [Parameter(Mandatory = $true)]
        [string]$DataBackupDir,

        [Parameter(Mandatory = $true)]
        [string]$TargetDataDir
    )

    if (-not (Test-Path -LiteralPath $DataBackupDir -PathType Container)) {
        throw "Data backup directory not found: $DataBackupDir"
    }

    $targetParent = Split-Path -Parent $TargetDataDir
    if (-not (Test-Path -LiteralPath $targetParent -PathType Container)) {
        throw "Target home directory not found: $targetParent"
    }

    if (Test-Path -LiteralPath $TargetDataDir -PathType Container) {
        $backupName = "data_backup_{0}" -f (Get-Date -Format 'yyyyMMdd_HHmmss')
        $backupDir = Join-Path $targetParent $backupName
        Write-Host "Backing up target data directory to: $backupDir"
        Rename-Item -LiteralPath $TargetDataDir -NewName $backupName
    }

    Write-Host "Copying data directory: $DataBackupDir -> $TargetDataDir"
    Copy-Item -LiteralPath $DataBackupDir -Destination $TargetDataDir -Recurse -Force
}

function Backup-And-CopyActivationFiles {
    param(
        [Parameter(Mandatory = $true)]
        [string]$ActivationBackupDir,

        [Parameter(Mandatory = $true)]
        [string]$TargetHome
    )

    $resolvedActivationBackupDir = Resolve-NormalizedPath -Path $ActivationBackupDir
    if (-not (Test-Path -LiteralPath $resolvedActivationBackupDir -PathType Container)) {
        throw "Activation backup directory not found: $resolvedActivationBackupDir"
    }

    $sourceActivationDir = Join-Path $resolvedActivationBackupDir 'activation'
    $sourceEnvFile = Join-Path $resolvedActivationBackupDir '.env'
    $targetActivationDir = Join-Path $TargetHome 'activation'
    $targetEnvFile = Join-Path $TargetHome '.env'
    $timestamp = Get-Date -Format 'yyyyMMdd_HHmmss'

    if (-not (Test-Path -LiteralPath $sourceActivationDir -PathType Container)) {
        throw "Activation directory not found in backup path: $sourceActivationDir"
    }

    if (-not (Test-Path -LiteralPath $sourceEnvFile -PathType Leaf)) {
        throw ".env file not found in backup path: $sourceEnvFile"
    }

    if (Test-Path -LiteralPath $targetActivationDir -PathType Container) {
        $targetActivationBackupName = "activation_backup_{0}" -f $timestamp
        Write-Host "Backing up target activation directory to: $(Join-Path $TargetHome $targetActivationBackupName)"
        Rename-Item -LiteralPath $targetActivationDir -NewName $targetActivationBackupName
    }

    if (Test-Path -LiteralPath $targetEnvFile -PathType Leaf) {
        $targetEnvBackupName = ".env.backup_{0}" -f $timestamp
        Write-Host "Backing up target .env file to: $(Join-Path $TargetHome $targetEnvBackupName)"
        Rename-Item -LiteralPath $targetEnvFile -NewName $targetEnvBackupName
    }

    Write-Host "Copying activation directory: $sourceActivationDir -> $targetActivationDir"
    Copy-Item -LiteralPath $sourceActivationDir -Destination $targetActivationDir -Recurse -Force

    Write-Host "Copying .env file: $sourceEnvFile -> $targetEnvFile"
    Copy-Item -LiteralPath $sourceEnvFile -Destination $targetEnvFile -Force
}

function Ensure-OutputDirectory {
    param(
        [Parameter(Mandatory = $true)]
        [string]$BaseDir,

        [Parameter(Mandatory = $true)]
        [string]$SourceHomePath
    )

    if (-not (Test-Path -LiteralPath $BaseDir -PathType Container)) {
        New-Item -ItemType Directory -Path $BaseDir -Force | Out-Null
    }

    $versionName = Split-Path -Leaf (Split-Path -Parent $SourceHomePath)
    if ([string]::IsNullOrWhiteSpace($versionName)) {
        $versionName = Split-Path -Leaf $SourceHomePath
    }

    $runDir = Join-Path $BaseDir ("{0}_{1}" -f $versionName, (Get-Date -Format 'yyyyMMdd_HHmmss'))
    New-Item -ItemType Directory -Path $runDir -Force | Out-Null
    return $runDir
}

if (-not $env:JAVA_HOME) {
    throw 'JAVA_HOME is not set.'
}

$sourceLayout = Get-TimechoLayout -Home $SourceHome
$targetLayout = Get-TimechoLayout -Home $TargetHome
$runOutputDir = Ensure-OutputDirectory -BaseDir (Resolve-NormalizedPath -Path $OutputRoot) -SourceHomePath $sourceLayout.Home
$resolvedDataBackupDir = Resolve-NormalizedPath -Path $DataBackupDir
$resolvedActivationBackupDir = Resolve-NormalizedPath -Path $ActivationBackupDir

Write-Host "Output directory: $runOutputDir"

$report = [ordered]@{
    SourceHome   = $sourceLayout.Home
    TargetHome   = $targetLayout.Home
    DataBackupDir = $resolvedDataBackupDir
    ActivationBackupDir = $resolvedActivationBackupDir
    SourceFamily = $sourceLayout.Family
    TargetFamily = $targetLayout.Family
    CountSql     = $CountSql
    SqlDialect   = $SqlDialect
    StartTime    = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    Result       = 'RUNNING'
}

try {
    Stop-Timecho -Layout $targetLayout -Host $TargetHost -Port $TargetPort -TimeoutSec $ShutdownTimeoutSec
    Stop-Timecho -Layout $sourceLayout -Host $SourceHost -Port $SourcePort -TimeoutSec $ShutdownTimeoutSec

    Start-Timecho -Layout $sourceLayout
    Wait-TimechoReady -Layout $sourceLayout -Host $SourceHost -Port $SourcePort -User $SourceUser -Password $SourcePassword -SqlDialect $SqlDialect -TimeoutSec $StartupTimeoutSec

    $sourceCount = Invoke-CliCommand -Layout $sourceLayout -Host $SourceHost -Port $SourcePort -User $SourceUser -Password $SourcePassword -Command $CountSql -SqlDialect $SqlDialect
    $sourceComparable = Convert-CliOutputToComparableText -CliOutput $sourceCount.Output
    Set-Content -LiteralPath (Join-Path $runOutputDir 'source_count_raw.txt') -Value $sourceCount.Output -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $runOutputDir 'source_count_normalized.txt') -Value $sourceComparable -Encoding UTF8

    if ($sourceCount.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($sourceComparable)) {
        throw "Source version count SQL failed. Output:`n$($sourceCount.Output)"
    }

    Stop-Timecho -Layout $sourceLayout -Host $SourceHost -Port $SourcePort -TimeoutSec $ShutdownTimeoutSec
    Backup-And-CopyData -DataBackupDir $resolvedDataBackupDir -TargetDataDir $targetLayout.DataDir
    Backup-And-CopyActivationFiles -ActivationBackupDir $resolvedActivationBackupDir -TargetHome $targetLayout.Home

    Start-Timecho -Layout $targetLayout
    Wait-TimechoReady -Layout $targetLayout -Host $TargetHost -Port $TargetPort -User $TargetUser -Password $TargetPassword -SqlDialect $SqlDialect -TimeoutSec $StartupTimeoutSec

    $targetCount = Invoke-CliCommand -Layout $targetLayout -Host $TargetHost -Port $TargetPort -User $TargetUser -Password $TargetPassword -Command $CountSql -SqlDialect $SqlDialect
    $targetComparable = Convert-CliOutputToComparableText -CliOutput $targetCount.Output
    Set-Content -LiteralPath (Join-Path $runOutputDir 'target_count_raw.txt') -Value $targetCount.Output -Encoding UTF8
    Set-Content -LiteralPath (Join-Path $runOutputDir 'target_count_normalized.txt') -Value $targetComparable -Encoding UTF8

    if ($targetCount.ExitCode -ne 0 -or [string]::IsNullOrWhiteSpace($targetComparable)) {
        throw "Target version count SQL failed. Output:`n$($targetCount.Output)"
    }

    if ($sourceComparable -ceq $targetComparable) {
        $report.Result = 'PASS'
        Write-Host 'Verification passed: source and target count results match.'
    }
    else {
        $report.Result = 'FAIL'
        Write-Warning 'Verification failed: source and target count results differ.'
        Compare-Object -ReferenceObject ($sourceComparable -split "`r?`n") -DifferenceObject ($targetComparable -split "`r?`n") |
            Out-File -LiteralPath (Join-Path $runOutputDir 'count_diff.txt') -Encoding UTF8
    }

    $report.SourceCountFile = Join-Path $runOutputDir 'source_count_normalized.txt'
    $report.TargetCountFile = Join-Path $runOutputDir 'target_count_normalized.txt'
}
catch {
    $report.Result = 'ERROR'
    $report.Error = $_.Exception.Message
    throw
}
finally {
    if (-not $KeepTargetRunning) {
        try {
            Stop-Timecho -Layout $targetLayout -Host $TargetHost -Port $TargetPort -TimeoutSec $ShutdownTimeoutSec
        }
        catch {
            Write-Warning "Failed to stop target instance: $($_.Exception.Message)"
        }
    }

    $report.EndTime = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    $reportPath = Join-Path $runOutputDir 'report.json'
    $report | ConvertTo-Json | Set-Content -LiteralPath $reportPath -Encoding UTF8
    Write-Host "Report file: $reportPath"
}
