<#
.SYNOPSIS
    Validates development-environment requirements using envcheck.

.DESCRIPTION
    Performs software, environment-variable, file, and TCP connectivity
    validation against an envcheck JSON configuration file or the embedded
    default configuration.

    When -Bootstrap is specified, missing software with a configured PackageId
    may be offered for installation through Winget.

    Returns a structured result object and does not terminate the PowerShell
    host with exit.

.PARAMETER Config
    Optional path to an envcheck JSON configuration file.

    If omitted, envcheck looks for .\envcheck.json in the current directory.
    If that file does not exist, the embedded configuration is used.

.PARAMETER Bootstrap
    Enables optional Winget remediation for missing software.

.PARAMETER Yes
    Automatically accepts configured Winget installations and agreements.
    Has no effect unless -Bootstrap is also specified.

.PARAMETER NonInteractive
    Prevents envcheck from prompting for input. When combined with -Bootstrap
    without -Yes, installations are skipped.
#>
function Invoke-EnvCheck {
    [CmdletBinding()]
    param(
        [Parameter(Position = 0)]
        [string]$Config,

        [switch]$Bootstrap,

        [switch]$Yes,

        [switch]$NonInteractive
    )

    $script:Results = [System.Collections.Generic.List[object]]::new()

    if ($Yes -and -not $Bootstrap) {
        Write-Warning '-Yes has no effect without -Bootstrap.'
    }

    $configuration = Get-EnvCheckConfig -Config $Config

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

    $failedCount = Write-EnvCheckSummary -Bootstrap:$Bootstrap

    if ($Bootstrap) {
        Invoke-EnvCheckBootstrap -Yes:$Yes -NonInteractive:$NonInteractive
    }

    $passedCount = @(
        $script:Results | Where-Object { $_.Status -eq 'PASS' }
    ).Count

    $warningCount = @(
        $script:Results | Where-Object { $_.Status -eq 'WARN' }
    ).Count

    return [pscustomobject]@{
        Name     = $projectName
        Passed   = $passedCount
        Warnings = $warningCount
        Failed   = $failedCount
        Success  = ($failedCount -eq 0)
        Results  = @($script:Results.ToArray())
    }
}
