# Changelog

All notable changes to this project are documented in this file. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

<!-- When v1.0.0 is tagged on master, rename [Unreleased] to [1.0.0] and add the release date. -->

## [Unreleased]

### Added

- First public release: `FillPdf.ps1` fills the AcroForm fields of a PDF template with
  values from a semicolon-delimited CSV file or an Excel workbook (`.xlsx`, first
  worksheet only) and writes one filled PDF per data row, preserving the template's
  field formatting
- JSON mapping (PDF field name → data column), validated against the template before
  the first file is written; extended mapping with per-field sources
  (`column`/`variable`/`env`/`value`/`concat`/`counter`) and modifiers
  (`dateFormat`/`separator`/`map`), plus path, JSON-string and object inputs for
  `-Mapping`/`-Data`/`-Variables` (ADR 0007)
- Custom output file names via the reserved `_fileName` mapping key; resolved names are
  sanitized, length-capped and containment-checked under the output directory (ADR 0009)
- Checkbox and radio fields in PDF name notation (`/Yes`, `/Off`); optionally flattened
  output (default) or an editable AcroForm (`-NoFlatten`); selectable CSV encoding
  (`-EncodingName`)
- iText 9.8.1.1 vendored unpacked into `lib/` — no package manager, no build step, no
  network access at runtime
- CI test workflow (smoke harness + pinned Pester suite on every push/PR to `dev` and
  `master`) and a release workflow that attaches a minimal zip to every `v*` tag
- Project-level AGPL v3 `LICENSE` at the repository root

### Changed

- Choice-field text baselines are repaired after filling (metric-centered `/Ch`
  appearance streams, ADR 0005)
- Supported runtime enforced at startup: PowerShell 7.6 LTS (.NET 10) or pwsh 7.7.1+
  (.NET 11.0.1+); exactly .NET 11.0.0 (pwsh 7.7.0) is rejected with a clean error
  (ADR 0012)

### Security

- Output file names resolved from data are sanitized, length-capped and
  containment-checked before any write; a within-run name collision is a hard error
  (ADR 0009)
- The mapping is declarative only and never evaluated; error messages never echo field
  values or row data
