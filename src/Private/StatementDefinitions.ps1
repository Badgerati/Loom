# Control statement definitions: adding them to a collection, finding what a template's "@name" means, and running them.
# Splitting a template into statements, building the tree, and rendering it are in src/Private/Statements.ps1.
#
# - Built-in and custom statements are the same: both are added with Add-LoomStatement, and have a script block that uses
#   the public functions. A built-in must not need anything that a custom one can't do. The built-ins are in
#   src/Private/Statements/.
# - Templates write "@acme.retry". Without a collection, "@name" means Defaults.Collection, and a collection that's
#   missing one uses the collection it extends, as with actions (src/Private/Collections.ps1).
# - A definition, in its collection's Statements, is @{ Role; Type; AllowIn; Name; Collection; FullName; Value;
#   ArgumentType; Branches; End; EndStatement; ScriptBlock }. FullName is "acme.retry", but only "if" for a built-in. Value
#   is what follows the keyword: None, Argument, or NamedArgument ("name in value"). Branches and EndStatement are from
#   New-LoomStatementPart, plus each branch's Order.
# - A block's own branches and end are matched first, and never have a collection, so a new statement can't change what
#   they mean. Branches must be in the order they were registered. One with an argument can be repeated.
# - A script block renders the sections it wants with Invoke-LoomBody. $Loom.Node is the tree node, and $Loom.LastScope
#   and $Loom.LastMetadata are from the last section rendered: the end's argument is evaluated with those, so it can
#   read the variables of that pass. The arguments of branches and the end are only evaluated when the script asks,
#   with Invoke-LoomArgument.
# - Type is Block, Loop or Inline. Role is Block for the first two, and Inline for one with no section, which has no
#   Branches, End or EndStatement. AllowIn is checked when the tree is built.
# - @break and @continue: Exit-LoomLoop and Step-LoomLoop set $context.LoopSignal, rather than throwing, as an error would
#   lose the text of the pass, and could be caught by a statement's script. While it's set, Invoke-LoomTemplateNode stops
#   after the current statement, and Invoke-LoomBody renders nothing, so each block around it finishes as normal. The
#   innermost Loop's Invoke-LoomBody clears it, and sets $Loom.Break for Break. InLoop in the metadata is how the two
#   functions know they're in a loop; included templates start with new metadata, so they can't affect one outside.
# - "break()" and "continue()" set the same signal, part-way through an expression. While it's set, Invoke-LoomAst runs
#   nothing more and returns null, and an action or statement whose arguments set it isn't run. An action that's already
#   running, and evaluating a lazy argument, is ended by an error from Invoke-LoomArgument (New-LoomLoopStop), which
#   Invoke-LoomResolverAction catches. If the action catches it first, the signal is still set. A statement isn't ended
#   that way, as the text it has output would be lost: it gets null, and $Loom.Break. Actions that loop, such as
#   "foreach", use Invoke-LoomArgument -Loop, which clears the signal and sets $Loom.Break or $Loom.Continue.
# - Loop budget: Invoke-LoomBody counts a call towards Defaults.MaxIterations if it's a loop pass (it has a value, index,
#   variables or new scope), or the statement has already rendered a section ($Loom.Rendered). So a section rendered
#   once, such as @if's, is free, but nothing can loop without being counted.
# - Access rules (Test-LoomStatementAccess) are checked when the statement runs, against the collection that holds it.

function Assert-LoomStatementArgumentType {
    param(
        [Parameter()]
        [hashtable]
        $ArgumentType
    )

    if (($null -ne $ArgumentType) -and !(Test-LoomArgumentTypeEntry -ArgumentType $ArgumentType)) {
        throw 'ArgumentType was not created with New-LoomArgumentType.'
    }
}

function New-LoomStatementPart {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only creates a hashtable')]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateSet('Branch', 'End')]
        [string]
        $Role,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [hashtable]
        $ArgumentType
    )

    return @{
        IsLoomStatementPart = $true
        Role                = $Role
        Name                = $Name
        Value               = $(if ($null -eq $ArgumentType) { 'None' } else { 'Argument' })
        ArgumentType        = $ArgumentType
    }
}

