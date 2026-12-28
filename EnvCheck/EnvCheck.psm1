# Auto-generated module file for EnvCheck

Set-StrictMode -Version Latest

# Module state and defaults
$script:DefaultWingetSource = 'winget'
$script:EmbeddedConfig = @{
    Name         = 'Development Environment'
    Software     = @()
    Environment  = @()
    Files        = @()
    Connectivity = @()
}
$script:Results = [System.Collections.Generic.List[object]]::new()

# Import public functions
Get-ChildItem -Path "$PSScriptRoot\Public\*.ps1" | ForEach-Object {
    . $_.FullName
}

# Import private functions
Get-ChildItem -Path "$PSScriptRoot\Private\*.ps1" | ForEach-Object {
    . $_.FullName
}

# Export only public functions
$publicFunctions = @(
    Get-ChildItem -Path "$PSScriptRoot\Public\*.ps1" |
        ForEach-Object {
            $match = Select-String -Path $_.FullName -Pattern '^function\s+([^\s{]+)'
            if ($match) { $match.Matches.Groups[1].Value }
        }
)

Export-ModuleMember -Function $publicFunctions
