<#
.SYNOPSIS
    Checks whether the current machine satisfies a project's development
    environment requirements.

.DESCRIPTION
    envcheck validates:

      - Installed software
      - Software versions
      - Environment variables
      - Required files
      - TCP connectivity

    By default, envcheck is read-only.

    When -Bootstrap is specified, missing software with a configured Winget
    package can optionally be installed.

    Version mismatches are reported but are NOT automatically remediated in
    V0.1.

.PARAMETER Config
    Optional path to an envcheck JSON configuration file.

    If omitted, envcheck looks for:

        .\envcheck.json

    If that file does not exist, the embedded configuration is used.

.PARAMETER Bootstrap
    Enables optional Winget remediation for missing software.

    This does not automatically install anything. Each installation is
    prompted unless -Yes is also specified.

.PARAMETER Yes
    Automatically authorizes configured Winget installations and accepts
    any required Winget source and package agreements.

    Has no effect unless -Bootstrap is also specified.

.PARAMETER NonInteractive
    Prevents envcheck from prompting for input.

    When combined with -Bootstrap without -Yes, installations are skipped.

.PARAMETER CompareEnvA
    Path to the first .env configuration file (Environment A) for comparison
    and drift detection mode. Must be used with -CompareEnvB.

.PARAMETER CompareEnvB
    Path to the second .env configuration file (Environment B) for comparison
    and drift detection mode. Must be used with -CompareEnvA.

.PARAMETER CompareFilter
    Optional category filter(s) for displayed rows in .env comparison mode.
    Valid values: All, MissingFromA, MissingFromB, Different, EmptyVsPopulated,
    Identical. Defaults to All.

.PARAMETER RevealKeys
    Optional list of exact variable names whose values may be revealed in
    .env comparison mode. All other values remain masked as ********.

.EXAMPLE
    .\envcheck.ps1

.EXAMPLE
    .\envcheck.ps1 -Config .\envcheck.json

.EXAMPLE
    .\envcheck.ps1 -Bootstrap

.EXAMPLE
    .\envcheck.ps1 -Bootstrap -Yes

.EXAMPLE
    .\envcheck.ps1 -Bootstrap -NonInteractive -Yes

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod -CompareFilter Different,MissingFromB

.EXAMPLE
    .\envcheck.ps1 -CompareEnvA .\.env.dev -CompareEnvB .\.env.prod -RevealKeys APP_ENV

#>

[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Config,
    [switch]$Bootstrap,
    [switch]$Yes,
    [switch]$NonInteractive,
    [string]$CompareEnvA,
    [string]$CompareEnvB,
    [ValidateSet('All', 'MissingFromA', 'MissingFromB', 'Different', 'EmptyVsPopulated', 'Identical')]
    [string[]]$CompareFilter = @('All'),
    [string[]]$RevealKeys = @()

)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'


# ============================================================================
# Embedded configuration
# ============================================================================

$EmbeddedConfig = @{
    Name         = 'Development Environment'
    Software     = @()
    Environment  = @()
    Files        = @()
    Connectivity = @()
}


# ============================================================================
# Runtime state
# ============================================================================

$script:Results = [System.Collections.Generic.List[object]]::new()
$script:DefaultWingetSource = 'winget'


# ============================================================================
# General helpers
# ============================================================================

<#
.SYNOPSIS
    Retrieves a named value from an envcheck configuration object.

.DESCRIPTION
    Provides uniform access to configuration values regardless of whether the
    configuration came from the embedded PowerShell hashtable or an external
    JSON file converted to a PSCustomObject.

    Returns the supplied default value when the object, property, or value
    does not exist.
#>
function Get-ConfigValue {
    param(
        [Parameter(Mandatory)]
        [object]$Object,

        [Parameter(Mandatory)]
        [string]$Name,

        [object]$Default = $null
    )

    if ($null -eq $Object) {
        return $Default
    }

    # Embedded configuration uses PowerShell hashtables.
    if ($Object -is [System.Collections.IDictionary]) {
        if ($Object.Contains($Name)) {
            return $Object[$Name]
        }

        return $Default
    }

    # JSON configuration is converted into PSCustomObject instances.
    $property = $Object.PSObject.Properties[$Name]

    if ($null -eq $property) {
        return $Default
    }

    if ($null -eq $property.Value) {
        return $Default
    }

    return $property.Value
}


<#
.SYNOPSIS
    Returns the property names present on a hashtable or PSCustomObject.
#>
function Get-ConfigPropertyNames {
    param(
        [Parameter(Mandatory)]
        [object]$Object
    )

    if ($Object -is [System.Collections.IDictionary]) {
        return @($Object.Keys | ForEach-Object { [string]$_ })
    }

    return @($Object.PSObject.Properties | ForEach-Object { $_.Name })
}


<#
.SYNOPSIS
    Determines whether a configuration object explicitly defines a property.
#>
function Test-HasConfigProperty {
    param(
        [Parameter(Mandatory)]
        [object]$Object,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $Object) {
        return $false
    }

    if ($Object -is [System.Collections.IDictionary]) {
        return $Object.Contains($Name)
    }

    return ($null -ne $Object.PSObject.Properties[$Name])
}


<#
.SYNOPSIS
    Writes a formatted section heading to the console.

.DESCRIPTION
    Provides consistent visual separation between envcheck output sections
    such as Software, Environment, Files, Connectivity, Bootstrap, and Summary.
#>
function Write-Section {
    param(
        [Parameter(Mandatory)]
        [string]$Name
    )

    Write-Host ''
    Write-Host $Name -ForegroundColor Cyan
    Write-Host ('-' * $Name.Length) -ForegroundColor Cyan
}


<#
.SYNOPSIS
    Records and displays the result of an envcheck validation.

.DESCRIPTION
    Creates a normalized result object, adds it to the script-wide Results
    collection, and writes the result to the console using a color appropriate
    for PASS, WARN, or FAIL.

    Result metadata is also retained for later summary reporting and optional
    Winget remediation.
#>
function Add-CheckResult {
    param(
        [Parameter(Mandatory)]
        [ValidateSet('PASS', 'WARN', 'FAIL')]
        [string]$Status,

        [Parameter(Mandatory)]
        [string]$Category,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$Message,

        [bool]$Required = $true,

        [string]$PackageId = '',

        [string]$ExpectedVersion = '',

        [string]$FailureKind = ''
    )

    $result = [pscustomobject]@{
        Status          = $Status
        Category        = $Category
        Name            = $Name
        Message         = $Message
        Required        = $Required
        PackageId       = $PackageId
        ExpectedVersion = $ExpectedVersion
        FailureKind     = $FailureKind
    }

    $script:Results.Add($result)

    $color = switch ($Status) {
        'PASS' {
            'Green'
        }

        'WARN' {
            'Yellow'
        }

        'FAIL' {
            'Red'
        }
    }

    Write-Host (
        '{0,-5} {1,-22} {2}' -f
        $Status,
        $Name,
        $Message
    ) -ForegroundColor $color
}


# ============================================================================
# Configuration loading
# ============================================================================

<#
.SYNOPSIS
    Loads the configuration used by envcheck.

.DESCRIPTION
    Uses the explicitly supplied -Config file when present. Otherwise looks
    for .\envcheck.json in the current directory.

    If neither exists, returns the embedded configuration defined in the
    script.

    External configuration files are expected to contain valid JSON.
#>
function Get-EnvCheckConfig {
    $configPath = $null

    if (-not [string]::IsNullOrWhiteSpace($Config)) {
        $configPath = $Config
    }
    elseif (Test-Path -LiteralPath '.\envcheck.json' -PathType Leaf) {
        $configPath = '.\envcheck.json'
    }

    if ($null -eq $configPath) {
        return [pscustomobject]$EmbeddedConfig
    }

    if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
        throw "Configuration file not found: $configPath"
    }

    try {
        $json = Get-Content `
            -LiteralPath $configPath `
            -Raw

        $configObject = $json | ConvertFrom-Json
    }
    catch {
        throw "Could not load configuration '$configPath': $($_.Exception.Message)"
    }

    Test-EnvCheckConfiguration -Configuration $configObject

    return $configObject
}


<#
.SYNOPSIS
    Performs lightweight runtime validation of top-level configuration shape.

.DESCRIPTION
    Checks required properties, allowed top-level keys, and SchemaVersion
    against envcheck.schema.json without requiring an external JSON Schema
    validator dependency.
