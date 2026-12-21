function Register-LoomActionEach {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'each')
    }

    Register-LoomActionEachProperty -Parameters $params
}

function Register-LoomActionEachProperty {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Property'

    $intOutput = New-LoomOutputType -Type ([int])

    Add-LoomAction @Parameters -Name 'value' -ScriptBlock {
        # a null item still has the key, so only a missing key is an error
        if (!$Loom.Metadata.ContainsKey('Value')) {
            if ($Loom.Metadata.ContainsKey('Index')) {
                throw "'each:value' can't be used in a loop that only has 'each:index', such as '@while' or '@do'."
            }

            throw "'each:value' can only be used inside a loop."
        }

        return , $Loom.Metadata.Value
    }

    Add-LoomAction @Parameters -Name 'index' -OutputType $intOutput -ScriptBlock {
        if (!$Loom.Metadata.ContainsKey('Index')) {
            throw "'each:index' can only be used inside a loop."
        }

        return [int]$Loom.Metadata.Index
    }

    #TODO: each:key for dictionaries and hashtables
}