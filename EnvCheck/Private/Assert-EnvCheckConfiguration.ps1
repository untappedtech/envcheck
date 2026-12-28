<#
.SYNOPSIS
    Validates an envcheck configuration object and throws on any errors.

.DESCRIPTION
    Collects all independent validation errors across Root, Software,
    Environment, Files, and Connectivity against envcheck.schema.json.
    Throws a single error containing all diagnostics if validation fails.
#>
function Assert-EnvCheckConfiguration {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Configuration
    )

    $errors = @(Get-EnvCheckConfigurationErrors -Configuration $Configuration)
    if ($errors.Count -gt 0) {
        $details = ($errors | ForEach-Object { "  - $_" }) -join [Environment]::NewLine
        throw "Configuration validation failed with $($errors.Count) error(s):$([Environment]::NewLine)$details"
    }
}
