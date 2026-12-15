# Tests and Pester

<p align="center">
  <a href="testing.md">English</a> | <a href="de/testing.md">Deutsch</a>
</p>

This documentation describes FillPDF's test strategy, how to run the automated tests and
the conventions for new tests.

FillPDF uses two complementary test levels:

1. **Pester tests** under `test/*.Tests.ps1` check functions, integration points, error
   cases and regressions.
2. The **smoke test** `test/test_FillPDF.ps1` starts the actual entry point `FillPdf.ps1` as
   a separate PowerShell process and checks the complete CLI flow.

For changes to FillPDF's behavior, both test levels must generally pass.

## Prerequisites

### PowerShell

FillPDF and all tests require PowerShell 7 or newer:

```powershell
pwsh --version
```

All Pester test files start with:

```powershell
#Requires -Version 7.0
```

The tests should therefore be run with `pwsh`, not with Windows PowerShell 5.1.

### Pester

The automated tests require Pester 5. Pester 6 is currently not supported. The tests use
the Pester 5 assertion syntax (Should -Be, Should -Throw, Should -Contain etc.), which is not
compatible with the changed assertion syntax of Pester 6.

A bare `Invoke-Pester` loads the newest installed Pester version (if present 6.x) — so pin
the version before every run (`Import-Module Pester -RequiredVersion 5.7.1`, see below) or
use the fresh-process one-liner directly from the note in “Entire Pester suite”.

Show installed versions:

```powershell
Get-Module -ListAvailable Pester |
    Sort-Object Version -Descending
```

Install Pester for the current user if needed:

```powershell
Install-Module Pester -Scope CurrentUser
```

If several versions are installed, a suitable version can be imported explicitly before the
test run:

```powershell
Import-Module Pester -RequiredVersion 5.7.1
```

### ImportExcel

Tests that create or process XLSX files additionally need the `ImportExcel` module. This
applies in particular to `Read-ExcelData.Tests.ps1` and to future XLSX tests.

Show installed versions:

```powershell
Get-Module -ListAvailable ImportExcel |
    Sort-Object Version -Descending
```

Install the module if needed:

```powershell
Install-Module ImportExcel -Scope CurrentUser
```

If `ImportExcel` is missing, the affected XLSX tests are not skipped automatically but fail.
CSV tests and pure PDF tests do not need the module.

### iText

The tests use the real iText assemblies from `lib/`. No package restore or network access
during the test run is required.

`Import-iText` must have run before a test uses iText types. The function is idempotent and
can therefore be called multiple times.

## Running tests

The following commands are run from the repository root.

### Entire Pester suite

```powershell
Invoke-Pester -Path ./test
```

For detailed output:

```powershell
Invoke-Pester -Path ./test -Output Detailed
```

**Note:** run the suite in a fresh pwsh process each run (one-liner below). On the
supported runtimes — pwsh 7.6 LTS (.NET 10) and pwsh 7.7.1+ (.NET 11.0.1+), ADR 0012 —
repeated in-process runs are verified safe (2026-12-15 experiment: 3 consecutive
`Invoke-Pester` passes in one pwsh 7.7.1 process, all green); a fresh process per run
remains the recommended isolation. The old caveat applied to .NET 11.0.0 (pwsh 7.7.0),
which is now rejected at startup: there a long-lived process could fail process-wide with
a `NullReferenceException` in `SetValue` (see
`docs/analyses/ERROR_setvalue-nre/` and ADR 0006). Fresh process per run:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"
```

Pester looks under `test/` for files matching the naming scheme:

```text
*.Tests.ps1
```

A successful run ends without failed tests.

### Vibe configuration tests (`Vibe-Config.Tests.ps1`)

`test/Vibe-Config.Tests.ps1` does not test production code but the project's Vibe
configuration: the agent profiles under `.vibe/agents/` (TOML present,
`agent_type = \"subagent\"`, reference to the persona `.md`, report-only personas without
write permissions), the declarations in `.vibe/hooks.toml` (hook commands reference existing
scripts) and the behavior of the hook scripts (e.g. the deny/allow matrix of the shell
guard) using sample payloads. Only PowerShell built-ins are needed for this.