function Add-LoomStatement {
    param(
        # the collection's table
        [Parameter(Mandatory = $true)]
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

        [Parameter()]
        [hashtable[]]
        $Branch,

        [Parameter()]
        [hashtable]
        $End,

        # the argument is written as "name in value"
        [switch]
        $NamedArgument,

        [Parameter(Mandatory = $true)]
        [scriptblock]
        $ScriptBlock
    )

    $fullName = $Name
    if ($Collection.Name -ine 'loom') {
        $fullName = "$($Collection.Name).$($Name)"
    }

    if ($Collection.Statements.Contains($Name)) {
        throw "Statement '@$($fullName)' already exists."
    }

    $value = 'None'
    if ($null -ne $ArgumentType) {
        $value = 'Argument'
    }

    if ($NamedArgument) {
        if ($null -eq $ArgumentType) {
            throw "NamedArgument needs an ArgumentType, for the value after 'in'."
        }

        if ($ArgumentType.HasDefault) {
            throw "A named argument can't have a default, as it always has to be supplied."
        }

        $value = 'NamedArgument'
    }

    $inline = ($Type -ieq 'Inline')
    if ($inline) {
        if (($null -ne $End) -or (@($Branch | Where-Object { $null -ne $_ }).Count -gt 0)) {
            throw "An Inline statement has no section, so it can't have a Branch or End."
        }
    }
    elseif ($null -eq $End) {
        $End = New-LoomStatementPart -Role 'End' -Name 'end'
    }
    elseif (!$End.IsLoomStatementPart -or ($End.Role -ine 'End')) {
        throw 'End was not created with New-LoomStatementEnd.'
    }

    # copies of the branches, as each one's order is only for this statement
    $branches = [System.Collections.Generic.List[hashtable]]::new()

    foreach ($entry in $Branch) {
        if (($null -eq $entry) -or !$entry.IsLoomStatementPart -or ($entry.Role -ine 'Branch')) {
            throw "Branch entry $($branches.Count + 1) was not created with New-LoomStatementBranch."
        }

        if ($entry.Name -ieq $End.Name) {
            throw "Branch '$($entry.Name)' of statement '@$($fullName)' has the same name as its end."
        }

        if (@($branches | ForEach-Object { $_.Name }) -contains $entry.Name) {
            throw "Statement '@$($fullName)' has more than one branch named '$($entry.Name)'."
        }

        $copy = $entry.Clone()
        $copy.Order = $branches.Count
        $branches.Add($copy)
    }

    $Collection.Statements[$Name] = @{
        Role         = $(if ($inline) { 'Inline' } else { 'Block' })
        Type         = $Type
        AllowIn      = $AllowIn
        Name         = $Name
        Collection   = $Collection.Name
        FullName     = $fullName
        Value        = $value
        ArgumentType = $ArgumentType
        Branches     = $branches.ToArray()
        End          = $(if (!$inline) { $End.Name })
        EndStatement = $End
        ScriptBlock  = $ScriptBlock
    }
}

function Find-LoomStatement {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the block's name as a template writes it: "retry", or "acme.retry"
        [Parameter()]
        [string]
        $Name
    )

    # returns the definition of a statement that starts a block, or $null. a context built by hand may not have a default
    # collection
    $collectionName = $Context.Defaults.Collection
    if ([string]::IsNullOrEmpty($collectionName)) {
        $collectionName = 'loom'
    }

    $index = $Name.IndexOf('.')
    if ($index -ge 0) {
        $collectionName = $Name.Substring(0, $index)
        $Name = $Name.Substring($index + 1)
    }

    # the collection, then each one it extends
    while (![string]::IsNullOrEmpty($collectionName)) {
        $collection = Find-LoomCollection -Context $Context -Name $collectionName
        if ($collection.Statements.Contains($Name)) {
            return $collection.Statements[$Name]
        }

        $collectionName = $collection.Extends
    }

    return $null
}

function Get-LoomStatementCollection {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # every collection, for error messages - the built-in one first
    Get-LoomBuiltinCollection
    if ($null -ne $Context.Collections) {
        $Context.Collections.Values | Sort-Object -Property { $_.Name }
    }
}

