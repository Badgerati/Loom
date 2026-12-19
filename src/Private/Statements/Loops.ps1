function Register-LoomStatementLoop {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $array = New-LoomArgumentType -Type ([array])

    # each item of an array, as a variable that only exists for that pass
    Add-LoomStatement -Collection $Collection -Name 'for' -ArgumentType $array -NamedArgument -ScriptBlock {
        $index = 0
        foreach ($item in $Loom.Arguments[0]) {
            Invoke-LoomBody -Loom $Loom -Value $item -Index $index -Variables @{ $Loom.ArgumentName = $item }
            $index++
        }
    }

    # each item of an array
    Add-LoomStatement -Collection $Collection -Name 'foreach' -ArgumentType $array -ScriptBlock {
        $index = 0
        foreach ($item in $Loom.Arguments[0]) {
            Invoke-LoomBody -Loom $Loom -Value $item -Index $index -NewScope
            $index++
        }
    }

    # while the condition is true. it's lazy, so it's evaluated before each pass, and outside of the pass's scope
    Add-LoomStatement -Collection $Collection -Name 'while' -ArgumentType (New-LoomArgumentType -Type ([bool]) -AllowNull -Lazy) -ScriptBlock {
        $index = 0
        while (Invoke-LoomArgument -Loom $Loom -Index 0) {
            Invoke-LoomBody -Loom $Loom -Index $index -NewScope
            $index++
        }
    }

    # at least once, until the condition is true - which can read the variables of the pass before it
    Add-LoomStatement -Collection $Collection -Name 'do' -End (
        New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]) -AllowNull)
    ) -ScriptBlock {
        $index = 0
        do {
            Invoke-LoomBody -Loom $Loom -Index $index -NewScope
            $index++
        } until (Invoke-LoomArgument -Loom $Loom -End)
    }
}
