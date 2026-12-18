function Register-LoomActionEach {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'each'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params
    Register-LoomActionEachProperty -Parameters $params
}

function Register-LoomActionEachProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    Register-LoomAction @Parameters -Name 'value' -ScriptBlock {
        # a null item still has the key, so only a missing key is an error
        if (!$Loom.Metadata.ContainsKey('Value')) {
            if ($Loom.Metadata.ContainsKey('Index')) {
                throw "'each:value' can't be used in a '@while' loop, which only has 'each:index'."
            }

            throw "'each:value' can only be used inside a loop."
        }

        return , $Loom.Metadata.Value
    }

    Register-LoomAction @Parameters -Name 'index' -ScriptBlock {
        if (!$Loom.Metadata.ContainsKey('Index')) {
            throw "'each:index' can only be used inside a loop."
        }

        return [int]$Loom.Metadata.Index
    }

    #TODO: each:key for dictionaries and hashtables
}