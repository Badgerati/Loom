<#
.SYNOPSIS
Build script for the Loom module.

.DESCRIPTION
InvokeBuild script for the Loom module. Run it with Invoke-Build from the repository root.

.EXAMPLE
Invoke-Build

.PARAMETER ApiPassword
The PowerShell Gallery API key, used by the Deploy task to publish the module.

.EXAMPLE
Invoke-Build Test

.EXAMPLE
Invoke-Build Check

.EXAMPLE
Invoke-Build Deploy -ApiPassword '<api-key>'
#>
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingCmdletAliases', '', Justification = 'task, exec and assert are InvokeBuild''s build-script keywords.')]
[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingPlainTextForPassword', 'ApiPassword', Justification = 'Publish-Module takes the API key as a string.')]
# a plain parameter, without [Parameter()]: Invoke-Build adds the script's parameters to its own, and an advanced
# script's common parameters would clash with them
param(
    [string]
    $ApiPassword
)

# the versions of the modules and tools the build uses, installed if they're missing
$Versions = @{
    # runs the tests
    Pester           = '6.0.1'

    # lints the code, in the Check task
    PSScriptAnalyzer = '1.22.0'

    # generates the function documentation from the comment-based help
    PlatyPS          = '0.14.2'

    # builds the documentation site, with the Material theme, and deploys it as versions with mike
    MkDocs           = '1.6.1'
    MkDocsMaterial   = '9.7.7'
    Mike             = '2.2.0'
}

function Test-LoomBuildIsWindows {
    $v = $PSVersionTable
    return ($v.Platform -ilike '*win*' -or ($null -eq $v.Platform -and $v.PSEdition -ieq 'desktop'))
}

function Test-LoomBuildCommand($cmd) {
    $path = $null

    if (Test-LoomBuildIsWindows) {
        $path = (Get-Command $cmd -ErrorAction Ignore)
    }
    else {
        $path = (which $cmd)
    }

    return (![string]::IsNullOrWhiteSpace($path))
}

function Update-LoomBuildPath {
    # reload the PATH from the registry, so a tool installed by another process can be found in this session
    if (Test-LoomBuildIsWindows) {
        $env:PATH = @(
            [System.Environment]::GetEnvironmentVariable('PATH', 'Machine'),
            [System.Environment]::GetEnvironmentVariable('PATH', 'User')
        ) -join ';'
    }
}

function Invoke-LoomBuildInstall($name, $version, $packageNames = @{}) {
    # $version is optional, for the latest version. $packageNames overrides the package's name for a package manager,
    # such as @{ apt = 'python3-pip' }, as they don't all use the same names
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $label = (@($name, $version) | Where-Object { $_ }) -join ' '

    if (Test-LoomBuildIsWindows) {
        if (Test-LoomBuildCommand 'choco') {
            $package = if ($packageNames.choco) { $packageNames.choco } else { $name }

            # upgrade installs a missing package, and moves an installed one to the version - up or down
            if ($version) {
                choco upgrade $package --version $version -y --no-progress --allow-downgrade
            }
            else {
                choco upgrade $package -y --no-progress
            }
        }
        else {
            throw "Cannot install $($label): Chocolatey (choco) is not installed."
        }
    }
    else {
        # these package managers install their own version, which the caller checks afterwards
        if (Test-LoomBuildCommand 'brew') {
            $package = if ($packageNames.brew) { $packageNames.brew } else { $name }
            brew install $package
        }
        elseif (Test-LoomBuildCommand 'apt-get') {
            $package = if ($packageNames.apt) { $packageNames.apt } else { $name }
            sudo apt-get update
            sudo apt-get install $package -y
        }
        elseif (Test-LoomBuildCommand 'yum') {
            $package = if ($packageNames.yum) { $packageNames.yum } else { $name }
            sudo yum install $package -y
        }
        else {
            throw "Cannot install $($label): no supported package manager (brew, apt-get or yum) was found."
        }
    }

    if ($LASTEXITCODE -ne 0) {
        throw "Failed to install $($label) (exit code $($LASTEXITCODE))."
    }

    Update-LoomBuildPath
}

function Get-LoomBuildPython {
    # the Python command that runs - not the Windows Store's "python" alias, which fails when Python isn't installed
    foreach ($python in @('python', 'python3')) {
        if (!(Test-LoomBuildCommand $python)) {
            continue
        }

        $null = & $python --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            return $python
        }
    }

    return $null
}

