#Requires -Version 7.2
<#
    MamDeploy — déploiement MAM (Intune App Protection + accès conditionnel) par Microsoft Graph.
    Fonctionne sur le cloud public Microsoft (Global) et sur Bleu (cloud de confiance).
    Toutes les écritures passent par Invoke-MamGraph et respectent -WhatIf.
#>

Set-StrictMode -Version 1.0   # 1.0 : les clés JSON facultatives absentes valent $null

# ------------------------------------------------------------------ Clouds
$script:Clouds = @{
    Global = @{ Graph = 'https://graph.microsoft.com';   Login = 'https://login.microsoftonline.com'; MgEnvironment = 'Global' }
    Bleu   = @{ Graph = 'https://graph.svc.sovcloud.fr'; Login = 'https://login.sovcloud-identity.fr'; MgEnvironment = 'BleuCloud' }
}

$script:Session = $null      # @{ Mode; GraphBase; Token; TenantId; Cloud }
$script:Cache   = @{ Groups = @{}; Users = @{} }

$script:Scopes = @(
    'DeviceManagementApps.ReadWrite.All',
    'DeviceManagementServiceConfig.ReadWrite.All',
    'Policy.ReadWrite.ConditionalAccess',
    'Policy.Read.All',
    'Application.Read.All',
    'Group.ReadWrite.All',
    'User.Read.All'
)

# Champs en lecture seule à retirer avant un POST/PATCH
$script:ReadOnlyFields = @(
    'id', 'createdDateTime', 'lastModifiedDateTime', 'modifiedDateTime', 'version', 'isAssigned',
    'deployedAppCount', 'templateId', 'apps', 'assignments', 'deploymentSummary', 'priority',
    'deviceEnrollmentConfigurationType', '@odata.context', 'apps@odata.context', 'assignments@odata.context'
)

# ------------------------------------------------------------------ Connexion
function Get-MamCloud {
    <# 'BleuCloud' (nom de l'environnement Graph PowerShell) est accepté comme synonyme de 'Bleu'. #>
    [CmdletBinding()]
    param([ValidateSet('Global', 'Bleu', 'BleuCloud')][string]$Name = 'Bleu')
    if ($Name -eq 'BleuCloud') { $Name = 'Bleu' }
    $script:Clouds[$Name]
}

function Get-GitHubOidcToken {
    <# Jeton OIDC émis par GitHub Actions (permission id-token: write requise). #>
    [CmdletBinding()]
    param([string]$Audience = 'api://AzureADTokenExchange')
    if (-not $env:ACTIONS_ID_TOKEN_REQUEST_URL -or -not $env:ACTIONS_ID_TOKEN_REQUEST_TOKEN) {
        throw "Jeton OIDC GitHub indisponible : ajoutez 'permissions: id-token: write' au job."
    }
    $uri = "$($env:ACTIONS_ID_TOKEN_REQUEST_URL)&audience=$([uri]::EscapeDataString($Audience))"
    $r = Invoke-RestMethod -Uri $uri -Headers @{ Authorization = "Bearer $($env:ACTIONS_ID_TOKEN_REQUEST_TOKEN)" }
    $r.value
}

function Get-JwtClaims {
    <# Décode la charge utile d'un JWT (sans vérifier la signature) — pour diagnostic uniquement. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Jwt)
    $p = $Jwt.Split('.')[1].Replace('-', '+').Replace('_', '/')
    switch ($p.Length % 4) { 2 { $p += '==' } 3 { $p += '=' } }
    [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p)) | ConvertFrom-Json
}

