# Collections, and the namespaces and actions in them.
#
# - A name's full form is "collection.namespace:action". Without a collection it means Defaults.Collection, which is the
#   built-in "loom" one (src/Private/Builtin.ps1) unless it's changed. Other collections are never searched, so a new
#   built-in can't change what an existing template runs. An unknown namespace's error only suggests them.
# - $context.Collections holds the custom collections. Each is @{ LoomType; Name; Extends; Namespaces; Aliases;
#   Statements; Collections }, where Collections is $context.Collections itself, as namespaces are registered without a context. Each
#   namespace in it is @{ LoomType; Name; Collection; FullName; Extends; Actions }. Get-LoomCollection and Get-LoomNamespace
#   return these live, and the Register- functions take them from the pipeline. LoomType is how Assert-LoomTable tells
#   them apart, as they and contexts are all hashtables.
# - FullName is "acme.date", but only "string" for a built-in. Access rules, errors, and checks such as "is this var?"
#   all use it, so never compare what the template wrote.
# - Extends is the name of a collection, or the full name of a namespace, that fills in what's missing. An action is
#   looked for in the namespace itself (by name, then its wildcard), then in what the namespace extends, then in the same
#   namespace of what its collection extends. Find-LoomAction does this, and returns the action along with the namespace
#   that holds it, which is the one that access rules, errors and $Loom use. So anything that runs or recognises an
#   action must use Find-LoomAction; Find-LoomNamespace only finds a namespace's own table, for the public functions.
# - Aliases belong to their collection. A namespace and an alias in one collection can't share a name.
# - The public functions check names and that a collection isn't built in; Add-LoomNamespace and Add-LoomAction are
#   shared with the built-ins.

function New-LoomCollectionTable {
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Only creates a hashtable')]
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [string]
        $Extends,

        # the context's collections, which this one is added to
        [Parameter()]
        [hashtable]
        $Collections = @{}
    )

    return @{
        LoomType    = 'Collection'
        Name        = $Name
        Extends     = $Extends
        Namespaces  = @{}
        Aliases     = @{}
        Statements  = [ordered]@{}
        Collections = $Collections
    }
}

function Assert-LoomTable {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Value,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Context', 'Collection', 'Namespace')]
        [string]
        $Type
    )

    # a context may be built by hand, so it's anything without a type
    $actual = $Value.LoomType
    if ([string]::IsNullOrEmpty($actual)) {
        $actual = 'Context'
    }

    if ($actual -ine $Type) {
        $source = "$(if ($Type -ieq 'Context') { 'New' } else { 'Get' })-Loom$($Type)"
        throw "Expected a $($Type.ToLowerInvariant()) from $($source), but got a $($actual.ToLowerInvariant())."
    }
}

function Assert-LoomRegisteredName {
    param(
        [Parameter()]
        [string]
        $Name,

        # what's being named, for the error - such as "namespace"
        [Parameter(Mandatory = $true)]
        [string]
        $Kind
    )

    # only names that a template can write
    if ($Name -notmatch '^\p{L}\w*\z') {
        throw "Invalid $($Kind) name: '$($Name)'. Names must start with a letter, and can only have letters, digits and '_'."
    }
}

function Assert-LoomCustomCollection {
    param(
        [Parameter()]
        [string]
        $Name
    )

    if ($Name -ieq 'loom') {
        throw "The 'loom' collection is built in, so it can't be changed. Register your own with Register-LoomCollection instead."
    }
}

function Find-LoomCollection {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    # the built-in one is never looked for in the context, so a context edited by hand can't replace it
    if ($Name -ieq 'loom') {
        return Get-LoomBuiltinCollection
    }

    if (($null -ne $Context.Collections) -and $Context.Collections.ContainsKey($Name)) {
        return $Context.Collections[$Name]
    }

    throw "Unknown collection: '$($Name)'"
}

function Find-LoomNamespace {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the namespace or its alias - "string" for a built-in one, or "acme.date"
        [Parameter(Mandatory = $true)]
        [string]
        $Namespace
    )

    $name = $Namespace
    $index = $Namespace.IndexOf('.')

    if ($index -ge 0) {
        $collection = Find-LoomCollection -Context $Context -Name $Namespace.Substring(0, $index)
        $name = $Namespace.Substring($index + 1)
    }
    else {
        $collection = Get-LoomBuiltinCollection
    }

    if ($collection.Namespaces.ContainsKey($name)) {
        return $collection.Namespaces[$name]
    }

    if ($collection.Aliases.ContainsKey($name)) {
        return $collection.Namespaces[$collection.Aliases[$name]]
    }

    # a template can't write this, so it's a name given to a function
    if ($name.Contains('.')) {
        throw "Unknown namespace: '$($name)'. Use the Collection parameter for a namespace's collection."
    }

    throw (Get-LoomUnknownNamespaceMessage -Context $Context -Collection $collection -Name $name)
}

