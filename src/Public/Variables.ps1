<#
.SYNOPSIS
Gets the value of a template variable.

.DESCRIPTION
Gets the value of a variable, as "var:name" does in a template. Loops such as "foreach" open a new scope for each
item, so the variable is looked for in the innermost scope first, then each outer scope, and then the context's own
variables. Returns $null when the variable doesn't exist, unlike "var:name", which throws; use Test-LoomVariable to
check for it. Inside an included template, only its own variables are found.

Use this in custom actions rather than reading $Loom.Context.Variables directly, which only holds the outermost
variables.

.PARAMETER Context
The context to get the variable from, for example $Loom.Context.

.PARAMETER Name
The name of the variable.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'user' -Type Property -ScriptBlock {
    return "Hello, $(Get-LoomVariable -Context $Loom.Context -Name 'name')!"
}
#>
function Get-LoomVariable {
    [CmdletBinding()]
    [OutputType([object], [object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name
    )

    $scope = Find-LoomVariableScope -Context $Context -Name $Name
    if ($null -eq $scope) {
        return $null
    }

    return , $scope[$Name]
}

<#
.SYNOPSIS
Checks whether a template variable exists.

.DESCRIPTION
Returns $true when a variable exists in any visible scope, as "hasvar('name')" does in a template, and $false when it
doesn't. A variable set to $null exists. Inside an included template, only its own variables are found.

Use this in custom actions to tell a missing variable from a $null one, as Get-LoomVariable returns $null for both.

.PARAMETER Context
The context to look for the variable in, for example $Loom.Context.

.PARAMETER Name
The name of the variable.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'user' -Type Property -ScriptBlock {
    if (!(Test-LoomVariable -Context $Loom.Context -Name 'name')) {
        throw "Set the 'name' variable first."
    }

    return "Hello, $(Get-LoomVariable -Context $Loom.Context -Name 'name')!"
}
#>
function Test-LoomVariable {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name
    )

    return ($null -ne (Find-LoomVariableScope -Context $Context -Name $Name))
}

<#
.SYNOPSIS
Sets the value of a template variable.

.DESCRIPTION
Sets the value of a variable, as "var('name')" does in a template. If the variable already exists in the current
scope or any outer scope, it's updated there. Otherwise it's created in the current scope, so a variable created
inside a loop, such as "foreach", only exists until that item is finished.

Use this in custom actions rather than writing to $Loom.Context.Variables directly, which would skip the scopes.

.PARAMETER Context
The context to set the variable in, for example $Loom.Context.

.PARAMETER Name
The name of the variable. It can only have letters, digits and "_".

.PARAMETER Value
The value of the variable, which can be $null.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'counter' | Register-LoomAction -Name 'next' -Type Property -ScriptBlock {
    $count = Get-LoomVariable -Context $Loom.Context -Name 'count'
    if ($null -eq $count) { $count = 0 }

    Set-LoomVariable -Context $Loom.Context -Name 'count' -Value ($count + 1)
    return ($count + 1)
}
#>
function Set-LoomVariable {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Name,

        [Parameter(Mandatory = $true)]
        [AllowNull()]
        [AllowEmptyCollection()]
        [AllowEmptyString()]
        [object]
        $Value
    )

    Assert-LoomVariableName -Name $Name

    $scope = Find-LoomVariableScope -Context $Context -Name $Name
    if ($null -eq $scope) {
        $scope = Get-LoomCurrentScope -Context $Context
    }

    $scope[$Name] = $Value
}
