# EnvCheck

[![PowerShell Gallery](https://img.shields.io/powershellgallery/v/EnvCheck.svg?style=flat-square)](https://www.powershellgallery.com/packages/EnvCheck)
[![Downloads](https://img.shields.io/powershellgallery/dt/EnvCheck.svg?style=flat-square)](https://www.powershellgallery.com/packages/EnvCheck)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=flat-square)](LICENSE)

A PowerShell module generated using the **New-ModuleTemplate** scaffolder.

---

## 📦 Module Metadata

| Field | Value |
|-------|-------|
| **Name** | `EnvCheck` |
| **Author** | `ksterling` |
| **License** | MIT |
| **Tags** | PowerShell, Module |

---

## 📚 Documentation

This module includes PlatyPS-generated Markdown help.

- Docs folder: [`Docs/`](Docs/)
- Update script: `Scripts/Update-ModuleDocumentation.ps1`

Regenerate docs:

```powershell
pwsh Scripts/Update-ModuleDocumentation.ps1
```

## **🚀 Installation**

Install from the PowerShell Gallery:

```powershell
Install-Module EnvCheck -Scope CurrentUser
```

Import:

```powershell
Import-Module EnvCheck
```

## **🧩 Features**

* Public/Private function separation  
* Strict mode enabled  
* PSScriptAnalyzer settings included  
* Pester test scaffolding  
* PlatyPS documentation integration  
* Build and publish scripts  
* Optional Git initialization  
* Clean, predictable module structure

## **📁 Folder Structure**

```text
EnvCheck/

  EnvCheck.psm1
  EnvCheck.psd1

  Public/
  Private/
  Tests/
  Docs/
  Scripts/
  Analyzer/
  README.md
  .gitignore
```

## **🧪 Testing**

Run all tests:

```powershell
Invoke-Pester -Path Tests
```

## **🔧 Build Script**

```powershell
pwsh Scripts/build.ps1
```

## **📤 Publish Script**

```powershell
pwsh Scripts/publish.ps1 -ApiKey '<Your PSGallery API Key>'
```

## **📄 License**

MIT

