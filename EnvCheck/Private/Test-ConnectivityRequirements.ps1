<#
.SYNOPSIS
    Validates configured network connectivity requirements.

.DESCRIPTION
    Checks each configured host and TCP port using Test-TcpEndpoint.

    Required endpoints fail validation when unreachable, while optional
    endpoints generate warnings.
#>
function Test-ConnectivityRequirements {
    param(
        [object[]]$Connectivity = @()
    )

    if ($Connectivity.Count -eq 0) {
        return
    }

    Write-Section -Name 'Connectivity'

    foreach ($item in $Connectivity) {
        $name = Get-ConfigValue `
            -Object $item `
            -Name 'Name' `
            -Default 'Unnamed endpoint'

        $hostName = Get-ConfigValue `
            -Object $item `
            -Name 'Host' `
            -Default ''

        $port = Get-ConfigValue `
            -Object $item `
            -Name 'Port' `
            -Default 0

        $timeoutMs = Get-ConfigValue `
            -Object $item `
            -Name 'TimeoutMs' `
            -Default 3000

        $required = Get-ConfigValue `
            -Object $item `
            -Name 'Required' `
            -Default $true

        if (
            [string]::IsNullOrWhiteSpace($hostName) -or
            $port -lt 1 -or
            $port -gt 65535
        ) {
            Add-CheckResult `
                -Status 'FAIL' `
                -Category 'Connectivity' `
                -Name $name `
                -Message 'Host or port is invalid.' `
                -Required $required

            continue
        }

        $available = Test-TcpEndpoint `
            -HostName $hostName `
            -Port $port `
            -TimeoutMs $timeoutMs

        if ($available) {
            Add-CheckResult `
                -Status 'PASS' `
                -Category 'Connectivity' `
                -Name $name `
                -Message "$hostName`:$port" `
                -Required $required

            continue
        }

        $status = if ($required) {
            'FAIL'
        }
        else {
            'WARN'
        }

        Add-CheckResult `
            -Status $status `
            -Category 'Connectivity' `
            -Name $name `
            -Message "Unable to connect to $hostName`:$port within $timeoutMs ms." `
            -Required $required
    }
}
