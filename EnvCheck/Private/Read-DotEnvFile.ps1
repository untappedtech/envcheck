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
