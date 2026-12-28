@ Requires -Module Pester    
Describe "EnvCheck Module" {

    BeforeAll {
        $manifest = Join-Path $PSScriptRoot '..' 'EnvCheck.psd1'
        Import-Module $manifest -Force
    }

    It "Loads without error" {
        { Import-Module $manifest -Force } | Should -Not -Throw
    }

    It "Exports at least one function" {
        (Get-Command -Module "EnvCheck").Count | Should -BeGreaterThan 0
    }
}
