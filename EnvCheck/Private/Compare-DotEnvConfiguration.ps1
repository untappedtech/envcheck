<#
.SYNOPSIS
    Compares two parsed .env dictionaries and classifies differences.
#>
function Compare-DotEnvConfiguration {
    param(
        [Parameter(Mandatory)]
        [System.Collections.Generic.IDictionary[string, string]]$EnvA,

        [Parameter(Mandatory)]
        [System.Collections.Generic.IDictionary[string, string]]$EnvB
    )

    $keySet = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::Ordinal
    )

    foreach ($k in $EnvA.Keys) {
        [void]$keySet.Add($k)
    }

    foreach ($k in $EnvB.Keys) {
        [void]$keySet.Add($k)
    }

    $sortedKeys = [System.Collections.Generic.List[string]]::new($keySet)
    $sortedKeys.Sort([System.StringComparer]::Ordinal)

    $results = [System.Collections.Generic.List[object]]::new()

    foreach ($key in $sortedKeys) {
        $inA = $EnvA.ContainsKey($key)
        $inB = $EnvB.ContainsKey($key)
        $valA = if ($inA) { $EnvA[$key] } else { '' }
        $valB = if ($inB) { $EnvB[$key] } else { '' }

        $category = ''
        $label = ''

        if (-not $inA -and $inB) {
            $category = 'MissingFromA'
            $label = 'Missing from A'
        }
        elseif ($inA -and -not $inB) {
            $category = 'MissingFromB'
            $label = 'Missing from B'
        }
        else {
            $emptyA = [string]::IsNullOrWhiteSpace($valA)
            $emptyB = [string]::IsNullOrWhiteSpace($valB)

            if ($emptyA -ne $emptyB) {
                $category = 'EmptyVsPopulated'
                $label = 'Empty vs populated'
            }
            elseif ([string]::Equals($valA, $valB, [System.StringComparison]::Ordinal)) {
                $category = 'Identical'
                $label = 'Identical'
            }
            else {
                $category = 'Different'
                $label = 'Different values'
            }
        }

        $results.Add([pscustomobject]@{
            Key           = $key
            Category      = $category
            CategoryLabel = $label
            InA           = $inA
            InB           = $inB
            ValueA        = $valA
            ValueB        = $valB
        })
    }

    return @($results)
}