The `.vibe/` directory is optional for the production tests. If it is missing (e.g. in an
export of the repo without the AI setup), `Vibe-Config.Tests.ps1` registers no tests at
discovery time — the run stays green. If you have `.vibe/` but want to skip the
configuration tests specifically:

```powershell
Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'
```

or in a fresh process:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1' -Output Detailed"
```

### Single test file

During development a single test file can be run:

```powershell
Invoke-Pester `
    -Path ./test/Set-PdfFormFields.Tests.ps1 `
    -Output Detailed
```

PowerShell normally uses the backtick for line continuations. The more portable,
unambiguous spelling is a parameter hashtable:

```powershell
$config = @{
    Path   = './test/Set-PdfFormFields.Tests.ps1'
    Output = 'Detailed'
}

Invoke-Pester @config
```

### Selecting a single test

A specific `It` block can be selected by its name:

```powershell
Invoke-Pester `
    -Path ./test `
    -TestName 'loads assemblies'
```

Alternatively:

```powershell
$config = @{
    Path     = './test'
    TestName = 'loads assemblies'
    Output   = 'Detailed'
}

Invoke-Pester @config
```

The test name must match the name of the `It` block in question. A focused test run
shortens the development cycle but does not replace the full test suite before a change is
completed.

### Smoke test

The smoke test is run separately:

```powershell
pwsh -File test/test_FillPDF.ps1
```

`test/test_FillPDF.ps1` is a standalone PowerShell test script, not a Pester test. It starts
`FillPdf.ps1` as a child process and checks the behavior from the perspective of a real CLI
caller.

The smoke test checks in particular:

- successful calls with exit code `0`,
- defined error paths with exit code `1`,
- one generated PDF per data row,
- the expected naming of the output files,
- values read back from the generated PDF files,
- the default output with a flattened AcroForm,
- the output with `-NoFlatten`,
- the input template remaining unchanged.

The basic smoke-test combination consists of:

```text
test/pdf-templates/test.pdf
test/test-data/data.csv
test/test-mapping/mapping.json
```

### Full verification

Before a commit or the completion of a behavior change, both test runs must be executed:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"

pwsh -File test/test_FillPDF.ps1
```

A change is not considered fully tested if only a single directly affected test passes.

## Test structure

The tests and test data live under `test/`:

```text
test/
├── *.Tests.ps1
├── test_FillPDF.ps1
├── pdf-templates/
├── test-data/
└── test-mapping/
```

| Area | Purpose |
|---|---|
| `*.Tests.ps1` | Pester tests for functions, integration points and regressions |
| `Vibe-Config.Tests.ps1` | Configuration tests for `.vibe/` (agent profiles, hooks); optional, see “Vibe configuration tests” |
| `test_FillPDF.ps1` | Smoke test of the complete CLI flow |
| `pdf-templates/` | synthetic PDF templates |
| `test-data/` | synthetic CSV and XLSX test data |
| `test-mapping/` | mapping files for the test fixtures |

Besides the basic smoke-test fixtures, the directories contain further files for special
scenarios, e.g. XLSX processing, extended mapping and choice-field appearances.

A complete list of individual fixtures is deliberately not maintained here. The directory
structure and the respective tests are the authoritative reference, so this documentation
does not become unnecessarily outdated when new fixtures are added.

## Paths and fixtures

Test files resolve their fixtures relative to `$PSScriptRoot`. This makes them independent
of the caller's current working directory.

Example:

```powershell
$templatePath = Join-Path `
    $PSScriptRoot `
    'pdf-templates' `
    'test.pdf'
