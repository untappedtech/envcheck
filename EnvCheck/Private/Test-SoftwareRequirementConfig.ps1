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