#>
function Test-EnvCheckConfiguration {
    param(
        [Parameter(Mandatory)]
        [object]$Configuration
    )

    $allowedKeys = @(
        '$schema'
        'Name'
        'SchemaVersion'
        'Software'
        'Environment'
        'Files'
        'Connectivity'
    )

    foreach ($propName in (Get-ConfigPropertyNames -Object $Configuration)) {
        if ($allowedKeys -notcontains $propName) {
            throw "Unsupported top-level configuration property '$propName'."
        }
    }

    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Name')) {
        throw "Configuration property 'Name' is required and must be a non-empty string."
    }

    $name = Get-ConfigValue -Object $Configuration -Name 'Name'
    if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)) {
        throw "Configuration property 'Name' is required and must be a non-empty string."
    }

    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Software')) {
        throw "Configuration property 'Software' is required."
    }

    $softwareProp = $null
    if ($Configuration -is [System.Collections.IDictionary]) {
        $softwareProp = $Configuration['Software']
    }
    else {
        $softwareProp = $Configuration.PSObject.Properties['Software'].Value
    }
    if ($softwareProp -isnot [System.Array]) {
        throw "Configuration property 'Software' must be an array."
    }

    foreach ($arrayProp in @('Environment', 'Files', 'Connectivity')) {
        if (Test-HasConfigProperty -Object $Configuration -Name $arrayProp) {
            $arrayValue = $null
            if ($Configuration -is [System.Collections.IDictionary]) {
                $arrayValue = $Configuration[$arrayProp]
            }
            else {
                $arrayValue = $Configuration.PSObject.Properties[$arrayProp].Value
            }
            if ($arrayValue -isnot [System.Array]) {
                throw "Configuration property '$arrayProp' must be an array."
            }
        }
    }

    if (Test-HasConfigProperty -Object $Configuration -Name 'SchemaVersion') {
        $schemaVersion = Get-ConfigValue -Object $Configuration -Name 'SchemaVersion'
        if (($schemaVersion -isnot [int] -and $schemaVersion -isnot [long]) -or $schemaVersion -ne 1) {
            throw "Unsupported SchemaVersion. Expected integer 1."
        }
    }
}


# ============================================================================
# Version detection
# ============================================================================

<#
.SYNOPSIS
    Extracts a normalized numeric version from command output.

.DESCRIPTION
    Searches arbitrary version output for a conventional dotted numeric
    version.

    Prefers three- or four-component versions such as 8.4.7 or 1.2.3.4,
    falling back to two-component versions such as 8.4 when necessary.

    Common prefixes such as "v" and "go" are excluded from the returned value.
#>
function Get-NormalizedVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Text
    )

    if ($null -eq $Text -or $Text.Length -eq 0) {
        return $null
    }

    # Prefer a 3- or 4-component version first.
    #
    # Examples:
    #   8.4.7
    #   18.20.8
    #   1.2.3.4
    #
    # Optional prefixes such as "v" and "go" are ignored.
    $detailedPattern = '(?<!\d)(?:v|go)?(?<version>\d+\.\d+\.\d+(?:\.\d+)?)(?!\d)'

    $match = [regex]::Match(
        $Text,
        $detailedPattern,
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )

    if ($match.Success) {
        return $match.Groups['version'].Value
    }

    # Fall back to a 2-component version only if no more specific version
    # was found.
    #
    # Examples:
    #   8.4
    #   3.12
    $shortPattern = '(?<!\d)(?:v|go)?(?<version>\d+\.\d+)(?!\.\d)(?!\d)'

    $match = [regex]::Match(
        $Text,
        $shortPattern,
        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
    )

    if ($match.Success) {
        return $match.Groups['version'].Value
    }

    return $null
}


<#
.SYNOPSIS
    Executes a program and determines its installed version.

.DESCRIPTION
    Runs the supplied executable using its configured version arguments,
    defaulting to --version.

    When VersionPattern is supplied, the pattern is used to extract the
    version from command output. The pattern must contain a named capture
    group named "version".

    When VersionPattern is omitted, the output is passed through the standard
    Get-NormalizedVersion parser.
#>
function Get-InstalledVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Command,

        [object[]]$Arguments = @('--version'),

        [string]$VersionPattern = ''
    )

    try {
        $output = (
            & $Command @Arguments 2>&1 |
                Out-String
        ).Trim()

        # Some native Windows commands, including wsl.exe, may emit UTF-16-style
        # output containing embedded NUL characters when their output is captured.
        # Remove those characters before attempting version extraction.
        $output = $output.Replace("`0", '')

        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{
                Success = $false
                Version = $null
                Output  = $output
            }
        }

        if (
            $null -ne $VersionPattern -and
            $VersionPattern.Length -gt 0
        ) {
            $match = [regex]::Match(
                $output,
                $VersionPattern,
                [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
            )

            if (
                $match.Success -and
                $match.Groups['version'].Success
            ) {
                $version = $match.Groups['version'].Value
            }
            else {
                $version = $null
            }
        }
        else {
            $version = Get-NormalizedVersion `
                -Text $output
        }

        if ($null -eq $version -or $version.Length -eq 0) {
            return [pscustomobject]@{
                Success = $false
                Version = $null
                Output  = $output
            }
        }

        return [pscustomobject]@{
            Success = $true
            Version = $version
            Output  = $output
        }
    }
    catch {
        return [pscustomobject]@{
            Success = $false
            Version = $null
            Output  = $_.Exception.Message
        }
    }
}


<#
.SYNOPSIS
    Determines whether an installed version satisfies a configured version.

.DESCRIPTION
    Compares dotted numeric versions component by component.

    Supports trailing "x" wildcards for intentionally unconstrained version
    components. For example:

        8.4.7 matches 8.4.x
        8.4.12 matches 8.4.x
        8.5.0 does not match 8.4.x
        18.20.8 matches 18.x

    Without a wildcard, an exact component-for-component match is required.
#>
function Test-VersionMatch {
    param(
        [Parameter(Mandatory)]
        [string]$Actual,

        [Parameter(Mandatory)]
        [string]$Expected
    )

    if ($Expected.Length -eq 0) {
        return $true
    }

    $actualParts = $Actual.Split('.')
    $expectedParts = $Expected.Split('.')

    for ($i = 0; $i -lt $expectedParts.Count; $i++) {
        $expectedPart = $expectedParts[$i]

        if ($expectedPart -eq 'x') {
            # Once a wildcard is encountered, all remaining
            # components are intentionally unconstrained.
            return $true
        }

        if ($i -ge $actualParts.Count) {
            return $false
        }

        if ($actualParts[$i] -ne $expectedPart) {
            return $false
        }
    }

    # If no wildcard was specified, require an exact component count.
    return $actualParts.Count -eq $expectedParts.Count
}

# ============================================================================
# Software discovery
# ============================================================================

<#
.SYNOPSIS
    Resolves the executable backing a Windows service.

.DESCRIPTION
    Locates the requested Windows service and extracts its executable path
    from BinaryPathName.

    Falls back to Win32_Service through CIM when BinaryPathName is not exposed
    by Get-Service.

    Handles both quoted and unquoted executable paths and verifies that the
    resolved executable exists on disk.
#>
function Get-ServiceExecutablePath {
    param(
        [Parameter(Mandatory)]
        [string]$ServiceName
    )

    $service = Get-Service `
        -Name $ServiceName `
        -ErrorAction SilentlyContinue

    if ($null -eq $service) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $null
            Executable = ''
            Message    = "Service '$ServiceName' was not found."
        }
    }

    $binaryPath = $null

    if ($null -ne $service.PSObject.Properties['BinaryPathName']) {
        $binaryPath = $service.BinaryPathName
    }

    # Windows PowerShell may not expose BinaryPathName through Get-Service.
    # In that case, retrieve PathName from Win32_Service through CIM.
    if ($null -eq $binaryPath -or $binaryPath.Length -eq 0) {
        $escapedServiceName = $ServiceName.Replace("'", "''")

        $cimService = Get-CimInstance `
            -ClassName 'Win32_Service' `
            -Filter "Name='$escapedServiceName'" `
            -ErrorAction SilentlyContinue

        if ($null -ne $cimService) {
            $binaryPath = $cimService.PathName
        }
    }

    if ($null -eq $binaryPath -or $binaryPath.Length -eq 0) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = ''
            Message    = "Could not obtain BinaryPathName for service '$ServiceName'."
        }
    }

    $executable = ''

    # Example:
    #
    # "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysqld.exe"
    #     --defaults-file="C:\ProgramData\MySQL\..."
    #
    # Quoted paths are straightforward because the closing quote marks
    # the end of the executable path.
    if ($binaryPath.StartsWith('"')) {
        $closingQuote = $binaryPath.IndexOf('"', 1)

        if ($closingQuote -gt 1) {
            $executable = $binaryPath.Substring(
                1,
                $closingQuote - 1
            )
        }
    }
    else {
        # For an unquoted service path, capture through the first .exe.
        # This avoids incorrectly splitting paths containing spaces.
        $match = [regex]::Match(
            $binaryPath,
            '^(?<executable>.*?\.exe)(?:\s|$)',
            [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
        )

        if ($match.Success) {
            $executable = $match.Groups['executable'].Value
        }
    }

    if ($executable.Length -eq 0) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = ''
            Message    = "Could not parse the executable from service path: $binaryPath"
        }
    }

    if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = $executable
            Message    = "Service executable was not found: $executable"
        }
    }

    return [pscustomobject]@{
        Success    = $true
        Service    = $service
        Executable = $executable
        Message    = ''
    }
}

