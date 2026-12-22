<#
.SYNOPSIS
Registers a custom collection in a Loom context.

.DESCRIPTION
Registers a collection, which holds your own namespaces. Templates write its name first, such as "acme.date:now", so
custom namespaces never conflict with the built-in ones: a name without a collection means the built-in "loom" one,
unless DefaultCollection is set on Invoke-Loom or New-LoomContext. Throws if the collection already exists.

A collection can extend another, such as "loom", to use that one's actions for anything it doesn't have itself. With
DefaultCollection, it can then replace some of the built-in actions, and keep the rest.

Add namespaces to it by piping the collection, from Get-LoomCollection, into Register-LoomNamespace.

.PARAMETER Context
The context to register the collection in. Can be piped in.

.PARAMETER Name
The name of the collection. It must start with a letter, and can only have letters, digits and "_". "loom" is built in, and can't
be used.

.PARAMETER Extends
The name of a collection to extend: "loom", or one that's already registered. An action that isn't in this collection
is looked for in the same namespace of that one. Access rules apply to the collection that holds the action.

.PARAMETER PassThru
When supplied, the context is returned.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'date'

.EXAMPLE
$context = New-LoomContext -DefaultCollection 'acme' | Register-LoomCollection -Name 'acme' -Extends 'loom' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'string'
$context | Get-LoomNamespace -Collection 'acme' -Name 'string' | Register-LoomAction -Name 'upper' -Type Filter -ScriptBlock {
    $Loom.Value.ToUpperInvariant()
}

'{{ var:name | string:upper }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
#>
function Register-LoomCollection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [string]
        $Extends,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Context -Type Context
    Assert-LoomCustomCollection -Name $Name
    Assert-LoomRegisteredName -Name $Name -Kind 'collection'

    # a context built by hand may not have any collections yet
    if ($null -eq $Context.Collections) {
        $Context.Collections = @{}
    }

    if ($Context.Collections.ContainsKey($Name)) {
        throw "Collection '$($Name)' already exists."
    }

    # throws if the one to extend doesn't exist
    if (![string]::IsNullOrEmpty($Extends)) {
        $Extends = (Find-LoomCollection -Context $Context -Name $Extends).Name
    }

    $Context.Collections[$Name] = New-LoomCollectionTable -Name $Name -Extends $Extends -Collections $Context.Collections

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Gets a custom collection from a Loom context.

.DESCRIPTION
Gets a collection added with Register-LoomCollection, to pipe into Register-LoomNamespace or
Unregister-LoomNamespace. It's the context's own collection rather than a copy, so changes to it apply to the context.
Throws if the collection doesn't exist, and for the built-in "loom" collection, which can't be changed.

.PARAMETER Context
The context to get the collection from. Can be piped in.

.PARAMETER Name
The name of the collection.

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'date' -PassThru |
    Register-LoomNamespace -Name 'text'
#>
function Get-LoomCollection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    Assert-LoomTable -Value $Context -Type Context
    Assert-LoomCustomCollection -Name $Name

    return (Find-LoomCollection -Context $Context -Name $Name)
}

<#
.SYNOPSIS
Removes a custom collection from a Loom context.

.DESCRIPTION
Removes a collection added with Register-LoomCollection, along with its namespaces and actions. Any access rules for
them are kept, and apply again if they're registered again. Throws if the collection doesn't exist, or is extended by
another collection or namespace, and for the built-in "loom" collection.

.PARAMETER Context
The context to remove the collection from. Can be piped in.

.PARAMETER Name
The name of the collection.

.PARAMETER PassThru
When supplied, the context is returned.

.EXAMPLE
$context | Unregister-LoomCollection -Name 'acme'
#>
function Unregister-LoomCollection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Context -Type Context
    Assert-LoomCustomCollection -Name $Name

    # throws if it doesn't exist
    $collection = Find-LoomCollection -Context $Context -Name $Name
    Assert-LoomNotExtended -Collections $Context.Collections -Collection $collection.Name
    $Context.Collections.Remove($Name)

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Registers a namespace in a custom collection.

.DESCRIPTION
Registers a namespace that actions can be added to with Register-LoomAction. Pipe in the collection, from
Get-LoomCollection. Templates call its actions as "collection.namespace:name", or "collection.alias:name" when an alias
is supplied. Throws if the collection already has a namespace or alias with either name.

A namespace can extend another, to use that one's actions for anything it doesn't have itself.

.PARAMETER Collection
The collection to register the namespace in, from Get-LoomCollection. Can be piped in.

.PARAMETER Name
The name of the namespace. It must start with a letter, and can only have letters, digits and "_".

.PARAMETER Alias
An optional short alias for the namespace, within the collection. It follows the same rules as the name.

.PARAMETER Extends
The namespace to extend, written as in a template: "string" for a built-in one, or "acme.text" for one in a custom
collection. It must already exist. An action that isn't in this namespace is looked for in that one, and then in the
collection that this namespace's collection extends, if any. Access rules apply to the namespace that holds the action.

