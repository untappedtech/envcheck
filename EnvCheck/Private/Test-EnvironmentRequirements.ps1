<#
.SYNOPSIS
    Validates required environment variables.

.DESCRIPTION
    Checks whether configured environment variables are available to the
    current PowerShell process.

    Missing required values fail the check. Missing optional values generate
    warnings. Values marked Secret are never written to the console.
#>
function Test-EnvironmentRequirements {
    param(
        [object[]]$Environment = @()
    )

    if ($Environment.Count -eq 0) {
        return
    }

    Write-Section -Name 'Environment'

    foreach ($item in $Environment) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default ''

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        $secret = Get-ConfigValue `
            -Object $item `
            -Name 'Secret' `
            -Default $false

        if ([string]::IsNullOrWhiteSpace($name)) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Environment' `
                -Name '<unnamed>' `
                -Message 'Environment variable name is missing.' `
                -Required $required

            continue
        }

        $value = [Environment]::GetEnvironmentVariable($name)

        if ([string]::IsNullOrWhiteSpace($value)) {
            $status = if ($required) {
                'FAIL'
            }
            else {
                'WARN'
            }

            Add-CheckResult `
                -Status $status `
                -Category 'Environment' `
                -Name $name `
                -Message 'Not configured.' `
                -Required $required

            continue
        }

        $displayValue = if ($secret) {
            '********'
        }
        else {
            $value
        }

        Add-CheckResult `
            -Status 'PASS' `
            -Category 'Environment' `
            -Name $name `
            -Message $displayValue `
            -Required $required
    }
}
