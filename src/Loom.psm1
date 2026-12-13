# root path
$root = Split-Path -Parent -Path $MyInvocation.MyCommand.Path

try {
    # load private functions
    Get-ChildItem "$($root)/Private/*.ps1" -Recurse | ForEach-Object { . ([System.IO.Path]::GetFullPath($_)) }

    # current functions and aliases
    $sysFuncs = Get-ChildItem Function:
    $sysAliases = Get-ChildItem Alias:

    # load public functions and aliases
    Get-ChildItem "$($root)/Public/*.ps1" | Resolve-Path | ForEach-Object { . $_ }

    # get new functions and aliases
    $funcs = Get-ChildItem Function: | Where-Object { $sysFuncs -notcontains $_ }
    $aliases = Get-ChildItem Alias: | Where-Object { $sysAliases -notcontains $_ }

    # export the module's public functions/aliases
    $params = @{
        Function = $funcs.Name
    }

    if ($aliases) {
        $params.Alias = $aliases.Name
    }

    Export-ModuleMember @params
}
catch {
    throw "Failed to load the Loom module: $($_.Exception.Message)`n$($_.Exception.StackTrace)"
}
finally {
    Remove-Variable -ErrorAction SilentlyContinue -Name @(
        'root',
        'sysFuncs',
        'sysAliases',
        'funcs',
        'aliases',
        'params'
    )
}