function Connect-MamTenant {
    <#
    .SYNOPSIS  Ouvre la session Graph utilisée par toutes les fonctions du module.
    .PARAMETER Auth
        Existing        : réutilise la session Connect-MgGraph déjà ouverte (VM d'administration).
        Interactive     : Connect-MgGraph interactif (navigateur).
        ClientSecret    : application + secret (client credentials).
        FederatedGitHub : application + fédération d'identité GitHub Actions (OIDC, sans secret).
        AccessToken     : jeton Graph fourni.
    #>
    [CmdletBinding()]
    param(
        [ValidateSet('Global', 'Bleu', 'BleuCloud')][string]$Cloud = 'Bleu',
        [Parameter(Mandatory)][string]$TenantId,
        [ValidateSet('Existing', 'Interactive', 'ClientSecret', 'FederatedGitHub', 'AccessToken')][string]$Auth = 'Existing',
        [string]$ClientId,
        [securestring]$ClientSecret,
        [securestring]$AccessToken,
        [string]$GraphEndpoint,
        [string]$LoginEndpoint,
        [string]$FederationAudience = 'api://AzureADTokenExchange'
    )
    if ($Cloud -eq 'BleuCloud') { $Cloud = 'Bleu' }
    $c = Get-MamCloud $Cloud
    $graph = if ($GraphEndpoint) { $GraphEndpoint.TrimEnd('/') } else { $c.Graph }
    $login = if ($LoginEndpoint) { $LoginEndpoint.TrimEnd('/') } else { $c.Login }

    switch ($Auth) {
        'Existing' {
            $ctx = Get-MgContext -ErrorAction SilentlyContinue
            if (-not $ctx) { throw "Aucune session Connect-MgGraph ouverte. Connectez-vous ou utilisez -Auth Interactive." }
            if ($ctx.TenantId -ne $TenantId) { throw "La session Graph ouverte vise le tenant $($ctx.TenantId), pas $TenantId." }
            $mgEnv = if ($ctx.Environment) { Get-MgEnvironment -Name $ctx.Environment -ErrorAction SilentlyContinue }
            if ($mgEnv -and $mgEnv.GraphEndpoint -and $mgEnv.GraphEndpoint.TrimEnd('/') -ne $graph) {
                throw "La session Graph ouverte utilise l'environnement '$($ctx.Environment)' ($($mgEnv.GraphEndpoint)), pas $Cloud ($graph). Reconnectez-vous avec Connect-MgGraph -Environment $($c.MgEnvironment)."
            }
            $script:Session = @{ Mode = 'Sdk'; GraphBase = $graph; TenantId = $TenantId; Cloud = $Cloud; Account = $ctx.Account }
        }
        'Interactive' {
            # BleuCloud est intégré à Microsoft.Graph.Authentication 2.36.1+ ; ajouté ici pour les versions antérieures.
            if ($Cloud -ne 'Global' -and -not (Get-MgEnvironment -Name $c.MgEnvironment -ErrorAction SilentlyContinue)) {
                Add-MgEnvironment -Name $c.MgEnvironment -AzureADEndpoint $login -GraphEndpoint $graph | Out-Null
            }
            $cn = @{ Environment = $c.MgEnvironment; TenantId = $TenantId; Scopes = $script:Scopes; NoWelcome = $true; ErrorAction = 'Stop' }
            if ($ClientId) { $cn.ClientId = $ClientId }
            elseif ($Cloud -ne 'Global') {
                throw "Bleu n'accepte pas l'application Microsoft Graph PowerShell par défaut : passez -ClientId (application inscrite dans votre tenant Bleu)."
            }
            Connect-MgGraph @cn
            $script:Session = @{ Mode = 'Sdk'; GraphBase = $graph; TenantId = $TenantId; Cloud = $Cloud; Account = (Get-MgContext).Account }
        }
        'AccessToken' {
            if (-not $AccessToken) { throw '-AccessToken requis.' }
            $script:Session = @{ Mode = 'Rest'; GraphBase = $graph; TenantId = $TenantId; Cloud = $Cloud; Token = $AccessToken; Account = 'jeton fourni' }
        }
        default {
            if (-not $ClientId) { throw '-ClientId requis.' }
            $body = @{
                client_id  = $ClientId
                scope      = "$graph/.default"
                grant_type = 'client_credentials'
            }
            if ($Auth -eq 'ClientSecret') {
                if (-not $ClientSecret) { throw '-ClientSecret requis.' }
                $body.client_secret = [pscredential]::new('x', $ClientSecret).GetNetworkCredential().Password
            } else {
                $assertion = Get-GitHubOidcToken -Audience $FederationAudience
                $claims = Get-JwtClaims $assertion
                Write-Host "Jeton GitHub : sub = $($claims.sub)  (valeur à déclarer dans les identifiants fédérés de l'application)"
                $body.client_assertion_type = 'urn:ietf:params:oauth:client-assertion-type:jwt-bearer'
                $body.client_assertion      = $assertion
            }
            $tok = Invoke-RestMethod -Method Post -Uri "$login/$TenantId/oauth2/v2.0/token" -Body $body -ContentType 'application/x-www-form-urlencoded'
            $script:Session = @{
                Mode = 'Rest'; GraphBase = $graph; TenantId = $TenantId; Cloud = $Cloud
                Token = [System.Net.NetworkCredential]::new('', $tok.access_token).SecurePassword; Account = "application $ClientId"
            }
        }
    }
    $script:Cache = @{ Groups = @{}; Users = @{} }
    Write-Host "Connecté à $Cloud ($graph) — tenant $TenantId — $($script:Session.Account)"
}

function Set-MamSession {
    <# Injecte une session (tests unitaires). #>
    [CmdletBinding()]
    param([hashtable]$Session)
    $script:Session = $Session
    $script:Cache = @{ Groups = @{}; Users = @{} }
}

# ------------------------------------------------------------------ Appels Graph
function Invoke-MamGraph {
    [CmdletBinding()]
    param(
        [ValidateSet('GET', 'POST', 'PATCH', 'DELETE')][string]$Method = 'GET',
        [Parameter(Mandatory)][string]$Path,            # ex. 'beta/deviceAppManagement/iosManagedAppProtections'
        [object]$Body,
        [int]$MaxRetry = 4
    )
    if (-not $script:Session) { throw 'Pas de session : appelez Connect-MamTenant.' }
    $uri = if ($Path -match '^https://') { $Path } else { "$($script:Session.GraphBase)/$($Path.TrimStart('/'))" }
    $json = if ($null -ne $Body) { if ($Body -is [string]) { $Body } else { $Body | ConvertTo-Json -Depth 20 -Compress } } else { $null }

    for ($i = 0; ; $i++) {
        try {
            if ($script:Session.Mode -eq 'Sdk') {
                $p = @{ Method = $Method; Uri = $uri; OutputType = 'PSObject'; ErrorAction = 'Stop' }
                if ($json) { $p.Body = $json; $p.ContentType = 'application/json' }
                return Invoke-MgGraphRequest @p
            } else {
                $p = @{ Method = $Method; Uri = $uri; Authentication = 'Bearer'; Token = $script:Session.Token; ErrorAction = 'Stop' }
                if ($json) { $p.Body = [Text.Encoding]::UTF8.GetBytes($json); $p.ContentType = 'application/json; charset=utf-8' }
                return Invoke-RestMethod @p
            }
        } catch {
            $status = $null
            try { $status = [int]$_.Exception.Response.StatusCode } catch { Write-Verbose 'Code HTTP indisponible' }
            if ($status -in 429, 503, 504 -and $i -lt $MaxRetry) {
                Start-Sleep -Seconds ([math]::Pow(2, $i + 1))
                continue
            }
            $detail = if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $_.ErrorDetails.Message } else { $_.Exception.Message }
            throw "Graph $Method $Path a échoué ($status) : $detail"
        }
    }
}