.PARAMETER PassThru
When supplied, the collection is returned, so further namespaces can be chained.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'date' -Alias 'd' -PassThru |
    Register-LoomNamespace -Name 'text' -Extends 'string'
#>
function Register-LoomNamespace {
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
        [string]
        $Alias,

        [Parameter()]
        [string]
        $Extends,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Collection -Type Collection
    Assert-LoomCustomCollection -Name $Collection.Name
    Assert-LoomRegisteredName -Name $Name -Kind 'namespace'

    if (![string]::IsNullOrEmpty($Alias)) {
        Assert-LoomRegisteredName -Name $Alias -Kind 'alias'
    }

    # throws if the one to extend doesn't exist. there's no context here, but a collection holds the others
    if (![string]::IsNullOrEmpty($Extends)) {
        $Extends = (Find-LoomNamespace -Context @{ Collections = $Collection.Collections } -Namespace $Extends).FullName
    }

    $null = Add-LoomNamespace -Collection $Collection -Name $Name -Alias $Alias -Extends $Extends

    if ($PassThru) {
        return $Collection
    }
}

<#
.SYNOPSIS
Gets a custom namespace from a Loom context.

.DESCRIPTION
Gets a namespace added with Register-LoomNamespace, to pipe into Register-LoomAction or Unregister-LoomAction. It's the
context's own namespace rather than a copy, so changes to it apply to the context. Throws if the collection or
namespace doesn't exist, and for the built-in "loom" collection, which can't be changed.

.PARAMETER Context
The context to get the namespace from. Can be piped in.

.PARAMETER Collection
The name of the collection the namespace is in.

.PARAMETER Name
The name of the namespace, or its alias.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'date' |
    Register-LoomAction -Name 'year' -Type Property -ScriptBlock { (Get-Date).Year }
#>
function Get-LoomNamespace {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    Assert-LoomTable -Value $Context -Type Context
    Assert-LoomCustomCollection -Name $Collection

    return (Find-LoomNamespace -Context $Context -Namespace "$($Collection).$($Name)")
}

<#
.SYNOPSIS
Removes a namespace from a custom collection.

.DESCRIPTION
Removes a namespace added with Register-LoomNamespace, along with its actions and alias. Pipe in the collection, from
Get-LoomCollection. Any access rules for the namespace are kept, and apply again if it's registered again. Throws if
the namespace doesn't exist, or is extended by another.

.PARAMETER Collection
The collection to remove the namespace from, from Get-LoomCollection. Can be piped in.

.PARAMETER Name
The name of the namespace. An alias can't be used.

.PARAMETER PassThru
When supplied, the collection is returned, so further calls can be chained.

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Unregister-LoomNamespace -Name 'date'
#>
function Unregister-LoomNamespace {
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

    if (!$Collection.Namespaces.ContainsKey($Name)) {
        throw "Unknown namespace: '$($Collection.Name).$($Name)'"
    }

    $Name = $Collection.Namespaces[$Name].Name
    Assert-LoomNotExtended -Collections $Collection.Collections -Collection $Collection.Name -Namespace $Name
    $Collection.Namespaces.Remove($Name)

    # and any alias for it
    foreach ($alias in @($Collection.Aliases.Keys)) {
        if ($Collection.Aliases[$alias] -ieq $Name) {
            $Collection.Aliases.Remove($alias)
        }
    }

    if ($PassThru) {
        return $Collection
    }
}

<#
.SYNOPSIS
Registers an action in a custom namespace.

.DESCRIPTION
Registers an action that templates can call as "collection.namespace:name". Pipe in the namespace, from
Get-LoomNamespace. Registering an action that already exists throws an error; remove it with Unregister-LoomAction
first. An action is one of three types:

- Property: used only at the start of a pipeline, with no arguments. For example "var:name".
- Function: used anywhere and can take arguments. A piped value becomes its first argument, so
  "10 | string:random" is the same as "string:random(10)".
- Filter: used anywhere and can take arguments. It works on the piped value; when nothing is piped, its first
  argument becomes the value, so "string:upper(var:name)" is the same as "var:name | string:upper". The value's rules can be
  set with ValueType.

Actions take no arguments by default. Declare how many they take with MinArguments and MaxArguments, and the rules
for each one with ArgumentType. Loom checks the count, evaluates each argument, and checks its type before the action
runs, so the action doesn't need to. The rules for its output can be set with OutputType.

The ScriptBlock reads its input from a $Loom hashtable with Value, Arguments, Context, Namespace, Metadata and Action
("collection.namespace:name") keys, plus Name for wildcard actions, and Break and Continue for ones that loop, set by
Invoke-LoomArgument -Loop. Arguments holds the evaluated arguments, plus the default of
any that weren't supplied. A lazy argument isn't evaluated: evaluate it with Invoke-LoomArgument -Loom $Loom -Index 0.

.PARAMETER Namespace
The namespace to register the action in, from Get-LoomNamespace. Can be piped in.