<#
.SYNOPSIS
    Resolves executable-based software requirements to an executable path.

.DESCRIPTION
    Resolves software configured using either the Command or Service detection
    strategy.

    Command requirements are located through Get-Command. Service requirements
    are resolved through the Windows service's configured executable.

    Package-only requirements are deliberately not resolved here because they
    are package-based rather than executable-based.
#>
function Resolve-SoftwareExecutable {
    param(
        [Parameter(Mandatory)]
        [object]$Software
    )

    $detection = Get-SoftwareDetectionStrategy `
        -Software $Software

    if (-not $detection.Success) {
        return [pscustomobject]@{
            Success     = $false
            Executable  = ''
            Strategy    = ''
            Service     = $null
            FailureKind = 'Configuration'
            Message     = $detection.Message
        }
    }

    if ($detection.Strategy -eq 'Package') {
        return [pscustomobject]@{
            Success     = $false
            Executable  = ''
            Strategy    = 'Package'
            Service     = $null
            FailureKind = 'Configuration'
            Message     = 'Package-only requirements do not resolve to an executable.'
        }
    }

    if ($detection.Strategy -eq 'Command') {
        $commandName = Get-ConfigValue `
            -Object $Software `
            -Name 'Command' `
            -Default ''

        $resolvedCommand = Get-Command `
            -Name $commandName `
            -ErrorAction SilentlyContinue

        if ($null -eq $resolvedCommand) {
            return [pscustomobject]@{
                Success     = $false
                Executable  = ''
                Strategy    = 'Command'
                Service     = $null
                FailureKind = 'Missing'
                Message     = "Command '$commandName' was not found."
            }
        }

        $executable = $resolvedCommand.Path

        if ($null -eq $executable -or $executable.Length -eq 0) {
            $executable = $resolvedCommand.Source
        }

        if ($null -eq $executable -or $executable.Length -eq 0) {
            $executable = $resolvedCommand.Definition
        }

        return [pscustomobject]@{
            Success     = $true
            Executable  = $executable
            Strategy    = 'Command'
            Service     = $null
            FailureKind = ''
            Message     = ''
        }
    }

    if ($detection.Strategy -eq 'Path') {
        $configuredPath = Get-ConfigValue `
            -Object $Software `
            -Name 'Path' `
            -Default ''

        if ([string]::IsNullOrWhiteSpace($configuredPath)) {
            return [pscustomobject]@{
                Success     = $false
                Executable  = ''
                Strategy    = 'Path'
                Service     = $null
                FailureKind = 'Configuration'
                Message     = 'Configured Path is empty.'
            }
        }

        if (-not (Test-Path -LiteralPath $configuredPath)) {
            return [pscustomobject]@{
                Success     = $false
                Executable  = $configuredPath
                Strategy    = 'Path'
                Service     = $null
                FailureKind = 'Missing'
                Message     = "Executable path was not found: $configuredPath"
            }
        }

        if (-not (Test-Path -LiteralPath $configuredPath -PathType Leaf)) {
            return [pscustomobject]@{
                Success     = $false
                Executable  = $configuredPath
                Strategy    = 'Path'
                Service     = $null
                FailureKind = 'Configuration'
                Message     = "Configured Path is not a file: $configuredPath"
            }
        }

        $resolvedPath = (Get-Item -LiteralPath $configuredPath -ErrorAction Stop).FullName

        return [pscustomobject]@{
            Success     = $true
            Executable  = $resolvedPath
            Strategy    = 'Path'
            Service     = $null
            FailureKind = ''
            Message     = ''
        }
    }

    $serviceName = Get-ConfigValue `
        -Object $Software `
        -Name 'Service' `
        -Default ''

    $serviceResult = Get-ServiceExecutablePath `
        -ServiceName $serviceName

    if (-not $serviceResult.Success) {
        $failureKind = if ($null -eq $serviceResult.Service) {
            'Missing'
        }
        else {
            'ServiceExecutable'
        }

        return [pscustomobject]@{
            Success     = $false
            Executable  = $serviceResult.Executable
            Strategy    = 'Service'
            Service     = $serviceResult.Service
            FailureKind = $failureKind
            Message     = $serviceResult.Message
        }
    }

    return [pscustomobject]@{
        Success     = $true
        Executable  = $serviceResult.Executable
        Strategy    = 'Service'
        Service     = $serviceResult.Service
        FailureKind = ''
        Message     = ''
    }
}


<#
.SYNOPSIS
    Validates the required runtime state of a service-backed requirement.

.DESCRIPTION
    Checks whether software discovered through the Service strategy satisfies
    its MustBeRunning requirement.

    MustBeRunning defaults to true. The check is not applicable to software
    discovered through Command or package-only detection.
#>
function Test-RequiredServiceState {
    param(
        [Parameter(Mandatory)]
        [object]$Software,

        [Parameter(Mandatory)]
        [object]$DiscoveryResult
    )

    if ($DiscoveryResult.Strategy -ne 'Service') {
        return [pscustomobject]@{
            Applicable = $false
            Success    = $true
            Message    = ''
        }
    }

    $mustBeRunning = Get-ConfigValue `
        -Object $Software `
        -Name 'MustBeRunning' `
        -Default $true

    if (-not $mustBeRunning) {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $true
            Message    = ''
        }
    }

    if ($null -eq $DiscoveryResult.Service) {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $false
            Message    = 'The configured service was not found.'
        }
    }

    if ($DiscoveryResult.Service.Status -ne 'Running') {
        return [pscustomobject]@{
            Applicable = $true
            Success    = $false
            Message    = "Service is $($DiscoveryResult.Service.Status); expected Running."
        }
    }

    return [pscustomobject]@{
        Applicable = $true
        Success    = $true
        Message    = 'Service is running.'
    }
}

<#
.SYNOPSIS
    Determines how a software requirement should be detected.

.DESCRIPTION
    Identifies whether a software entry uses Command, Service, or package-only detection.

    Exactly one detection strategy must be configured. Missing or conflicting
    strategies are returned as configuration errors.
#>
function Get-SoftwareDetectionStrategy {
    param(
        [Parameter(Mandatory)]
        [object]$Software
    )

    $command = Get-ConfigValue `
        -Object $Software `
        -Name 'Command' `
        -Default ''

    $service = Get-ConfigValue `
        -Object $Software `
        -Name 'Service' `
        -Default ''

    $path = Get-ConfigValue `
        -Object $Software `
        -Name 'Path' `
        -Default ''

    $packageId = Get-ConfigValue `
        -Object $Software `
        -Name 'PackageId' `
        -Default ''

    $strategies = [System.Collections.Generic.List[string]]::new()

    if ($null -ne $command -and $command.Length -gt 0) {
        $strategies.Add('Command')
    }

    if ($null -ne $service -and $service.Length -gt 0) {
        $strategies.Add('Service')
    }

    if ($null -ne $path -and $path.Length -gt 0) {
        $strategies.Add('Path')
    }

    if ($strategies.Count -gt 1) {
        $configured = $strategies -join ', '

        return [pscustomobject]@{
            Success  = $false
            Strategy = ''
            Message  = "Detection strategies are mutually exclusive. Configured: $configured."
        }
    }

    if ($strategies.Count -eq 1) {
        return [pscustomobject]@{
            Success  = $true
            Strategy = $strategies[0]
            Message  = ''
        }
    }

    if ($null -ne $packageId -and $packageId.Length -gt 0) {
        return [pscustomobject]@{
            Success  = $true
            Strategy = 'Package'
            Message  = ''
        }
    }

    return [pscustomobject]@{
        Success  = $false
        Strategy = ''
        Message  = 'Specify Command, Service, Path, or PackageId.'
    }
}


<#
.SYNOPSIS
    Validates a single software requirement against the configuration contract.
