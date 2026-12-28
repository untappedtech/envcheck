<#
.SYNOPSIS
    Validates an envcheck JSON configuration file without executing checks.

.DESCRIPTION
    Performs lightweight runtime validation of an envcheck JSON configuration
    file using the existing configuration contract checks.

    Returns an object containing IsValid and Errors, and does not perform
    environment checks, bootstrap, or call exit.

.PARAMETER Path
    Path to the envcheck JSON configuration file to validate.
#>
function Test-EnvCheckConfiguration {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Path
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        $errors.Add("Configuration file not found: $Path")
        return [pscustomobject]@{
            IsValid = $false
            Errors  = @($errors.ToArray())
        }
    }

    $configObject = $null
    try {
        $json = Get-Content -LiteralPath $Path -Raw
        $configObject = $json | ConvertFrom-Json
    }
    catch {
        $errors.Add("Could not load configuration '$Path': $($_.Exception.Message)")
        return [pscustomobject]@{
            IsValid = $false
            Errors  = @($errors.ToArray())
        }
    }

    try {
        Assert-EnvCheckConfiguration -Configuration $configObject
    }
    catch {
        $errors.Add($_.Exception.Message)
        return [pscustomobject]@{
            IsValid = $false
            Errors  = @($errors.ToArray())
        }
    }

    $software = Get-ConfigValue `
        -Object $configObject `
        -Name 'Software' `
        -Default @()

    foreach ($item in @($software)) {
        $check = Test-SoftwareRequirementConfig -Software $item
        if (-not $check.Success) {
            $errors.Add($check.Message)
        }
    }

    return [pscustomobject]@{
        IsValid = ($errors.Count -eq 0)
        Errors  = @($errors.ToArray())
    }
}
