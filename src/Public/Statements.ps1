<#
.SYNOPSIS
Adds a custom control statement to a collection.

.DESCRIPTION
Adds a control statement to a collection, for templates to use as "@collection.name". Like "@if" and "@foreach", it has
a section of the template under it, closed by "@end". Pipe in the collection, from Get-LoomCollection. Throws if the
collection already has a statement with the name.

The ScriptBlock decides what to output. It reads its input from a $Loom hashtable, and calls Invoke-LoomBody to get the
section as text, as many times as needed. Everything it returns is output. $Loom has these keys:

- Arguments: the statement's argument, if it takes one, as $Loom.Arguments[0].
- ArgumentName: the name written before "in", with NamedArgument.
- Branches: the branches used in the template, in order. Each has a Name, and can be passed to Invoke-LoomBody and
  Invoke-LoomArgument.
- Break: whether the template has left the loop, such as with "@break". A Loop should check it after each pass.
- Context: the context, for functions such as Get-LoomVariable and Set-LoomVariable.
- Metadata: the Value and Index of the loop around the statement, if any.
- Statement: the statement's full name, such as "@acme.retry", for error messages.

Branches split the section into several, like "@else" does for "@if". They're written without the collection, such as
"@failed", and so is the end.

.PARAMETER Collection
The collection to add the statement to, from Get-LoomCollection. Can be piped in.

.PARAMETER Name
The name of the statement, with or without the "@". It must start with a letter, and can only have letters, digits and
"_".

.PARAMETER Type
What kind of statement it is:

- Block: the default. It has a section under it, such as "@if". "@break" and "@continue" inside it apply to the loop around it.
- Loop: it has a section, and "@break" and "@continue" inside it apply to this statement.
- Inline: it has no section, branches or end, such as "@break".

.PARAMETER AllowIn
Where templates can use the statement: "Any", the default, for anywhere; "Block" for inside any block, including a
loop; or "Loop" for inside a loop, at any level. Templates are checked before anything is output.

.PARAMETER ArgumentType
The rules for the statement's argument, from New-LoomArgumentType. When omitted, the statement takes no argument. One
with a default is optional, and one that's lazy is evaluated with Invoke-LoomArgument.

.PARAMETER NamedArgument
When supplied, templates write the argument as "name in value", like "@for". ArgumentType has the rules for the value,
and is required, without a default. The name is in $Loom.ArgumentName, and follows the rules for variable names. Use
it with the Variables parameter of Invoke-LoomBody.

.PARAMETER Branch
The branches the statement can have, from New-LoomStatementBranch. None can have the same name as another, or as the
end. Templates must use them in this order. They're all optional: a branch with an argument can be used any number of
times, and one without can be used once.

.PARAMETER End
What closes the statement, from New-LoomStatementEnd. The default is "@end", with no argument.

.PARAMETER ScriptBlock
The logic of the statement. What it returns is output.

.PARAMETER PassThru
When supplied, the collection is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'box' -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    "[$($Loom.Arguments[0])] $(Invoke-LoomBody -Loom $Loom)"
}

'{{ @acme.box "note" }}Hello{{ @end }}' | Invoke-Loom -Context $context

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'unless' -ArgumentType (New-LoomArgumentType -Type ([bool])) -Branch (
    New-LoomStatementBranch -Name 'else'
) -ScriptBlock {
    if ($Loom.Arguments[0]) {
        return Invoke-LoomBody -Loom $Loom -Branch 'else'
    }

    Invoke-LoomBody -Loom $Loom
}

'{{ @acme.unless var:ok }}down{{ @else }}up{{ @end }}' | Invoke-Loom -Context $context -Variables @{ ok = $true }

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'for' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([array])) -NamedArgument -ScriptBlock {
    foreach ($item in $Loom.Arguments[0]) {
        Invoke-LoomBody -Loom $Loom -Variables @{ $Loom.ArgumentName = $item }
        if ($Loom.Break) {
            break
        }
    }
}