#>
function Test-SoftwareRequirementConfig {
    param(
        [Parameter(Mandatory)]
        [object]$Software
    )

    $allowedProperties = @(
        'Name'
        'Command'
        'Service'
        'Path'
        'Version'
        'VersionArguments'
        'VersionPattern'
        'Required'
        'MustBeRunning'
        'PackageId'
    )

    foreach ($propName in (Get-ConfigPropertyNames -Object $Software)) {
        if ($allowedProperties -notcontains $propName) {
            return [pscustomobject]@{
                Success  = $false
                Strategy = ''
                Message  = "Unsupported software property: $propName."
            }
        }
    }

    foreach ($stringProp in @('Name', 'Command', 'Service', 'Path', 'PackageId', 'Version', 'VersionPattern')) {
        if (Test-HasConfigProperty -Object $Software -Name $stringProp) {
            $propValue = Get-ConfigValue -Object $Software -Name $stringProp
            if ($propValue -isnot [string] -or [string]::IsNullOrWhiteSpace($propValue)) {
                return [pscustomobject]@{
                    Success  = $false
                    Strategy = ''
                    Message  = "Software property '$stringProp' must be a non-empty string."
                }
            }
        }
    }

    if (-not (Test-HasConfigProperty -Object $Software -Name 'Name')) {
        return [pscustomobject]@{
            Success  = $false
            Strategy = ''
            Message  = 'Software requirement Name is required.'
        }
    }

    foreach ($boolProp in @('Required', 'MustBeRunning')) {
        if (Test-HasConfigProperty -Object $Software -Name $boolProp) {
            $boolValue = Get-ConfigValue -Object $Software -Name $boolProp
            if ($boolValue -isnot [bool]) {
                return [pscustomobject]@{
                    Success  = $false
                    Strategy = ''
                    Message  = "Software property '$boolProp' must be a boolean."
                }
            }
        }
    }

    $detection = Get-SoftwareDetectionStrategy -Software $Software
    if (-not $detection.Success) {
        return [pscustomobject]@{
            Success  = $false
            Strategy = ''
            Message  = $detection.Message
        }
    }

    if (
        (Test-HasConfigProperty -Object $Software -Name 'MustBeRunning') -and
        $detection.Strategy -ne 'Service'
    ) {
        return [pscustomobject]@{
            Success  = $false
            Strategy = $detection.Strategy
            Message  = 'MustBeRunning is only valid when Service is configured.'
        }
    }

    $hasVersion = Test-HasConfigProperty -Object $Software -Name 'Version'
    if ($hasVersion) {
        $version = Get-ConfigValue -Object $Software -Name 'Version'
        if ($version -notmatch '^\d+(?:\.\d+)*(?:\.x)?$') {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = "Invalid Version format '$version'. Expected numeric version or trailing '.x' wildcard."
            }
        }
    }

    $hasVersionPattern = Test-HasConfigProperty -Object $Software -Name 'VersionPattern'
    if ($hasVersionPattern) {
        if (-not $hasVersion) {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = 'VersionPattern requires Version to be configured.'
            }
        }

        if ($detection.Strategy -eq 'Package') {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = 'VersionPattern is not supported for PackageId-only detection.'
            }
        }

        $versionPattern = Get-ConfigValue -Object $Software -Name 'VersionPattern'
        if ($versionPattern -notmatch '\(\?<version>') {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = "VersionPattern must contain a named capture group '(?<version>...)'."
            }
        }

        try {
            [void][regex]::new(
                $versionPattern,
                [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
            )
        }
        catch {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = 'VersionPattern is not a valid regular expression.'
            }
        }
    }

    if (Test-HasConfigProperty -Object $Software -Name 'VersionArguments') {
        if ($detection.Strategy -eq 'Package') {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = 'VersionArguments is not supported for PackageId-only detection.'
            }
        }

        $versionArgs = $null
        if ($Software -is [System.Collections.IDictionary]) {
            $versionArgs = $Software['VersionArguments']
        }
        else {
            $versionArgs = $Software.PSObject.Properties['VersionArguments'].Value
        }
        if ($versionArgs -isnot [System.Array] -or $versionArgs.Count -lt 1) {
            return [pscustomobject]@{
                Success  = $false
                Strategy = $detection.Strategy
                Message  = 'VersionArguments must be a non-empty array of strings.'
            }
        }

        $seenArgs = [System.Collections.Generic.HashSet[string]]::new(
            [System.StringComparer]::Ordinal
        )

        foreach ($arg in $versionArgs) {
            if ($arg -isnot [string]) {
                return [pscustomobject]@{
                    Success  = $false
                    Strategy = $detection.Strategy
                    Message  = 'VersionArguments must contain only strings.'
                }
            }

            if (-not $seenArgs.Add($arg)) {
                return [pscustomobject]@{
                    Success  = $false
                    Strategy = $detection.Strategy
                    Message  = 'VersionArguments elements must be unique.'
                }
            }
        }
    }

    return [pscustomobject]@{
        Success  = $true
        Strategy = $detection.Strategy
        Message  = ''
    }
}


# ============================================================================
# Software checks
# ============================================================================

<#
.SYNOPSIS
    Locates the Winget executable.

.DESCRIPTION
    Attempts to resolve winget.exe and then winget through PowerShell command
    discovery.

    Returns the resolved command when available or null when Winget cannot be
    found.
#>
function Get-WingetCommand {
    $winget = Get-Command `
        -Name 'winget.exe' `
        -ErrorAction SilentlyContinue

    if ($null -eq $winget) {
        $winget = Get-Command `
            -Name 'winget' `
            -ErrorAction SilentlyContinue
    }

    return $winget
}

<#
.SYNOPSIS
    Determines whether a Winget package is installed.

.DESCRIPTION
    Queries Winget for an exact package ID and returns a structured result
    describing whether the package is installed.

    When possible, the installed version is extracted from Winget's output
    using the common envcheck version-normalization logic.
#>
function Get-InstalledWingetPackage {
    param(
        [Parameter(Mandatory)]
        [string]$PackageId
    )

    $winget = Get-WingetCommand

    if ($null -eq $winget) {
        return [pscustomobject]@{
            Success     = $false
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'WingetUnavailable'
            Message     = 'Winget is not available.'
        }
    }

    $arguments = @(
        'list'
        '--id'
        $PackageId
        '--exact'
        '--source'
        $script:DefaultWingetSource
    )

    $output = ( & $winget.Source @arguments 2>&1 | Out-String ).Trim()

    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        return [pscustomobject]@{
            Success     = $true
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'Missing'
            Message     = "Winget package '$PackageId' is not installed."
        }
    }

    $matchingLine = $output `
        -split "`r?`n" |
        Where-Object {
            $_ -match [regex]::Escape($PackageId)
        } |
        Select-Object -First 1

    if ($null -eq $matchingLine) {
        return [pscustomobject]@{
            Success     = $true
            Installed   = $false
            PackageId   = $PackageId
            Version     = ''
            FailureKind = 'Missing'
            Message     = "Winget package '$PackageId' is not installed."
        }
    }

    $version = Get-NormalizedVersion `
        -Text $matchingLine

    if ($null -eq $version) {
        $version = ''
    }

    return [pscustomobject]@{
        Success     = $true
        Installed   = $true
        PackageId   = $PackageId
        Version     = $version
        FailureKind = ''
        Message     = 'Installed.'
    }
}

<#
.SYNOPSIS
    Validates a software requirement detected through Winget.

.DESCRIPTION
    Checks whether the configured Winget package is installed and, when a
    version requirement is present, validates the detected package version.

    Version requirements support the same wildcard matching used by other
    software checks, such as 8.4.x.

    The PackageId value is also used as the default remediation package
    unless a separate PackageId is explicitly configured.

    Adds the resulting PASS, WARN, or FAIL result to the common envcheck
    result collection.