```

Alternatively without line continuation:

```powershell
$templatePath = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
```

Tests must not depend on being started from a specific directory. They must also not assume
production files, external shares or real personal data.

## Temporary files

Automated tests do not write their outputs to `out/`. Instead, every test gets its own
temporary directory.

```powershell
BeforeEach {
    $script:outputDirectory = Join-Path `
        ([System.IO.Path]::GetTempPath()) `
        "fillpdf-test-$([guid]::NewGuid())"

    New-Item `
        -ItemType Directory `
        -Path $script:outputDirectory |
        Out-Null
}

AfterEach {
    Remove-Item `
        -LiteralPath $script:outputDirectory `
        -Recurse `
        -Force `
        -ErrorAction SilentlyContinue
}
```

This isolation prevents:

- tests from changing the regular outputs under `out/`,
- one test's outputs from influencing another test,
- old files from making a test appear successful incorrectly,
- parallel or repeated test runs from using the same output path.

The cleanup logic belongs in `AfterEach` or `AfterAll` so it also runs when assertions fail.

## Structure of a Pester test file

A new test file is stored under the following name:

```text
test/<Component>.Tests.ps1
```

Example:

```text
test/Set-PdfFormFields.Tests.ps1
```

Basic structure:

```powershell
#Requires -Version 7.0

BeforeAll {
    . (Join-Path `
        $PSScriptRoot `
        '..' `
        'functions' `
        'Import-iText.ps1')

    . (Join-Path `
        $PSScriptRoot `
        '..' `
        'functions' `
        'Set-PdfFormFields.ps1')

    Import-iText | Out-Null

    $script:templatePath = Join-Path `
        $PSScriptRoot `
        'pdf-templates' `
        'test.pdf'
}

Describe 'Set-PdfFormFields' {

    BeforeEach {
        $script:outputDirectory = Join-Path `
            ([System.IO.Path]::GetTempPath()) `
            "fillpdf-test-$([guid]::NewGuid())"

        New-Item `
            -ItemType Directory `
            -Path $script:outputDirectory |
            Out-Null
    }

    AfterEach {
        Remove-Item `
            -LiteralPath $script:outputDirectory `
            -Recurse `
            -Force `
            -ErrorAction SilentlyContinue
    }

    It 'throws when a mapped field does not exist in the PDF' {

        # Arrange
        $outputPath = Join-Path $script:outputDirectory 'invalid.pdf'

        # Act and Assert
        {
            Set-PdfFormFields `
                -Path $script:templatePath `
                -Data @{ 'NoSuchField' = 'x' } `
                -OutputPath $outputPath
        } | Should -Throw -ExpectedMessage '*not found in PDF*'
    }
}
```

The example deliberately does not use a helper function from `test/test_FillPDF.ps1`.
Helper functions of the smoke harness are not automatically available in a separate Pester
test file.

If a Pester test file needs a read-back helper, it must be defined in the test file, included
via a shared test helper file, or replaced by an existing public function.

## Arrange, Act, Assert

Tests should follow the **Arrange → Act → Assert** pattern.

### Arrange

The test sets up all required preconditions:

- load functions,
- initialize iText,
- determine fixture paths,
- create a temporary directory,
- prepare input data.

### Act

The test performs exactly the behavior to be checked.

### Assert

The test compares the actual result with a concrete expectation.

Example:

```powershell
It 'converts a null field value to an empty string' {

    # Arrange
    $row = [pscustomobject]@{
        Name = $null
    }

    $mapping = @{
        TextField = 'Name'
    }

    # Act
    $result = ConvertTo-FieldMap `
        -Row $row `
        -FieldToColumn $mapping

    # Assert
    $result['TextField'] | Should -BeExactly ''
}
```

For error paths, execution and assertion can be combined in one script block:

```powershell
It 'throws when a mapped column is missing from the data row' {

    # Arrange
    $row = [pscustomobject]@{
        ExistingColumn = 'value'
    }

    $mapping = @{
        TextField = 'MissingColumn'
    }

    # Act and Assert
    {
        ConvertTo-FieldMap `
            -Row $row `
            -FieldToColumn $mapping
    } | Should -Throw -ExpectedMessage '*MissingColumn*'
}
```

## Pester blocks

### `BeforeAll`

`BeforeAll` runs once per scope. Suitable tasks:

- dot-source immutable functions,
- load iText,
- determine immutable fixture paths,
- define shared helper functions.

Mutable state that can be influenced by a test does not belong in `BeforeAll`.

Placement (valid for Pester 5, the supported target):

- A file-level `BeforeAll` (outside all `Describe`) applies to the whole file — shared
  functions are loaded there via dot-sourcing so every `Describe` block sees them.

- A `BeforeAll` inside a `Describe` is only visible in that block; adjacent `Describe`
  blocks do not see it.

- At most one `BeforeAll` per block: Pester 5 runs only the last of several `BeforeAll` in
  one block (Pester 6 runs all — tests written for Pester 6 therefore fail under Pester
  5). Merge multiple setup steps into one block.

### `BeforeEach`

`BeforeEach` runs before every `It` block. Suitable tasks:

- create a fresh temporary directory,
- create new test objects,
- set environment variables for the respective test,
- initialize mutable state.

### `AfterEach`

`AfterEach` restores the state after every test. This includes:

- removing temporary files,
- resetting set environment variables,
- closing opened resources,
- cleaning up other test-related side effects.

### `Context`

`Context` can be used when a `Describe` block contains several clearly distinguishable
conditions.

```powershell
Describe 'Resolve-Mapping' {

    Context 'when the input is a file path' {

        It 'loads and validates the JSON mapping' {

            # ...
        }
    }

    Context 'when the input is a raw JSON string' {

        It 'parses and validates the JSON mapping' {

            # ...
        }
    }
}
```

`Context` should only be used when the extra level improves readability.

## Test names

Test names describe the guaranteed behavior in plain language.

Recommended pattern:

```powershell
It '<expected behavior in plain English>' {

    # ...
}
```

Examples:

```powershell
Describe 'Import-iText' {

    It 'loads all iText assemblies from lib on the first call' {

        # ...
    }

    It 'is idempotent when called more than once' {

        # ...
    }

    It 'throws when the library directory does not exist' {

        # ...
    }
}