function Join-LoomSuggestion {
    param(
        # each one already in quotes
        [Parameter(Mandatory = $true)]
        [string[]]
        $Name
    )

    # "'a'", "'a' or 'b'", or "'a', 'b' or 'c'"
    $sorted = @($Name | Sort-Object)
    if ($sorted.Count -eq 1) {
        return $sorted[0]
    }

    return "$($sorted[0..($sorted.Count - 2)] -join ', ') or $($sorted[-1])"
}

function Get-LoomUnknownActionMessage {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the table of the namespace it was looked for in
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    $message = "Unknown action: '$($Namespace.FullName):$($Name)'"

    # another namespace may have it, such as "string" for "upper" - in the same collection, or any it extends
    $matching = [System.Collections.Generic.List[string]]::new()
    $visited = @()
    $collectionName = $Namespace.Collection

    while (![string]::IsNullOrEmpty($collectionName) -and ($visited -notcontains $collectionName)) {
        $visited += $collectionName
        $collection = Find-LoomCollection -Context $Context -Name $collectionName

        foreach ($other in $collection.Namespaces.Values) {
            if ($other.Actions.ContainsKey($Name)) {
                $matching.Add("'$($other.FullName):$($Name)'")
            }
        }

        $collectionName = $collection.Extends
    }

    if ($matching.Count -gt 0) {
        $message += ". Did you mean $(Join-LoomSuggestion -Name $matching)?"
    }

    return $message
}

function Get-LoomUnknownNamespaceMessage {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the collection it was looked for in
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        # suggest other collections, as the name was written without one
        [switch]
        $Suggest
    )

    $message = "Unknown namespace: '$($Collection.Name).$($Name)'"
    if ($Collection.Name -ieq 'loom') {
        $message = "Unknown namespace: '$($Name)'"
        $Suggest = $true
    }

    if (!$Suggest) {
        return $message
    }

    $matching = @(foreach ($other in (@((Get-LoomBuiltinCollection)) + @($Context.Collections.Values))) {
            if (($null -ne $other) -and ($other.Name -ine $Collection.Name) -and ($other.Namespaces.ContainsKey($Name) -or $other.Aliases.ContainsKey($Name))) {
                "'$($other.Name).$($Name)'"
            }
        })

    if ($matching.Count -gt 0) {
        $message += ". Did you mean $(Join-LoomSuggestion -Name $matching)?"
    }

    return $message
}

function Find-LoomAction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        # the namespace as a template writes it: "date", "acme.date", an alias, or empty for the default one
        [Parameter()]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name
    )

    if ([string]::IsNullOrEmpty($Namespace)) {
        $Namespace = $Context.Defaults.Namespace
    }

    # a context built by hand may not have a default collection
    $namespaceName = $Namespace
    $collectionName = $Context.Defaults.Collection
    if ([string]::IsNullOrEmpty($collectionName)) {
        $collectionName = 'loom'
    }

    $index = $Namespace.IndexOf('.')
    if ($index -ge 0) {
        $collectionName = $Namespace.Substring(0, $index)
        $namespaceName = $Namespace.Substring($index + 1)
    }

    $collection = Find-LoomCollection -Context $Context -Name $collectionName

    # the collection's own namespace usually has it
    $entry = $collection.Namespaces[$namespaceName]
    if (($null -eq $entry) -and $collection.Aliases.ContainsKey($namespaceName)) {
        $entry = $collection.Namespaces[$collection.Aliases[$namespaceName]]
    }

    if ($null -ne $entry) {
        $action = $entry.Actions[$Name]
        if ($null -ne $action) {
            return @{ Namespace = $entry; Action = $action; Wildcard = $false }
        }

        $action = $entry.Actions['*']
        if ($null -ne $action) {
            return @{ Namespace = $entry; Action = $action; Wildcard = $true }
        }

        $namespaceName = $entry.Name
    }
    else {
        # an alias may come from an extended collection - but its namespace is then looked for in this one first, so
        # an alias can't skip an action that this collection replaces
        $current = $collection
        while (![string]::IsNullOrEmpty($current.Extends)) {
            $current = Find-LoomCollection -Context $Context -Name $current.Extends
            if ($current.Namespaces.ContainsKey($namespaceName)) {
                break
            }

            if ($current.Aliases.ContainsKey($namespaceName)) {
                $namespaceName = $current.Aliases[$namespaceName]
                break
            }
        }
    }

    # otherwise, look in what the namespace and collection extend
    $visited = [System.Collections.Generic.List[hashtable]]::new()
    $found = Find-LoomExtendedAction -Context $Context -Collection $collection -Namespace $namespaceName -Name $Name -Visited $visited
    if ($null -ne $found) {
        return $found
    }

    if ($visited.Count -eq 0) {
        throw (Get-LoomUnknownNamespaceMessage -Context $Context -Collection $collection -Name $namespaceName -Suggest:($index -lt 0))
    }

    # the namespace exists, but not the action
    return @{ Namespace = $visited[0]; Action = $null; Wildcard = $false }
}