#>
function Test-PackageRequirement {
    param(
        [Parameter(Mandatory)]
        [object]$Software,

        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [bool]$Required
    )

    $packageId = Get-ConfigValue `
        -Object $Software `
        -Name 'PackageId' `
        -Default ''

    $expectedVersion = Get-ConfigValue `
        -Object $Software `
        -Name 'Version' `
        -Default ''

    $failureStatus = if ($Required) {
        'FAIL'
    }
    else {
        'WARN'
    }

    # ------------------------------------------------------------------------
    # Detect the package
    # ------------------------------------------------------------------------

    $package = Get-InstalledWingetPackage `
        -PackageId $packageId

    if (-not $package.Success) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message $package.Message `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind $package.FailureKind

        return
    }

    # ------------------------------------------------------------------------
    # Verify that the package is installed
    # ------------------------------------------------------------------------

    if (-not $package.Installed) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message $package.Message `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'Missing'

        return
    }

    # ------------------------------------------------------------------------
    # Determine whether version validation is required
    # ------------------------------------------------------------------------

    $hasExpectedVersion = (
        $null -ne $expectedVersion -and
        $expectedVersion.Length -gt 0
    )

    $hasDetectedVersion = (
        $null -ne $package.Version -and
        $package.Version.Length -gt 0
    )

    # If no version is required, presence of the package is sufficient.
    if (-not $hasExpectedVersion) {
        $message = if ($hasDetectedVersion) {
            "$($package.Version) installed"
        }
        else {
            'Installed'
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Software' `
            -Name $Name `
            -Message $message `
            -Required $Required `
            -PackageId $packageId

        return
    }

    # ------------------------------------------------------------------------
    # A version was required, so ensure one could actually be detected
    # ------------------------------------------------------------------------

    if (-not $hasDetectedVersion) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message "Installed, but the package version could not be determined. Expected $expectedVersion." `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'VersionDetection'

        return
    }

    # ------------------------------------------------------------------------
    # Compare detected version against the configured version requirement
    #
    # Examples:
    #
    #   Expected 8.4.7 -> exact match required
    #   Expected 8.4.x -> any 8.4 patch version accepted
    #   Expected 8.x   -> any 8.x version accepted
    # ------------------------------------------------------------------------

    $versionMatches = Test-VersionMatch `
        -Actual $package.Version `
        -Expected $expectedVersion

    if (-not $versionMatches) {
        Add-CheckResult `
            -Status $failureStatus `
            -Category 'Software' `
            -Name $Name `
            -Message "Expected $expectedVersion; found $($package.Version)." `
            -Required $Required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion `
            -FailureKind 'VersionMismatch'

        return
    }

    # ------------------------------------------------------------------------
    # Requirement satisfied
    # ------------------------------------------------------------------------

    Add-CheckResult `
        -Status 'PASS' `
        -Category 'Software' `
        -Name $Name `
        -Message "$($package.Version) installed (expected $expectedVersion)" `
        -Required $Required `
        -PackageId $packageId `
        -ExpectedVersion $expectedVersion
}

<#
.SYNOPSIS
    Validates all configured software requirements.

.DESCRIPTION
    Coordinates software validation across the supported detection strategies:

        Command
        Service
        PackageId

    Executable-backed requirements are checked for installation, version, and
    applicable service state. Winget-backed requirements are delegated to the
    Winget package checker.

    For command-backed requirements with a PackageId, a missing command is also
    checked against Winget. If Winget reports the package as installed while
    the command cannot be found, the installation is classified as broken
    rather than missing and automatic remediation is suppressed.

    Each requirement ultimately produces a normalized envcheck result.
#>
function Test-SoftwareRequirements {
    param(
        [object[]]$Software = @()
    )

    if ($Software.Count -eq 0) {
        return
    }

    Write-Section -Name 'Software'

    foreach ($item in $Software) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed software'

        $expectedVersion = Get-ConfigValue `
            -Object $item `
            -Name 'Version' `
            -Default ''

        $versionArguments = @(
            Get-ConfigValue `
                -Object $item `
                -Name 'VersionArguments' `
                -Default @('--version')
        )

        $versionPattern = Get-ConfigValue `
            -Object $item `
            -Name 'VersionPattern' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $packageId = Get-ConfigValue `
            -Object $item `
            -Name 'PackageId' `
            -Default ''

        $failureStatus = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        # --------------------------------------------------------------------
        # Validate configuration contract and detection strategy
        # --------------------------------------------------------------------

        $configCheck = Test-SoftwareRequirementConfig `
            -Software $item

        if (-not $configCheck.Success) {
            $displayName = if ($name -is [string] -and -not [string]::IsNullOrWhiteSpace($name)) {
                $name
            }
            else {
                'Unnamed software'
            }

            $requiredFlag = if ($required -is [bool]) {
                $required
            }
            else {
                $true
            }

            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Software' `
                -Name $displayName `
                -Message $configCheck.Message `
                -Required $requiredFlag `
                -FailureKind 'Configuration'

            continue
        }

        # --------------------------------------------------------------------
        # Package-only requirements have their own detection path
        # --------------------------------------------------------------------

        if ($configCheck.Strategy -eq 'Package') {
            Test-PackageRequirement `
                -Software $item `
                -Name $name `
                -Required $required

            continue
        }

        # --------------------------------------------------------------------
        # Locate Command-, Service-, or Path-backed software
        # --------------------------------------------------------------------

        $discovery = Resolve-SoftwareExecutable `
            -Software $item

        if (-not $discovery.Success) {

            # ----------------------------------------------------------------
            # Detect an inconsistent Command/Winget installation state.
            #
            # Example:
            #
            #   Get-Command node
            #       -> missing
            #
            #   winget list --id OpenJS.NodeJS.18
            #       -> installed
            #
            # In this state, the executable cannot be used even though
            # Winget considers its package installed. Treat this as a broken
            # installation instead of attempting normal bootstrap remediation.
            # ----------------------------------------------------------------

            $hasWingetRemediation = (
                $configCheck.Strategy -eq 'Command' -and
                $null -ne $packageId -and
                $packageId.Length -gt 0
            )

            if (
                $discovery.FailureKind -eq 'Missing' -and
                $hasWingetRemediation
            ) {
                $package = Get-InstalledWingetPackage `
                    -PackageId $packageId

                if (
                    $package.Success -and
                    $package.Installed
                ) {
                    $installedVersion = if (
                        $null -ne $package.Version -and
                        $package.Version.Length -gt 0
                    ) {
                        $package.Version
                    }
                    else {
                        'unknown version'
                    }

                    $message = (
                        "{0} Winget reports package '{1}' version {2} " +
                        'as installed, but its command cannot be found. ' +
                        'The installation appears incomplete or damaged; ' +
                        'automatic bootstrap has been disabled.'
                    ) -f
                    $discovery.Message,
                    $packageId,
                    $installedVersion

                    Add-CheckResult `
                        -Status $failureStatus `
                        -Category 'Software' `
                        -Name $name `
                        -Message $message `
                        -Required $required `
                        -PackageId '' `
                        -ExpectedVersion $expectedVersion `
                        -FailureKind 'BrokenInstallation'

                    continue
                }
            }

            # ----------------------------------------------------------------
            # Normal missing-software failure.
            #
            # Retain PackageId so genuinely missing software remains eligible
            # for remediation through -Bootstrap.
            # ----------------------------------------------------------------

            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message $discovery.Message `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind $discovery.FailureKind

            continue
        }

        # --------------------------------------------------------------------
        # Separate presence detection from version validation
        # --------------------------------------------------------------------

        $hasExpectedVersion = (
            $null -ne $expectedVersion -and
            $expectedVersion.Length -gt 0
        )

        if (-not $hasExpectedVersion) {
            $serviceState = Test-RequiredServiceState `
                -Software $item `
                -DiscoveryResult $discovery

            if (-not $serviceState.Success) {
                Add-CheckResult `
                    -Status $failureStatus `
                    -Category 'Software' `
                    -Name $name `
                    -Message $serviceState.Message `
                    -Required $required `
                    -PackageId $packageId `
                    -FailureKind 'ServiceState'

                continue
            }

            $message = "Found ($($discovery.Executable))"
            if (
                $serviceState.Applicable -and
                $serviceState.Message.Length -gt 0
            ) {
                $message += "; $($serviceState.Message)"
            }

            Add-CheckResult `
                -Status 'PASS' `
                -Category 'Software' `
                -Name $name `
                -Message $message `
                -Required $required `
                -PackageId $packageId

            continue
        }

        # --------------------------------------------------------------------
        # Determine the installed version
        # --------------------------------------------------------------------

        $versionResult = Get-InstalledVersion `
            -Command $discovery.Executable `
            -Arguments $versionArguments `
            -VersionPattern $versionPattern

        if (-not $versionResult.Success) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message "Found, but version could not be detected: $($versionResult.Output)" `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'VersionDetection'

            continue
        }

        # --------------------------------------------------------------------
        # Compare the installed version against the configured requirement
        # --------------------------------------------------------------------

        $versionMatches = Test-VersionMatch `
            -Actual $versionResult.Version `
            -Expected $expectedVersion

        if (-not $versionMatches) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message "Expected $expectedVersion; found $($versionResult.Version)." `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'VersionMismatch'

            continue
        }

        # --------------------------------------------------------------------
        # Check runtime state for service-backed software
        # --------------------------------------------------------------------

        $serviceState = Test-RequiredServiceState `
            -Software $item `
            -DiscoveryResult $discovery

        if (-not $serviceState.Success) {
            $message = (
                'Version {0} detected, but {1}' -f
                $versionResult.Version,
                $serviceState.Message
            )

            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Software' `
                -Name $name `
                -Message $message `
                -Required $required `
                -PackageId $packageId `
                -ExpectedVersion $expectedVersion `
                -FailureKind 'ServiceState'

            continue
        }

        # --------------------------------------------------------------------
        # Requirement satisfied
        # --------------------------------------------------------------------

        $message = "$($versionResult.Version) (expected $expectedVersion)"

        if (
            $serviceState.Applicable -and
            $serviceState.Message.Length -gt 0
        ) {
            $message += "; $($serviceState.Message)"
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Software' `
            -Name $name `
            -Message $message `
            -Required $required `
            -PackageId $packageId `
            -ExpectedVersion $expectedVersion
    }
}

# ============================================================================
# Environment-variable checks
# ============================================================================

<#
.SYNOPSIS
    Validates required environment variables.

.DESCRIPTION
    Checks whether configured environment variables are available to the
    current PowerShell process.

    Missing required values fail the check. Missing optional values generate
    warnings. Values marked Secret are never written to the console.