'{{ @acme.for user in var:users }}{{ var:user }} {{ @end }}' | Invoke-Loom -Context $context -Variables @{ users = @('Ann', 'Bob') }
#>
function Register-LoomStatement {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [ValidateSet('Block', 'Loop', 'Inline')]
        [string]
        $Type = 'Block',

        [Parameter()]
        [ValidateSet('Any', 'Block', 'Loop')]
        [string]
        $AllowIn = 'Any',

        [Parameter()]
        [hashtable]
        $ArgumentType,

        [switch]
        $NamedArgument,

        [Parameter()]
        [hashtable[]]
        $Branch = @(),

        [Parameter()]
        [hashtable]
        $End,

        [Parameter(Mandatory = $true)]
        [scriptblock]
        $ScriptBlock,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Collection -Type Collection
    Assert-LoomCustomCollection -Name $Collection.Name

    $Name = $Name.TrimStart('@')
    Assert-LoomRegisteredName -Name $Name -Kind 'statement'
    Assert-LoomStatementArgumentType -ArgumentType $ArgumentType

    Add-LoomStatement -Collection $Collection -Name $Name -Type $Type -AllowIn $AllowIn -ArgumentType $ArgumentType -NamedArgument:$NamedArgument -Branch $Branch -End $End -ScriptBlock $ScriptBlock

    if ($PassThru) {
        return $Collection
    }
}

<#
.SYNOPSIS
Removes a custom control statement from a collection.

.DESCRIPTION
Removes a statement added with Register-LoomStatement. Pipe in the collection, from Get-LoomCollection. Throws if the
statement doesn't exist.

.PARAMETER Collection
The collection to remove the statement from, from Get-LoomCollection. Can be piped in.

.PARAMETER Name
The name of the statement, with or without the "@".

.PARAMETER PassThru
When supplied, the collection is returned, so further calls can be chained.

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Unregister-LoomStatement -Name 'retry'
#>
function Unregister-LoomStatement {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Collection -Type Collection
    Assert-LoomCustomCollection -Name $Collection.Name

    $Name = $Name.TrimStart('@')
    if (!$Collection.Statements.Contains($Name)) {
        throw "Unknown statement: '@$($Collection.Name).$($Name)'"
    }

    $Collection.Statements.Remove($Name)

    if ($PassThru) {
        return $Collection
    }
}

<#
.SYNOPSIS
Defines a branch of a custom control statement.

.DESCRIPTION
Defines a branch for the Branch parameter of Register-LoomStatement. A branch starts another section of the statement's
block, as "@else" does for "@if". Templates write it without a collection, such as "@failed".

The statement's script block decides when to output the branch, with Invoke-LoomBody -Branch.

.PARAMETER Name
The name of the branch, with or without the "@". It must start with a letter, and can only have letters, digits and
"_". It can't be the same as the name of the statement's end.

.PARAMETER ArgumentType
The rules for the branch's argument, from New-LoomArgumentType. When omitted, the branch takes no argument, and can only
be used once in a block; otherwise, it can be used any number of times. One with a default is optional. The argument
is only evaluated when the script block calls Invoke-LoomArgument -Branch, whether or not it's lazy.

.EXAMPLE
New-LoomStatementBranch -Name 'else'

.EXAMPLE
New-LoomStatementBranch -Name 'case' -ArgumentType (New-LoomArgumentType -Type ([string]))
#>
function New-LoomStatementBranch {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [hashtable]
        $ArgumentType
    )

    $Name = $Name.TrimStart('@')
    Assert-LoomRegisteredName -Name $Name -Kind 'statement branch'
    Assert-LoomStatementArgumentType -ArgumentType $ArgumentType

    return New-LoomStatementPart -Role 'Branch' -Name $Name -ArgumentType $ArgumentType
}

<#
.SYNOPSIS
Defines what closes a custom control statement.

.DESCRIPTION
Defines the end of a statement's block, for the End parameter of Register-LoomStatement, when it should be something
other than "@end" with no argument. For example, "@until" closes the built-in "@do". Templates write it without a
collection.

.PARAMETER Name
The name of the end, with or without the "@". It must start with a letter, and can only have letters, digits and "_".
The default is "end".

