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