Describe 'ConvertTo-FieldMap' {

    It 'maps PDF field names to data columns' {

        # ...
    }

    It 'throws when a mapped column is missing from the data row' {

        # ...
    }

    It 'converts a null data value to an empty string' {

        # ...
    }
}
```

Not recommended:

```powershell
It 'test 1' { }
It 'works' { }
It 'calls helper function' { }
```

A good test name explains what is guaranteed for users or calling code. It does not
unnecessarily describe the internal implementation.

## Assertions

Typical assertions with Pester 5:

```powershell
$result | Should -Be 42

$result | Should -BeExactly 'abc'

$value | Should -BeLike '*pattern*'

$values | Should -Contain 'Textfeld 1'

$values | Should -HaveCount 4

$outputPath | Should -Exist

$value | Should -BeNullOrEmpty

{ Invoke-Something } | Should -Throw

{
    Invoke-Something
} | Should -Throw -ExpectedMessage '*not found*'

{
    Invoke-Something
} | Should -Not -Throw
```

Assertions should be as concrete as possible.

Preferred:

```powershell
$result | Should -BeExactly 'Hallo'
```

Less meaningful:

```powershell
$result | Should -Not -BeNullOrEmpty
```

For collections, not only their existence should be checked. If count, order or concrete
values are part of the contract, these properties must be tested explicitly.

## Test behavior, not implementation

Tests should check observable behavior:

- generated files,
- PDF field values,
- return values,
- exceptions and error messages,
- exit codes,
- unchanged input files,
- accepted or rejected input formats.

Tests should normally not depend on:

- which internal helper function was called,
- how many internal intermediate steps were executed,
- in which private data structure intermediate results were stored,
- how a function was internally refactored.

This keeps tests stable across internal refactorings as long as the guaranteed behavior
remains unchanged.

## Mocking and test doubles

Mocks are only used when an external or hard-to-control boundary must be isolated.

For FillPDF, the preferred approach is:

- real functions,
- real iText assemblies from `lib/`,
- synthetic PDF fixtures,
- synthetic CSV and XLSX data,
- temporary output directories,
- real child processes in the smoke test.

Do not mock unnecessarily:

- internal helper functions,
- pure data transformations,
- iText itself,
- PDF fixtures,
- the file system, when a temporary directory is enough.

A mock is justified when the real dependency is not deterministic, not safe or not available
in the test. The test should then still check the state or the result, not exclusively the
number of internal calls.

## Test coverage by area

### `Import-iText`

At least relevant scenarios:

- Assemblies are loaded on the first call.
- Repeated loading is idempotent.
- A missing library directory produces a defined error.
- A suitable TFM folder is selected for the current runtime.
- iText types are only used after a successful import.

### CSV import

At least relevant scenarios:

- Semicolon-delimited data is read correctly.
- The specified encoding is taken into account.
- Empty lines are handled according to the defined behavior.
- A file with a header row but no data rows produces an error.
- Corrupt or unreadable inputs produce an understandable error message.

### XLSX import

At least relevant scenarios:

- The first worksheet is read.
- Further worksheets are not accidentally processed.
- A workbook without data rows produces an error.
- A missing `ImportExcel` module produces an understandable error message.
- Cell values are passed on according to the defined data contract.

### Data format selection

At least relevant scenarios:

- `.csv` uses the CSV reader.
- `.xlsx` uses the XLSX reader.
- `.xls`, `.xlsm` and unknown file extensions are rejected.
- There is no silent fallback to another reader.
- Object and JSON inputs are processed according to their defined contract.

### Mapping

At least relevant scenarios:

- PDF field names are assigned to the right data sources.
- A missing column produces a defined error.
- `null` is treated as an empty string.
- Short form and extended mapping stay compatible.
- The sources `column`, `variable`, `env`, `value` and `concat` are resolved correctly.
- `dateFormat`, `separator` and `map` are applied according to their contract.
- Invalid combinations or unknown keys are rejected.
- Error messages name references but do not leak confidential values.

### PDF filling

At least relevant scenarios:

- Text values can be read back from an unflattened output.
- Checkbox and radio field values are processed correctly.
- Unknown PDF fields produce a defined error.
- The AcroForm is flattened by default.
- With `-NoFlatten` the form fields stay editable.
- Choice-field appearances are handled according to the implemented repair logic.
- Correctly placed appearances are not changed.
- The input template is never overwritten.

### CLI and process isolation

At least relevant scenarios:

- valid arguments lead to exit code `0`,
- invalid inputs lead to exit code `1`,
- error messages are written to the error channel,
- the expected number of PDFs is produced,
- the file names follow the defined scheme,
- object parameters survive the process boundary,
- large JSON payloads are transported via the intended fallback,
- the exit code of the isolated child process is passed on to the caller.

### Output security

At least relevant scenarios:

- outputs are produced exclusively in the intended output directory,
- the input PDF remains unchanged,
- invalid mappings are checked before the first output is written,
- partial outputs on early-detectable validation errors are avoided,
- tests use no production data and no real personal data.

## Happy path, edge cases and error paths

Every new functionality should be tested in several categories.

| Category | Purpose | Example |
|---|---|---|
| Normal case | expected input yields expected output | valid mapping fills a text field |
| Edge case | rare but valid input | empty string or exactly one data row |
| Validation | invalid input is rejected early | unknown PDF field |
| Error path | error is defined and understandable | missing input file |
| Side effect | unintended changes do not occur | template remains unchanged |
| Regression | an already fixed bug stays fixed | corrected choice-field appearance |

Not every function needs its own test in every category. The selection depends on its
contract and its risks. Relevant error paths, however, must not be checked manually only.

## Test-driven development

For new behavior and bug fixes:

```text
RED → GREEN → REFACTOR
```

### RED

First write a test that describes the desired behavior and fails with the current code.

For a bug fix, the test must demonstrate the reported or reproduced bug. A test that already
passes before the change does not prove the regression.

### GREEN

Then change only as much production code as needed to make the new test pass.

During this phase the focused test can be run repeatedly:

```powershell
Invoke-Pester `
    -Path ./test/RelevantComponent.Tests.ps1 `
    -Output Detailed
