function Register-LoomStatementLoop {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    # @break sets $Loom.Break, which each loop checks after a pass
    $array = New-LoomArgumentType -Type ([array])

    # each item of an array, as a variable that only exists for that pass
    Add-LoomStatement -Collection $Collection -Name 'for' -Type Loop -ArgumentType $array -NamedArgument -ScriptBlock {
        $index = 0
        foreach ($item in $Loom.Arguments[0]) {
            Invoke-LoomBody -Loom $Loom -Value $item -Index $index -Variables @{ $Loom.ArgumentName = $item }
            if ($Loom.Break) {
                break
            }

            $index++
        }
    }

    # each item of an array
    Add-LoomStatement -Collection $Collection -Name 'foreach' -Type Loop -ArgumentType $array -ScriptBlock {
        $index = 0
        foreach ($item in $Loom.Arguments[0]) {
            Invoke-LoomBody -Loom $Loom -Value $item -Index $index -NewScope
            if ($Loom.Break) {
                break
            }

            $index++
        }
    }

    # while the condition is true. it's lazy, so it's evaluated before each pass, and outside of the pass's scope
    Add-LoomStatement -Collection $Collection -Name 'while' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([bool]) -AllowNull -Lazy) -ScriptBlock {
        $index = 0
        while (Invoke-LoomArgument -Loom $Loom -Index 0) {
            Invoke-LoomBody -Loom $Loom -Index $index -NewScope
            if ($Loom.Break) {
                break
            }

            $index++
        }
    }

    # at least once, until the condition is true - which can read the variables of the pass before it
    Add-LoomStatement -Collection $Collection -Name 'do' -Type Loop -End (
        New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]) -AllowNull)
    ) -ScriptBlock {
        $index = 0
        do {
            Invoke-LoomBody -Loom $Loom -Index $index -NewScope
            if ($Loom.Break) {
                break
            }

            $index++
        } until (Invoke-LoomArgument -Loom $Loom -End)
    }

    # leave the innermost loop, or move on to its next pass - always, or only if the condition is true
    $condition = New-LoomArgumentType -Type ([bool]) -AllowNull -Default $true

    Add-LoomStatement -Collection $Collection -Name 'break' -Type Inline -AllowIn Loop -ArgumentType $condition -ScriptBlock {
        if ($Loom.Arguments[0]) {
            Exit-LoomLoop -Loom $Loom
        }
    }

    Add-LoomStatement -Collection $Collection -Name 'continue' -Type Inline -AllowIn Loop -ArgumentType $condition -ScriptBlock {
        if ($Loom.Arguments[0]) {
            Step-LoomLoop -Loom $Loom
        }
    }
}
