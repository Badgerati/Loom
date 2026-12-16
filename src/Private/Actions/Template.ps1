function Register-LoomActionTemplate {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    $params = @{
        Namespace  = 'template'
        Context    = $Context
        NoPassThru = $true
    }

    Register-LoomNamespace @params -Alias 'tpl'
    Register-LoomActionTemplateFunction -Parameters $params
}

function Register-LoomActionTemplateFunction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Parameters
    )

    $Parameters.Type = 'Function'

    # renders another template file, from the template's own folder or the context's IncludePath, and returns its text
    Register-LoomAction @Parameters -Name 'include' -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
        return Invoke-LoomInclude -Context $Loom.Context -Path $Loom.Arguments[0]
    }
}
