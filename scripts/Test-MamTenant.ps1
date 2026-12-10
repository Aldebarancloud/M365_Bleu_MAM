#Requires -Version 7.2
<#
.SYNOPSIS
    Contrôle en lecture seule qu'un tenant est prêt pour le déploiement MAM :
    état de l'abonnement Intune, lecture des stratégies de protection, lecture de l'accès conditionnel.
.EXAMPLE
    ./scripts/Test-MamTenant.ps1 -TenantId <tenant-id> -Cloud Bleu -Auth Existing
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$TenantId,
    [ValidateSet('Global', 'Bleu', 'BleuCloud')][string]$Cloud = 'Bleu',
    [ValidateSet('Existing', 'Interactive', 'ClientSecret', 'FederatedGitHub', 'AccessToken')][string]$Auth = 'Existing',
    [string]$ClientId,
    [securestring]$ClientSecret
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path (Split-Path $PSScriptRoot -Parent) 'src/MamDeploy/MamDeploy.psm1') -Force
Connect-MamTenant -Cloud $Cloud -TenantId $TenantId -Auth $Auth -ClientId $ClientId -ClientSecret $ClientSecret
$t = Test-MamTenant
$t | Format-List
if ($t.IntuneSubscriptionState -ne 'active' -or -not $t.IntuneReadable) {
    Write-Warning 'Intune n''est pas utilisable sur ce tenant : seules les règles d''accès conditionnel pourront être déployées.'
}