function Get-MamGraphCollection {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    $all = [System.Collections.Generic.List[object]]::new()
    $next = $Path
    while ($next) {
        $r = Invoke-MamGraph -Path $next
        if ($r.PSObject.Properties['value']) { foreach ($v in @($r.value)) { $all.Add($v) } }
        $next = if ($r.PSObject.Properties['@odata.nextLink']) { $r.'@odata.nextLink' } else { $null }
    }
    $all.ToArray()   # déroulé : les appelants utilisent @(...)
}

# ------------------------------------------------------------------ Outils
function ConvertTo-MamHashtable {
    [CmdletBinding()]
    param([Parameter(ValueFromPipeline)]$InputObject)
    process {
        if ($null -eq $InputObject) { return $null }
        if ($InputObject -is [System.Collections.IDictionary]) {
            $h = [ordered]@{}; foreach ($k in $InputObject.Keys) { $h[$k] = ConvertTo-MamHashtable $InputObject[$k] }; return $h
        }
        if ($InputObject -is [System.Management.Automation.PSCustomObject]) {
            $h = [ordered]@{}; foreach ($p in $InputObject.PSObject.Properties) { $h[$p.Name] = ConvertTo-MamHashtable $p.Value }; return $h
        }
        if ($InputObject -is [System.Collections.IEnumerable] -and $InputObject -isnot [string]) {
            return , @($InputObject | ForEach-Object { ConvertTo-MamHashtable $_ })
        }
        $InputObject
    }
}

function Remove-MamReadOnlyField {
    [CmdletBinding()]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Object, [string[]]$Extra = @())
    $o = ConvertTo-MamHashtable $Object
    foreach ($f in ($script:ReadOnlyFields + $Extra)) { if ($o.Contains($f)) { $o.Remove($f) } }
    foreach ($k in @($o.Keys)) { if ($k -like '*@odata.*' -and $k -ne '@odata.type') { $o.Remove($k) } }
    $o
}

function Read-MamJson {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path $Path)) { throw "Fichier introuvable : $Path" }
    Get-Content $Path -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
}

function New-MamResult {
    param([string]$Kind, [string]$Name, [string]$Action, [string]$Id = '', [string]$Detail = '')
    [pscustomobject]@{ Kind = $Kind; Name = $Name; Action = $Action; Id = $Id; Detail = $Detail }
}

# ------------------------------------------------------------------ Résolution des références
function Resolve-MamGroupId {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$DisplayName)
    if ($script:Cache.Groups.ContainsKey($DisplayName)) { return $script:Cache.Groups[$DisplayName] }
    $f = [uri]::EscapeDataString("displayName eq '$($DisplayName.Replace("'", "''"))'")
    $r = @(Get-MamGraphCollection -Path "v1.0/groups?`$filter=$f&`$select=id,displayName")
    if ($r.Count -gt 1) { throw "Plusieurs groupes nommés '$DisplayName' : nom ambigu." }
    $id = if ($r.Count -eq 1) { $r[0].id } else { $null }
    if ($id) { $script:Cache.Groups[$DisplayName] = $id }
    $id
}

function Resolve-MamUserId {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$UserPrincipalName)
    if ($script:Cache.Users.ContainsKey($UserPrincipalName)) { return $script:Cache.Users[$UserPrincipalName] }
    try { $u = Invoke-MamGraph -Path "v1.0/users/$([uri]::EscapeDataString($UserPrincipalName))?`$select=id" } catch { $u = $null }
    $id = if ($u) { $u.id } else { $null }
    if ($id) { $script:Cache.Users[$UserPrincipalName] = $id }
    $id
}