function Find-LoomExtendedAction {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection,

        # the namespace's own name, not an alias
        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        # the namespaces already looked in, so ones that extend each other don't go round forever
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [System.Collections.Generic.List[hashtable]]
        $Visited
    )

    $entry = $Collection.Namespaces[$Namespace]
    if ($null -ne $entry) {
        foreach ($other in $Visited) {
            if ([object]::ReferenceEquals($other, $entry)) {
                return $null
            }
        }

        $Visited.Add($entry)

        # the namespace's own actions
        foreach ($key in @($Name, '*')) {
            if ($entry.Actions.ContainsKey($key)) {
                return @{ Namespace = $entry; Action = $entry.Actions[$key]; Wildcard = ($key -ine $Name) }
            }
        }

        # then the namespace it extends, including anything that one extends
        if (![string]::IsNullOrEmpty($entry.Extends)) {
            $target = Find-LoomNamespace -Context $Context -Namespace $entry.Extends
            $targetCollection = Find-LoomCollection -Context $Context -Name $target.Collection
            $found = Find-LoomExtendedAction -Context $Context -Collection $targetCollection -Namespace $target.Name -Name $Name -Visited $Visited
            if ($null -ne $found) {
                return $found
            }
        }
    }

    # then the same namespace in the collection this one extends
    if (![string]::IsNullOrEmpty($Collection.Extends)) {
        $extended = Find-LoomCollection -Context $Context -Name $Collection.Extends
        return (Find-LoomExtendedAction -Context $Context -Collection $extended -Namespace $Namespace -Name $Name -Visited $Visited)
    }

    return $null
}

function Assert-LoomNotExtended {
    param(
        # the context's collections
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collections,

        # the collection being removed, or that the namespace being removed is in
        [Parameter(Mandatory = $true)]
        [string]
        $Collection,

        [Parameter()]
        [string]
        $Namespace
    )

    $users = @(foreach ($other in $Collections.Values) {
            if ([string]::IsNullOrEmpty($Namespace)) {
                # anything in the collection is removed along with it
                if ($other.Name -ieq $Collection) {
                    continue
                }

                if ($other.Extends -ieq $Collection) {
                    "'$($other.Name)'"
                }
            }

            foreach ($entry in $other.Namespaces.Values) {
                if ([string]::IsNullOrEmpty($entry.Extends)) {
                    continue
                }

                $parts = $entry.Extends -split '\.', 2
                if (($parts[0] -ieq $Collection) -and ([string]::IsNullOrEmpty($Namespace) -or ($parts[1] -ieq $Namespace))) {
                    "'$($entry.FullName)'"
                }
            }
        })

    if ($users.Count -eq 0) {
        return
    }

    $description = "Collection '$($Collection)'"
    if (![string]::IsNullOrEmpty($Namespace)) {
        $description = "Namespace '$($Collection).$($Namespace)'"
    }

    throw "$($description) can't be removed, because it's extended by $(($users | Sort-Object) -join ', ')."
}

