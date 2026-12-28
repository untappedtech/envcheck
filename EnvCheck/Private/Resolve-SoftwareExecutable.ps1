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