function Assert-LoomStatementPart {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # a keyword that isn't part of the innermost block, and doesn't start one
        [Parameter()]
        [string]
        $Name,

        # the innermost open block, if any
        [Parameter()]
        [hashtable]
        $Frame,

        [Parameter(Mandatory = $true)]
        [int]
        $Line
    )

    # throws if it's the end or a branch of another statement, saying where it belongs
    $ends = [System.Collections.Generic.List[string]]::new()
    $branches = [System.Collections.Generic.List[string]]::new()

    foreach ($collection in (Get-LoomStatementCollection -Context $Context)) {
        foreach ($definition in $collection.Statements.Values) {
            if ($definition.End -ieq $Name) {
                $ends.Add("'@$($definition.FullName)'")
            }

            foreach ($branch in $definition.Branches) {
                if ($branch.Name -ieq $Name) {
                    $branches.Add("'@$($definition.FullName)'")
                }
            }
        }
    }

    if ($ends.Count -gt 0) {
        if ($null -ne $Frame) {
            throw "The '@$($Frame.Definition.FullName)' block on line $($Frame.Line) must end with '@$($Frame.Definition.End)', not '@$($Name)' (line $($Line))."
        }

        if ($Name -ieq 'end') {
            throw "The '@$($Name)' statement on line $($Line) has no block to end."
        }

        throw "The '@$($Name)' statement on line $($Line) has no $($ends -join ' or ') block to end."
    }

    if ($branches.Count -gt 0) {
        throw "The '@$($Name)' statement on line $($Line) isn't inside an $($branches -join ' or ') block."
    }
}

function Get-LoomUnknownStatementMessage {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the name as the template writes it, without the "@"
        [Parameter()]
        [string]
        $Name,

        # the statement's text, for what was written when it isn't a name
        [Parameter(Mandatory = $true)]
        [string]
        $Statement,

        [Parameter(Mandatory = $true)]
        [int]
        $Line
    )

    $word = ($Statement -split '\s', 2)[0]
    $message = "Unknown statement '$($word)' on line $($Line)."

    if ($Name.Contains('.')) {
        return $message
    }

    # it may be in a collection that has to be named
    if ("@$($Name)" -ieq $word) {
        $matching = @(foreach ($collection in (Get-LoomStatementCollection -Context $Context)) {
                if ($collection.Statements.Contains($Name)) {
                    "'@$($collection.Name).$($Name)'"
                }
            })

        if ($matching.Count -gt 0) {
            return "$($message) Did you mean $(($matching | Sort-Object) -join ' or ')?"
        }
    }

    # the built-in ones, each with its branches and end
    $names = @(foreach ($definition in (Get-LoomBuiltinCollection).Statements.Values) {
            "@$($definition.Name)"
            foreach ($part in $definition.Branches) {
                "@$($part.Name)"
            }

            if (($null -ne $definition.End) -and ($definition.End -ine 'end')) {
                "@$($definition.End)"
            }
        }) + '@end'

    return "$($message) Statements are $($names[0..($names.Length - 2)] -join ', ') and $($names[-1])."
}

function Get-LoomStatementArgument {
    param(
        # $null when the template didn't supply the argument
        [Parameter()]
        [object]
        $Ast,

        [Parameter()]
        [hashtable]
        $ArgumentType,

        # what the argument is, for error messages
        [Parameter(Mandatory = $true)]
        [string]
        $Description,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata
    )

    # the template has already been checked, so one that wasn't supplied has a default, or there's no argument at all
    if ($null -eq $Ast) {
        if ($null -eq $ArgumentType) {
            return $null
        }

        return , $ArgumentType.Default
    }

    $value = Invoke-LoomAst -Ast $Ast -Context $Context -Metadata $Metadata

    # it left the loop around the statement, such as with "break()", so it has no value to check
    if ($null -ne $Context.LoopSignal) {
        return $null
    }

    Assert-LoomArgumentValue -ArgumentType $ArgumentType -Value $value -Description $Description
    return , $value
}

function Assert-LoomStatementRunning {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        # what was used, for the error
        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    # an action's $Loom has no node
    if ($null -eq $Loom.Node) {
        throw "$($Name) can only be used in a statement, registered with Register-LoomStatement."
    }
}

function Set-LoomLoopSignal {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only changes a hashtable')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Break', 'Continue')]
        [string]
        $Signal,

        # the public function that was used, for errors
        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    if (!$Loom.Metadata.InLoop) {
        if ($null -eq $Loom.Node) {
            throw "The '$($Loom.Action)' action can only be used inside a loop."
        }

        throw "$($Name) can only be used inside a loop, but the '$($Loom.Statement)' statement on line $($Loom.Node.Line) isn't in one."
    }

    $Loom.Context.LoopSignal = $Signal
}