.PARAMETER Name
The name of the action. It must start with a letter, and can only have letters, digits and "_". When omitted, the action is a wildcard that handles any name in the namespace, and the
requested name is available as $Loom.Name.

.PARAMETER Type
The type of action: Property, Function, or Filter.

.PARAMETER ValueType
The rules for a Filter action's value, created with New-LoomValueType: its types, whether it can be null, and its
default when there's no value (nothing piped, and no arguments). A value that breaks them throws an error before the
action runs. When omitted, the value can be anything, including null. Only valid for Filter actions.

.PARAMETER MinArguments
The fewest arguments the action takes, from 0 (the default). Fewer throws an error. For a Function, a piped value
counts as the first argument; for a Filter, the value isn't an argument.

.PARAMETER MaxArguments
The most arguments the action takes, from 0 (the default). More throws an error. Use [int]::MaxValue for no limit.

.PARAMETER ArgumentType
The rules for each argument, by position, created with New-LoomArgumentType: its types, whether it can be null, its
default, and whether it's evaluated lazily. The last entry also applies to any arguments after it. Arguments without
an entry can be any type, but not null. Only valid for Function and Filter actions.

.PARAMETER OutputType
The rules for what the action outputs, created with New-LoomOutputType: its types, and whether it can be null. Output that
breaks them throws an error, and is never converted. When omitted, the output can be anything, including null. Valid for
every type of action.

.PARAMETER ScriptBlock
The logic of the action. Its output is the action's result.

.PARAMETER PassThru
When supplied, the namespace is returned, so further actions can be chained.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'greet'

$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' |
    Register-LoomAction -Name 'hello' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock {
        "Hello, $($Loom.Value)!"
    }

'{{ var:name | acme.greet:hello }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' |
    Register-LoomAction -Name 'say' -Type Filter -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        New-LoomArgumentType -Type ([string]) -Default '!'
    ) -ScriptBlock {
        "$($Loom.Arguments[0]), $($Loom.Value)$($Loom.Arguments[1])"
    }

'{{ var:name | acme.greet:say("Hi") }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

.EXAMPLE
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'setting'
$context | Get-LoomNamespace -Collection 'acme' -Name 'setting' | Register-LoomAction -Type Property -ScriptBlock {
    @{ timeout = 30; retries = 3 }[$Loom.Name]
}

'{{ acme.setting:timeout }}' | Invoke-Loom -Context $context
#>
function Register-LoomAction {
    [CmdletBinding(DefaultParameterSetName = 'Partial')]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Namespace,

        [Parameter(Mandatory = $true, ParameterSetName = 'Full')]
        [string]
        $Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Property', 'Function', 'Filter')]
        [string]
        $Type,

        [Parameter()]
        [hashtable]
        $ValueType = $null,

        [Parameter()]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $MinArguments = 0,

        [Parameter()]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $MaxArguments = 0,

        [Parameter()]
        [ValidateNotNull()]
        [hashtable[]]
        $ArgumentType = @(),

        [Parameter()]
        [hashtable]
        $OutputType = $null,

        [Parameter(Mandatory = $true)]
        [scriptblock]
        $ScriptBlock,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Namespace -Type Namespace
    Assert-LoomCustomCollection -Name $Namespace.Collection

    # without a name, the action handles any name in the namespace
    if ($PSBoundParameters.ContainsKey('Name')) {
        Assert-LoomRegisteredName -Name $Name -Kind 'action'
    }

    $params = @{
        Namespace    = $Namespace
        Name         = $Name
        Type         = $Type
        ValueType    = $ValueType
        MinArguments = $MinArguments
        MaxArguments = $MaxArguments
        ArgumentType = $ArgumentType
        OutputType   = $OutputType
        ScriptBlock  = $ScriptBlock
    }

    Add-LoomAction @params

    if ($PassThru) {
        return $Namespace
    }
}

<#
.SYNOPSIS
Removes an action from a custom namespace.

.DESCRIPTION
Removes an action added with Register-LoomAction. Pipe in the namespace, from Get-LoomNamespace. Any access rules for
the action are kept, and apply again if it's registered again. Throws if the action doesn't exist.

.PARAMETER Namespace
The namespace to remove the action from, from Get-LoomNamespace. Can be piped in.

.PARAMETER Name
The name of the action. When omitted, the action registered without a name is removed.

.PARAMETER PassThru
When supplied, the namespace is returned, so further calls can be chained.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'date' | Unregister-LoomAction -Name 'year'
#>
function Unregister-LoomAction {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Namespace,

        [Parameter()]
        [string]
        $Name,

        [switch]
        $PassThru
    )

    Assert-LoomTable -Value $Namespace -Type Namespace
    Assert-LoomCustomCollection -Name $Namespace.Collection

    if ([string]::IsNullOrEmpty($Name)) {
        $Name = '*'
    }

    if (!$Namespace.Actions.ContainsKey($Name)) {
        throw "Unknown action: '$($Namespace.FullName):$($Name)'"
    }

    $Namespace.Actions.Remove($Name)

    if ($PassThru) {
        return $Namespace
    }
}
