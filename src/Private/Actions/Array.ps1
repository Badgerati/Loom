function Register-LoomActionArray {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'array'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'arr'
    Register-LoomActionArrayFilter -Parameters $params
}

function Register-LoomActionArrayFilter {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Filter'
    $Parameters.ValueType = ([System.Collections.IEnumerable])

    Register-LoomAction @Parameters -Name 'upper' -ScriptBlock {
        $results = foreach ($item in $Loom.Value) {
            , (Resolve-LoomActionByType -Name 'upper' -Value $item -Arguments $Loom.Arguments -Context $Loom.Context)
        }

        return , @($results)
    }

    Register-LoomAction @Parameters -Name 'lower' -ScriptBlock {
        $results = foreach ($item in $Loom.Value) {
            , (Resolve-LoomActionByType -Name 'lower' -Value $item -Arguments $Loom.Arguments -Context $Loom.Context)
        }

        return , @($results)
    }

    Register-LoomAction @Parameters -Name 'contains' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'array:contains' action requires exactly one argument."
        }

        $itemToFind = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        return $Loom.Value -ccontains $itemToFind
    }

    Register-LoomAction @Parameters -Name 'matches' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'array:matches' action requires exactly one argument."
        }

        $pattern = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($pattern -isnot [string]) {
            throw "The 'array:matches' action argument must evaluate to a string."
        }

        return Test-LoomRegexMatch -Value @($Loom.Value) -Pattern $pattern -Context $Loom.Context -ActionName 'array:matches'
    }

    Register-LoomAction @Parameters -Name 'join' -ScriptBlock {
        if ($Loom.Arguments.Count -gt 1) {
            throw "The 'array:join' action only accepts a single argument."
        }

        $separator = ' '
        if ($Loom.Arguments.Count -eq 1) {
            $separator = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
            if ($separator -isnot [string]) {
                throw "The 'array:join' action argument must evaluate to a string."
            }
        }

        return ($Loom.Value | ForEach-Object { ConvertTo-LoomString -Value $_ }) -join $separator
    }

    Register-LoomAction @Parameters -Name 'length' -ScriptBlock {
        return $Loom.Value.Count
    }

    Register-LoomAction @Parameters -Name 'isempty' -ScriptBlock {
        return ($Loom.Value.Count -eq 0)
    }

    Register-LoomAction @Parameters -Name 'get' -ScriptBlock {
        if ($Loom.Arguments.Count -ne 1) {
            throw "The 'array:get' action requires exactly one argument."
        }

        $index = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
        if ($index -isnot [int]) {
            throw "The 'array:get' action argument must evaluate to an integer."
        }

        if (($index -ge $Loom.Value.Count) -or ($index -lt - $Loom.Value.Count)) {
            return $null
        }

        return , $Loom.Value[$index]
    }
}