function Resolve-MamPlaceholder {
    <#
        Remplace dans un objet les marqueurs {{group:Nom}} et {{user:UPN}} par les identifiants du tenant cible.
        En simulation (-AllowUnresolved), un groupe encore inexistant devient '<à créer:Nom>'.
    #>
    [CmdletBinding()]
    param($InputObject, [switch]$AllowUnresolved)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [string]) {
        if ($InputObject -match '^\{\{(group|user):(.+)\}\}$') {
            $kind = $Matches[1]; $name = $Matches[2]
            $id = if ($kind -eq 'group') { Resolve-MamGroupId $name } else { Resolve-MamUserId $name }
            if (-not $id) {
                if ($AllowUnresolved) { return "<à créer:$name>" }
                throw "Référence introuvable dans le tenant cible : $kind '$name'."
            }
            return $id
        }
        return $InputObject
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $h = [ordered]@{}
        foreach ($k in $InputObject.Keys) { $h[$k] = Resolve-MamPlaceholder $InputObject[$k] -AllowUnresolved:$AllowUnresolved }
        return $h
    }
    if ($InputObject -is [System.Collections.IEnumerable]) {
        return , @($InputObject | ForEach-Object { Resolve-MamPlaceholder $_ -AllowUnresolved:$AllowUnresolved })
    }
    $InputObject
}

# ------------------------------------------------------------------ Contrôles préalables
function Test-MamTenant {
    <# Lecture seule : état d'Intune et de l'accès conditionnel sur le tenant connecté. #>
    [CmdletBinding()]
    param()
    $state = [ordered]@{ IntuneSubscriptionState = $null; IntuneReadable = $false; ConditionalAccessReadable = $false; Errors = @() }
    try {
        $dm = Invoke-MamGraph -Path 'v1.0/deviceManagement?$select=id,subscriptionState'
        $state.IntuneSubscriptionState = $dm.subscriptionState
    } catch { $state.Errors += "deviceManagement : $_" }
    try {
        $null = Invoke-MamGraph -Path 'beta/deviceAppManagement/iosManagedAppProtections?$top=1&$select=id'
        $state.IntuneReadable = $true
    } catch { $state.Errors += "iosManagedAppProtections : $_" }
    try {
        $null = Invoke-MamGraph -Path 'v1.0/identity/conditionalAccess/policies?$top=1&$select=id'
        $state.ConditionalAccessReadable = $true
    } catch { $state.Errors += "conditionalAccess : $_" }
    [pscustomobject]$state
}

# ------------------------------------------------------------------ Groupes
function Deploy-MamGroup {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Definition)
    $name = $Definition.displayName
    $id = Resolve-MamGroupId $name
    if ($id) { return New-MamResult 'Groupe' $name 'Existant' $id }
    if (-not $Definition.create) {
        return New-MamResult 'Groupe' $name 'Manquant' '' 'Groupe attendu mais absent (non créé par le script)'
    }
    if (-not $PSCmdlet.ShouldProcess($name, 'Créer le groupe de sécurité')) {
        return New-MamResult 'Groupe' $name 'À créer'
    }
    $body = @{
        displayName = $name; mailNickname = ($name -replace '[^A-Za-z0-9\-_.]', '')
        mailEnabled = $false; securityEnabled = $true
        description = $Definition.description
    }
    $g = Invoke-MamGraph -Method POST -Path 'v1.0/groups' -Body $body
    $script:Cache.Groups[$name] = $g.id
    New-MamResult 'Groupe' $name 'Créé' $g.id
}

# ------------------------------------------------------------------ Protection des applications
function Get-MamAppProtectionEndpoint {
    param([Parameter(Mandatory)][string]$ODataType)
    switch ($ODataType) {
        '#microsoft.graph.iosManagedAppProtection'     { 'beta/deviceAppManagement/iosManagedAppProtections' }
        '#microsoft.graph.androidManagedAppProtection' { 'beta/deviceAppManagement/androidManagedAppProtections' }
        default { throw "Type de stratégie de protection non pris en charge : $ODataType" }
    }
}

function Deploy-MamAppProtection {
    <#
        Définition attendue : propriétés de la stratégie (beta) + 'targetApps' { appGroupType, apps[] }
        + 'assignments' { include = [noms de groupes], exclude = [noms de groupes] }.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Definition, [switch]$UpdateExisting)

    $def = ConvertTo-MamHashtable $Definition
    $name = $def.displayName
    $ep = Get-MamAppProtectionEndpoint $def.'@odata.type'
    $existing = @(Get-MamGraphCollection -Path "$ep`?`$select=id,displayName") | Where-Object displayName -eq $name | Select-Object -First 1

    $targetApps = $def.targetApps; $assign = $def.assignments
    $policy = Remove-MamReadOnlyField $def -Extra @('targetApps', 'assignments')

    $mobileIdType = if ($ep -like '*ios*') { '#microsoft.graph.iosMobileAppIdentifier' } else { '#microsoft.graph.androidMobileAppIdentifier' }
    $idProp = if ($ep -like '*ios*') { 'bundleId' } else { 'packageId' }
    $appsBody = @{
        appGroupType = $targetApps.appGroupType
        apps = @(@($targetApps.apps) | Where-Object { $_ } | ForEach-Object {
            @{ mobileAppIdentifier = @{ '@odata.type' = $mobileIdType; $idProp = $_ } }
        })
    }

    $sim = -not $PSCmdlet.ShouldProcess($name, $(if ($existing) { 'Mettre à jour la stratégie de protection' } else { 'Créer la stratégie de protection' }))
    $include = @(@($assign.include) | Where-Object { $_ } | ForEach-Object { Resolve-MamPlaceholder "{{group:$_}}" -AllowUnresolved:$sim })
    $exclude = @(@($assign.exclude) | Where-Object { $_ } | ForEach-Object { Resolve-MamPlaceholder "{{group:$_}}" -AllowUnresolved:$sim })
    if ($include.Count -eq 0) { throw "La stratégie '$name' n'a aucun groupe d'affectation : refus de l'affecter à tous." }

    if ($existing -and -not $UpdateExisting) {
        return New-MamResult 'Protection app' $name 'Existant' $existing.id 'Inchangé (utilisez -UpdateExisting pour réappliquer)'
    }
    if ($sim) {
        return New-MamResult 'Protection app' $name $(if ($existing) { 'À mettre à jour' } else { 'À créer' }) '' "$(@($appsBody.apps).Count) app(s) ; affectation : $($assign.include -join ', ')"
    }

    if ($existing) {
        $null = Invoke-MamGraph -Method PATCH -Path "$ep/$($existing.id)" -Body $policy
        $id = $existing.id; $action = 'Mis à jour'
    } else {
        $created = Invoke-MamGraph -Method POST -Path $ep -Body $policy
        $id = $created.id; $action = 'Créé'
    }
    $null = Invoke-MamGraph -Method POST -Path "$ep/$id/targetApps" -Body $appsBody
    $targets = @($include | ForEach-Object { @{ target = @{ '@odata.type' = '#microsoft.graph.groupAssignmentTarget'; groupId = $_ } } }) +
               @($exclude | ForEach-Object { @{ target = @{ '@odata.type' = '#microsoft.graph.exclusionGroupAssignmentTarget'; groupId = $_ } } })
    $null = Invoke-MamGraph -Method POST -Path "$ep/$id/assign" -Body @{ assignments = $targets }
    New-MamResult 'Protection app' $name $action $id "$(@($appsBody.apps).Count) app(s) ; affectation : $($assign.include -join ', ')"
}

