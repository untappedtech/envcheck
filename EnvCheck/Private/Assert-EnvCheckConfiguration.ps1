<#
.SYNOPSIS
    Performs lightweight runtime validation of top-level configuration shape.

.DESCRIPTION
    Checks required properties, allowed top-level keys, and SchemaVersion
    against envcheck.schema.json without requiring an external JSON Schema
    validator dependency.
#>
function Assert-EnvCheckConfiguration {
    param(
        [Parameter(Mandatory)]
        [object]$Configuration
    )

    $allowedKeys = @(
        '$schema'
        'Name'
        'SchemaVersion'
        'Software'
        'Environment'
        'Files'
        'Connectivity'
    )

    foreach ($propName in (Get-ConfigPropertyNames -Object $Configuration)) {
        if ($allowedKeys -notcontains $propName) {
            throw "Unsupported top-level configuration property '$propName'."
        }
    }

    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Name')) {
        throw "Configuration property 'Name' is required and must be a non-empty string."
    }

    $name = Get-ConfigValue -Object $Configuration -Name 'Name'
    if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name)) {
        throw "Configuration property 'Name' is required and must be a non-empty string."
    }

    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Software')) {
        throw "Configuration property 'Software' is required."
    }

    $softwareProp = $null
    if ($Configuration -is [System.Collections.IDictionary]) {
        $softwareProp = $Configuration['Software']
    }
    else {
        $softwareProp = $Configuration.PSObject.Properties['Software'].Value
    }
    if ($softwareProp -isnot [System.Array]) {
        throw "Configuration property 'Software' must be an array."
    }

    foreach ($arrayProp in @('Environment', 'Files', 'Connectivity')) {
        if (Test-HasConfigProperty -Object $Configuration -Name $arrayProp) {
            $arrayValue = $null
            if ($Configuration -is [System.Collections.IDictionary]) {
                $arrayValue = $Configuration[$arrayProp]
            }
            else {
                $arrayValue = $Configuration.PSObject.Properties[$arrayProp].Value
            }
            if ($arrayValue -isnot [System.Array]) {
                throw "Configuration property '$arrayProp' must be an array."
            }
        }
    }

    if (Test-HasConfigProperty -Object $Configuration -Name 'SchemaVersion') {
        $schemaVersion = Get-ConfigValue -Object $Configuration -Name 'SchemaVersion'
        if (($schemaVersion -isnot [int] -and $schemaVersion -isnot [long]) -or $schemaVersion -ne 1) {
            throw "Unsupported SchemaVersion. Expected integer 1."
        }
    }
}
