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