function Add-LoomNamespace {
    param(
        # the collection's table
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection,

        [Parameter(Mandatory = $true)]
        [string]
        $Name,

        [Parameter()]
        [string]
        $Alias,

        # the full name of a namespace
        [Parameter()]
        [string]
        $Extends
    )

    $fullName = $Name
    $prefix = ''
    if ($Collection.Name -ine 'loom') {
        $prefix = "$($Collection.Name)."
        $fullName = "$($prefix)$($Name)"
    }

    # check both names before changing anything, so a failure leaves the collection untouched
    if ($Collection.Namespaces.ContainsKey($Name)) {
        throw "Namespace '$($fullName)' already exists."
    }

    if ($Collection.Aliases.ContainsKey($Name)) {
        throw "Namespace '$($fullName)' already exists, as an alias of '$($prefix)$($Collection.Aliases[$Name])'."
    }

    $hasAlias = ![string]::IsNullOrEmpty($Alias)
    if ($hasAlias) {
        if ($Collection.Aliases.ContainsKey($Alias)) {
            throw "Alias '$($prefix)$($Alias)' already exists."
        }

        if ($Collection.Namespaces.ContainsKey($Alias) -or ($Alias -ieq $Name)) {
            throw "Alias '$($prefix)$($Alias)' already exists, as a namespace."
        }
    }

    $namespace = @{
        LoomType   = 'Namespace'
        Name       = $Name
        Collection = $Collection.Name
        FullName   = $fullName
        Extends    = $Extends
        Actions    = @{}
    }

    $Collection.Namespaces[$Name] = $namespace

    if ($hasAlias) {
        $Collection.Aliases[$Alias] = $Name
    }

    return $namespace
}

function Add-LoomAction {
    param(
        # the namespace's table
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Namespace,

        # a wildcard, when empty
        [Parameter()]
        [string]
        $Name,

        [Parameter(Mandatory = $true)]
        [string]
        $Type,

        [Parameter()]
        [hashtable]
        $ValueType = $null,

        [Parameter()]
        [int]
        $MinArguments = 0,

        [Parameter()]
        [int]
        $MaxArguments = 0,

        [Parameter()]
        [hashtable[]]
        $ArgumentType = @(),

        [Parameter()]
        [hashtable]
        $OutputType = $null,

        [Parameter(Mandatory = $true)]
        [scriptblock]
        $ScriptBlock
    )

    # value type is only for filters
    if (($Type -ine 'Filter') -and ($null -ne $ValueType)) {
        throw 'ValueType can only be specified for Filter type actions.'
    }

    if ($null -ne $ValueType) {
        Assert-LoomTypeRuleKind -Rule $ValueType -Kind Value -Name 'ValueType'
    }

    if ($null -ne $OutputType) {
        Assert-LoomTypeRuleKind -Rule $OutputType -Kind Output -Name 'OutputType'
    }

    # arguments are only for functions and filters
    if (($Type -eq 'Property') -and (($MinArguments -gt 0) -or ($MaxArguments -gt 0) -or ($ArgumentType.Length -gt 0))) {
        throw 'Property type actions cannot take arguments, so MinArguments, MaxArguments and ArgumentType cannot be specified.'
    }

    if ($MinArguments -gt $MaxArguments) {
        throw "MinArguments ($($MinArguments)) cannot be more than MaxArguments ($($MaxArguments))."
    }

    if ($ArgumentType.Length -gt $MaxArguments) {
        throw "There are more ArgumentType entries ($($ArgumentType.Length)) than MaxArguments ($($MaxArguments))."
    }

    # each entry must come from New-LoomArgumentType, and arguments with a default must come last
    $firstDefault = -1
    for ($i = 0; $i -lt $ArgumentType.Length; $i++) {
        Assert-LoomTypeRuleKind -Rule $ArgumentType[$i] -Kind Argument -Name "ArgumentType entry $($i + 1)"

        if ($ArgumentType[$i].HasDefault) {
            if ($firstDefault -lt 0) {
                $firstDefault = $i
            }
        }
        elseif ($firstDefault -ge 0) {
            throw "ArgumentType entry $($i + 1) has no default, but comes after entry $($firstDefault + 1), which has one. Arguments with a default must come last."
        }
    }

    # a default is only used when its argument isn't supplied, which MinArguments can rule out
    if (($firstDefault -ge 0) -and ($MinArguments -gt $firstDefault)) {
        throw "MinArguments ($($MinArguments)) means argument $($firstDefault + 1) is always supplied, so its default would never be used."
    }

    # add action to the namespace
    if ([string]::IsNullOrEmpty($Name)) {
        $Name = '*'
    }

    if ($Namespace.Actions.ContainsKey($Name)) {
        throw "Action '$($Namespace.FullName):$($Name)' already exists."
    }

    $Namespace.Actions[$Name] = @{
        ScriptBlock  = $ScriptBlock
        Type         = $Type
        ValueType    = $ValueType
        MinArguments = $MinArguments
        MaxArguments = $MaxArguments
        ArgumentType = $ArgumentType
        OutputType   = $OutputType
    }
}