.PARAMETER ArgumentType
The rules for the end's argument, from New-LoomArgumentType. When omitted, it takes no argument. One with a default is
optional. The argument is only evaluated when the script block calls Invoke-LoomArgument -End, whether or not it's lazy.
It can read the variables of the last section that was rendered, even those in a new scope.

.EXAMPLE
New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]))
#>
function New-LoomStatementEnd {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [string]
        $Name = 'end',

        [Parameter()]
        [hashtable]
        $ArgumentType
    )

    $Name = $Name.TrimStart('@')
    Assert-LoomRegisteredName -Name $Name -Kind 'statement end'
    Assert-LoomStatementArgumentType -ArgumentType $ArgumentType

    return New-LoomStatementPart -Role 'End' -Name $Name -ArgumentType $ArgumentType
}

<#
.SYNOPSIS
Renders a section of a custom control statement.

.DESCRIPTION
Renders the section under a statement that's running, or under one of its branches, and returns it as text. Call it in
the script block of Register-LoomStatement, once for each time the section should be output.

Calls count as loop passes towards MaxIterations, so a statement that never stops still ends with an error. Only the first
call without Value, Index, Variables or NewScope is free, for statements that render one section, like "@if".

After "@break" or "@continue", the rest of the section isn't rendered. Once the loop has been left, $Loom.Break is $true in
a statement with the Loop type, and any further calls return nothing.

.PARAMETER Loom
The $Loom hashtable of the running statement.

.PARAMETER Branch
The branch to render, instead of the statement's own section: an entry of $Loom.Branches, or a branch's name for the
first one with that name. Nothing is returned if the template doesn't have the branch.

.PARAMETER Value
The value of "each:value" in the section. When neither Value nor Index is supplied, "each:value" and "each:index" are
those of the loop around the statement, if any.

.PARAMETER Index
The value of "each:index" in the section.

.PARAMETER NewScope
When supplied, the section is rendered in a new variable scope, like each pass of "@foreach". Variables it creates are
removed once it's rendered, while variables that already exist are still updated.

.PARAMETER Variables
A hashtable of variables for this section only, such as the item of a loop. They're always in a new scope, so one with the
same name as a variable outside hides it, without changing it. Names can only have letters, digits and "_".

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'repeat' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    for ($i = 0; $i -lt $Loom.Arguments[0]; $i++) {
        Invoke-LoomBody -Loom $Loom -Index $i -NewScope
        if ($Loom.Break) {
            break
        }
    }
}

