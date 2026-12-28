Import-Module PlatyPS -ErrorAction Stop

# Ensure module is imported before updating docs
Import-Module "$PSScriptRoot\..\EnvCheck.psd1" -Force

New-MarkdownHelp -Module EnvCheck -OutputFolder "$PSScriptRoot\..\Docs\" -WithModulePage -Force