function Get-LoomBuildPip {
    # the command to run pip with, as an array: pip itself, or "python -m pip" - or nothing, if there's no pip
    foreach ($pip in @('pip', 'pip3')) {
        if (Test-LoomBuildCommand $pip) {
            return , @($pip)
        }
    }

    $python = Get-LoomBuildPython
    if ($null -ne $python) {
        $null = & $python -m pip --version 2>&1
        if ($LASTEXITCODE -eq 0) {
            return , @($python, '-m', 'pip')
        }
    }

    return $null
}

function Install-LoomBuildPip {
    # returns only the pip command - the installers' output goes to the host, so it isn't returned too

    # Python is installed without pip, so add pip with Python's own ensurepip (which some Linux distributions disable)
    $pip = $null
    $python = Get-LoomBuildPython
    if ($null -ne $python) {
        & $python -m ensurepip --upgrade | Out-Host
        $pip = Get-LoomBuildPip
    }

    # no Python, or ensurepip didn't work, so install Python and pip with the package manager
    if ($null -eq $pip) {
        Invoke-LoomBuildInstall -name 'python' -packageNames @{ apt = 'python3-pip'; yum = 'python3-pip' } | Out-Host
        $pip = Get-LoomBuildPip
    }

    if ($null -eq $pip) {
        throw 'pip was installed, but this session cannot find it. Open a new session, and run the build again.'
    }

    return , $pip
}

function Get-LoomBuildModuleInstalled($name, $version) {
    $installed = Get-Module -Name $name -ListAvailable | Where-Object { $_.Version -eq [version]$version }
    return ($null -ne $installed)
}

function Install-LoomBuildModule($name, $version) {
    if (Get-LoomBuildModuleInstalled $name $version) {
        Write-Build Green "$($name) $($version) is already installed."
        return
    }

    Write-Build Yellow "$($name) $($version) is missing, installing..."
    $params = @{
        Name               = $name
        RequiredVersion    = $version
        Scope              = 'CurrentUser'
        Force              = $true
        SkipPublisherCheck = $true
        AllowClobber       = $true
        AllowPrerelease    = $true
        ErrorAction        = 'Stop'
    }

    Install-Module @params
}

function Get-LoomBuildShell {
    # the shells to check with: this one, and on Windows the other edition too, if it's installed
    $current = (Get-Process -Id $PID).Path
    $shells = @($current)

    if (Test-LoomBuildIsWindows) {
        $other = 'pwsh'
        if ($PSVersionTable.PSEdition -ieq 'Core') {
            $other = 'powershell.exe'
        }

        $command = Get-Command $other -ErrorAction Ignore
        if ($null -ne $command) {
            $shells += $command.Source
        }
        else {
            Write-Build Yellow "$($other) isn't installed, so only $($current) is checked."
        }
    }

    return , $shells
}

function Invoke-LoomBuildShell($shell, $script) {
    # runs the script in a new shell process, and returns its output as text (errors included) and its exit code
    $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($script))
    $output = & $shell -NoProfile -NonInteractive -EncodedCommand $encoded 2>&1 | ForEach-Object { "$_" }

    return @{
        Output   = @($output)
        ExitCode = $LASTEXITCODE
    }
}

function Get-LoomBuildShellName($shell) {
    return [System.IO.Path]::GetFileNameWithoutExtension($shell)
}

function Get-LoomBuildPipPackageVersion($pip, $name) {
    # "Version: 9.7.7" - or nothing, if the package isn't installed
    $output = (& $pip[0] @($pip | Select-Object -Skip 1) show $name 2>$null) -join "`n"
    if ($output -match '(?m)^Version:\s*(?<version>\S+)') {
        return $Matches['version']
    }

    return $null
}

# Synopsis: Install the expected version of Pester, if it is missing.
task TestDeps {
    Install-LoomBuildModule 'Pester' $Versions.Pester
}

