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
    param(
        [string]$Config = ''
    )

    $configPath = $null

    if (-not [string]::IsNullOrWhiteSpace($Config)) {
        $configPath = $Config
    }
    elseif (Test-Path -LiteralPath '.\envcheck.json' -PathType Leaf) {
        $configPath = '.\envcheck.json'
    }

    if ($null -eq $configPath) {
        return [pscustomobject]$script:EmbeddedConfig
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

    Assert-EnvCheckConfiguration -Configuration $configObject

    return $configObject
}
