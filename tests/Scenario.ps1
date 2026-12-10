<#
    Scénarios communs aux tests Pester et au test hors ligne.
    Ils se basent sur le profil de la branche (config/profiles/*.json) : plateformes autorisées,
    nombre de stratégies, de règles et de restrictions. Les mêmes tests valident donc chaque branche.
#>
$script:Root = Split-Path $PSScriptRoot -Parent
$script:ProfilePath = @(Get-ChildItem (Join-Path $script:Root 'config/profiles') -Filter *.json)[0].FullName
$script:Prof = Read-MamJson $script:ProfilePath
$script:AllPlatforms = @('iOS', 'android')
$script:Blocked = @($script:AllPlatforms | Where-Object { $script:Prof.allowedPlatforms -notcontains $_ })
$script:TargetGroup = @($script:Prof.groups)[0].displayName
$script:BreakGlassGroup = @($script:Prof.breakGlass.groups)[0]

function Get-AppPlatform([System.Collections.IDictionary]$Policy) {
    if ($Policy.'@odata.type' -like '*ios*') { 'iOS' } else { 'android' }
}

function Invoke-ScenarioApply {
    $t = New-FakeTenant -Groups @($script:BreakGlassGroup); Install-FakeGraph $t
    $r = Invoke-MamDeployment -ProfilePath $script:ProfilePath -Confirm:$false
    [pscustomobject]@{ Tenant = $t; Results = $r }
}

function Test-BlockRule([hashtable]$Tenant, [string]$Platform) {
    [bool]($Tenant.CA.Values | Where-Object {
        @($_.conditions.platforms.includePlatforms) -contains $Platform -and
        @($_.grantControls.builtInControls) -contains 'block' -and
        @($_.conditions.users.includeUsers) -contains 'All' })
}

function Get-ScenarioChecks {
    <# Liste ordonnée de vérifications { Name; Test } exécutables par Pester ou par le test hors ligne. #>
    $checks = [System.Collections.Generic.List[object]]::new()
    $add = { param($n, $s) $checks.Add([pscustomobject]@{ Name = $n; Test = $s }) }

    & $add 'tous les fichiers JSON sont valides' {
        -not (Get-ChildItem (Join-Path $script:Root 'config') -Recurse -Filter *.json | Where-Object {
            try { $null = Get-Content $_.FullName -Raw | ConvertFrom-Json -AsHashtable; $false } catch { $true } })
    }
    & $add 'le profil ne référence que des fichiers existants' {
        $files = @($script:Prof.appProtection) + @($script:Prof.conditionalAccess) + @($script:Prof.enrollmentRestrictions) | Where-Object { $_ }
        -not ($files | ForEach-Object { if ($_ -is [System.Collections.IDictionary]) { $_.file } else { $_ } } |
            Where-Object { -not (Test-Path (Join-Path $script:Root "config/$_")) })
    }
    & $add 'toutes les règles sont livrées en rapport uniquement' {
        -not (Get-ChildItem (Join-Path $script:Root 'config/conditional-access') -Filter *.json |
            Where-Object { (Read-MamJson $_.FullName).state -ne 'enabledForReportingButNotEnforced' })
    }
    & $add 'aucune donnée propre à un tenant dans config/' {
        -not (Get-ChildItem (Join-Path $script:Root 'config') -Recurse -Filter *.json |
            Select-String -Pattern '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}|@[\w-]+\.(onmicrosoft|onsovcloud)\.')
    }
    & $add 'simulation : aucune écriture et aucun échec' {
        $t = New-FakeTenant -Groups @($script:BreakGlassGroup); Install-FakeGraph $t
        $r = Invoke-MamDeployment -ProfilePath $script:ProfilePath -WhatIf
        (Get-FakeWrites $t).Count -eq 0 -and -not ($r | Where-Object Action -eq 'Échec')
    }
    & $add 'application : aucun échec' {
        -not ((Invoke-ScenarioApply).Results | Where-Object Action -eq 'Échec')
    }
    & $add 'application : groupe cible créé' {
        (Invoke-ScenarioApply).Tenant.Groups.Values -contains $script:TargetGroup
    }
    & $add 'une stratégie de protection par plateforme autorisée, aucune pour les plateformes bloquées' {
        $t = (Invoke-ScenarioApply).Tenant
        $plats = @($t.Ios.Values) + @($t.Android.Values) | ForEach-Object { Get-AppPlatform $_ }
        (@($plats | Sort-Object) -join ',') -eq (@($script:Prof.allowedPlatforms | Sort-Object) -join ',')
    }
    & $add 'chaque stratégie cible des applications et le groupe cible' {
        $t = (Invoke-ScenarioApply).Tenant
        $gid = @($t.Groups.GetEnumerator() | Where-Object Value -eq $script:TargetGroup)[0].Key
        $ids = @($t.Ios.Keys) + @($t.Android.Keys)
        -not ($ids | Where-Object { @($t.Targets[$_].apps).Count -lt 5 -or $t.Assignments[$_].assignments[0].target.groupId -ne $gid })
    }
    & $add 'protection des applications exigée sur chaque plateforme autorisée' {
        $t = (Invoke-ScenarioApply).Tenant
        $rule = $t.CA.Values | Where-Object { @($_.grantControls.builtInControls) -contains 'compliantApplication' }
        (@($rule.conditions.platforms.includePlatforms | Sort-Object) -join ',') -eq (@($script:Prof.allowedPlatforms | Sort-Object) -join ',')
    }
    & $add 'chaque plateforme non autorisée est bloquée pour tous (accès et inscription)' {
        $t = (Invoke-ScenarioApply).Tenant
        $ok = $true
        foreach ($b in $script:Blocked) {
            if (-not (Test-BlockRule $t $b)) { $ok = $false }
            $pt = if ($b -eq 'iOS') { @('ios') } else { @('android', 'androidForWork') }
            foreach ($x in $pt) { if (-not ($t.Enrollment.Values | Where-Object platformType -eq $x)) { $ok = $false } }
        }
        $ok -and $t.Enrollment.Count -eq @($script:Prof.enrollmentRestrictions | Where-Object { $_ }).Count
    }
    & $add 'MFA, ActiveSync/héritée et plateformes non prises en charge couverts' {
        $t = (Invoke-ScenarioApply).Tenant
        [bool]($t.CA.Values | Where-Object { @($_.grantControls.builtInControls) -contains 'mfa' }) -and
        [bool]($t.CA.Values | Where-Object { @($_.conditions.clientAppTypes) -contains 'exchangeActiveSync' }) -and
        [bool]($t.CA.Values | Where-Object { @($_.conditions.platforms.excludePlatforms).Count -gt 0 })
    }
    & $add 'toutes les règles créées en rapport uniquement avec le groupe brise-glace exclu' {
        $t = (Invoke-ScenarioApply).Tenant
        $bg = @($t.Groups.GetEnumerator() | Where-Object Value -eq $script:BreakGlassGroup)[0].Key
        $t.CA.Count -eq @($script:Prof.conditionalAccess).Count -and
        -not ($t.CA.Values | Where-Object { $_.state -ne 'enabledForReportingButNotEnforced' -or $_.conditions.users.excludeGroups -notcontains $bg })
    }
    & $add 'idempotent : un second passage ne réécrit rien' {
        $s = Invoke-ScenarioApply; $n = (Get-FakeWrites $s.Tenant).Count
        $null = Invoke-MamDeployment -ProfilePath $script:ProfilePath -Confirm:$false
        (Get-FakeWrites $s.Tenant).Count -eq $n
    }
    & $add 'garde-fou : règles refusées sans groupe brise-glace' {
        $t = New-FakeTenant -Groups @(); Install-FakeGraph $t
        $null = Invoke-MamDeployment -ProfilePath $script:ProfilePath -Confirm:$false
        $t.CA.Count -eq 0
    }
    & $add 'garde-fou : Intune indisponible, protection ignorée et règle de protection maintenue en rapport uniquement' {
        $t = New-FakeTenant -IntuneUnavailable -Groups @($script:BreakGlassGroup); Install-FakeGraph $t
        $r = Invoke-MamDeployment -ProfilePath $script:ProfilePath -ConditionalAccessState Enabled -Confirm:$false 3>$null
        $app = $t.CA.Values | Where-Object { @($_.grantControls.builtInControls) -contains 'compliantApplication' }
        $mfa = $t.CA.Values | Where-Object { @($_.grantControls.builtInControls) -contains 'mfa' }
        -not ($r | Where-Object { $_.Kind -eq 'Protection app' -and $_.Action -ne 'Ignoré' }) -and
        $app.state -eq 'enabledForReportingButNotEnforced' -and $mfa.state -eq 'enabled'
    }
    & $add 'export puis redéploiement sur un autre tenant : configuration identique' {
        $s = Invoke-ScenarioApply
        $out = Join-Path ([IO.Path]::GetTempPath()) "mam-export-$([guid]::NewGuid().Guid.Substring(0, 8))"
        Export-MamConfiguration -OutputPath $out -ProfileName 'export' 3>$null 6>$null
        $exp = Read-MamJson (Join-Path $out 'profiles/export.json')
        $exp.breakGlass = @{ groups = @($script:BreakGlassGroup); users = @() }
        $exp | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $out 'profiles/export.json')
        $d = New-FakeTenant -Groups @($script:BreakGlassGroup); Install-FakeGraph $d
        $r = Invoke-MamDeployment -ProfilePath (Join-Path $out 'profiles/export.json') -Confirm:$false
        Remove-Item $out -Recurse -Force
        $srcApp = @($s.Tenant.Ios.Values) + @($s.Tenant.Android.Values) | Select-Object -First 1
        $dstApp = @($d.Ios.Values) + @($d.Android.Values) | Where-Object displayName -eq $srcApp.displayName
        -not ($r | Where-Object Action -eq 'Échec') -and $d.CA.Count -eq $s.Tenant.CA.Count -and
        ($d.Ios.Count + $d.Android.Count) -eq ($s.Tenant.Ios.Count + $s.Tenant.Android.Count) -and
        -not ($srcApp.Keys | Where-Object { "$($srcApp[$_])" -ne "$($dstApp[$_])" })
    }
    & $add 'rapport Markdown généré' {
        (Export-MamReport -Results (Invoke-ScenarioApply).Results -Title 'Test') -match '\| Accès conditionnel \|'
    }
    $checks.ToArray()
}
