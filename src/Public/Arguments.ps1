<#
.SYNOPSIS
Creates the rules for one argument of a Loom action or statement.

.DESCRIPTION
Creates the rules for one argument of an action, for Register-LoomAction's ArgumentType parameter, which takes one
entry per argument position. The last entry also applies to any arguments after it. It's also used for the argument of
a statement, and of its branches and end, with Register-LoomStatement, New-LoomStatementBranch and New-LoomStatementEnd.

By default, an argument can be any type, can't be null, must be supplied (within the action's MinArguments), and is
evaluated before the action runs, so $Loom.Arguments holds its value.

.PARAMETER Type
The types the argument can be. A value of any one of them is accepted. When omitted, any type is accepted. Array
types ([array], [object[]] or [System.Collections.IEnumerable]) accept any collection, but not strings or
dictionaries.

A number of another type is converted to the type given: [int] also accepts a [long] that fits, [long] an [int], and
[decimal] either of them. Decimals in a template are a [decimal], and one can also be asked for as a [double]. The
action always gets the type it asked for.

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
New-LoomArgumentType -Type ([string]), ([int]) -AllowNull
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

    return New-LoomTypeRule @PSBoundParameters -Kind Argument
}

<#
.SYNOPSIS
Creates the rules for the value of a Loom filter.

.DESCRIPTION
Creates the rules for the value a Filter action works on, for Register-LoomAction's ValueType parameter: its types, whether
it can be null, and its default. A value that breaks them throws an error before the action runs.

By default, the value can be any type, but not null.

.PARAMETER Type
The types the value can be. A value of any one of them is accepted. When omitted, any type is accepted. Array types
([array], [object[]] or [System.Collections.IEnumerable]) accept any collection, but not strings or dictionaries.

A number of another type is converted to the type given: [int] also accepts a [long] that fits, [long] an [int], and
[decimal] either of them. Decimals in a template are a [decimal], and one can also be asked for as a [double]. The
action always gets the type it asked for.

.PARAMETER Default
The value used when there's no value at all: nothing is piped in, and there are no arguments. It must match Type, and
can be $null only with AllowNull.

.PARAMETER AllowNull
When supplied, the value can be $null.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -ValueType (
    New-LoomValueType -Type ([string]) -Default 'World'
) -ScriptBlock {
    "Hello, $($Loom.Value)!"
}

.EXAMPLE
New-LoomValueType -Type ([string]), ([int]) -AllowNull
#>
function New-LoomValueType {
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
        $AllowNull
    )

    return New-LoomTypeRule @PSBoundParameters -Kind Value
}

<#
.SYNOPSIS
Creates the rules for the output of a Loom action.

.DESCRIPTION
Creates the rules for what an action outputs, for Register-LoomAction's OutputType parameter: its types, and whether it can
be null. Output that breaks them throws an error, and is never converted. Use it to catch mistakes in an action, such as
one that outputs a number as a string, or an array that PowerShell has unrolled.

By default, the output can be any type, but not null.

.PARAMETER Type
The types the output can be. Output of any one of them is accepted. When omitted, any type is accepted. Array types
([array], [object[]] or [System.Collections.IEnumerable]) accept any collection, but not strings or dictionaries.

.PARAMETER AllowNull
When supplied, the output can be $null, or nothing at all.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'text' | Register-LoomAction -Name 'words' -Type Filter -OutputType (
    New-LoomOutputType -Type ([array])
) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
}

.EXAMPLE
New-LoomOutputType -Type ([string]) -AllowNull
#>
function New-LoomOutputType {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [ValidateNotNull()]
        [type[]]
        $Type = @(),

        [switch]
        $AllowNull
    )

    return New-LoomTypeRule @PSBoundParameters -Kind Output
}

<#
.SYNOPSIS
Evaluates an argument inside a Loom action or statement.

.DESCRIPTION
Evaluates an argument of the action that's running, by its position in $Loom.Arguments. Arguments marked with
New-LoomArgumentType -Lazy aren't evaluated before the action runs: call this to evaluate one, as many times as
needed. It uses the action's context and the current metadata (such as each:value in a loop), and checks the result
against the argument's rules, throwing the same errors as for other arguments.

An argument that isn't lazy has already been evaluated, so its value is returned as it is. An argument that wasn't
supplied, and has no default, returns $null.

If the template leaves a loop in the argument, such as with "break()", the action ends there, without a result. An action
that is itself a loop uses Loop, so it's that loop that ends.

In a statement, from Register-LoomStatement, it also evaluates the argument of a branch or of the statement's end.
These are never evaluated before the script block runs. If the template leaves the loop around the statement in one, it
returns $null, and $Loom.Break is $true.

.PARAMETER Loom
The $Loom hashtable of the running action or statement.

.PARAMETER Index
The position of the argument, from 0. A statement only has one.

.PARAMETER Branch
In a statement, the branch whose argument to evaluate: an entry of $Loom.Branches, or a branch's name for the first one
with that name. Returns $null if the template doesn't have the branch, or the branch takes no argument.

.PARAMETER End
In a statement, evaluates the argument of its end. It can read the variables of the last section that was rendered with
Invoke-LoomBody, even those in a new scope.

.PARAMETER Loop
In an action, evaluates the argument as one pass of a loop, so "break()" and "continue()" in it apply to this action. After
either, $null is returned, and $Loom.Break or $Loom.Continue is $true: check both before using the result. Each call counts
towards MaxIterations.

.PARAMETER NewScope
When supplied, the argument is evaluated in a new variable scope, like each item of "foreach". Variables it creates
are removed once it's evaluated, while variables that already exist are still updated. Use this when evaluating an
argument once per item.

