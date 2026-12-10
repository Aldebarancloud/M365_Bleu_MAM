#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5' }

BeforeDiscovery {
    $root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'src/MamDeploy/MamDeploy.psm1') -Force
    . (Join-Path $PSScriptRoot 'FakeGraph.ps1')
    . (Join-Path $PSScriptRoot 'Scenario.ps1')
    $cases = Get-ScenarioChecks | ForEach-Object { @{ Name = $_.Name; Test = $_.Test.ToString() } }
    $profileName = $script:Prof.name
}

BeforeAll {
    $root = Split-Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'src/MamDeploy/MamDeploy.psm1') -Force
    . (Join-Path $PSScriptRoot 'FakeGraph.ps1')
    . (Join-Path $PSScriptRoot 'Scenario.ps1')
}

Describe 'Profil <profileName>' -ForEach @(@{ profileName = $profileName }) {
    It '<Name>' -TestCases $cases {
        param($Name, $Test)
        (& ([scriptblock]::Create($Test)) 6>$null 3>$null) | Should -BeTrue -Because $Name
    }
}

Describe 'Export portable' {
    It 'Remplace les GUID par des marqueurs' {
        $g = [guid]::NewGuid().Guid; $u = [guid]::NewGuid().Guid
        $o = ConvertTo-MamPortable @{ conditions = @{ users = @{ includeGroups = @($g); excludeUsers = @($u) } } } @{ $g = 'GRP-X' } @{ $u = 'a@b.c' }
        ($o.conditions.users.includeGroups -join ',') | Should -Be '{{group:GRP-X}}'
        ($o.conditions.users.excludeUsers -join ',') | Should -Be '{{user:a@b.c}}'
    }
}
