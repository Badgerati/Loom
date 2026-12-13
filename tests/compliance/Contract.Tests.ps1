[System.Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseDeclaredVarsMoreThanAssignments', '', Justification = 'Pester shares variables between setup and test blocks')]
param()

BeforeDiscovery {
    $srcPath = Join-Path $PSScriptRoot '../../src'

    # parse every top-level function in a set of files, including its comment-based help
    function Get-TestFunctionInfo {
        param([string]$Path, [switch]$Recurse)

        foreach ($file in (Get-ChildItem -Path $Path -Filter '*.ps1' -Recurse:$Recurse)) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)

            $functions = $ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false)
            foreach ($function in $functions) {
                # help counts as "above" the function when a .SYNOPSIS block comment is separated from it only by whitespace
                $start = $function.Extent.StartOffset
                $helpAbove = @($tokens | Where-Object {
                        ($_.Kind -eq 'Comment') -and
                        ($_.Text -match '\.SYNOPSIS') -and
                        ($_.Extent.EndOffset -le $start) -and
                        [string]::IsNullOrWhiteSpace($ast.Extent.Text.Substring($_.Extent.EndOffset, $start - $_.Extent.EndOffset))
                    }).Count -gt 0

                $parameters = @()
                if ($null -ne $function.Body.ParamBlock) {
                    $parameters = @($function.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath })
                }

                @{
                    Name       = $function.Name
                    File       = $file.FullName.Substring((Resolve-Path $srcPath).Path.Length + 1)
                    Help       = $function.GetHelpContent()
                    HelpAbove  = $helpAbove
                    Parameters = $parameters
                }
            }
        }
    }

    $publicFunctions = @(Get-TestFunctionInfo -Path (Join-Path $srcPath 'Public'))
    $privateFunctions = @(Get-TestFunctionInfo -Path (Join-Path $srcPath 'Private') -Recurse)
    $allFunctions = $publicFunctions + $privateFunctions
}

BeforeAll {
    $srcPath = Join-Path $PSScriptRoot '../../src'
    $manifestPath = Join-Path $srcPath 'Loom.psd1'
    $manifest = Import-PowerShellDataFile -Path $manifestPath

    # parse the names of all functions and aliases defined in a set of files
    function Get-TestDefinedName {
        param([string]$Path, [switch]$Recurse)

        $functions = @()
        $aliases = @()

        foreach ($file in (Get-ChildItem -Path $Path -Filter '*.ps1' -Recurse:$Recurse)) {
            $tokens = $null
            $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)

            $functions += @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.FunctionDefinitionAst] }, $false) | ForEach-Object { $_.Name })

            # aliases created with New-Alias or Set-Alias, by -Name or the first positional argument
            $commands = $ast.FindAll({ ($args[0] -is [System.Management.Automation.Language.CommandAst]) -and ($args[0].GetCommandName() -in @('New-Alias', 'Set-Alias')) }, $true)
            foreach ($command in $commands) {
                $elements = $command.CommandElements
                for ($i = 1; $i -lt $elements.Count; $i++) {
                    if (($elements[$i] -is [System.Management.Automation.Language.CommandParameterAst]) -and ($elements[$i].ParameterName -ieq 'Name')) {
                        $aliases += $elements[$i + 1].Value
                        break
                    }

                    if ($elements[$i] -isnot [System.Management.Automation.Language.CommandParameterAst]) {
                        $aliases += $elements[$i].Value
                        break
                    }
                }
            }
        }

        return @{
            Functions = $functions
            Aliases   = $aliases
        }
    }

    $public = Get-TestDefinedName -Path (Join-Path $srcPath 'Public')
}

Describe 'Module manifest' {
    It 'exports the public function <Name>' -ForEach $publicFunctions {
        $manifest.FunctionsToExport | Should-ContainCollection $Name
    }

    It 'only exports functions that are public' {
        $notPublic = @($manifest.FunctionsToExport | Where-Object { $_ -notin $public.Functions })
        $notPublic.Count | Should-Be 0 -Because "these exported functions are not defined in src/Public: $($notPublic -join ', ')"
    }

    It 'exports every public alias' {
        $public.Aliases.Count | Should-BeGreaterThan 0
        $missing = @($public.Aliases | Where-Object { $_ -notin $manifest.AliasesToExport })
        $missing.Count | Should-Be 0 -Because "these public aliases are missing from AliasesToExport: $($missing -join ', ')"
    }

    It 'only exports aliases that are public' {
        $notPublic = @($manifest.AliasesToExport | Where-Object { $_ -notin $public.Aliases })
        $notPublic.Count | Should-Be 0 -Because "these exported aliases are not defined in src/Public: $($notPublic -join ', ')"
    }

    It 'does not use wildcards in <_>' -ForEach @('FunctionsToExport', 'AliasesToExport') {
        @($manifest[$_] | Where-Object { $_ -match '\*' }).Count | Should-Be 0
    }

    It 'exports exactly the manifest functions and aliases when imported' {
        $module = Import-Module $manifestPath -Force -PassThru
        try {
            Should-BeCollection -Actual @($module.ExportedFunctions.Keys | Sort-Object) -Expected @($manifest.FunctionsToExport | Sort-Object)
            Should-BeCollection -Actual @($module.ExportedAliases.Keys | Sort-Object) -Expected @($manifest.AliasesToExport | Sort-Object)
        }
        finally {
            Remove-Module $module -Force
        }
    }
}

Describe 'Function names' {
    BeforeAll {
        # Build and Deploy are approved in PowerShell 7 but not in Windows PowerShell 5.1, which must be supported
        $approvedVerbs = @(Get-Verb | ForEach-Object { $_.Verb } | Where-Object { $_ -notin @('Build', 'Deploy') })
    }

    It '<Name> in <File> uses an approved verb' -ForEach $allFunctions {
        $verb = $Name.Split('-')[0]
        $approvedVerbs | Should-ContainCollection $verb -Because "'$verb' is not an approved verb in Windows PowerShell 5.1"
    }

    It 'has no duplicate function names across public and private files' {
        $duplicates = @($allFunctions | Group-Object -Property { $_.Name } | Where-Object { $_.Count -gt 1 } | ForEach-Object {
                "$($_.Name) ($(($_.Group | ForEach-Object { $_.File }) -join ', '))"
            })
        $duplicates.Count | Should-Be 0 -Because "these functions are defined more than once: $($duplicates -join '; ')"
    } -TestCases @(@{ allFunctions = $allFunctions })
}

Describe 'Public function help for <Name>' -ForEach $publicFunctions {
    It 'has comment-based help' {
        $Help | Should-NotBeNull
    }

    It 'has its help directly above the function keyword' {
        $HelpAbove | Should-BeTrue
    }

    It 'has a synopsis' {
        $Help.Synopsis | Should-NotBeWhiteSpaceString
    }

    It 'has a description' {
        $Help.Description | Should-NotBeWhiteSpaceString
    }

    It 'has at least one example' {
        $Help.Examples.Count | Should-BeGreaterThanOrEqual 1
    }

    It 'documents the <_> parameter' -ForEach $Parameters {
        $Help.Parameters.Keys | Should-ContainCollection $_.ToUpperInvariant() -Because "comment-based help is missing .PARAMETER $_"
        $Help.Parameters[$_.ToUpperInvariant()] | Should-NotBeWhiteSpaceString
    }
}