.PARAMETER Variables
A hashtable of variables for this evaluation only, such as the item of a loop. They're always in a new scope, so one
with the same name as a variable outside hides it, without changing it. Names can only have letters, digits and "_".

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'when' -Type Filter -ValueType (New-LoomValueType -Type ([bool])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    if ($Loom.Value) {
        return Invoke-LoomArgument -Loom $Loom -Index 0
    }
}

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'times' -Type Filter -ValueType (New-LoomValueType -Type ([int])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    $Loom.Metadata = $Loom.Metadata.Clone()

    $results = for ($i = 0; $i -lt $Loom.Value; $i++) {
        $Loom.Metadata.Index = $i
        $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
        if ($Loom.Break) { break }
        if ($Loom.Continue) { continue }
        $result
    }

    return , @($results)
}

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'loop' -End (
    New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]))
) -ScriptBlock {
    do {
        Invoke-LoomBody -Loom $Loom -NewScope
    } until (Invoke-LoomArgument -Loom $Loom -End)
}
#>
function Invoke-LoomArgument {
    [CmdletBinding(DefaultParameterSetName = 'Index')]
    [OutputType([object], [object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        [Parameter(Mandatory = $true, ParameterSetName = 'Index')]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $Index,

        [Parameter(Mandatory = $true, ParameterSetName = 'Branch')]
        [ValidateNotNullOrEmpty()]
        [object]
        $Branch,

        [Parameter(Mandatory = $true, ParameterSetName = 'End')]
        [switch]
        $End,

        [Parameter(ParameterSetName = 'Index')]
        [switch]
        $Loop,

        [switch]
        $NewScope,

        [Parameter()]
        [System.Collections.IDictionary]
        $Variables
    )

    # a new scope, holding any variables given, so they hide outer ones
    $scope = $null
    if ($PSBoundParameters.ContainsKey('Variables')) {
        $scope = ConvertTo-LoomVariableTable -Values $Variables
    }
    elseif ($NewScope) {
        $scope = @{}
    }

    # the argument of a statement's branch or end
    if ($PSCmdlet.ParameterSetName -ine 'Index') {
        Assert-LoomStatementRunning -Loom $Loom -Name "Invoke-LoomArgument -$($PSCmdlet.ParameterSetName)"

        $metadata = $Loom.Metadata
        $lastScope = $null

        if ($End) {
            $part = $Loom.Node.End

            # the end sees what the last section rendered did
            if ($null -ne $Loom.LastMetadata) {
                $metadata = $Loom.LastMetadata
                $lastScope = $Loom.LastScope

                # but it isn't part of the pass, so "break()" in it is for the loop around this one
                if ($metadata.InLoop -and !$Loom.Metadata.InLoop) {
                    $metadata = $metadata.Clone()
                    $metadata.Remove('InLoop')
                }
            }
        }
        else {
            $part = Find-LoomStatementBranch -Loom $Loom -Branch $Branch
            if ($null -eq $part) {
                return $null
            }
        }

        if ($null -ne $lastScope) {
            Push-LoomScope -Context $Loom.Context -Scope $lastScope
        }

        if ($null -ne $scope) {
            Push-LoomScope -Context $Loom.Context -Scope $scope
        }

        try {
            $value = Get-LoomStatementArgument -Ast $part.Ast -ArgumentType $part.Definition.ArgumentType -Description "The '@$($part.Definition.Name)' argument on line $($part.Line)" -Context $Loom.Context -Metadata $metadata
            if ($null -ne $Loom.Context.LoopSignal) {
                $Loom.Break = $true
            }

            return , $value
        }
        finally {
            if ($null -ne $scope) {
                Pop-LoomScope -Context $Loom.Context
            }

            if ($null -ne $lastScope) {
                Pop-LoomScope -Context $Loom.Context
            }
        }
    }

    if ($Loop) {
        if ($null -ne $Loom.Node) {
            throw "Invoke-LoomArgument -Loop can only be used in an action. For a statement, use Register-LoomStatement -Type Loop."
        }

        # each call is a loop pass, even after the loop has been left, in case the script never checks for that
        Add-LoomIteration -Context $Loom.Context
        $Loom.Continue = $false
        if ($Loom.Break) {
            return $null
        }
    }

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
    if ($null -ne $scope) {
        Push-LoomScope -Context $Loom.Context -Scope $scope
    }

    # the metadata may be shared with the loop around the action, so InLoop is put back afterwards
    if ($Loop) {
        if ($null -eq $Loom.Metadata) {
            $Loom.Metadata = @{}
        }

        $wasInLoop = $Loom.Metadata.InLoop
        $Loom.Metadata.InLoop = $true
    }

    try {
        $value = Invoke-LoomAst -Ast $argument.Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }
    finally {
        if ($Loop) {
            $Loom.Metadata.InLoop = $wasInLoop
        }

        if ($null -ne $scope) {
            Pop-LoomScope -Context $Loom.Context
        }
    }

    # "break()" or "continue()" in it, so there's no value (src/Private/StatementDefinitions.ps1)
    if ($null -ne $Loom.Context.LoopSignal) {
        if ($Loop) {
            $Loom.Break = ($Loom.Context.LoopSignal -ieq 'Break')
            $Loom.Continue = !$Loom.Break
            $Loom.Context.LoopSignal = $null
            return $null
        }

        # a statement keeps the text it has output so far, so it's left to finish
        if ($null -ne $Loom.Node) {
            $Loom.Break = $true
            return $null
        }

        throw (New-LoomLoopStop)
    }

    $description = "The '$($Loom.Action)' action argument $($Index + 1)"
    if ($null -ne $Loom.Node) {
        $description = "The '$($Loom.Statement)' argument on line $($Loom.Node.Line)"
    }

    return , (Resolve-LoomTypeRule -Rule $argumentType -Value $value -Description $description)
}
