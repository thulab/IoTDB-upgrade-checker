[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$TargetHome,

    [Parameter(Mandatory = $true)]
    [string]$DataBackupDir,

    [Parameter(Mandatory = $true)]
    [string]$ActivationBackupDir,

    [string]$SourceRoot = 'D:\timecodb',
    [string[]]$IncludeVersions,
    [string[]]$ExcludeVersions = @('2.0.9.4', 'V2.0.9.4'),
    [string]$SourceUser = 'root',
    [string]$SourcePassword = 'TimechoDB@2021',
    [string]$TargetUser = 'root',
    [string]$TargetPassword,
    [string]$CountSql = 'select count(*) from root',
    [string]$OutputRoot = (Join-Path $PSScriptRoot 'output')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if (-not $PSBoundParameters.ContainsKey('TargetPassword')) {
    $TargetPassword = $SourcePassword
}

function Test-TimechoHome {
    param([string]$Path)

    return (Test-Path -LiteralPath (Join-Path $Path 'conf') -PathType Container) -and
        (Test-Path -LiteralPath (Join-Path $Path 'sbin') -PathType Container)
}

function Find-TimechoHome {
    param([string]$VersionDir)

    if (Test-TimechoHome -Path $VersionDir) {
        return $VersionDir
    }

    $candidates = Get-ChildItem -LiteralPath $VersionDir -Directory -Recurse -ErrorAction SilentlyContinue |
        Where-Object { Test-TimechoHome -Path $_.FullName } |
        Sort-Object FullName

    if ($candidates) {
        return $candidates[0].FullName
    }

    return $null
}

$runner = Join-Path $PSScriptRoot 'invoke-upgrade-verify.ps1'
if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) {
    throw "Main script not found: $runner"
}

$versionDirs = Get-ChildItem -LiteralPath $SourceRoot -Directory |
    Where-Object { $_.Name -match '^2\.0\.' -or $_.Name -match '^V2\.0\.' } |
    Where-Object { $ExcludeVersions -notcontains $_.Name }

if ($IncludeVersions) {
    $versionDirs = $versionDirs | Where-Object { $IncludeVersions -contains $_.Name }
}

if (-not $versionDirs) {
    throw "No 2.0.x.x source versions found. SourceRoot=$SourceRoot"
}

foreach ($versionDir in ($versionDirs | Sort-Object Name)) {
    $sourceHome = Find-TimechoHome -VersionDir $versionDir.FullName
    if (-not $sourceHome) {
        Write-Warning "Skip $($versionDir.FullName), TimechoDB home not found."
        continue
    }

    Write-Host "Verifying version: $($versionDir.Name)"
    & $runner `
        -SourceHome $sourceHome `
        -TargetHome $TargetHome `
        -DataBackupDir $DataBackupDir `
        -ActivationBackupDir $ActivationBackupDir `
        -SourceUser $SourceUser `
        -SourcePassword $SourcePassword `
        -TargetUser $TargetUser `
        -TargetPassword $TargetPassword `
        -CountSql $CountSql `
        -SqlDialect tree `
        -OutputRoot $OutputRoot
}