```

### REFACTOR

After the green test run, the implementation can be improved. The existing tests must
continue to pass.

### Wrap-up

After the focused cycle, always run:

```powershell
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"

pwsh -File test/test_FillPDF.ps1
```

A bug fix without a reproducing regression test should be avoided.

## Anti-patterns

| Anti-pattern | Problem | Better approach |
|---|---|---|
| Testing implementation details | Refactorings break tests without a behavior change | Check outputs, states and error behavior |
| Shared mutable state | Tests influence each other | Create fresh state in `BeforeEach` |
| Writing outputs to `out/` | Old or manual files distort results | Own temporary directory per test |
| Mocking iText | The test moves away from real PDF behavior | Use real DLLs and synthetic PDFs |
| Only using `Should -Not -BeNullOrEmpty` | Content regressions go unnoticed | Check the concrete expected value |
| Skipping tests to get a green run | Real errors are hidden | Fix the cause or remove the invalid test |
| Testing only success paths | Error handling remains unsecured | Check important errors with `Should -Throw` |
| Manual checks only | The insight is lost on the next run | Automate the reproducible check |
| Assuming helper functions of another script | Test does not run standalone | Define helpers explicitly or provide them jointly |
| Using real personal data | Data protection and security risk | Use exclusively synthetic fixtures |

## Adding new tests

When adding a test file:

1. Create the file as `test/<Component>.Tests.ps1`.

2. Add `#Requires -Version 7.0`.

