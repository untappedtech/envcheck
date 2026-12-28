<#
.SYNOPSIS
    Validates required files and their contents.

.DESCRIPTION
    Checks that each configured file exists and is not empty.

    Missing or zero-byte required files fail validation. Missing or zero-byte
    optional files produce warnings.

    Relative paths are evaluated from the current working directory.
#>
function Test-FileRequirements {
    param(
        [object[]]$Files = @()
    )

    if ($Files.Count -eq 0) {
        return
    }

    Write-Section -Name 'Files'

    foreach ($item in $Files) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed file'

        $path = Get-ConfigValue `
            -Object $item `
            -Name 'Path' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $failureStatus = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        if ([string]::IsNullOrWhiteSpace($path)) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Files' `
                -Name $name `
                -Message 'No file path configured.' `
                -Required $required

            continue
        }

        if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Files' `
                -Name $name `
                -Message "Not found: $path" `
                -Required $required

            continue
        }

        $file = Get-Item `
            -LiteralPath $path `
            -ErrorAction Stop

        if ($file.Length -eq 0) {
            Add-CheckResult `
                -Status $failureStatus `
                -Category 'Files' `
                -Name $name `
                -Message "File is empty: $path" `
                -Required $required `
                -FailureKind 'EmptyFile'

            continue
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Files' `
            -Name $name `
            -Message "$path ($($file.Length) bytes)" `
            -Required $required
    }
}