#>
function Test-EnvironmentRequirements {
    param(
        [object[]]$Environment = @()
    )

    if ($Environment.Count -eq 0) {
        return
    }

    Write-Section -Name 'Environment'

    foreach ($item in $Environment) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $secret = Get-ConfigValue `
            -Object $item `
            -Name 'Secret' `
            -Default $false

        if ([string]::IsNullOrWhiteSpace($name)) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Environment' `
                -Name '<unnamed>' `
                -Message 'Environment variable name is missing.' `
                -Required $required

            continue
        }

        $value = [Environment]::GetEnvironmentVariable($name)

        if ([string]::IsNullOrWhiteSpace($value)) {
            $status = if ($required) {
                'FAIL'
            }
            else {
                'WARN'
            }

            Add-CheckResult `
                -Status $status `
                -Category 'Environment' `
                -Name $name `
                -Message 'Not configured.' `
                -Required $required

            continue
        }

        $displayValue = if ($secret) {
            '********'
        }
        else {
            $value
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Environment' `
            -Name $name `
            -Message $displayValue `
            -Required $required
    }
}


# ============================================================================
# File checks
# ============================================================================

<#
.SYNOPSIS
    Validates required files and their contents.

.DESCRIPTION
    Checks that each configured file exists and is not empty.

    Missing or zero-byte required files fail validation. Missing or zero-byte
    optional files produce warnings.

    Relative paths are evaluated from the current working directory.
#>
function Test-FileRequirements {
    param(
        [object[]]$Files = @()
    )

    if ($Files.Count -eq 0) {
        return
    }

    Write-Section -Name 'Files'

    foreach ($item in $Files) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed file'

        $path = Get-ConfigValue `
            -Object $item `
            -Name 'Path' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $failureStatus = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        if ([string]::IsNullOrWhiteSpace($path)) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Files' `
                -Name $name `
                -Message 'No file path configured.' `
                -Required $required

            continue
        }

        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Files' `
                -Name $name `
                -Message "Not found: $path" `
                -Required $required

            continue
        }

        $file = Get-Item `
            -LiteralPath $path `
            -ErrorAction Stop

        if ($file.Length -eq 0) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Files' `
                -Name $name `
                -Message "File is empty: $path" `
                -Required $required `
                -FailureKind 'EmptyFile'

            continue
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Files' `
            -Name $name `
            -Message "$path ($($file.Length) bytes)" `
            -Required $required
    }
}


# ============================================================================
# TCP connectivity checks
# ============================================================================

<#
.SYNOPSIS
    Tests TCP connectivity to a host and port.

.DESCRIPTION
    Attempts to establish a TCP connection to the specified endpoint within
    the configured timeout.

    Returns true when the connection succeeds and false when the connection
    fails or times out.

    This test validates TCP reachability only. It does not perform
    protocol-level or authentication checks.
#>
function Test-TcpEndpoint {
    param(
        [Parameter(Mandatory)]
        [string]$HostName,

        [Parameter(Mandatory)]
        [int]$Port,

        [int]$TimeoutMs = 3000
    )

    $client = [System.Net.Sockets.TcpClient]::new()

    try {
        $task = $client.ConnectAsync(
            $HostName,
            $Port
        )

        $completed = $task.Wait($TimeoutMs)

        if (-not $completed) {
            return $false
        }

        return $client.Connected
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}



<#
.SYNOPSIS
    Validates configured network connectivity requirements.

.DESCRIPTION
    Checks each configured host and TCP port using Test-TcpEndpoint.

    Required endpoints fail validation when unreachable, while optional
    endpoints generate warnings.
#>
function Test-ConnectivityRequirements {
    param(
        [object[]]$Connectivity = @()
    )

    if ($Connectivity.Count -eq 0) {
        return
    }

    Write-Section -Name 'Connectivity'

    foreach ($item in $Connectivity) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed endpoint'

        $hostName = Get-ConfigValue `
            -Object $item `
            -Name 'Host' `
            -Default ''

        $port = Get-ConfigValue `
            -Object $item `
            -Name 'Port' `
            -Default 0

        $timeoutMs = Get-ConfigValue `
            -Object $item `
            -Name 'TimeoutMs' `
            -Default 3000

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        if (
            [string]::IsNullOrWhiteSpace($hostName) -or
            $port -lt 1 -or
            $port -gt 65535
        ) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Connectivity' `
                -Name $name `
                -Message 'Host or port is invalid.' `
                -Required $required

            continue
        }

        $available = Test-TcpEndpoint `
            -HostName $hostName `
            -Port $port `
            -TimeoutMs $timeoutMs

        if ($available) {
            Add-CheckResult `
                -Status 'PASS' `
                -Category 'Connectivity' `
                -Name $name `
                -Message "$hostName`:$port" `
                -Required $required

            continue
        }

        $status = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        Add-CheckResult `
            -Status $status `
            -Category 'Connectivity' `
            -Name $name `
            -Message "Unable to connect to $hostName`:$port within $timeoutMs ms." `
            -Required $required
    }
}


# ============================================================================
# Bootstrap
# ============================================================================

<#
.SYNOPSIS
    Determines whether a proposed software installation is authorized.

.DESCRIPTION
    Returns true immediately when -Yes is specified.

    In interactive mode, prompts the user before installation. In
    non-interactive mode, returns false unless -Yes has explicitly authorized
    installation.

    This function provides the consent boundary between validation and
    machine-changing remediation.
#>
function Request-InstallationConsent {
    param(
        [Parameter(Mandatory)]
        [string]$Name,

        [Parameter(Mandatory)]
        [string]$PackageId
    )

    if ($Yes) {
        return $true
    }

    Write-Host ''
    Write-Host "Package: $PackageId" -ForegroundColor DarkGray

    $answer = Read-Host "Install $Name using Winget? [y/N]"

    return $answer -match '^(?i:y|yes)$'
}


<#
.SYNOPSIS
    Installs a configured package using Winget.

.DESCRIPTION
    Builds and executes the Winget installation command represented by an
    envcheck result.

    Uses exact package IDs and configured package sources. When -Yes is supplied,
    installation is silent/non-interactive and required Winget agreements are
    accepted automatically. Otherwise Winget remains interactive.

    Returns true when Winget exits successfully and false otherwise.
#>
function Install-WingetPackage {
    param(
        [Parameter(Mandatory)]
        [object]$Result
    )

    $winget = Get-WingetCommand

    if ($null -eq $winget) {
        Write-Host 'FAIL  Winget is unavailable.' -ForegroundColor Red
        return $false
    }

    $arguments = @(
        'install'
        '--id'
        $Result.PackageId
        '--exact'
        '--source'
        $script:DefaultWingetSource
    )

    # -Yes authorizes unattended installation and automatic acceptance of
    # Winget source and package agreements. Without -Yes, Winget and the
    # underlying installer remain interactive and present agreements directly
    # to the user.
    if ($Yes) {
        $arguments += @(
            '--accept-source-agreements'
            '--accept-package-agreements'
            '--disable-interactivity'
            '--silent'
        )
    }

    Write-Host ''
    Write-Host "Installing $($Result.Name)..." -ForegroundColor Cyan

    & $winget.Source @arguments

    $exitCode = $LASTEXITCODE

    if ($exitCode -ne 0) {
        Write-Host "FAIL  Winget exited with code $exitCode while installing $($Result.Name)." `
            -ForegroundColor Red

        return $false
    }

    Write-Host "PASS  Winget completed installation of $($Result.Name)." `
        -ForegroundColor Green

    return $true
}


<#
.SYNOPSIS
    Offers remediation for missing Winget-managed software.

.DESCRIPTION
    Processes failed software checks that are classified as Missing and have
    an associated Winget package.

    Installation requires user consent unless -Yes was specified.

    Version mismatches are reported but intentionally not remediated in V0.1.
    Packages are processed in configuration/result order.
#>
function Invoke-EnvCheckBootstrap {
    Write-Section -Name 'Bootstrap'

    $missingSoftware = @(
        $script:Results |
            Where-Object {
                $_.Status -ne 'PASS' -and
                $_.FailureKind -eq 'Missing' -and
                $_.PackageId.Length -gt 0
            }
    )

    $versionMismatches = @(
        $script:Results |
            Where-Object {
                $_.FailureKind -eq 'VersionMismatch' -and
                $_.PackageId.Length -gt 0
            }
    )

    foreach ($result in $versionMismatches) {
        $message = "SKIP  $($result.Name): version mismatch remediation is disabled in V0.1."
        Write-Host $message -ForegroundColor Yellow
    }

    if ($missingSoftware.Count -eq 0) {
        Write-Host 'No missing Winget-managed software can be installed.' `
            -ForegroundColor DarkGray

        return
    }

    $wingetCommand = Get-Command `
        -Name 'winget' `
        -ErrorAction SilentlyContinue

    if ($null -eq $wingetCommand) {
        Write-Host 'FAIL  Winget is unavailable. Configured packages cannot be installed.' `
            -ForegroundColor Red

        return
    }

    foreach ($result in $missingSoftware) {
        $approved = Request-InstallationConsent `
            -Name $result.Name `
            -PackageId $result.PackageId

        if (-not $approved) {
            Write-Host "SKIP  $($result.Name) was not installed." `
                -ForegroundColor Yellow

            continue
        }

        Install-WingetPackage -Result $result | Out-Null
    }

    Write-Host ''

    Write-Host 'Re-run envcheck so a new process can observe PATH and other environment changes.' `
        -ForegroundColor Cyan
}


# ============================================================================
# Summary
# ============================================================================

<#
.SYNOPSIS
    Writes the final envcheck validation summary.

.DESCRIPTION
    Counts accumulated PASS, WARN, and FAIL results and displays the totals.

    When bootstrap is not active, also indicates when one or more failed
    requirements have Winget remediation available.

    Returns the number of failed checks for use by the script's exit logic.
#>
function Write-EnvCheckSummary {
    $passed = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'PASS'
            }
    ).Count

    $warnings = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'WARN'
            }
    ).Count

    $failed = @(
        $script:Results |
            Where-Object {
                $_.Status -eq 'FAIL'
            }
    ).Count

    Write-Section -Name 'Summary'

    Write-Host "$passed passed" -ForegroundColor Green
    Write-Host "$warnings warnings" -ForegroundColor Yellow

    if ($failed -gt 0) {
        Write-Host "$failed failed" -ForegroundColor Red
    }
    else {
        Write-Host "$failed failed" -ForegroundColor Green
    }

    $remediationAvailable = @(
        $script:Results |
            Where-Object {
                $_.FailureKind -eq 'Missing' -and
                $_.PackageId.Length -gt 0
            }
    ).Count -gt 0

    if (-not $Bootstrap -and $remediationAvailable) {
        Write-Host ''

        Write-Host 'Winget remediation is available. Run envcheck again with -Bootstrap to review installations.' `
            -ForegroundColor Cyan
    }

    return $failed
}