3. Load only the needed functions.

4. Resolve fixtures relative to `$PSScriptRoot`.

5. Re-create mutable state per test.

6. Write outputs to a temporary directory.

7. Formulate test names as observable behavior.

8. Use concrete assertions.

9. Cover success, edge and relevant error cases.

10. Run the new test focused first.

11. Then run the entire Pester suite.

12. Finally run the smoke test.

## Checklist before completing a change

- [ ] The change's acceptance criteria are covered by tests.

- [ ] New behavior has at least one test that fails without the change.

- [ ] A bug fix has a reproducing regression test.

- [ ] Test names describe the expected behavior.

- [ ] Fixtures contain exclusively synthetic data.

- [ ] Paths are resolved relative to `$PSScriptRoot`.

- [ ] Test outputs are written to temporary directories.

- [ ] The input PDF is not modified.

- [ ] Relevant error paths are checked automatically.

- [ ] No unnecessary mocks were introduced.

- [ ] The focused test passes.

- [ ] The Pester suite passes in a fresh pwsh process (one-liner see note in “Entire Pester suite”).

- [ ] `pwsh -File test/test_FillPDF.ps1` passes.

- [ ] Changes to test conventions or project structure are documented.

## Quick reference

```powershell
# Entire Pester suite — pin Pester first and run in a fresh process
# (see note in “Entire Pester suite”):
#   Import-Module Pester -RequiredVersion 5.7.1
Invoke-Pester -Path ./test -Output Detailed

# Single test file
Invoke-Pester `
    -Path ./test/Set-PdfFormFields.Tests.ps1 `
    -Output Detailed

# Select a single test
Invoke-Pester `
    -Path ./test `
    -TestName 'loads assemblies' `
    -Output Detailed

# Suite without the Vibe configuration tests (e.g. without .vibe/ directory in the export)
Invoke-Pester -Path ./test -ExcludePath '*Vibe-Config.Tests.ps1'

# Smoke test
pwsh -File test/test_FillPDF.ps1

# Full verification (fresh process, Pester 5.7.1 pinned)
pwsh -NoProfile -Command "Import-Module Pester -RequiredVersion 5.7.1; Invoke-Pester -Path ./test -Output Detailed"

pwsh -File test/test_FillPDF.ps1
```
