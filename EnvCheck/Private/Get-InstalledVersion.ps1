<#
.SYNOPSIS
    Executes a program and determines its installed version.

.DESCRIPTION
    Runs the supplied executable using its configured version arguments,
    defaulting to --version.

    When VersionPattern is supplied, the pattern is used to extract the
    version from command output. The pattern must contain a named capture
    group named "version".

    When VersionPattern is omitted, the output is passed through the standard
    Get-NormalizedVersion parser.
#>
function Get-InstalledVersion {
    param(
        [Parameter(Mandatory)]
        [string]$Command,

        [object[]]$Arguments = @('--version'),

        [string]$VersionPattern = ''
    )

    try {
        $output = (
            & $Command @Arguments 2>&1 |
                Out-String
        ).Trim()

        # Some native Windows commands, including wsl.exe, may emit UTF-16-style
        # output containing embedded NUL characters when their output is captured.
        # Remove those characters before attempting version extraction.
        $output = $output.Replace("`0", '')

        if ($LASTEXITCODE -ne 0) {
            return [pscustomobject]@{
                Success = $false
                Version = $null
                Output  = $output
            }
        }

        if (
            $null -ne $VersionPattern -and
            $VersionPattern.Length -gt 0
        ) {
            $match = [regex]::Match(
                $output,
                $VersionPattern,
                [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
            )

            if (
                $match.Success -and
                $match.Groups['version'].Success
            ) {
                $version = $match.Groups['version'].Value
            }
            else {
                $version = $null
            }
        }
        else {
            $version = Get-NormalizedVersion `
                -Text $output
        }

        if ($null -eq $version -or $version.Length -eq 0) {
            return [pscustomobject]@{
                Success = $false
                Version = $null
                Output  = $output
            }
        }

        return [pscustomobject]@{
            Success = $true
            Version = $version
            Output  = $output
        }
    }
    catch {
        return [pscustomobject]@{
            Success = $false
            Version = $null
            Output  = $_.Exception.Message
        }
    }
}