function New-LoomLoopStop {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only creates an error record')]
    param()

    # ends the running action, when one of its lazy arguments has left the loop. an action's own "catch" may see it
    $exception = [System.OperationCanceledException]::new('The template has left the loop, or moved on to its next pass.')
    return [System.Management.Automation.ErrorRecord]::new($exception, 'LoomLoopStop', [System.Management.Automation.ErrorCategory]::OperationStopped, $null)
}

function Test-LoomLoopStop {
    param(
        [Parameter()]
        [System.Exception]
        $Exception
    )

    return (($Exception -is [System.Management.Automation.RuntimeException]) -and ($Exception.ErrorRecord.FullyQualifiedErrorId -ieq 'LoomLoopStop'))
}

function Find-LoomStatementBranch {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Loom,

        # an entry of $Loom.Branches, or a branch's name for the first one
        [Parameter(Mandatory = $true)]
        [object]
        $Branch
    )

    # returns the tree's branch, or $null if the template doesn't have it
    if ($Branch -is [hashtable]) {
        if (($Branch.Index -isnot [int]) -or ($Branch.Index -lt 0) -or ($Branch.Index -ge $Loom.Node.Branches.Count)) {
            throw "Branch must be an entry of `$Loom.Branches, or a branch's name."
        }

        return $Loom.Node.Branches[$Branch.Index]
    }

    $name = ([string]$Branch).TrimStart('@')
    foreach ($entry in $Loom.Node.Branches) {
        if ($entry.Definition.Name -ieq $name) {
            return $entry
        }
    }

    # not having it is fine, but a name that's never valid is a mistake
    if (@($Loom.Node.Definition.Branches | ForEach-Object { $_.Name }) -notcontains $name) {
        throw "The '$($Loom.Statement)' statement has no '@$($name)' branch."
    }

    return $null
}

function Invoke-LoomStatement {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Node,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [hashtable]
        $Metadata,

        [Parameter(Mandatory = $true)]
        [System.Text.StringBuilder]
        $Builder
    )

    $definition = $Node.Definition
    $name = "@$($definition.FullName)"

    # check access before the argument is evaluated
    if (!(Test-LoomStatementAccess -Context $Context -Collection $definition.Collection)) {
        throw "Access to '$($name)' is not allowed."
    }

    if ($null -eq $Metadata) {
        $Metadata = @{}
    }

    # the statement's argument - a lazy one is left for Invoke-LoomArgument
    $arguments = @()
    $argumentType = $definition.ArgumentType
    if ($null -ne $argumentType) {
        if ($argumentType.Lazy) {
            $ast = $Node.Ast
            if ($null -eq $ast) {
                $ast = @(New-LoomResolverLiteral -Value $argumentType.Default)
            }

            $arguments = @(@{ Ast = $ast })
        }
        else {
            $value = Get-LoomStatementArgument -Ast $Node.Ast -ArgumentType $argumentType -Description "The '$($name)' argument on line $($Node.Line)" -Context $Context -Metadata $Metadata
            if ($null -ne $Context.LoopSignal) {
                return
            }

            $arguments = [object[]]::new(1)
            $arguments[0] = $value
        }
    }

    # the branches the template has, in order
    $branches = @(for ($i = 0; $i -lt $Node.Branches.Count; $i++) {
            @{ Name = $Node.Branches[$i].Definition.Name; Index = $i }
        })

    $Loom = @{
        Arguments     = $arguments
        ArgumentName  = $Node.Variable
        ArgumentTypes = @($argumentType)
        Branches      = $branches
        Context       = $Context
        Collection    = $definition.Collection
        Statement     = $name
        Metadata      = $Metadata
        Node          = $Node
        Rendered      = $false
        Break         = $false
        LastScope     = $null
        LastMetadata  = $null
    }

    # run it as actions are (Invoke-LoomResolverAction)
    $variables = [System.Collections.Generic.List[psvariable]]::new()
    $variables.Add([psvariable]::new('Loom', $Loom))

    try {
        $results = $definition.ScriptBlock.InvokeWithContext($null, $variables)
    }
    catch [System.Management.Automation.MethodInvocationException] {
        # the statement's own error, rather than the "Exception calling InvokeWithContext" wrapper
        throw $_.Exception.InnerException
    }

    # everything it returned is output, with nothing between
    foreach ($result in $results) {
        $null = $Builder.Append((ConvertTo-LoomString -Value $result))
    }
}
