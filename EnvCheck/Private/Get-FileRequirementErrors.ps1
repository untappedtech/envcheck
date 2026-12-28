<#
.SYNOPSIS
    Collects all independent validation errors for a single Files entry.
#>
function Get-FileRequirementErrors {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$File,

        [Parameter(Mandatory)]
        [string]$Location
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if ($null -eq $File -or (-not ($File -is [System.Collections.IDictionary]) -and -not ($File -is [System.Management.Automation.PSCustomObject]))) {
        $errors.Add("${Location}: expected object.")
        return @($errors.ToArray())
    }

    $allowedProperties = @('Name', 'Path', 'Required')
    foreach ($propName in (Get-ConfigPropertyNames -Object $File)) {
        if ($allowedProperties -notcontains $propName) {
            $errors.Add("${Location}.${propName}: unsupported property.")
        }
    }

    foreach ($stringProp in @('Name', 'Path')) {
        if (-not (Test-HasConfigProperty -Object $File -Name $stringProp)) {
            $errors.Add("${Location}.${stringProp}: required nonempty string.")
        }
        else {
            $propVal = $null
            if ($File -is [System.Collections.IDictionary]) { $propVal = $File[$stringProp] }
            else { $propVal = $File.PSObject.Properties[$stringProp].Value }
            if ($propVal -isnot [string] -or [string]::IsNullOrWhiteSpace($propVal)) {
                $errors.Add("${Location}.${stringProp}: expected nonempty string.")
            }
        }
    }

    if (Test-HasConfigProperty -Object $File -Name 'Required') {
        $reqVal = $null
        if ($File -is [System.Collections.IDictionary]) { $reqVal = $File['Required'] }
        else { $reqVal = $File.PSObject.Properties['Required'].Value }
        if ($reqVal -isnot [bool]) {
            $errors.Add("${Location}.Required: expected boolean.")
        }
    }

    return @($errors.ToArray())
}
