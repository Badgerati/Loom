function Register-LoomStatementIf {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $condition = New-LoomArgumentType -Type ([bool]) -AllowNull

    # the first section whose condition is true, else the @else. later conditions aren't evaluated
    Add-LoomStatement -Collection $Collection -Name 'if' -ArgumentType $condition -Branch @(
        New-LoomStatementBranch -Name 'elseif' -ArgumentType $condition
        New-LoomStatementBranch -Name 'else'
    ) -ScriptBlock {
        if ($Loom.Arguments[0]) {
            return Invoke-LoomBody -Loom $Loom
        }

        foreach ($branch in $Loom.Branches) {
            if (($branch.Name -ieq 'else') -or (Invoke-LoomArgument -Loom $Loom -Branch $branch)) {
                return Invoke-LoomBody -Loom $Loom -Branch $branch
            }
        }
    }
}