# Synopsis: Run the Pester tests.
task Test TestDeps, {
    # make sure only the expected version of Pester is loaded
    Remove-Module -Name Pester -Force -ErrorAction Ignore
    Import-Module -Name Pester -RequiredVersion $Versions.Pester -Force -ErrorAction Stop

    $config = New-PesterConfiguration
    $config.Run.Path = Join-Path $BuildRoot 'tests'
    $config.Run.PassThru = $true
    $config.Output.Verbosity = 'Normal'

    $result = Invoke-Pester -Configuration $config

    # tests, blocks (for example a failing BeforeAll), and containers (for example a file that fails discovery) can all fail
    $failed = $result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount
    assert ($failed -eq 0) "Pester failed: $($result.FailedCount) test(s), $($result.FailedBlocksCount) block(s), $($result.FailedContainersCount) container(s)."
}

# Synopsis: Install the expected versions of platyPS, mkdocs, mkdocs-material and mike, and pip, if they are missing.
task DocsDeps {
    # platyPS
    if (Get-LoomBuildModuleInstalled 'platyPS' $Versions.PlatyPS) {
        Write-Build Green "platyPS $($Versions.PlatyPS) is already installed."
    }
    else {
        Write-Build Yellow "platyPS $($Versions.PlatyPS) is missing, installing..."
        Install-Module -Name platyPS -RequiredVersion $Versions.PlatyPS -Scope CurrentUser -Force -AllowClobber -ErrorAction Stop
    }

    # pip, which is installed with Python if there's no Python either
    $pip = Get-LoomBuildPip
    if ($null -ne $pip) {
        Write-Build Green "pip is already installed ($($pip -join ' '))."
    }
    else {
        Write-Build Yellow 'pip is missing, installing...'
        $pip = Install-LoomBuildPip
        Write-Build Green "pip is installed ($($pip -join ' '))."
    }

    # mkdocs, its theme, and mike, with pip - so they're all installed into the same Python
    $packages = [ordered]@{
        'mkdocs'          = $Versions.MkDocs
        'mkdocs-material' = $Versions.MkDocsMaterial
        'mike'            = $Versions.Mike
    }

    foreach ($name in $packages.Keys) {
        $version = $packages[$name]
        $installed = Get-LoomBuildPipPackageVersion $pip $name

        if ($installed -eq $version) {
            Write-Build Green "$($name) $($version) is already installed."
            continue
        }

        Write-Build Yellow "$($name) $($version) is missing (found: $(if ($installed) { $installed } else { 'none' })), installing..."
        exec { & $pip[0] @($pip | Select-Object -Skip 1) install "$($name)==$($version)" --disable-pip-version-check --quiet }
    }
}

# Synopsis: Generate the function documentation with platyPS, from the public functions' comment-based help.
task DocsHelp DocsDeps, {
    Import-Module -Name platyPS -RequiredVersion $Versions.PlatyPS -Force -ErrorAction Stop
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
    }

    Write-Build Green "Generated $(@($files).Count) function pages in $($outputPath)"
}

# Synopsis: Build the documentation site with mkdocs.
task Docs DocsHelp, {
    exec { mkdocs build --config-file (Join-Path $BuildRoot 'mkdocs.yml') }
}

# Synopsis: Build the documentation as the module's version with mike, and push it to the gh-pages branch.
task DocsDeploy DocsHelp, {
    # the version comes from the module manifest
    $manifest = Import-PowerShellDataFile -Path (Join-Path $BuildRoot 'src/Loom.psd1')
    $version = $manifest.ModuleVersion

    # "dev" for the develop branch, otherwise "latest" - GitHub Actions checks out a detached HEAD, so use its
    # branch name there
    $branch = $env:GITHUB_REF_NAME
    if ([string]::IsNullOrWhiteSpace($branch)) {
        $branch = exec { git rev-parse --abbrev-ref HEAD }
    }

    $alias = 'latest'
    if ($branch -ieq 'develop') {
        $alias = 'dev'
    }

    # fetch gh-pages, if it exists on origin, so mike adds to it - a fresh clone, such as in CI, doesn't have it, and
    # mike would otherwise start a new gh-pages that can't be pushed
    $null = git ls-remote --exit-code --heads origin gh-pages
    if ($LASTEXITCODE -eq 0) {
        exec { git fetch origin gh-pages --depth=1 }
    }
    else {
        Write-Build Yellow 'There is no gh-pages branch on origin yet, so mike will create it.'
    }

    Write-Build Green "Deploying the documentation for version $($version), as '$($alias)', from the '$($branch)' branch."
    exec { mike deploy --config-file (Join-Path $BuildRoot 'mkdocs.yml') --push --update-aliases $version $alias }
}