# ------------------------------------------------------------------ Restrictions d'inscription
function Deploy-MamEnrollmentRestriction {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][System.Collections.IDictionary]$Definition, [switch]$UpdateExisting)
    $def = ConvertTo-MamHashtable $Definition
    $name = $def.displayName
    $ep = 'beta/deviceManagement/deviceEnrollmentConfigurations'
    $existing = @(Get-MamGraphCollection -Path $ep) | Where-Object displayName -eq $name | Select-Object -First 1
    $assign = $def.assignments
    $body = Remove-MamReadOnlyField $def -Extra @('assignments')

    if ($existing -and -not $UpdateExisting) { return New-MamResult 'Restriction inscription' $name 'Existant' $existing.id }
    if (-not $PSCmdlet.ShouldProcess($name, 'Créer/mettre à jour la restriction d''inscription')) {
        return New-MamResult 'Restriction inscription' $name $(if ($existing) { 'À mettre à jour' } else { 'À créer' }) '' "$($def.platformType) bloqué"
    }
    if ($existing) {
        $null = Invoke-MamGraph -Method PATCH -Path "$ep/$($existing.id)" -Body @{ '@odata.type' = $body.'@odata.type'; platformRestriction = $body.platformRestriction }
        $id = $existing.id; $action = 'Mis à jour'
    } else {
        $id = (Invoke-MamGraph -Method POST -Path $ep -Body $body).id; $action = 'Créé'
    }
    $target = if ($assign.allLicensedUsers) { @{ '@odata.type' = '#microsoft.graph.allLicensedUsersAssignmentTarget' } }
              else { @{ '@odata.type' = '#microsoft.graph.groupAssignmentTarget'; groupId = (Resolve-MamPlaceholder "{{group:$($assign.include[0])}}") } }
    $null = Invoke-MamGraph -Method POST -Path "$ep/$id/assign" -Body @{ enrollmentConfigurationAssignments = @(@{ target = $target }) }
    New-MamResult 'Restriction inscription' $name $action $id "$($def.platformType) bloqué"
}