'{{ @acme.repeat 3 }}{{ each:index }}{{ @end }}' | Invoke-Loom -Context $context
#>
function Invoke-LoomBody {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [object]
        $Branch,

        [Parameter()]
        [AllowNull()]
        [object]
        $Value,

        [Parameter()]
        [int]
        $Index,

        [switch]
        $NewScope,

        [Parameter()]
        [ValidateNotNull()]
        [System.Collections.IDictionary]
        $Variables
    )

    Assert-LoomStatementRunning -Loom $Loom -Name 'Invoke-LoomBody'

    $definition = $Loom.Node.Definition
    if ($definition.Role -ieq 'Inline') {
        throw "Invoke-LoomBody can't be used in the '$($Loom.Statement)' statement, as it's Inline, so it has no section."
    }

    # this loop, or one around it, has been left. it still counts, in case the script never checks for that
    if ($Loom.Break -or ($null -ne $Loom.Context.LoopSignal)) {
        Add-LoomIteration -Context $Loom.Context
        return ''
    }

    $nodes = $Loom.Node.Body
    if ($PSBoundParameters.ContainsKey('Branch')) {
        $found = Find-LoomStatementBranch -Loom $Loom -Branch $Branch
        if ($null -eq $found) {
            return
        }

        $nodes = $found.Body
    }

    $context = $Loom.Context

    # a copy of the metadata, so it doesn't replace an outer loop's item - and an outer item isn't mixed with this one's
    $metadata = @{}
    if ($null -ne $Loom.Metadata) {
        $metadata = $Loom.Metadata.Clone()
    }

    $hasValue = $PSBoundParameters.ContainsKey('Value')
    $hasIndex = $PSBoundParameters.ContainsKey('Index')
    if ($hasValue -or $hasIndex) {
        $metadata.Remove('Value')
        $metadata.Remove('Index')

        if ($hasValue) {
            $metadata.Value = $Value
        }

        if ($hasIndex) {
            $metadata.Index = $Index
        }
    }

    $isLoop = ($definition.Type -ieq 'Loop')
    if ($isLoop) {
        $metadata.InLoop = $true
    }

    # the variables are the new scope itself, so they hide any outer ones
    $scope = $null
    if ($PSBoundParameters.ContainsKey('Variables')) {
        $scope = ConvertTo-LoomVariableTable -Values $Variables
    }
    elseif ($NewScope) {
        $scope = @{}
    }

    # a section that's only rendered once isn't a loop pass
    if ($Loom.Rendered -or $hasValue -or $hasIndex -or ($null -ne $scope)) {
        Add-LoomIteration -Context $context
    }

    $Loom.Rendered = $true

    # for the argument of the statement's end
    $Loom.LastScope = $scope
    $Loom.LastMetadata = $metadata

    if ($null -ne $scope) {
        Push-LoomScope -Context $context -Scope $scope
    }

    $builder = [System.Text.StringBuilder]::new()
    try {
        Invoke-LoomTemplateNode -Nodes $nodes -Context $context -Metadata $metadata -Builder $builder
    }
    finally {
        if ($null -ne $scope) {
            Pop-LoomScope -Context $context
        }
    }

    # a "@break" or "@continue" goes no further than the innermost loop
    if ($isLoop -and ($null -ne $context.LoopSignal)) {
        $Loom.Break = ($context.LoopSignal -ieq 'Break')
        $context.LoopSignal = $null
    }

    return $builder.ToString()
}

<#
.SYNOPSIS
Leaves the loop around a custom control statement or action.

.DESCRIPTION
Leaves the innermost loop around the statement or action that's running, as "@break" and "break()" do. Nothing after it is
rendered in this pass, but text that's already been output is kept. Call it in the script block of Register-LoomStatement
or Register-LoomAction. Anything a statement returns is still output, but an action's result is ignored, along with the rest
of its expression.

Throws if it isn't inside a loop. For a statement, use AllowIn on Register-LoomStatement to check for that before the template
outputs anything.

.PARAMETER Loom
The $Loom hashtable of the running statement or action.

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'limit' -Type Inline -AllowIn Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    if ($Loom.Metadata.Index -ge $Loom.Arguments[0]) {
        Exit-LoomLoop -Loom $Loom
    }
}

'{{ @foreach int:range(10) }}{{ @acme.limit 3 }}{{ each:value }}{{ @end }}' | Invoke-Loom -Context $context
#>
function Exit-LoomLoop {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom
    )

    Set-LoomLoopSignal -Loom $Loom -Signal Break -Name 'Exit-LoomLoop'
}

<#
.SYNOPSIS
Moves the loop around a custom control statement or action on to its next pass.

.DESCRIPTION
Ends the current pass of the innermost loop around the statement or action that's running, as "@continue" and "continue()"
do. Nothing after it is rendered in this pass, but text that's already been output is kept. Call it in the script block of
Register-LoomStatement or Register-LoomAction. Anything a statement returns is still output, but an action's result is
ignored, along with the rest of its expression.

Throws if it isn't inside a loop. For a statement, use AllowIn on Register-LoomStatement to check for that before the template
outputs anything.

.PARAMETER Loom
The $Loom hashtable of the running statement or action.

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'skipempty' -Type Inline -AllowIn Loop -ScriptBlock {
    if ([string]::IsNullOrEmpty($Loom.Metadata.Value)) {
        Step-LoomLoop -Loom $Loom
    }
}

'{{ @foreach var:names }}{{ @acme.skipempty }}{{ each:value }} {{ @end }}' | Invoke-Loom -Context $context -Variables @{ names = @('Ann', '', 'Bob') }
#>
function Step-LoomLoop {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom
    )

    Set-LoomLoopSignal -Loom $Loom -Signal Continue -Name 'Step-LoomLoop'
}