# Synopsis: Copy the module from src into a folder named after the module, ready to publish.
task Package {
    $packagePath = Join-Path $BuildRoot 'Loom'

    # start from an empty folder, so files removed from src don't linger
    if (Test-Path -Path $packagePath) {
        Remove-Item -Path $packagePath -Recurse -Force
    }

    Copy-Item -Path (Join-Path $BuildRoot 'src') -Destination $packagePath -Recurse -Force
    Write-Build Green "Packaged the module into $($packagePath)"
}

# Synopsis: Publish the packaged module to the PowerShell Gallery, with the -ApiPassword API key.
task Deploy Package, {
    assert (![string]::IsNullOrWhiteSpace($ApiPassword)) 'The Deploy task needs the PowerShell Gallery API key: Invoke-Build Deploy -ApiPassword <api-key>'

    $manifest = Import-PowerShellDataFile -Path (Join-Path $BuildRoot 'Loom/Loom.psd1')
    Write-Build Green "Publishing Loom $($manifest.ModuleVersion) to the PowerShell Gallery."

    Publish-Module -Path (Join-Path $BuildRoot 'Loom') -Repository 'PSGallery' -NuGetApiKey $ApiPassword -ErrorAction Stop
}

# Synopsis: Install the expected versions of Pester and PSScriptAnalyzer, if they are missing.
task CheckDeps {
    Install-LoomBuildModule 'Pester' $Versions.Pester
    Install-LoomBuildModule 'PSScriptAnalyzer' $Versions.PSScriptAnalyzer
}

