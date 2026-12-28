<#
.SYNOPSIS
    Parses lines from a .env configuration file into a key-value dictionary.

.DESCRIPTION
    Safely parses dotenv-style entries without executing content or performing
    variable interpolation. Supports blank lines, # comments, optional leading
    "export ", values containing "=", and matching single or double outer quotes.

    Parse error messages intentionally exclude raw line contents so secrets
    are never exposed.
#>
function ConvertFrom-DotEnvContent {
    param(
        [string[]]$Lines = @(),
        [string]$SourceLabel = 'input'
    )

    $entries = [System.Collections.Generic.Dictionary[string, string]]::new(
        [System.StringComparer]::Ordinal
    )

    $lineNumber = 0

    foreach ($line in $Lines) {
        $lineNumber++

        if ($null -eq $line) {
            continue
        }

        if ($lineNumber -eq 1 -and $line.Length -gt 0 -and $line[0] -eq [char]0xFEFF) {
            $line = $line.Substring(1)
        }

        $line = $line.TrimEnd("`r")
        $trimmed = $line.Trim()

        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith('#')) {
            continue
        }

        $work = $trimmed -creplace '^export\s+', ''
        $separatorIndex = $work.IndexOf('=')

        if ($separatorIndex -lt 1) {
            throw "Invalid .env syntax in '$SourceLabel' on line $lineNumber."
        }

        $key = $work.Substring(0, $separatorIndex).Trim()

        if ($key -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*$') {
            throw "Invalid .env syntax in '$SourceLabel' on line $lineNumber."
        }

        $rawValue = $work.Substring($separatorIndex + 1).Trim()
        $value = $rawValue

        if ($rawValue.Length -gt 0 -and $rawValue[0] -eq '"') {
            $sb = [System.Text.StringBuilder]::new()
            $closed = $false
            $i = 1

            while ($i -lt $rawValue.Length) {
                $ch = $rawValue[$i]

                if ($ch -eq '\') {
                    if ($i + 1 -lt $rawValue.Length) {
                        $next = $rawValue[$i + 1]
                        switch ($next) {
                            '"' { [void]$sb.Append('"') }
                            '\' { [void]$sb.Append('\') }
                            'n' { [void]$sb.Append("`n") }
                            'r' { [void]$sb.Append("`r") }
                            't' { [void]$sb.Append("`t") }
                            default {
                                [void]$sb.Append('\')
                                [void]$sb.Append($next)
                            }
                        }
                        $i += 2
                        continue
                    }

                    [void]$sb.Append('\')
                    $i++
                    continue
                }

                if ($ch -eq '"') {
                    $closed = $true
                    $trailing = $rawValue.Substring($i + 1).Trim()
                    if ($trailing.Length -gt 0 -and -not $trailing.StartsWith('#')) {
                        throw "Invalid .env syntax in '$SourceLabel' on line ${lineNumber}: unexpected characters after closing quote."
                    }
                    break
                }

                [void]$sb.Append($ch)
                $i++
            }

            if (-not $closed) {
                throw "Unterminated double-quoted value in '$SourceLabel' on line $lineNumber."
            }

            $value = $sb.ToString()
        }
        elseif ($rawValue.Length -gt 0 -and $rawValue[0] -eq "'") {
            $closingIndex = $rawValue.IndexOf("'", 1)

            if ($closingIndex -lt 0) {
                throw "Unterminated single-quoted value in '$SourceLabel' on line $lineNumber."
            }

            $value = $rawValue.Substring(1, $closingIndex - 1)
            $trailing = $rawValue.Substring($closingIndex + 1).Trim()

            if ($trailing.Length -gt 0 -and -not $trailing.StartsWith('#')) {
                throw "Invalid .env syntax in '$SourceLabel' on line ${lineNumber}: unexpected characters after closing quote."
            }
        }

        if ($entries.ContainsKey($key)) {
            throw "Duplicate key '$key' in '$SourceLabel' on line $lineNumber."
        }

        $entries[$key] = $value
    }

    return $entries
}
