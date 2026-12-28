# Changelog

All notable changes to envcheck will be documented in this file.

## [Unreleased]

### Added

- JSON configuration support
- JSON Schema validation
- Command, service, path, and Winget package detection
- Exact and wildcard version requirements
- Custom version extraction patterns
- Broken installation detection
- Environment-variable validation
- `.env` configuration comparison and drift detection mode (`-CompareEnvA`, `-CompareEnvB`, `-CompareFilter`, `-RevealKeys`) with strict parsing, duplicate-key rejection, UTF-8 BOM/newline normalization, case-sensitive keys, default masking, and exit codes `0`/`1`/`2`
- Required file validation
- TCP connectivity checks
- Optional Winget bootstrap

## [0.1.0]

Initial PowerShell prototype.