<#
.SYNOPSIS
    Tests TCP connectivity to a host and port.

.DESCRIPTION
    Attempts to establish a TCP connection to the specified endpoint within
    the configured timeout.

    Returns true when the connection succeeds and false when the connection
    fails or times out.

    This test validates TCP reachability only. It does not perform
    protocol-level or authentication checks.
#>
function Test-TcpEndpoint {
    param(
        [Parameter(Mandatory)]
        [string]$HostName,

        [Parameter(Mandatory)]
        [int]$Port,

        [int]$TimeoutMs = 3000
    )

    $client = [System.Net.Sockets.TcpClient]::new()

    try {
        $task = $client.ConnectAsync(
            $HostName,
            $Port
        )

        $completed = $task.Wait($TimeoutMs)

        if (-not $completed) {
            return $false
        }

        return $client.Connected
    }
    catch {
        return $false
    }
    finally {
        $client.Dispose()
    }
}
