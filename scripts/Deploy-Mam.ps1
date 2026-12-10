#Requires -Version 7.2
<#
.SYNOPSIS
    Déploie un profil MAM (groupes, protection des applications, restrictions d'inscription, accès conditionnel)
    sur un tenant Microsoft 365 public ou Bleu, par Microsoft Graph.

.DESCRIPTION
    Par défaut le script SIMULE (aucune écriture) et affiche ce qu'il ferait.
    Ajoutez -Apply pour écrire sur le tenant. Les règles d'accès conditionnel sont créées
    en « Rapport uniquement » sauf demande explicite (-ConditionalAccessState Enabled).

.EXAMPLE
    # Poste d'administration déjà connecté par Connect-MgGraph : simulation
    ./scripts/Deploy-Mam.ps1 -ProfileName best-practice -TenantId <tenant-id> -Cloud Bleu -Auth Existing

.EXAMPLE
    # Application réelle, règles en rapport uniquement
    ./scripts/Deploy-Mam.ps1 -ProfileName best-practice -TenantId <tenant-id> -Cloud Global -Auth Interactive -Apply

.EXAMPLE
    # Profil exporté depuis un autre tenant (voir Export-MamConfig.ps1)
    ./scripts/Deploy-Mam.ps1 -ProfileName ./config/exports/source/profiles/export.json -TenantId <tenant-id> -Auth Existing
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][Alias('Profile')][string]$ProfileName,   # nom d'un profil de config/profiles ou chemin d'un fichier profil
    [Parameter(Mandatory)][string]$TenantId,
    [ValidateSet('Global', 'Bleu', 'BleuCloud')][string]$Cloud,                # par défaut : valeur « cloud » du profil
    [ValidateSet('Existing', 'Interactive', 'ClientSecret', 'FederatedGitHub', 'AccessToken')][string]$Auth = 'Existing',
    [string]$ClientId,
    [securestring]$ClientSecret,
    [ValidateSet('ReportOnly', 'Enabled', 'Disabled', 'AsDefined')][string]$ConditionalAccessState = 'ReportOnly',
    [switch]$Apply,
    [switch]$UpdateExisting,
    [switch]$SkipIntune,
    [string]$ReportPath = (Join-Path ([IO.Path]::GetTempPath()) 'mam-deploy-report.md')
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'src/MamDeploy/MamDeploy.psm1') -Force

$profilePath = if (Test-Path $ProfileName) { $ProfileName } else { Join-Path $root "config/profiles/$ProfileName.json" }
$prof = Read-MamJson $profilePath
if (-not $Cloud) { $Cloud = if ($prof.cloud) { $prof.cloud } else { 'Bleu' } }

if (-not $ClientSecret -and $env:MAM_CLIENT_SECRET) { $ClientSecret = [System.Net.NetworkCredential]::new('', $env:MAM_CLIENT_SECRET).SecurePassword }
if (-not $ClientId -and $env:MAM_CLIENT_ID) { $ClientId = $env:MAM_CLIENT_ID }

if ($ConditionalAccessState -eq 'Enabled' -and $Apply) {
    Write-Warning 'Les règles d''accès conditionnel seront ACTIVÉES (blocage réel des utilisateurs ciblés).'
}

Connect-MamTenant -Cloud $Cloud -TenantId $TenantId -Auth $Auth -ClientId $ClientId -ClientSecret $ClientSecret

$mode = if ($Apply) { 'APPLICATION' } else { 'SIMULATION (aucune écriture ; ajoutez -Apply pour écrire)' }
Write-Host "Mode : $mode — accès conditionnel : $ConditionalAccessState"

$results = Invoke-MamDeployment -ProfilePath $profilePath -ConditionalAccessState $ConditionalAccessState `
    -UpdateExisting:$UpdateExisting -SkipIntune:$SkipIntune -WhatIf:(-not $Apply)

$results | Format-Table Kind, Name, Action, Detail -AutoSize -Wrap | Out-String -Width 220 | Write-Host
$null = Export-MamReport -Results $results -Title "Déploiement MAM — profil $($prof.name) — $Cloud — $mode" -Path $ReportPath
Write-Host "Rapport : $ReportPath"

if ($results | Where-Object Action -eq 'Échec') { throw 'Au moins une étape a échoué : voir le rapport.' }
