<#
.SYNOPSIS
    Collects all independent validation errors for a single Environment entry.
#>
function Get-EnvironmentRequirementErrors {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Environment,

        [Parameter(Mandatory)]
        [string]$Location
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if ($null -eq $Environment -or (-not ($Environment -is [System.Collections.IDictionary]) -and -not ($Environment -is [System.Management.Automation.PSCustomObject]))) {
        $errors.Add("${Location}: expected object.")
        return @($errors.ToArray())
    }

    $allowedProperties = @('Name', 'Required', 'Secret')
    foreach ($propName in (Get-ConfigPropertyNames -Object $Environment)) {
        if ($allowedProperties -notcontains $propName) {
            $errors.Add("${Location}.${propName}: unsupported property.")
        }
    }

    if (-not (Test-HasConfigProperty -Object $Environment -Name 'Name')) {
        $errors.Add("${Location}.Name: required nonempty string.")
    }
    else {
        $nameVal = $null
        if ($Environment -is [System.Collections.IDictionary]) { $nameVal = $Environment['Name'] }
        else { $nameVal = $Environment.PSObject.Properties['Name'].Value }
        if ($nameVal -isnot [string] -or [string]::IsNullOrWhiteSpace($nameVal)) {
            $errors.Add("${Location}.Name: expected nonempty string.")
        }
    }

    foreach ($boolProp in @('Required', 'Secret')) {
        if (Test-HasConfigProperty -Object $Environment -Name $boolProp) {
            $boolVal = $null
            if ($Environment -is [System.Collections.IDictionary]) { $boolVal = $Environment[$boolProp] }
            else { $boolVal = $Environment.PSObject.Properties[$boolProp].Value }
            if ($boolVal -isnot [bool]) {
                $errors.Add("${Location}.${boolProp}: expected boolean.")
            }
        }
    }

    return @($errors.ToArray())
}
