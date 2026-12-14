<#
.SYNOPSIS
Build script for the Loom module.

.DESCRIPTION
InvokeBuild script for the Loom module. Run it with Invoke-Build from the repository root.

.EXAMPLE
Invoke-Build

.EXAMPLE
Invoke-Build Test
#>

# the version of Pester the tests are run with
$PesterVersion = '6.0.1'

# the version of platyPS the function documentation is generated with
$PlatyPSVersion = '0.14.2'

# Synopsis: Install the expected version of Pester, if it is missing.
task TestDeps {
    $installed = Get-Module -Name Pester -ListAvailable | Where-Object { $_.Version -eq [version]$PesterVersion }
    if ($null -ne $installed) {
        Write-Build Green "Pester $($PesterVersion) is already installed."
        return
    }

    Write-Build Yellow "Pester $($PesterVersion) is missing, installing..."
    $params = @{
        Name               = 'Pester'
        RequiredVersion    = $PesterVersion
        Scope              = 'CurrentUser'
        Force              = $true
        SkipPublisherCheck = $true
        AllowClobber       = $true
        AllowPrerelease    = $true
        ErrorAction        = 'Stop'
    }

    Install-Module @params
}

# Synopsis: Run the Pester tests.
task Test TestDeps, {
    # make sure only the expected version of Pester is loaded
    Remove-Module -Name Pester -Force -ErrorAction Ignore
    Import-Module -Name Pester -RequiredVersion $PesterVersion -Force -ErrorAction Stop

    $config = New-PesterConfiguration
    $config.Run.Path = Join-Path $BuildRoot 'tests'
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'Normal'

    $result = Invoke-Pester -Configuration $config

    # tests, blocks (for example a failing BeforeAll), and containers (for example a file that fails discovery) can all fail
    $failed = $result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount
    assert ($failed -eq 0) "Pester failed: $($result.FailedCount) test(s), $($result.FailedBlocksCount) block(s), $($result.FailedContainersCount) container(s)."
}

# Synopsis: Generate the function documentation with platyPS, from the public functions' comment-based help.
task DocsHelp {
    Import-Module -Name platyPS -RequiredVersion $PlatyPSVersion -Force -ErrorAction Stop
    Import-Module -Name (Join-Path $BuildRoot 'src/Loom.psd1') -Force -ErrorAction Stop

    # regenerate every page, so pages for removed functions don't linger
    $outputPath = Join-Path $BuildRoot 'docs/Functions'
    if (Test-Path -Path $outputPath) {
        Remove-Item -Path (Join-Path $outputPath '*.md') -Force
    }

    $files = New-MarkdownHelp -Module 'Loom' -OutputFolder $outputPath -NoMetadata -Force -ErrorAction Stop

    foreach ($file in $files) {
        $content = [System.IO.File]::ReadAllText($file.FullName)

        # platyPS 0.14 adds the ProgressAction common parameter in PowerShell 7.4+, as if it were the function's own
        $content = $content -replace ' ?\[-ProgressAction <ActionPreference>\]', ''
        $content = $content -replace '(?ms)^### -ProgressAction\r?\n.*?(?=^### )', ''

        # remove sections that platyPS leaves empty
        $content = $content -replace '(?m)^## (INPUTS|OUTPUTS|NOTES|RELATED LINKS)\s*(?=^## |\z)', ''

        # mark untyped code blocks as PowerShell, so they are highlighted
        $inBlock = $false
        $lines = foreach ($line in ($content -split '\r?\n')) {
            if ($line.StartsWith('```')) {
                if (!$inBlock -and ($line -eq '```')) {
                    $line = '```powershell'
                }

                $inBlock = !$inBlock
            }

            $line
        }

        # CRLF, to match .gitattributes
        $content = ($lines -join "`r`n").TrimEnd() + "`r`n"
        assert ($content -notmatch '\{\{ (Fill|Insert|Add|Manually)') "Incomplete help in $($file.Name): check the function's comment-based help."

        [System.IO.File]::WriteAllText($file.FullName, $content, [System.Text.UTF8Encoding]::new($false))
        Write-Build Green "Generated $($file.Name)"
    }
}

# Synopsis: Build the documentation site with mkdocs.
task Docs DocsHelp, {
    exec { mkdocs build --config-file (Join-Path $BuildRoot 'mkdocs.yml') }
}

# Synopsis: Run the default tasks.
task . Test
