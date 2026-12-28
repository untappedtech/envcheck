<#
.SYNOPSIS
    Displays a responsive side-by-side .env comparison report and summary.
#>
function Write-EnvComparisonReport {
    param(
        [object[]]$Comparisons = @(),
        [Parameter(Mandatory)]
        [string]$PathA,
        [Parameter(Mandatory)]
        [string]$PathB,
        [string[]]$Filter = @('All'),
        [string[]]$RevealList = @()
    )

    $showAll = $false
    foreach ($entry in $Filter) {
        if ($entry -eq 'All') {
            $showAll = $true
            break
        }
    }

    $filtered = if ($showAll) {
        @($Comparisons)
    }
    else {
        @(
            $Comparisons | Where-Object {
                $Filter -contains $_.Category
            }
        )
    }

    $title = 'Environment Configuration Comparison'
    Write-Host ''
    Write-Host $title -ForegroundColor White
    Write-Host ('=' * $title.Length) -ForegroundColor White
    Write-Host 'Mode: compare (.env)' -ForegroundColor DarkGray
    Write-Host "Environment A: $PathA" -ForegroundColor DarkGray
    Write-Host "Environment B: $PathB" -ForegroundColor DarkGray
    Write-Host ("Filter: " + ($Filter -join ', ')) -ForegroundColor DarkGray
    if ($RevealList.Count -gt 0) {
        Write-Host ("Values: masked by default (revealed keys: " + ($RevealList -join ', ') + ')') -ForegroundColor DarkGray
    }
    else {
        Write-Host 'Values: masked by default' -ForegroundColor DarkGray
    }

    $consoleWidth = 100
    try {
        $detectedWidth = $Host.UI.RawUI.WindowSize.Width
        if ($detectedWidth -ge 72) {
            $consoleWidth = $detectedWidth
        }
    }
    catch {
        $consoleWidth = 100
    }

    $catWidth = 18
    $gapCount = 3
    $gapWidth = 2
    $remaining = $consoleWidth - $catWidth - ($gapCount * $gapWidth) - 1
    if ($remaining -lt 48) {
        $remaining = 48
    }
    $keyWidth = [Math]::Max(18, [Math]::Floor($remaining * 0.4))
    $valWidth = [Math]::Max(14, [Math]::Floor(($remaining - $keyWidth) / 2))

    $formatString = "{0,-$catWidth}  {1,-$keyWidth}  {2,-$valWidth}  {3,-$valWidth}"

    Write-Section -Name 'Comparison'
    Write-Host ($formatString -f 'Category', 'Variable', 'Environment A', 'Environment B') -ForegroundColor White
    Write-Host ($formatString -f ('-' * $catWidth), ('-' * $keyWidth), ('-' * $valWidth), ('-' * $valWidth)) -ForegroundColor DarkGray

    if ($filtered.Count -eq 0) {
        Write-Host 'No variables matched the selected filter.' -ForegroundColor DarkGray
    }
    else {
        foreach ($row in $filtered) {
            $displayA = Format-EnvComparisonValue -Key $row.Key -Present $row.InA -Value $row.ValueA -RevealList $RevealList
            $displayB = Format-EnvComparisonValue -Key $row.Key -Present $row.InB -Value $row.ValueB -RevealList $RevealList

            $color = switch ($row.Category) {
                'Identical' { 'Green' }
                'Different' { 'Yellow' }
                'EmptyVsPopulated' { 'Yellow' }
                default { 'Red' }
            }

            Write-Host (
                $formatString -f
                (Format-TruncatedCell -Text $row.CategoryLabel -Width $catWidth),
                (Format-TruncatedCell -Text $row.Key -Width $keyWidth),
                (Format-TruncatedCell -Text $displayA -Width $valWidth),
                (Format-TruncatedCell -Text $displayB -Width $valWidth)
            ) -ForegroundColor $color
        }
    }

    $missingFromACount = @($Comparisons | Where-Object { $_.Category -eq 'MissingFromA' }).Count
    $missingFromBCount = @($Comparisons | Where-Object { $_.Category -eq 'MissingFromB' }).Count
    $differentCount = @($Comparisons | Where-Object { $_.Category -eq 'Different' }).Count
    $emptyVsPopulatedCount = @($Comparisons | Where-Object { $_.Category -eq 'EmptyVsPopulated' }).Count
    $identicalCount = @($Comparisons | Where-Object { $_.Category -eq 'Identical' }).Count
    $driftCount = $Comparisons.Count - $identicalCount

    Write-Section -Name 'Summary'
    Write-Host "$($Comparisons.Count) total variables" -ForegroundColor White
    Write-Host "$missingFromACount missing from A" -ForegroundColor $(if ($missingFromACount -gt 0) { 'Red' } else { 'Green' })
    Write-Host "$missingFromBCount missing from B" -ForegroundColor $(if ($missingFromBCount -gt 0) { 'Red' } else { 'Green' })
    Write-Host "$differentCount different values" -ForegroundColor $(if ($differentCount -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host "$emptyVsPopulatedCount empty vs populated" -ForegroundColor $(if ($emptyVsPopulatedCount -gt 0) { 'Yellow' } else { 'Green' })
    Write-Host "$identicalCount identical" -ForegroundColor Green

    if (-not $showAll) {
        Write-Host "$($filtered.Count) shown (filtered)" -ForegroundColor DarkGray
    }

    return $driftCount
}