# ============================================================================
# Environment configuration comparison (.env)
# ============================================================================

<#
.SYNOPSIS
    Parses lines from a .env configuration file into a key-value dictionary.

.DESCRIPTION
    Safely parses dotenv-style entries without executing content or performing
    variable interpolation. Supports blank lines, # comments, optional leading
    "export ", values containing "=", and matching single or double outer quotes.

    Parse error messages intentionally exclude raw line contents so secrets
    are never exposed.
#>
function ConvertFrom-DotEnvContent {
    param(
        [string[]]$Lines = @(),
        [string]$SourceLabel = 'input'
    )

    $entries = [System.Collections.Generic.Dictionary[string, string]]::new(
        [System.StringComparer]::Ordinal
    )

    $lineNumber = 0

    foreach ($line in $Lines) {
        $lineNumber++

        if ($null -eq $line) {
            continue
        }

        if ($lineNumber -eq 1 -and $line.Length -gt 0 -and $line[0] -eq [char]0xFEFF) {
            $line = $line.Substring(1)
        }

        $line = $line.TrimEnd("`r")
        $trimmed = $line.Trim()

        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith('#')) {
            continue
        }

        $work = $trimmed -creplace '^export\s+', ''
        $separatorIndex = $work.IndexOf('=')

        if ($separatorIndex -lt 1) {
            throw "Invalid .env syntax in '$SourceLabel' on line $lineNumber."
        }

        $key = $work.Substring(0, $separatorIndex).Trim()

        if ($key -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
            throw "Invalid .env syntax in '$SourceLabel' on line $lineNumber."
        }

        $rawValue = $work.Substring($separatorIndex + 1).Trim()
        $value = $rawValue

        if ($rawValue.Length -gt 0 -and $rawValue[0] -eq '"') {
            $sb = [System.Text.StringBuilder]::new()
            $closed = $false
            $i = 1

            while ($i -lt $rawValue.Length) {
                $ch = $rawValue[$i]

                if ($ch -eq '\') {
                    if ($i + 1 -lt $rawValue.Length) {
                        $next = $rawValue[$i + 1]
                        switch ($next) {
                            '"' { [void]$sb.Append('"') }
                            '\' { [void]$sb.Append('\') }
                            'n' { [void]$sb.Append("`n") }
                            'r' { [void]$sb.Append("`r") }
                            't' { [void]$sb.Append("`t") }
                            default {
                                [void]$sb.Append('\')
                                [void]$sb.Append($next)
                            }
                        }
                        $i += 2
                        continue
                    }

                    [void]$sb.Append('\')
                    $i++
                    continue
                }

                if ($ch -eq '"') {
                    $closed = $true
                    $trailing = $rawValue.Substring($i + 1).Trim()
                    if ($trailing.Length -gt 0 -and -not $trailing.StartsWith('#')) {
                        throw "Invalid .env syntax in '$SourceLabel' on line ${lineNumber}: unexpected characters after closing quote."
                    }
                    break
                }

                [void]$sb.Append($ch)
                $i++
            }

            if (-not $closed) {
                throw "Unterminated double-quoted value in '$SourceLabel' on line $lineNumber."
            }

            $value = $sb.ToString()
        }
        elseif ($rawValue.Length -gt 0 -and $rawValue[0] -eq "'") {
            $closingIndex = $rawValue.IndexOf("'", 1)

            if ($closingIndex -lt 0) {
                throw "Unterminated single-quoted value in '$SourceLabel' on line $lineNumber."
            }

            $value = $rawValue.Substring(1, $closingIndex - 1)
            $trailing = $rawValue.Substring($closingIndex + 1).Trim()

            if ($trailing.Length -gt 0 -and -not $trailing.StartsWith('#')) {
                throw "Invalid .env syntax in '$SourceLabel' on line ${lineNumber}: unexpected characters after closing quote."
            }
        }

        if ($entries.ContainsKey($key)) {
            throw "Duplicate key '$key' in '$SourceLabel' on line $lineNumber."
        }

        $entries[$key] = $value
    }

    return $entries
}


<#
.SYNOPSIS
    Reads and parses a .env file into memory without persisting contents.
#>
function Read-DotEnvFile {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Environment file not found: $Path"
    }

    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop

    if ([string]::IsNullOrEmpty($raw)) {
        return ConvertFrom-DotEnvContent -Lines @() -SourceLabel $Path
    }

    if ($raw[0] -eq [char]0xFEFF) {
        $raw = $raw.Substring(1)
    }

    $lines = $raw -split "\r\n|\n|\r"

    return ConvertFrom-DotEnvContent -Lines @($lines) -SourceLabel $Path
}


<#
.SYNOPSIS
    Compares two parsed .env dictionaries and classifies differences.
#>
function Compare-DotEnvConfiguration {
    param(
        [Parameter(Mandatory)]
        [System.Collections.Generic.IDictionary[string, string]]$EnvA,

        [Parameter(Mandatory)]
        [System.Collections.Generic.IDictionary[string, string]]$EnvB
    )

    $keySet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )

    foreach ($k in $EnvA.Keys) {
        [void]$keySet.Add($k)
    }

    foreach ($k in $EnvB.Keys) {
        [void]$keySet.Add($k)
    }

    $sortedKeys = [System.Collections.Generic.List[string]]::new($keySet)
    $sortedKeys.Sort([System.StringComparer]::Ordinal)

    $results = [System.Collections.Generic.List[object]]::new()

    foreach ($key in $sortedKeys) {
        $inA = $EnvA.ContainsKey($key)
        $inB = $EnvB.ContainsKey($key)
        $valA = if ($inA) { $EnvA[$key] } else { '' }
        $valB = if ($inB) { $EnvB[$key] } else { '' }

        $category = ''
        $label = ''

        if (-not $inA -and $inB) {
            $category = 'MissingFromA'
            $label = 'Missing from A'
        }
        elseif ($inA -and -not $inB) {
            $category = 'MissingFromB'
            $label = 'Missing from B'
        }
        else {
            $emptyA = [string]::IsNullOrWhiteSpace($valA)
            $emptyB = [string]::IsNullOrWhiteSpace($valB)

            if ($emptyA -ne $emptyB) {
                $category = 'EmptyVsPopulated'
                $label = 'Empty vs populated'
            }
            elseif ([string]::Equals($valA, $valB, [System.StringComparison]::Ordinal)) {
                $category = 'Identical'
                $label = 'Identical'
            }
            else {
                $category = 'Different'
                $label = 'Different values'
            }
        }

        $results.Add([pscustomobject]@{
            Key           = $key
            Category      = $category
            CategoryLabel = $label
            InA           = $inA
            InB           = $inB
            ValueA        = $valA
            ValueB        = $valB
        })
    }

    return @($results)
}


<#
.SYNOPSIS
    Formats a single value cell for .env comparison output with masking.
#>
function Format-EnvComparisonValue {
    param(
        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [bool]$Present,

        [string]$Value = '',

        [string[]]$RevealList = @()
    )

    if (-not $Present) {
        return '<missing>'
    }

    if ($Value.Length -eq 0) {
        return '<empty>'
    }

    if ([string]::IsNullOrWhiteSpace($Value)) {
        return '<whitespace>'
    }

    foreach ($revealKey in $RevealList) {
        if ([string]::Equals($revealKey, $Key, [System.StringComparison]::Ordinal)) {
            return $Value
        }
    }

    return '********'
}


