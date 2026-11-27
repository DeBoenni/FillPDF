#Requires -Version 7.0

BeforeAll {
    $script:repoRoot    = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
    $script:fillPdfPath = Join-Path $script:repoRoot 'FillPdf.ps1'
    $script:pwshExe     = [Environment]::ProcessPath
    $script:template    = Join-Path $PSScriptRoot 'pdf-templates' 'test.pdf'
    $script:dataPath    = Join-Path $PSScriptRoot 'test-data' 'data.csv'
    $script:mappingPath = Join-Path $PSScriptRoot 'test-mapping' 'mapping.json'

    # Startet FillPdf.ps1 als untergeordneten pwsh-Prozess (wie der Smoke-Test) und liefert
    # Exitcode und konsolidierte Ausgabe zurück.
    function Invoke-FillPdfProcess {
        param(
            [string]$OutDir,
            [switch]$NoFlatten,
            [switch]$VerboseOutput
        )
        $arguments = @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', $script:template,
            '-Data', $script:dataPath,
            '-Mapping', $script:mappingPath,
            '-OutputDir', $OutDir
        )
        if ($NoFlatten) { $arguments += '-NoFlatten' }
        if ($VerboseOutput) { $arguments += '-Verbose' }
        $text = @(& $script:pwshExe @arguments 2>&1 | ForEach-Object { [string]$_ })
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Text = $text }
    }
}

Describe 'FillPdf.ps1 entry point (process isolation)' {
    BeforeEach {
        $script:outDir = Join-Path ([System.IO.Path]::GetTempPath()) ("fillpdf-test-" + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $script:outDir -Force | Out-Null
    }

    AfterEach {
        Remove-Item -LiteralPath $script:outDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    It 'relaunches itself in an isolated child process and fills the template' {
        $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput

        ($result.Text -join "`n") | Should -BeLike '*relaunching in an isolated child process*'
        $result.ExitCode | Should -Be 0
        (Join-Path $script:outDir 'test_filled_1.pdf') | Should -Exist
    }

    It 'forwards -Verbose to the isolated run' {
        $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput

        $result.ExitCode | Should -Be 0
        ($result.Text -join "`n") | Should -BeLike '*iText assemblies loaded*'
    }

    It 'does not relaunch when the process is already isolated (FILLPDF_ISOLATED=1)' {
        $previous = [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED')
        [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', '1')
        try {
            $result = Invoke-FillPdfProcess -OutDir $script:outDir -NoFlatten -VerboseOutput
        }
        finally {
            if ($null -eq $previous) { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $null) }
            else { [Environment]::SetEnvironmentVariable('FILLPDF_ISOLATED', $previous) }
        }

        ($result.Text -join "`n") | Should -Not -BeLike '*relaunching in an isolated child process*'
        $result.ExitCode | Should -Be 0
        (Join-Path $script:outDir 'test_filled_1.pdf') | Should -Exist
    }

    It 'propagates the isolated run''s exit code and stderr message on failure' {
        $arguments = @(
            '-NoProfile', '-File', $script:fillPdfPath,
            '-Template', (Join-Path $script:outDir 'missing.pdf'),
            '-Data', $script:dataPath,
            '-Mapping', $script:mappingPath,
            '-OutputDir', $script:outDir
        )
        $text = @(& $script:pwshExe @arguments 2>&1 | ForEach-Object { [string]$_ })

        $LASTEXITCODE | Should -Be 1
        ($text -join "`n") | Should -BeLike '*not found*'
    }

    It 'leaves no FILLPDF_ISOLATED behind in the calling process' {
        [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED') | Should -BeNullOrEmpty

        & $script:fillPdfPath -Template $script:template -Data $script:dataPath `
            -Mapping $script:mappingPath -OutputDir $script:outDir -NoFlatten *> $null

        $LASTEXITCODE | Should -Be 0
        [Environment]::GetEnvironmentVariable('FILLPDF_ISOLATED') | Should -BeNullOrEmpty
    }
}
