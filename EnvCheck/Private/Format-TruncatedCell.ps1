<#
.SYNOPSIS
    Truncates a string to fit within a console column width.
#>
function Format-TruncatedCell {
    param(
        [string]$Text = '',
        [Parameter(Mandatory)]
        [int]$Width
    )

    if ($Text.Length -le $Width) {
        return $Text
    }

    if ($Width -le 3) {
        return $Text.Substring(0, $Width)
    }

    return $Text.Substring(0, $Width - 3) + '...'
}