# ------------------------------------------------------------------ Accès conditionnel
function Deploy-MamConditionalAccess {
    <#
        Applique l'état demandé (rapport uniquement par défaut) et ajoute systématiquement
        les exclusions brise-glace. Refuse un état « enabled » si aucune exclusion brise-glace n'est résolue.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Definition,
        [ValidateSet('ReportOnly', 'Enabled', 'Disabled', 'AsDefined')][string]$State = 'ReportOnly',
        [string[]]$BreakGlassGroups = @(),
        [string[]]$BreakGlassUsers = @(),
        [switch]$UpdateExisting
    )
    $def = ConvertTo-MamHashtable $Definition
    $name = $def.displayName
    $ep = 'v1.0/identity/conditionalAccess/policies'
    $existing = @(Get-MamGraphCollection -Path "$ep`?`$select=id,displayName,state") | Where-Object displayName -eq $name | Select-Object -First 1

    $def.state = switch ($State) {
        'ReportOnly' { 'enabledForReportingButNotEnforced' }
        'Enabled'    { 'enabled' }
        'Disabled'   { 'disabled' }
        default      { if ($def.state) { $def.state } else { 'enabledForReportingButNotEnforced' } }
    }
    $sim = -not $PSCmdlet.ShouldProcess($name, $(if ($existing) { "Mettre à jour la règle ($($def.state))" } else { "Créer la règle ($($def.state))" }))

    # Exclusions venant d'un autre tenant (ex. comptes d'urgence du tenant source) : ignorées si introuvables.
    $clean = Remove-MamReadOnlyField $def
    $dropped = @()
    foreach ($k in 'excludeGroups', 'excludeUsers') {
        if (-not $clean.conditions.users.Contains($k)) { continue }
        $clean.conditions.users[$k] = @(@($clean.conditions.users[$k]) | Where-Object { $_ } | ForEach-Object {
            if ($_ -match '^\{\{(group|user):(.+)\}\}$') {
                $id = if ($Matches[1] -eq 'group') { Resolve-MamGroupId $Matches[2] } else { Resolve-MamUserId $Matches[2] }
                if ($id) { $id } else { $dropped += $Matches[2] }
            } else { $_ }
        })
    }
    $resolved = Resolve-MamPlaceholder $clean -AllowUnresolved:$sim
    $users = $resolved.conditions.users
    foreach ($k in 'excludeGroups', 'excludeUsers', 'includeGroups', 'includeUsers') { if (-not $users.Contains($k)) { $users[$k] = @() } }
    $bgG = @($BreakGlassGroups | ForEach-Object { Resolve-MamPlaceholder "{{group:$_}}" -AllowUnresolved:$sim })
    $bgU = @($BreakGlassUsers  | ForEach-Object { Resolve-MamPlaceholder "{{user:$_}}"  -AllowUnresolved:$sim })
    $users.excludeGroups = @(@($users.excludeGroups) + $bgG | Where-Object { $_ } | Select-Object -Unique)
    $users.excludeUsers  = @(@($users.excludeUsers)  + $bgU | Where-Object { $_ } | Select-Object -Unique)
    foreach ($k in @($users.Keys)) { if (@($users[$k]).Count -eq 0) { $users.Remove($k) } }

    if (($bgG.Count + $bgU.Count) -eq 0) {
        throw "Aucune exclusion brise-glace résolue pour '$name' : déploiement refusé."
    }
    if ($existing -and -not $UpdateExisting) {
        return New-MamResult 'Accès conditionnel' $name 'Existant' $existing.id "État actuel : $($existing.state) (inchangé)"
    }
    $note = "État : $($def.state)" + $(if ($dropped) { " ; exclusions absentes ignorées : $($dropped -join ', ')" } else { '' })
    if ($sim) {
        return New-MamResult 'Accès conditionnel' $name $(if ($existing) { 'À mettre à jour' } else { 'À créer' }) '' $note
    }
    if ($existing) {
        $null = Invoke-MamGraph -Method PATCH -Path "$ep/$($existing.id)" -Body $resolved
        return New-MamResult 'Accès conditionnel' $name 'Mis à jour' $existing.id $note
    }
    $p = Invoke-MamGraph -Method POST -Path $ep -Body $resolved
    New-MamResult 'Accès conditionnel' $name 'Créé' $p.id $note
}