# Synopsis: Run every check, printing only a summary and any failures: tests and examples (in both PowerShell editions on Windows), PSScriptAnalyzer, line endings, and the docs build.
task Check CheckDeps, DocsHelp, {
    assert ($PSVersionTable.PSEdition -ieq 'Core') 'Run the Check task under pwsh, as the docs build needs PowerShell 7.'

    # every check runs, and the task fails at the end if any of them failed
    $failures = [System.Collections.Generic.List[string]]::new()
    $shells = Get-LoomBuildShell

    # the tests, in a new process per shell. Pester prints nothing; the script prints each failure, then a summary
    $testScript = @'
$ErrorActionPreference = 'Stop'
if (!(Get-Module -Name Pester -ListAvailable | Where-Object { $_.Version -eq [version]'__PESTER__' })) {
    Install-Module -Name Pester -RequiredVersion '__PESTER__' -Scope CurrentUser -Force -SkipPublisherCheck -AllowClobber -AllowPrerelease
}

Import-Module -Name Pester -RequiredVersion '__PESTER__' -Force
$config = New-PesterConfiguration
$config.Run.Path = '__TESTS__'
$config.Run.PassThru = $true
$config.Output.Verbosity = 'None'
$result = Invoke-Pester -Configuration $config

foreach ($test in $result.Failed) { "FAIL $($test.ExpandedPath): $($test.ErrorRecord[0].Exception.Message)" }
foreach ($block in $result.FailedBlocks) { "FAIL block $($block.ExpandedPath): $($block.ErrorRecord[0].Exception.Message)" }
foreach ($container in $result.FailedContainers) { "FAIL file $($container.Item): $($container.ErrorRecord[0].Exception.Message)" }

"$($result.PassedCount) passed, $($result.FailedCount) failed, $($result.SkippedCount) skipped"
exit ($result.FailedCount + $result.FailedBlocksCount + $result.FailedContainersCount)
'@
    $testScript = $testScript.Replace('__PESTER__', $Versions.Pester).Replace('__TESTS__', (Join-Path $BuildRoot 'tests').Replace("'", "''"))

    foreach ($shell in $shells) {
        $name = Get-LoomBuildShellName $shell
        $result = Invoke-LoomBuildShell $shell $testScript
        $result.Output | Where-Object { $_ -like 'FAIL *' } | ForEach-Object { Write-Build Red "Tests ($($name)): $($_)" }

        if ($result.ExitCode -ne 0) {
            # no summary means the script itself failed, so show everything it printed
            if (!($result.Output | Where-Object { $_ -like '* passed, * failed, * skipped' })) {
                $result.Output | ForEach-Object { Write-Build Red "Tests ($($name)): $($_)" }
            }

            $failures.Add("Tests ($($name))")
        }

        Write-Build Green "Tests ($($name)): $(@($result.Output)[-1])"
    }

    # the examples, in a new process per shell. Each one's output is discarded, and any error it raises is a failure
    $exampleScript = @'
$failed = 0
$examples = @(Get-ChildItem -Path '__EXAMPLES__' -Filter '*.ps1' | Sort-Object Name)
foreach ($example in $examples) {
    try {
        $errors = @(& $example.FullName *>&1 | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
    }
    catch {
        $errors = @($_)
    }

    if ($errors.Count -gt 0) {
        $failed++
        "FAIL $($example.Name): $($errors[0])"
    }
}

"$($examples.Count - $failed) of $($examples.Count) examples ran without errors"
exit $failed
'@
    $exampleScript = $exampleScript.Replace('__EXAMPLES__', (Join-Path $BuildRoot 'examples').Replace("'", "''"))

    foreach ($shell in $shells) {
        $name = Get-LoomBuildShellName $shell
        $result = Invoke-LoomBuildShell $shell $exampleScript
        $result.Output | Where-Object { $_ -like 'FAIL *' } | ForEach-Object { Write-Build Red "Examples ($($name)): $($_)" }

        if ($result.ExitCode -ne 0) {
            $failures.Add("Examples ($($name))")
        }

        Write-Build Green "Examples ($($name)): $(@($result.Output)[-1])"
    }

    # PSScriptAnalyzer, with the repository's settings
    Import-Module -Name PSScriptAnalyzer -RequiredVersion $Versions.PSScriptAnalyzer -Force -ErrorAction Stop
    $settings = Join-Path $BuildRoot 'PSScriptAnalyzerSettings.psd1'
    $findings = @(foreach ($path in @('src', 'tests', '.build.ps1')) {
            Invoke-ScriptAnalyzer -Path (Join-Path $BuildRoot $path) -Recurse -Settings $settings
        })

    foreach ($finding in $findings) {
        Write-Build Red "Analyzer: $($finding.ScriptPath):$($finding.Line) $($finding.RuleName): $($finding.Message)"
    }

    if ($findings.Count -gt 0) {
        $failures.Add('Analyzer')
    }

    Write-Build Green "Analyzer: $($findings.Count) finding(s)"

    # line endings: every file git tracks, or would add, must be CRLF in the working tree (w/none is a file with no line breaks)
    Push-Location $BuildRoot
    try {
        $badEndings = @(git ls-files --eol --cached --others --exclude-standard | Where-Object { $_ -match '\bw/(lf|mixed)\b' })
    }
    finally {
        Pop-Location
    }

    foreach ($line in $badEndings) {
        Write-Build Red "Line endings: $($line)"
    }

    if ($badEndings.Count -gt 0) {
        $failures.Add('Line endings')
    }

    Write-Build Green "Line endings: $($badEndings.Count) file(s) not CRLF"

    # the docs, built into a temporary folder that is removed afterwards. Only mkdocs' warnings and errors are shown
    $sitePath = Join-Path ([System.IO.Path]::GetTempPath()) "loom-site-$([guid]::NewGuid().ToString('N'))"
    try {
        $output = @(mkdocs build --config-file (Join-Path $BuildRoot 'mkdocs.yml') --site-dir $sitePath 2>&1 | ForEach-Object { "$_" })
        $exitCode = $LASTEXITCODE
    }
    finally {
        if (Test-Path -Path $sitePath) {
            Remove-Item -Path $sitePath -Recurse -Force
        }
    }

    $warnings = @($output | Where-Object { $_ -match '^\s*(WARNING|ERROR)\b' })
    foreach ($warning in $warnings) {
        Write-Build Red "Docs: $($warning.Trim())"
    }

    if (($exitCode -ne 0) -or ($warnings.Count -gt 0)) {
        $failures.Add('Docs')
    }

    Write-Build Green "Docs: built with $($warnings.Count) warning(s)"

    # DocsHelp may have regenerated function pages, which then need committing with the help change
    Push-Location $BuildRoot
    try {
        $changedPages = @(git status --porcelain -- docs/Functions)
    }
    finally {
        Pop-Location
    }

    if ($changedPages.Count -gt 0) {
        Write-Build Yellow "Docs: $($changedPages.Count) function page(s) changed or added in docs/Functions, from the help."
    }

    assert ($failures.Count -eq 0) "Checks failed: $($failures -join ', ')"
    Write-Build Green 'All checks passed.'
}

# Synopsis: Run the default tasks.
task . Test
