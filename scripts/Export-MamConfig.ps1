#Requires -Version 7.2
<#
.SYNOPSIS
    Exporte la configuration MAM d'un tenant source (par exemple un tenant de recette) au format du dépôt.
    Lecture seule : aucune modification du tenant source.

.DESCRIPTION
    Récupère les stratégies de protection d'application (préfixe APP- par défaut) et les règles d'accès
    conditionnel (préfixe CA- par défaut), remplace les identifiants de groupes et d'utilisateurs par des
    marqueurs {{group:Nom}} / {{user:UPN}}, et écrit un profil réutilisable par Deploy-Mam.ps1.

.EXAMPLE
    ./scripts/Export-MamConfig.ps1 -TenantId <tenant-source> -Cloud Global -Auth Interactive -OutputPath ./config/exports/source
    ./scripts/Deploy-Mam.ps1 -ProfileName ./config/exports/source/profiles/export.json -TenantId <tenant-cible> -Cloud Bleu
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TenantId,
    [ValidateSet('Global', 'Bleu', 'BleuCloud')][string]$Cloud = 'Global',
    [ValidateSet('Existing', 'Interactive', 'ClientSecret', 'FederatedGitHub', 'AccessToken')][string]$Auth = 'Interactive',
    [string]$ClientId,
    [securestring]$ClientSecret,
    [string]$OutputPath = (Join-Path (Split-Path $PSScriptRoot -Parent) "config/exports/$(Get-Date -Format 'yyyyMMdd-HHmm')"),
    [string[]]$ConditionalAccessPrefix = @('CA-'),
    [string[]]$AppProtectionPrefix = @('APP-'),
    [string]$ProfileName = 'export'
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/MamDeploy/MamDeploy.psm1') -Force
Connect-MamTenant -Cloud $Cloud -TenantId $TenantId -Auth $Auth -ClientId $ClientId -ClientSecret $ClientSecret
Export-MamConfiguration -OutputPath $OutputPath -ConditionalAccessPrefix $ConditionalAccessPrefix `
    -AppProtectionPrefix $AppProtectionPrefix -ProfileName $ProfileName
