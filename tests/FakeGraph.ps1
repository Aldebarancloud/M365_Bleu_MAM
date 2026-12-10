<#
    Faux tenant Graph en mémoire, injecté dans le module à la place d'Invoke-MamGraph.
    Utilisé par les tests Pester et par le test hors ligne (tests/Invoke-OfflineSmokeTest.ps1).
#>
function New-FakeTenant {
    param([switch]$IntuneUnavailable, [string[]]$Groups = @('GRP-BreakGlass'), [string[]]$Users = @())
    $t = @{
        IntuneUnavailable = [bool]$IntuneUnavailable
        Calls = [System.Collections.Generic.List[object]]::new()
        Groups = @{}; Users = @{}
        Ios = @{}; Android = @{}; Enrollment = @{}; CA = @{}
        Targets = @{}; Assignments = @{}
    }
    foreach ($g in $Groups) { $t.Groups[[guid]::NewGuid().Guid] = $g }
    foreach ($u in $Users) { $t.Users[[guid]::NewGuid().Guid] = $u }
    $t
}

function Install-FakeGraph {
    param([Parameter(Mandatory)][hashtable]$Tenant)
    Set-MamSession @{ Mode = 'Rest'; GraphBase = 'https://graph.fake'; TenantId = 'fake'; Cloud = 'Bleu'; Account = 'test' }
    $m = Get-Module MamDeploy
    & $m { param($t) $script:FakeTenant = $t } $Tenant
    & $m {
        function script:Invoke-MamGraph {
            param([string]$Method = 'GET', [string]$Path, [object]$Body, [int]$MaxRetry = 0)
            $t = $script:FakeTenant
            $t.Calls.Add([pscustomobject]@{ Method = $Method; Path = $Path; Body = $Body })
            $p = ($Path -replace '^https://graph\.fake/', '')
            $obj = { param($h) [pscustomobject]$h }
            $full = { param($k, $v) $o = [ordered]@{ id = $k }; foreach ($e in $v.GetEnumerator()) { $o[$e.Key] = $e.Value }; [pscustomobject]$o }
            $list = { param($store) [pscustomobject]@{ value = @($store.GetEnumerator() | ForEach-Object { & $full $_.Key $_.Value }) } }
            $new = [guid]::NewGuid().Guid

            if ($t.IntuneUnavailable -and $p -match 'deviceAppManagement|deviceManagement') { throw "Graph $Method $Path a échoué (403) : Forbidden" }
            switch -Regex ($p) {
                '^v1\.0/deviceManagement\?' { return & $obj @{ id = 'dm'; subscriptionState = 'active' } }
                '^v1\.0/groups\?\$filter=(.+?)&' {
                    $name = ([uri]::UnescapeDataString($Matches[1]) -replace "^displayName eq '(.*)'$", '$1') -replace "''", "'"
                    $hit = @($t.Groups.GetEnumerator() | Where-Object Value -eq $name | ForEach-Object { [pscustomobject]@{ id = $_.Key; displayName = $_.Value } })
                    return [pscustomobject]@{ value = $hit }
                }
                '^v1\.0/groups$' { $t.Groups[$new] = $Body.displayName; return & $obj @{ id = $new } }
                '^v1\.0/groups/([0-9a-f-]+)' { return & $obj @{ displayName = $t.Groups[$Matches[1]] } }
                '^v1\.0/users/(.+?)\?' {
                    $upn = [uri]::UnescapeDataString($Matches[1])
                    $k = @($t.Users.GetEnumerator() | Where-Object { $_.Value -eq $upn -or $_.Key -eq $upn } | Select-Object -First 1)
                    if (-not $k) { throw 'Graph GET users a échoué (404)' }
                    return & $obj @{ id = $k[0].Key; userPrincipalName = $k[0].Value }
                }
                '^beta/deviceAppManagement/(ios|android)ManagedAppProtections(.*)$' {
                    $store = if ($Matches[1] -eq 'ios') { $t.Ios } else { $t.Android }
                    $rest = $Matches[2]
                    if ($Method -eq 'GET' -and ($rest -eq '' -or $rest.StartsWith('?'))) { return & $list $store }
                    if ($Method -eq 'POST' -and $rest -eq '') { $store[$new] = $Body; return & $obj @{ id = $new } }
                    if ($Method -eq 'GET' -and $rest -match '^/([0-9a-f-]+)\?\$expand') {
                        $id = $Matches[1]; $o = & $full $id $store[$id]
                        $o | Add-Member apps @($t.Targets[$id].apps) -Force
                        $o | Add-Member assignments @($t.Assignments[$id].assignments) -Force
                        return $o
                    }
                    if ($rest -match '^/([0-9a-f-]+)/targetApps$') { $t.Targets[$Matches[1]] = $Body; return $null }
                    if ($rest -match '^/([0-9a-f-]+)/assign$') { $t.Assignments[$Matches[1]] = $Body; return $null }
                    if ($Method -eq 'PATCH' -and $rest -match '^/([0-9a-f-]+)$') { $store[$Matches[1]] = $Body; return $null }
                }
                '^beta/deviceManagement/deviceEnrollmentConfigurations(.*)$' {
                    $rest = $Matches[1]
                    if ($Method -eq 'GET') { return & $list $t.Enrollment }
                    if ($Method -eq 'POST' -and $rest -eq '') { $t.Enrollment[$new] = $Body; return & $obj @{ id = $new } }
                    if ($rest -match '/assign$') { return $null }
                    if ($Method -eq 'PATCH') { return $null }
                }
                '^v1\.0/identity/conditionalAccess/policies(.*)$' {
                    $rest = $Matches[1]
                    if ($Method -eq 'GET') { return & $list $t.CA }
                    if ($Method -eq 'POST') { $t.CA[$new] = $Body; return & $obj @{ id = $new } }
                    if ($Method -eq 'PATCH' -and $rest -match '^/([0-9a-f-]+)$') { $t.CA[$Matches[1]] = $Body; return $null }
                }
            }
            throw "FakeGraph : appel non prévu $Method $p"
        }
    }
}

function Get-FakeWrites {
    param([hashtable]$Tenant)
    @($Tenant.Calls | Where-Object Method -ne 'GET')
}