<#
.SYNOPSIS
    Truncates a string to fit within a console column width.
#>
function Format-TruncatedCell {
    param(
        [string]$Text = '',
        [Parameter(Mandatory)]
        [int]$Width
    )

    if ($Text.Length -le $Width) {
        return $Text
    }

    if ($Width -le 3) {
        return $Text.Substring(0, $Width)
    }

    return $Text.Substring(0, $Width - 3) + '...'
}


<#
.SYNOPSIS
    Displays a responsive side-by-side .env comparison report and summary.
#>
function Write-EnvComparisonReport {
    param(
        [object[]]$Comparisons = @(),
        [Parameter(Mandatory)]
        [string]$PathA,
        [Parameter(Mandatory)]
        [string]$PathB,
        [string[]]$Filter = @('All'),
        [string[]]$RevealList = @()
    )

    $showAll = $false
    foreach ($entry in $Filter) {
        if ($entry -eq 'All') {
            $showAll = $true
            break
        }
    }

    $filtered = if ($showAll) {
        @($Comparisons)
    }
    else {
        @(
            $Comparisons | Where-Object {
                $Filter -contains $_.Category
            }
        )
    }

    $title = 'Environment Configuration Comparison'
    Write-Host ''
    Write-Host $title -ForegroundColor White
    Write-Host ('=' * $title.Length) -ForegroundColor White
    Write-Host 'Mode: compare (.env)' -ForegroundColor DarkGray
    Write-Host "Environment A: $PathA" -ForegroundColor DarkGray
    Write-Host "Environment B: $PathB" -ForegroundColor DarkGray
    Write-Host ("Filter: " + ($Filter -join ', ')) -ForegroundColor DarkGray
    if ($RevealList.Count -gt 0) {
        Write-Host ("Values: masked by default (revealed keys: " + ($RevealList -join ', ') + ')') -ForegroundColor DarkGray
    }
    else {
        Write-Host 'Values: masked by default' -ForegroundColor DarkGray
    }

    $consoleWidth = 100
    try {
        $detectedWidth = $Host.UI.RawUI.WindowSize.Width
        if ($detectedWidth -ge 72) {
            $consoleWidth = $detectedWidth
        }
    }
    catch {
        $consoleWidth = 100
    }

    $catWidth = 18
    $gapCount = 3
    $gapWidth = 2
    $remaining = $consoleWidth - $catWidth - ($gapCount * $gapWidth) - 1
    if ($remaining -lt 48) {
        $remaining = 48
    }
    $keyWidth = [Math]::Max(18, [Math]::Floor($remaining * 0.4))
    $valWidth = [Math]::Max(14, [Math]::Floor(($remaining - $keyWidth) / 2))

    $formatString = "{0,-$catWidth}  {1,-$keyWidth}  {2,-$valWidth}  {3,-$valWidth}"

    Write-Section -Name 'Comparison'
    Write-Host ($formatString -f 'Category', 'Variable', 'Environment A', 'Environment B') -ForegroundColor White
    Write-Host ($formatString -f ('-' * $catWidth), ('-' * $keyWidth), ('-' * $valWidth), ('-' * $valWidth)) -ForegroundColor DarkGray

    if ($filtered.Count -eq 0) {
        Write-Host 'No variables matched the selected filter.' -ForegroundColor DarkGray
    }
    else {
        foreach ($row in $filtered) {
            $displayA = Format-EnvComparisonValue -Key $row.Key -Present $row.InA -Value $row.ValueA -RevealList $RevealList
            $displayB = Format-EnvComparisonValue -Key $row.Key -Present $row.InB -Value $row.ValueB -RevealList $RevealList

            $color = switch ($row.Category) {
                'Identical' { 'Green' }
                'Different' { 'Yellow' }
                'EmptyVsPopulated' { 'Yellow' }
                default { 'Red' }
            }

            Write-Host (
                $formatString -f
                (Format-TruncatedCell -Text $row.CategoryLabel -Width $catWidth),
                (Format-TruncatedCell -Text $row.Key -Width $keyWidth),
                (Format-TruncatedCell -Text $displayA -Width $valWidth),
                (Format-TruncatedCell -Text $displayB -Width $valWidth)
            ) -ForegroundColor $color
        }
    }

    $missingFromACount = @($Comparisons | Where-Object { $_.Category -eq 'MissingFromA' }).Count
    $missingFromBCount = @($Comparisons | Where-Object { $_.Category -eq 'MissingFromB' }).Count
    $differentCount = @($Comparisons | Where-Object { $_.Category -eq 'Different' }).Count
    $emptyVsPopulatedCount = @($Comparisons | Where-Object { $_.Category -eq 'EmptyVsPopulated' }).Count
    $identicalCount = @($Comparisons | Where-Object { $_.Category -eq 'Identical' }).Count
    $driftCount = $Comparisons.Count - $identicalCount

    Write-Section -Name 'Summary'
    Write-Host "$($Comparisons.Count) total variables" -ForegroundColor White
    Write-Host "$missingFromACount missing from A" -ForegroundColor $(if ($missingFromACount -gt 0) { 'Red' } else { 'Green' })
    Write-Host "$missingFromBCount missing from B" -ForegroundColor $(if ($missingFromBCount -gt 0) { 'Red' } else { 'Green' })
    Write-Host "$differentCount different values" -ForegroundColor $(if ($differentCount -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host "$emptyVsPopulatedCount empty vs populated" -ForegroundColor $(if ($emptyVsPopulatedCount -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host "$identicalCount identical" -ForegroundColor Green

    if (-not $showAll) {
        Write-Host "$($filtered.Count) shown (filtered)" -ForegroundColor DarkGray
    }

    return $driftCount
}


# ============================================================================
# Entry point
# ============================================================================

try {
    $hasCompareA = -not [string]::IsNullOrWhiteSpace($CompareEnvA)
    $hasCompareB = -not [string]::IsNullOrWhiteSpace($CompareEnvB)

    if ($hasCompareA -or $hasCompareB) {
        if (-not ($hasCompareA -and $hasCompareB)) {
            throw 'Both -CompareEnvA and -CompareEnvB must be specified to compare environment configurations.'
        }

        if ($Bootstrap) {
            Write-Warning '-Bootstrap has no effect in .env comparison mode.'
        }

        $envA = Read-DotEnvFile -Path $CompareEnvA
        $envB = Read-DotEnvFile -Path $CompareEnvB
        $comparisons = @(Compare-DotEnvConfiguration -EnvA $envA -EnvB $envB)
        $driftCount = Write-EnvComparisonReport `
            -Comparisons $comparisons `
            -PathA $CompareEnvA `
            -PathB $CompareEnvB `
            -Filter $CompareFilter `
            -RevealList $RevealKeys

        if ($driftCount -gt 0) {
            exit 1
        }

        exit 0
    }

    if ($Yes -and -not $Bootstrap) {
        Write-Warning '-Yes has no effect without -Bootstrap.'
    }

    $configuration = Get-EnvCheckConfig

    $projectName = Get-ConfigValue `
        -Object $configuration `
        -Name 'Name' `
        -Default 'Development Environment'

    Write-Host ''
    Write-Host $projectName -ForegroundColor White
    Write-Host ('=' * $projectName.Length) -ForegroundColor White

    if ($Bootstrap) {
        Write-Host 'Mode: check + bootstrap' -ForegroundColor DarkGray
    }
    else {
        Write-Host 'Mode: check only' -ForegroundColor DarkGray
    }

    $software = Get-ConfigValue `
        -Object $configuration `
        -Name 'Software' `
        -Default @()

    $environment = Get-ConfigValue `
        -Object $configuration `
        -Name 'Environment' `
        -Default @()

    $files = Get-ConfigValue `
        -Object $configuration `
        -Name 'Files' `
        -Default @()

    $connectivity = Get-ConfigValue `
        -Object $configuration `
        -Name 'Connectivity' `
        -Default @()

    $totalRequirements = (
        @($software).Count +
        @($environment).Count +
        @($files).Count +
        @($connectivity).Count
    )

    if ($totalRequirements -eq 0) {
        Write-Host ''
        Write-Host 'No requirements are configured. Create .\envcheck.json (see envcheck.example.json) or specify -Config <path>.' `
            -ForegroundColor DarkGray
    }

    Test-SoftwareRequirements -Software @($software)
    Test-EnvironmentRequirements -Environment @($environment)
    Test-FileRequirements -Files @($files)
    Test-ConnectivityRequirements -Connectivity @($connectivity)

    $failedCount = Write-EnvCheckSummary

    if ($Bootstrap) {
        Invoke-EnvCheckBootstrap
    }

    if ($failedCount -gt 0) {
        exit 1
    }

    exit 0
}
catch {
    Write-Host ''
    Write-Host "envcheck error: $($_.Exception.Message)" -ForegroundColor Red

    exit 2
}