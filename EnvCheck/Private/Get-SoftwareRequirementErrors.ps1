<#
.SYNOPSIS
    Collects all independent validation errors for a single Software entry.
#>
function Get-SoftwareRequirementErrors {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Software,

        [Parameter(Mandatory)]
        [string]$Location
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if ($null -eq $Software -or (-not ($Software -is [System.Collections.IDictionary]) -and -not ($Software -is [System.Management.Automation.PSCustomObject]))) {
        $errors.Add("${Location}: expected object.")
        return @($errors.ToArray())
    }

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
            $errors.Add("${Location}.${propName}: unsupported property.")
        }
    }

    if (-not (Test-HasConfigProperty -Object $Software -Name 'Name')) {
        $errors.Add("${Location}.Name: required nonempty string.")
    }
    else {
        $nameVal = $null
        if ($Software -is [System.Collections.IDictionary]) { $nameVal = $Software['Name'] }
        else { $nameVal = $Software.PSObject.Properties['Name'].Value }
        if ($nameVal -isnot [string] -or [string]::IsNullOrWhiteSpace($nameVal)) {
            $errors.Add("${Location}.Name: expected nonempty string.")
        }
    }

    foreach ($stringProp in @('Command', 'Service', 'Path', 'PackageId', 'Version', 'VersionPattern')) {
        if (Test-HasConfigProperty -Object $Software -Name $stringProp) {
            $propValue = $null
            if ($Software -is [System.Collections.IDictionary]) { $propValue = $Software[$stringProp] }
            else { $propValue = $Software.PSObject.Properties[$stringProp].Value }
            if ($propValue -isnot [string] -or [string]::IsNullOrWhiteSpace($propValue)) {
                $errors.Add("${Location}.${stringProp}: expected nonempty string.")
            }
        }
    }

    foreach ($boolProp in @('Required', 'MustBeRunning')) {
        if (Test-HasConfigProperty -Object $Software -Name $boolProp) {
            $boolValue = $null
            if ($Software -is [System.Collections.IDictionary]) { $boolValue = $Software[$boolProp] }
            else { $boolValue = $Software.PSObject.Properties[$boolProp].Value }
            if ($boolValue -isnot [bool]) {
                $errors.Add("${Location}.${boolProp}: expected boolean.")
            }
        }
    }

    $hasCommand = Test-HasConfigProperty -Object $Software -Name 'Command'
    $hasService = Test-HasConfigProperty -Object $Software -Name 'Service'
    $hasPath = Test-HasConfigProperty -Object $Software -Name 'Path'
    $hasPackageId = Test-HasConfigProperty -Object $Software -Name 'PackageId'

    $primaryDetectors = [System.Collections.Generic.List[string]]::new()
    if ($hasCommand) { $primaryDetectors.Add('Command') }
    if ($hasService) { $primaryDetectors.Add('Service') }
    if ($hasPath) { $primaryDetectors.Add('Path') }

    $strategy = ''
    if ($primaryDetectors.Count -gt 1) {
        $errors.Add("${Location}: detection strategies are mutually exclusive ($($primaryDetectors -join ', ')).")
    }
    elseif ($primaryDetectors.Count -eq 1) {
        $strategy = $primaryDetectors[0]
    }
    elseif ($hasPackageId) {
        $strategy = 'Package'
    }
    else {
        $errors.Add("${Location}: specify Command, Service, Path, or PackageId.")
    }

    if ((Test-HasConfigProperty -Object $Software -Name 'MustBeRunning') -and $strategy -ne 'Service') {
        $errors.Add("${Location}.MustBeRunning: only valid when Service is configured.")
    }

    $hasVersion = Test-HasConfigProperty -Object $Software -Name 'Version'
    if ($hasVersion) {
        $versionVal = $null
        if ($Software -is [System.Collections.IDictionary]) { $versionVal = $Software['Version'] }
        else { $versionVal = $Software.PSObject.Properties['Version'].Value }
        if ($versionVal -is [string] -and -not [string]::IsNullOrWhiteSpace($versionVal)) {
            if ($versionVal -notmatch '^\d+(?:\.\d+)*(?:\.x)?$') {
                $errors.Add("${Location}.Version: invalid version format.")
            }
        }
    }

    if (Test-HasConfigProperty -Object $Software -Name 'VersionArguments') {
        if ($strategy -eq 'Package') {
            $errors.Add("${Location}.VersionArguments: not supported for PackageId-only detection.")
        }

        $versionArgs = $null
        if ($Software -is [System.Collections.IDictionary]) { $versionArgs = $Software['VersionArguments'] }
        else { $versionArgs = $Software.PSObject.Properties['VersionArguments'].Value }

        if ($versionArgs -isnot [System.Array] -or $versionArgs.Count -lt 1) {
            $errors.Add("${Location}.VersionArguments: expected nonempty array of strings.")
        }
        else {
            $seenArgs = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
            $hasNonString = $false
            $hasDuplicate = $false

            foreach ($arg in $versionArgs) {
                if ($arg -isnot [string]) {
                    $hasNonString = $true
                    continue
                }
                if (-not $seenArgs.Add($arg)) {
                    $hasDuplicate = $true
                }
            }

            if ($hasNonString) {
                $errors.Add("${Location}.VersionArguments: must contain only strings.")
            }
            if ($hasDuplicate) {
                $errors.Add("${Location}.VersionArguments: elements must be unique.")
            }
        }
    }

    if (Test-HasConfigProperty -Object $Software -Name 'VersionPattern') {
        if (-not $hasVersion) {
            $errors.Add("${Location}.VersionPattern: requires Version to be configured.")
        }

        if ($strategy -eq 'Package') {
            $errors.Add("${Location}.VersionPattern: not supported for PackageId-only detection.")
        }

        $patternVal = $null
        if ($Software -is [System.Collections.IDictionary]) { $patternVal = $Software['VersionPattern'] }
        else { $patternVal = $Software.PSObject.Properties['VersionPattern'].Value }

        if ($patternVal -is [string] -and -not [string]::IsNullOrWhiteSpace($patternVal)) {
            if ($patternVal -notmatch '\(\?<version>') {
                $errors.Add("${Location}.VersionPattern: must contain named capture group '(?<version>...)'.")
            }
            else {
                try {
                    [void][regex]::new(
                        $patternVal,
                        [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
                    )
                }
                catch {
                    $errors.Add("${Location}.VersionPattern: invalid regular expression.")
                }
            }
        }
    }

    return @($errors.ToArray())
}
