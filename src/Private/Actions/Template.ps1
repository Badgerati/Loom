function Register-LoomActionTemplate {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    $params = @{
        Namespace = (Add-LoomNamespace -Collection $Collection -Name 'template' -Alias 'tpl')
    }

    Register-LoomActionTemplateFunction -Parameters $params
}

function Register-LoomActionTemplateFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    $stringOutput = New-LoomOutputType -Type ([string])

    # renders another template file, from the template's own folder or the context's IncludePath, and returns its text.
    # the optional dictionary's entries are the included template's variables - it can't see any others
    Add-LoomAction @Parameters -Name 'include' -OutputType $stringOutput -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        New-LoomArgumentType -Type ([System.Collections.IDictionary]) -AllowNull -Default $null
    ) -ScriptBlock {
        return Invoke-LoomInclude -Context $Loom.Context -Path $Loom.Arguments[0] -Variables $Loom.Arguments[1]
    }
}
