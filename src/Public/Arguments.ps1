<#
.SYNOPSIS
Creates the rules for one argument of a Loom action.

.DESCRIPTION
Creates the rules for one argument of an action, for Register-LoomAction's ArgumentType parameter, which takes one
entry per argument position. The last entry also applies to any arguments after it.

By default, an argument can be any type, can't be null, must be supplied (within the action's MinArguments), and is
evaluated before the action runs, so $Loom.Arguments holds its value.

.PARAMETER Type
The types the argument can be. A value of any one of them is accepted. When omitted, any type is accepted. Array
types ([array], [object[]] or [System.Collections.IEnumerable]) accept any collection, but not strings or
dictionaries.

.PARAMETER Default
The value used when the argument isn't supplied. It must match Type, and can be $null only with AllowNull. Arguments
with a default must come after any without one.

.PARAMETER AllowNull
When supplied, the argument can be $null.

.PARAMETER Lazy
When supplied, the argument isn't evaluated before the action runs. Evaluate it in the action with
Invoke-LoomArgument, which applies the same checks. Use this for arguments that are evaluated more than once (such as
for each item in a loop), or only sometimes.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Default 'Hello'
) -ScriptBlock {
    "$($Loom.Arguments[0]), $($Loom.Value)!"
}

.EXAMPLE
New-LoomArgumentType -Type ([double]), ([int]) -AllowNull
#>
function New-LoomArgumentType {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [ValidateNotNull()]
        [type[]]
        $Type = @(),

        [Parameter()]
        [object]
        $Default,

        [switch]
        $AllowNull,

        [switch]
        $Lazy
    )

    $argumentType = @{
        IsLoomArgumentType = $true
        Type               = $Type
        AllowNull          = $AllowNull.IsPresent
        Lazy               = $Lazy.IsPresent
        HasDefault         = $PSBoundParameters.ContainsKey('Default')
        Default            = $Default
    }

    # the default has to follow the same rules as a supplied value
    if ($argumentType.HasDefault) {
        Assert-LoomArgumentValue -ArgumentType $argumentType -Value $Default -Description 'The default value'
    }

    return $argumentType
}

<#
.SYNOPSIS
Evaluates a lazy argument inside a Loom action.

.DESCRIPTION
Evaluates an argument of the action that's running, by its position in $Loom.Arguments. Arguments marked with
New-LoomArgumentType -Lazy aren't evaluated before the action runs: call this to evaluate one, as many times as
needed. It uses the action's context and the current metadata (such as each:value in a loop), and checks the result
against the argument's rules, throwing the same errors as for other arguments.

An argument that isn't lazy has already been evaluated, so its value is returned as it is. An argument that wasn't
supplied, and has no default, returns $null.

.PARAMETER Loom
The $Loom hashtable of the running action.

.PARAMETER Index
The position of the argument, from 0.

.PARAMETER NewScope
When supplied, the argument is evaluated in a new variable scope, like each item of "foreach". Variables it creates
are removed once it's evaluated, while variables that already exist are still updated. Use this when evaluating an
argument once per item.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'when' -Type Filter -ValueType (New-LoomArgumentType -Type ([bool])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    if ($Loom.Value) {
        return Invoke-LoomArgument -Loom $Loom -Index 0
    }
}
#>
function Invoke-LoomArgument {
    [CmdletBinding()]
    [OutputType([object], [object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $Index,

        [switch]
        $NewScope
    )

    # not supplied, and no default
    if (($null -eq $Loom.Arguments) -or ($Index -ge $Loom.Arguments.Count)) {
        return $null
    }

    # an argument that isn't lazy is already a value
    $argument = $Loom.Arguments[$Index]
    $argumentType = Get-LoomArgumentTypeAt -ArgumentType $Loom.ArgumentTypes -Index $Index

    if (($null -eq $argumentType) -or !$argumentType.Lazy) {
        return , $argument
    }

    # evaluate the lazy argument now, with the current metadata, and check it like any other argument. a new scope
    # holds the variables it creates, and is closed even if it throws
    if ($NewScope) {
        Push-LoomScope -Context $Loom.Context
    }

    try {
        $value = Invoke-LoomAst -Ast $argument.Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }
    finally {
        if ($NewScope) {
            Pop-LoomScope -Context $Loom.Context
        }
    }
    Assert-LoomArgumentValue -ArgumentType $argumentType -Value $value -Description "The '$($Loom.Action)' action argument $($Index + 1)"

    return , $value
}
