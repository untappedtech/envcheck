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
