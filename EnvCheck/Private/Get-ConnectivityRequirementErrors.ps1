<#
.SYNOPSIS
    Collects all independent validation errors for a single Connectivity entry.
#>
function Get-ConnectivityRequirementErrors {
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$Connectivity,

        [Parameter(Mandatory)]
        [string]$Location
    )

    $errors = [System.Collections.Generic.List[string]]::new()

    if ($null -eq $Connectivity -or (-not ($Connectivity -is [System.Collections.IDictionary]) -and -not ($Connectivity -is [System.Management.Automation.PSCustomObject]))) {
        $errors.Add("${Location}: expected object.")
        return @($errors.ToArray())
    }

    $allowedProperties = @('Name', 'Host', 'Port', 'TimeoutMs', 'Required')
    foreach ($propName in (Get-ConfigPropertyNames -Object $Connectivity)) {
        if ($allowedProperties -notcontains $propName) {
            $errors.Add("${Location}.${propName}: unsupported property.")
        }
    }

    foreach ($stringProp in @('Name', 'Host')) {
        if (-not (Test-HasConfigProperty -Object $Connectivity -Name $stringProp)) {
            $errors.Add("${Location}.${stringProp}: required nonempty string.")
        }
        else {
            $propVal = $null
            if ($Connectivity -is [System.Collections.IDictionary]) { $propVal = $Connectivity[$stringProp] }
            else { $propVal = $Connectivity.PSObject.Properties[$stringProp].Value }
            if ($propVal -isnot [string] -or [string]::IsNullOrWhiteSpace($propVal)) {
                $errors.Add("${Location}.${stringProp}: expected nonempty string.")
            }
        }
    }

    if (-not (Test-HasConfigProperty -Object $Connectivity -Name 'Port')) {
        $errors.Add("${Location}.Port: required integer between 1 and 65535.")
    }
    else {
        $portVal = $null
        if ($Connectivity -is [System.Collections.IDictionary]) { $portVal = $Connectivity['Port'] }
        else { $portVal = $Connectivity.PSObject.Properties['Port'].Value }
        if (($portVal -isnot [int] -and $portVal -isnot [long]) -or $portVal -lt 1 -or $portVal -gt 65535) {
            $errors.Add("${Location}.Port: expected integer between 1 and 65535.")
        }
    }

    if (Test-HasConfigProperty -Object $Connectivity -Name 'TimeoutMs') {
        $timeoutVal = $null
        if ($Connectivity -is [System.Collections.IDictionary]) { $timeoutVal = $Connectivity['TimeoutMs'] }
        else { $timeoutVal = $Connectivity.PSObject.Properties['TimeoutMs'].Value }
        if (($timeoutVal -isnot [int] -and $timeoutVal -isnot [long]) -or $timeoutVal -lt 1) {
            $errors.Add("${Location}.TimeoutMs: expected positive integer.")
        }
    }

    if (Test-HasConfigProperty -Object $Connectivity -Name 'Required') {
        $reqVal = $null
        if ($Connectivity -is [System.Collections.IDictionary]) { $reqVal = $Connectivity['Required'] }
        else { $reqVal = $Connectivity.PSObject.Properties['Required'].Value }
        if ($reqVal -isnot [bool]) {
            $errors.Add("${Location}.Required: expected boolean.")
        }
    }

    return @($errors.ToArray())
}
