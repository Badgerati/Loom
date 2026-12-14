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
Invoke-Build Deploy -ApiPassword '<api-key>'
#>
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
    Pester         = '6.0.1'

    # generates the function documentation from the comment-based help
    PlatyPS        = '0.14.2'

    # builds the documentation site, with the Material theme, and deploys it as versions with mike
    MkDocs         = '1.6.1'
    MkDocsMaterial = '9.7.7'
    Mike           = '2.2.0'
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
    if (Get-LoomBuildModuleInstalled 'Pester' $Versions.Pester) {
        Write-Build Green "Pester $($Versions.Pester) is already installed."
        return
    }

    Write-Build Yellow "Pester $($Versions.Pester) is missing, installing..."
    $params = @{
        Name               = 'Pester'
        RequiredVersion    = $Versions.Pester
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
        Write-Build Green "Generated $($file.Name)"
    }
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

# Synopsis: Run the default tasks.
task . Test
