#Requires -Version 7.2
<#
    Test hors ligne, sans Pester ni tenant : rejoue sur un faux tenant Graph les mêmes vérifications
    que les tests Pester (tests/Scenario.ps1), pour le profil de la branche.
        pwsh ./tests/Invoke-OfflineSmokeTest.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Import-Module (Join-Path $root 'src/MamDeploy/MamDeploy.psm1') -Force
. (Join-Path $PSScriptRoot 'FakeGraph.ps1')
. (Join-Path $PSScriptRoot 'Scenario.ps1')

Write-Host "Profil : $($script:Prof.name) — plateformes autorisées : $($script:Prof.allowedPlatforms -join ', ')"
$fail = 0
foreach ($c in Get-ScenarioChecks) {
    try {
        $ok = & $c.Test 6>$null 3>$null
        if ($ok) { Write-Host "  OK    $($c.Name)" -ForegroundColor Green } else { throw 'condition fausse' }
    } catch { $fail++; Write-Host "  ÉCHEC $($c.Name) — $_" -ForegroundColor Red }
}
if ($fail) { throw "$fail vérification(s) en échec" }
Write-Host "`nToutes les vérifications sont passées." -ForegroundColor Green
