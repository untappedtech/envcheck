<#
.SYNOPSIS
    Resolves the executable backing a Windows service.

.DESCRIPTION
    Locates the requested Windows service and extracts its executable path
    from BinaryPathName.

    Falls back to Win32_Service through CIM when BinaryPathName is not exposed
    by Get-Service.

    Handles both quoted and unquoted executable paths and verifies that the
    resolved executable exists on disk.
#>
function Get-ServiceExecutablePath {
    param(
        [Parameter(Mandatory)]
        [string]$ServiceName
    )

    $service = Get-Service `
        -Name $ServiceName `
        -ErrorAction SilentlyContinue

    if ($null -eq $service) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $null
            Executable = ''
            Message    = "Service '$ServiceName' was not found."
        }
    }

    $binaryPath = $null

    if ($null -ne $service.PSObject.Properties['BinaryPathName']) {
        $binaryPath = $service.BinaryPathName
    }

    # Windows PowerShell may not expose BinaryPathName through Get-Service.
    # In that case, retrieve PathName from Win32_Service through CIM.
    if ($null -eq $binaryPath -or $binaryPath.Length -eq 0) {
        $escapedServiceName = $ServiceName.Replace("'", "''")

        $cimService = Get-CimInstance `
            -ClassName 'Win32_Service' `
            -Filter "Name='$escapedServiceName'" `
            -ErrorAction SilentlyContinue

        if ($null -ne $cimService) {
            $binaryPath = $cimService.PathName
        }
    }

    if ($null -eq $binaryPath -or $binaryPath.Length -eq 0) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = ''
            Message    = "Could not obtain BinaryPathName for service '$ServiceName'."
        }
    }

    $executable = ''

    # Example:
    #
    # "C:\Program Files\MySQL\MySQL Server 8.4\bin\mysqld.exe"
    #     --defaults-file="C:\ProgramData\MySQL\..."
    #
    # Quoted paths are straightforward because the closing quote marks
    # the end of the executable path.
    if ($binaryPath.StartsWith('"')) {
        $closingQuote = $binaryPath.IndexOf('"', 1)

        if ($closingQuote -gt 1) {
            $executable = $binaryPath.Substring(
                1,
                $closingQuote - 1
            )
        }
    }
    else {
        # For an unquoted service path, capture through the first .exe.
        # This avoids incorrectly splitting paths containing spaces.
        $match = [regex]::Match(
            $binaryPath,
            '^(?<executable>.*?\.exe)(?:\s|$)',
            [System.Text.RegularExpressions.RegexOptions]::IgnoreCase
        )

        if ($match.Success) {
            $executable = $match.Groups['executable'].Value
        }
    }

    if ($executable.Length -eq 0) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = ''
            Message    = "Could not parse the executable from service path: $binaryPath"
        }
    }

    if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
        return [pscustomobject]@{
            Success    = $false
            Service    = $service
            Executable = $executable
            Message    = "Service executable was not found: $executable"
        }
    }

    return [pscustomobject]@{
        Success    = $true
        Service    = $service
        Executable = $executable
        Message    = ''
    }
}
