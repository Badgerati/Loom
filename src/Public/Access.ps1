<#
.SYNOPSIS
Allows every namespace in the approved collections of a Loom context.

.DESCRIPTION
Adds collections to the context's approved list, which approves every namespace in them, including any registered
later. Once any collection or namespace is approved, templates can only use a namespace when it, or its collection, is
approved; any other throws an error. Anything that's also denied stays denied. Calls add to the list, so they can be
chained.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Name
The names of the collections to approve: "loom" for the built-in one, or any that are registered.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Approve-LoomCollection -Name 'loom', 'acme'
#>
function Approve-LoomCollection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [switch]
        $PassThru
    )

    Add-LoomAccessCollection -Context $Context -Name $Name -Rule 'Approve'

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Blocks every namespace and statement in a collection of a Loom context.

.DESCRIPTION
Adds collections to the context's denied list. Templates that use any namespace or control statement in a denied
collection throw an error. Denying "loom" blocks the built-in statements, such as "@if", as well as the built-in actions,
even if the collection or the namespace is also approved. Calls add to the list, so they can be chained.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Name
The names of the collections to deny: "loom" for the built-in one, or any that are registered.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Deny-LoomCollection -Name 'acme'
#>
function Deny-LoomCollection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [switch]
        $PassThru
    )

    Add-LoomAccessCollection -Context $Context -Name $Name -Rule 'Deny'

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Allows only the approved namespaces in a Loom context.

.DESCRIPTION
Adds namespaces to the context's approved list. Once any namespace is approved, templates can only use approved
namespaces, or those in a collection approved with Approve-LoomCollection; any other namespace throws an error. While
nothing is approved, all namespaces are allowed. A namespace that's also denied, or is in a denied collection, stays
denied. Calls add to the list, so they can be chained.

The namespace must already be registered, and an alias can be used in place of its name. Rules apply to what
templates write: a generic "loom" action, such as "upper", still works on its value even if the namespace it
passes the work to, such as "string", isn't approved.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Collection
The collection the namespaces are in. The default is "loom", the built-in one.

.PARAMETER Namespace
The names, or aliases, of the namespaces to approve.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Approve-LoomNamespace -Namespace 'loom', 'var', 'string' -PassThru
'{{ var:name | upper }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
#>
function Approve-LoomNamespace {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Collection = 'loom',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Namespace,

        [switch]
        $PassThru
    )

    Add-LoomAccessNamespace -Context $Context -Collection $Collection -Namespace $Namespace -Rule 'Approve'

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Blocks namespaces in a Loom context.

.DESCRIPTION
Adds namespaces to the context's denied list. Templates that use a denied namespace throw an error, even if the
namespace is also approved with Approve-LoomNamespace. Calls add to the list, so they can be chained.

The namespace must already be registered, and an alias can be used in place of its name. Templates can't get
around a denied namespace through its alias.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Collection
The collection the namespaces are in. The default is "loom", the built-in one.

.PARAMETER Namespace
The names, or aliases, of the namespaces to deny.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
'{{ env:PATH }}' | Invoke-Loom -Context $context
#>
function Deny-LoomNamespace {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Collection = 'loom',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Namespace,

        [switch]
        $PassThru
    )

    Add-LoomAccessNamespace -Context $Context -Collection $Collection -Namespace $Namespace -Rule 'Deny'

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Allows only the approved actions within a namespace of a Loom context.

.DESCRIPTION
Adds action names to a namespace's approved list. Once any name is approved in a namespace, templates can only use
approved names in that namespace; other namespaces aren't affected. A name that's also denied with
Deny-LoomAction stays denied. Calls add to the list, so they can be chained.

The name is what a template writes after "namespace:". For most namespaces that's the action, such as "random" in
"string:random". For "env" and "var" it's the name of the environment variable or variable, such as "HOME" in
"env:HOME". Names can use wildcards, such as "LOOM_*", and are matched without case.

The namespace must already be registered, and an alias can be used in place of its name.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Collection
The collection the namespace is in. The default is "loom", the built-in one.

.PARAMETER Namespace
The name, or alias, of the namespace the actions belong to.

.PARAMETER Name
The names of the actions to approve. Wildcards are supported.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Approve-LoomAction -Namespace 'env' -Name 'HOME', 'LOOM_*' -PassThru
'{{ env:HOME }}' | Invoke-Loom -Context $context

.EXAMPLE
$context = New-LoomContext |
    Approve-LoomAction -Namespace 'int' -Name 'random' -PassThru |
    Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru
'{{ int:random(10) }}' | Invoke-Loom -Context $context
#>
function Approve-LoomAction {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Collection = 'loom',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [switch]
        $PassThru
    )

    Add-LoomAccessAction -Context $Context -Collection $Collection -Namespace $Namespace -Name $Name -Rule 'Approve'

    if ($PassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Blocks actions within a namespace of a Loom context.

.DESCRIPTION
Adds action names to a namespace's denied list. Templates that use a denied name throw an error, even if the name
is also approved with Approve-LoomAction. Other namespaces aren't affected. Calls add to the list, so they can be
chained.

The name is what a template writes after "namespace:". For most namespaces that's the action, such as "random" in
"string:random". For "env" and "var" it's the name of the environment variable or variable, such as "PATH" in
"env:PATH". Names can use wildcards, such as "*TOKEN*", and are matched without case.

Rules apply to what templates write: denying "string:upper" doesn't stop the generic "loom:upper" from passing a
string to it, so deny both to block it completely.

The namespace must already be registered, and an alias can be used in place of its name.

.PARAMETER Context
The context to update. Can be piped in.

.PARAMETER Collection
The collection the namespace is in. The default is "loom", the built-in one.

.PARAMETER Namespace
The name, or alias, of the namespace the actions belong to.

.PARAMETER Name
The names of the actions to deny. Wildcards are supported.

.PARAMETER PassThru
When supplied, the context is returned, so further calls can be chained.

.EXAMPLE
$context = New-LoomContext | Deny-LoomAction -Namespace 'env' -Name '*TOKEN*', '*SECRET*' -PassThru
'{{ env:GITHUB_TOKEN }}' | Invoke-Loom -Context $context
#>
function Deny-LoomAction {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $Collection = 'loom',

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string[]]
        $Name,

        [switch]
        $PassThru
    )

    Add-LoomAccessAction -Context $Context -Collection $Collection -Namespace $Namespace -Name $Name -Rule 'Deny'

    if ($PassThru) {
        return $Context
    }
}
