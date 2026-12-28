<#
.SYNOPSIS
    Validates an envcheck configuration object and returns all errors.
#>
function Get-EnvCheckConfigurationErrors {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Configuration
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if ($null -eq $Configuration -or (-not ($Configuration -is [System.Collections.IDictionary]) -and -not ($Configuration -is [System.Management.Automation.PSCustomObject]))) {
        $errors.Add('Root: expected JSON object.')
        return @($errors.ToArray())
    }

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
            $errors.Add("Root.${propName}: unsupported property.")
        }
    }

    if (Test-HasConfigProperty -Object $Configuration -Name '$schema') {
        $schemaVal = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $schemaVal = $Configuration['$schema'] }
        else { $schemaVal = $Configuration.PSObject.Properties['$schema'].Value }
        if ($schemaVal -isnot [string]) {
            $errors.Add('Root.$schema: expected string.')
        }
    }

    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Name')) {
        $errors.Add('Root.Name: required nonempty string.')
    }
    else {
        $nameVal = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $nameVal = $Configuration['Name'] }
        else { $nameVal = $Configuration.PSObject.Properties['Name'].Value }
        if ($nameVal -isnot [string] -or [string]::IsNullOrWhiteSpace($nameVal)) {
            $errors.Add('Root.Name: expected nonempty string.')
        }
    }

    if (Test-HasConfigProperty -Object $Configuration -Name 'SchemaVersion') {
        $schemaVersion = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $schemaVersion = $Configuration['SchemaVersion'] }
        else { $schemaVersion = $Configuration.PSObject.Properties['SchemaVersion'].Value }
        if (($schemaVersion -isnot [int] -and $schemaVersion -isnot [long]) -or $schemaVersion -ne 1) {
            $errors.Add('Root.SchemaVersion: expected integer 1.')
        }
    }

    $softwareArr = $null
    if (-not (Test-HasConfigProperty -Object $Configuration -Name 'Software')) {
        $errors.Add('Root.Software: required array.')
    }
    else {
        $rawSoftware = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $rawSoftware = $Configuration['Software'] }
        else { $rawSoftware = $Configuration.PSObject.Properties['Software'].Value }
        if ($rawSoftware -isnot [System.Array]) {
            $errors.Add('Root.Software: expected array.')
        }
        else {
            $softwareArr = $rawSoftware
        }
    }

    $environmentArr = $null
    if (Test-HasConfigProperty -Object $Configuration -Name 'Environment') {
        $rawEnvironment = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $rawEnvironment = $Configuration['Environment'] }
        else { $rawEnvironment = $Configuration.PSObject.Properties['Environment'].Value }
        if ($rawEnvironment -isnot [System.Array]) {
            $errors.Add('Root.Environment: expected array.')
        }
        else {
            $environmentArr = $rawEnvironment
        }
    }

    $filesArr = $null
    if (Test-HasConfigProperty -Object $Configuration -Name 'Files') {
        $rawFiles = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $rawFiles = $Configuration['Files'] }
        else { $rawFiles = $Configuration.PSObject.Properties['Files'].Value }
        if ($rawFiles -isnot [System.Array]) {
            $errors.Add('Root.Files: expected array.')
        }
        else {
            $filesArr = $rawFiles
        }
    }

    $connectivityArr = $null
    if (Test-HasConfigProperty -Object $Configuration -Name 'Connectivity') {
        $rawConnectivity = $null
        if ($Configuration -is [System.Collections.IDictionary]) { $rawConnectivity = $Configuration['Connectivity'] }
        else { $rawConnectivity = $Configuration.PSObject.Properties['Connectivity'].Value }
        if ($rawConnectivity -isnot [System.Array]) {
            $errors.Add('Root.Connectivity: expected array.')
        }
        else {
            $connectivityArr = $rawConnectivity
        }
    }

    if ($null -ne $softwareArr) {
        for ($i = 0; $i -lt $softwareArr.Count; $i++) {
            foreach ($err in @(Get-SoftwareRequirementErrors -Software $softwareArr[$i] -Location "Software[$i]")) {
                $errors.Add($err)
            }
        }
    }

    if ($null -ne $environmentArr) {
        for ($i = 0; $i -lt $environmentArr.Count; $i++) {
            foreach ($err in @(Get-EnvironmentRequirementErrors -Environment $environmentArr[$i] -Location "Environment[$i]")) {
                $errors.Add($err)
            }
        }
    }

    if ($null -ne $filesArr) {
        for ($i = 0; $i -lt $filesArr.Count; $i++) {
            foreach ($err in @(Get-FileRequirementErrors -File $filesArr[$i] -Location "Files[$i]")) {
                $errors.Add($err)
            }
        }
    }

    if ($null -ne $connectivityArr) {
        for ($i = 0; $i -lt $connectivityArr.Count; $i++) {
            foreach ($err in @(Get-ConnectivityRequirementErrors -Connectivity $connectivityArr[$i] -Location "Connectivity[$i]")) {
                $errors.Add($err)
            }
        }
    }

    return @($errors.ToArray())
}