# ------------------------------------------------------------------ Orchestration
function Invoke-MamDeployment {
    <#
    .SYNOPSIS  Déploie un profil (config/profiles/*.json) sur le tenant connecté.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ProfilePath,
        [ValidateSet('ReportOnly', 'Enabled', 'Disabled', 'AsDefined')][string]$ConditionalAccessState = 'ReportOnly',
        [switch]$UpdateExisting,
        [switch]$SkipIntune
    )
    $profileDir = Split-Path (Resolve-Path $ProfilePath) -Parent
    $configRoot = Split-Path $profileDir -Parent
    $prof = Read-MamJson $ProfilePath
    $results = [System.Collections.Generic.List[object]]::new()
    $whatIf = -not $PSCmdlet.ShouldProcess("profil $($prof.name)", 'Déployer')

    Write-Host "== Profil : $($prof.name) — $($prof.description)"
    $pre = Test-MamTenant
    Write-Host "Intune : subscriptionState = $($pre.IntuneSubscriptionState) ; lecture des stratégies = $($pre.IntuneReadable)"
    $pre.Errors | ForEach-Object { Write-Warning $_ }
    $intuneOk = $pre.IntuneReadable -and -not $SkipIntune
    if (-not $intuneOk) { Write-Warning 'Intune non utilisable : les stratégies de protection et restrictions d''inscription sont ignorées.' }

    # 1. Groupes
    foreach ($g in @($prof.groups)) {
        try { $results.Add((Deploy-MamGroup -Definition $g -WhatIf:$whatIf)) }
        catch { $results.Add((New-MamResult 'Groupe' $g.displayName 'Échec' '' "$_")) }
    }
    $bg = $prof.breakGlass
    foreach ($n in @($bg.groups)) {
        if (-not $n) { continue }
        if (-not (Resolve-MamGroupId $n)) { $results.Add((New-MamResult 'Brise-glace' $n 'Manquant' '' 'Groupe brise-glace introuvable')) }
    }

    # 2. Protection des applications
    foreach ($rel in @($prof.appProtection)) {
        if (-not $rel) { continue }
        if ($rel -is [System.Collections.IDictionary]) {
            # Entrée { file, include, exclude } : l'affectation du profil remplace celle du fichier
            $def = Read-MamJson (Join-Path $configRoot $rel.file)
            if ($rel.Contains('include')) { $def.assignments = @{ include = @($rel.include); exclude = @($rel.exclude | Where-Object { $_ }) } }
        } else {
            $def = Read-MamJson (Join-Path $configRoot $rel)
        }
        if (-not $intuneOk) { $results.Add((New-MamResult 'Protection app' $def.displayName 'Ignoré' '' 'Intune non utilisable')); continue }
        try { $results.Add((Deploy-MamAppProtection -Definition $def -UpdateExisting:$UpdateExisting -WhatIf:$whatIf)) }
        catch { $results.Add((New-MamResult 'Protection app' $def.displayName 'Échec' '' "$_")) }
    }

    # 3. Restrictions d'inscription
    foreach ($rel in @($prof.enrollmentRestrictions)) {
        if (-not $rel) { continue }
        $def = Read-MamJson (Join-Path $configRoot $rel)
        if (-not $intuneOk) { $results.Add((New-MamResult 'Restriction inscription' $def.displayName 'Ignoré' '' 'Intune non utilisable')); continue }
        try { $results.Add((Deploy-MamEnrollmentRestriction -Definition $def -UpdateExisting:$UpdateExisting -WhatIf:$whatIf)) }
        catch { $results.Add((New-MamResult 'Restriction inscription' $def.displayName 'Échec' '' "$_")) }
    }

    # 4. Accès conditionnel
    $appOk = -not ($results | Where-Object { $_.Kind -eq 'Protection app' -and $_.Action -in 'Échec', 'Ignoré' })
    foreach ($rel in @($prof.conditionalAccess)) {
        if (-not $rel) { continue }
        $def = Read-MamJson (Join-Path $configRoot $rel)
        $state = $ConditionalAccessState
        $needsApp = @($def.grantControls.builtInControls) -contains 'compliantApplication'
        if ($needsApp -and -not $appOk -and $state -eq 'Enabled') {
            Write-Warning "$($def.displayName) exige une stratégie de protection absente : créée en rapport uniquement."
            $state = 'ReportOnly'
        }
        try {
            $results.Add((Deploy-MamConditionalAccess -Definition $def -State $state -BreakGlassGroups @($bg.groups | Where-Object { $_ }) `
                -BreakGlassUsers @($bg.users | Where-Object { $_ }) -UpdateExisting:$UpdateExisting -WhatIf:$whatIf))
        } catch { $results.Add((New-MamResult 'Accès conditionnel' $def.displayName 'Échec' '' "$_")) }
    }
    $results.ToArray()
}

function Export-MamReport {
    <# Tableau Markdown des résultats ; ajouté au résumé GitHub Actions si disponible. #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][object[]]$Results, [string]$Title = 'Déploiement MAM', [string]$Path)
    $icon = @{ 'Créé' = '🟢'; 'Mis à jour' = '🟢'; 'Existant' = '⚪'; 'À créer' = '🔵'; 'À mettre à jour' = '🔵'; 'Ignoré' = '🟠'; 'Manquant' = '🟠'; 'Échec' = '🔴' }
    $lines = @("## $Title", '', '| | Type | Nom | Action | Détail |', '|---|---|---|---|---|')
    foreach ($r in $Results) {
        $d = ($r.Detail -replace '\|', '/' -replace "`r?`n", ' ')
        if ($d.Length -gt 300) { $d = $d.Substring(0, 300) + '…' }
        $lines += "| $($icon[$r.Action]) | $($r.Kind) | $($r.Name) | $($r.Action) | $d |"
    }
    $md = $lines -join "`n"
    if ($Path) { Set-Content -Path $Path -Value $md -Encoding utf8 }
    if ($env:GITHUB_STEP_SUMMARY) { Add-Content -Path $env:GITHUB_STEP_SUMMARY -Value $md -Encoding utf8 }
    $md
}

# ------------------------------------------------------------------ Export depuis un tenant source
function ConvertTo-MamPortable {
    <# Remplace les GUID de groupes/utilisateurs par des marqueurs {{group:Nom}} / {{user:UPN}}. #>
    [CmdletBinding()]
    param($InputObject, [hashtable]$GroupNames, [hashtable]$UserNames)
    if ($null -eq $InputObject) { return $null }
    if ($InputObject -is [string]) {
        if ($GroupNames.ContainsKey($InputObject)) { return "{{group:$($GroupNames[$InputObject])}}" }
        if ($UserNames.ContainsKey($InputObject))  { return "{{user:$($UserNames[$InputObject])}}" }
        return $InputObject
    }
    if ($InputObject -is [System.Collections.IDictionary]) {
        $h = [ordered]@{}; foreach ($k in $InputObject.Keys) { $h[$k] = ConvertTo-MamPortable $InputObject[$k] $GroupNames $UserNames }; return $h
    }
    if ($InputObject -is [System.Collections.IEnumerable]) { return , @($InputObject | ForEach-Object { ConvertTo-MamPortable $_ $GroupNames $UserNames }) }
    $InputObject
}

function Export-MamConfiguration {
    <#
    .SYNOPSIS  Exporte depuis le tenant connecté les stratégies MAM et d'accès conditionnel au format du dépôt.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$OutputPath,
        [string[]]$ConditionalAccessPrefix = @('CA-'),
        [string[]]$AppProtectionPrefix = @('APP-'),
        [string]$ProfileName = 'export'
    )
    $null = New-Item -ItemType Directory -Force -Path (Join-Path $OutputPath 'app-protection'), (Join-Path $OutputPath 'conditional-access'), (Join-Path $OutputPath 'profiles')
    $groupNames = @{}; $userNames = @{}
    $nameOf = {
        param($id, $kind)
        if ($id -notmatch '^[0-9a-f-]{36}$') { return }
        if ($kind -eq 'group' -and -not $groupNames.ContainsKey($id)) {
            try { $groupNames[$id] = (Invoke-MamGraph -Path "v1.0/groups/$id`?`$select=displayName").displayName } catch { Write-Warning "Groupe $id introuvable" }
        }
        if ($kind -eq 'user' -and -not $userNames.ContainsKey($id)) {
            try { $userNames[$id] = (Invoke-MamGraph -Path "v1.0/users/$id`?`$select=userPrincipalName").userPrincipalName } catch { Write-Warning "Utilisateur $id introuvable" }
        }
    }
    $prof = [ordered]@{ name = $ProfileName; description = "Export du tenant $($script:Session.TenantId) le $(Get-Date -Format 'yyyy-MM-dd')"
        breakGlass = @{ groups = @(); users = @() }; groups = @(); appProtection = @(); enrollmentRestrictions = @(); conditionalAccess = @() }
    $pilotGroups = @{}

    foreach ($kind in 'ios', 'android') {
        $ep = "beta/deviceAppManagement/$($kind)ManagedAppProtections"
        foreach ($p in @(Get-MamGraphCollection -Path $ep)) {
            if (-not ($AppProtectionPrefix | Where-Object { $p.displayName -like "$_*" })) { continue }
            $full = Invoke-MamGraph -Path "$ep/$($p.id)?`$expand=apps,assignments"
            $h = ConvertTo-MamHashtable $full
            $idProp = if ($kind -eq 'ios') { 'bundleId' } else { 'packageId' }
            $apps = @($h.apps | ForEach-Object { $_.mobileAppIdentifier.$idProp } | Where-Object { $_ })
            $inc = @(); $exc = @()
            foreach ($a in @($h.assignments)) {
                $gid = $a.target.groupId; & $nameOf $gid 'group'
                if ($a.target.'@odata.type' -like '*exclusion*') { $exc += $groupNames[$gid] } else { $inc += $groupNames[$gid]; $pilotGroups[$groupNames[$gid]] = $true }
            }
            $clean = Remove-MamReadOnlyField $h -Extra @('roleScopeTagIds')
            $clean.'@odata.type' = "#microsoft.graph.$($kind)ManagedAppProtection"
            $clean.targetApps = [ordered]@{ appGroupType = $h.appGroupType; apps = $apps }
            $clean.assignments = [ordered]@{ include = $inc; exclude = $exc }
            $file = "app-protection/$($p.displayName -replace '[^\w\-]', '_').json"
            $clean | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $OutputPath $file) -Encoding utf8
            $prof.appProtection += $file
        }
    }

    foreach ($p in @(Get-MamGraphCollection -Path 'v1.0/identity/conditionalAccess/policies')) {
        if (-not ($ConditionalAccessPrefix | Where-Object { $p.displayName -like "$_*" })) { continue }
        $h = ConvertTo-MamHashtable $p
        foreach ($k in 'includeGroups', 'excludeGroups') { foreach ($id in @($h.conditions.users.$k)) { & $nameOf $id 'group' } }
        foreach ($k in 'includeUsers', 'excludeUsers') { foreach ($id in @($h.conditions.users.$k)) { & $nameOf $id 'user' } }
        $clean = ConvertTo-MamPortable (Remove-MamReadOnlyField $h) $groupNames $userNames
        $file = "conditional-access/$($p.displayName -replace '[^\w\-]', '_').json"
        $clean | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $OutputPath $file) -Encoding utf8
        $prof.conditionalAccess += $file
    }
    $prof.groups = @($pilotGroups.Keys | ForEach-Object { [ordered]@{ displayName = $_; create = $true; description = 'Groupe repris du tenant source' } })
    $prof | ConvertTo-Json -Depth 10 | Set-Content (Join-Path $OutputPath "profiles/$ProfileName.json") -Encoding utf8
    Write-Host "Export : $($prof.appProtection.Count) stratégie(s) de protection, $($prof.conditionalAccess.Count) règle(s) d'accès conditionnel → $OutputPath"
    Write-Warning 'Complétez breakGlass.groups / breakGlass.users dans le profil exporté avant tout déploiement.'
}

Export-ModuleMember -Function Connect-MamTenant, Set-MamSession, Invoke-MamGraph, Get-MamGraphCollection, Get-MamCloud,
    Get-GitHubOidcToken, Get-JwtClaims, Test-MamTenant, Resolve-MamGroupId, Resolve-MamUserId, Resolve-MamPlaceholder,
    Remove-MamReadOnlyField, ConvertTo-MamHashtable, Read-MamJson,
    Deploy-MamGroup, Deploy-MamAppProtection, Deploy-MamEnrollmentRestriction, Deploy-MamConditionalAccess,
    Invoke-MamDeployment, Export-MamReport, ConvertTo-MamPortable, Export-MamConfiguration
