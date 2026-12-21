# The built-in collection, "loom".
#
# - The built-ins are kept in the module ($script:LoomBuiltin), not in a context, so nothing holding a context - such as
#   a custom action, through $Loom.Context - can change them. Never put this table, or part of it, in a context or
#   $Loom, or return it from a public function.
# - They're built once, on first use: registering them takes longer than rendering most templates.
# - It's the same kind of table as a custom collection (src/Private/Collections.ps1).

$script:LoomBuiltin = $null

function Get-LoomBuiltinCollection {
    if ($null -eq $script:LoomBuiltin) {
        $collection = New-LoomCollectionTable -Name 'loom'
        Register-LoomActionInbuilt -Collection $collection
        Register-LoomStatementInbuilt -Collection $collection
        $script:LoomBuiltin = $collection
    }

    return $script:LoomBuiltin
}

function Register-LoomActionInbuilt {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    Register-LoomActionCore -Collection $Collection
    Register-LoomActionEach -Collection $Collection
    Register-LoomActionVar -Collection $Collection
    Register-LoomActionEnv -Collection $Collection
    Register-LoomActionTemplate -Collection $Collection

    Register-LoomActionString -Collection $Collection
    Register-LoomActionInt -Collection $Collection
    Register-LoomActionLong -Collection $Collection
    Register-LoomActionDecimal -Collection $Collection
    Register-LoomActionBool -Collection $Collection
    Register-LoomActionArray -Collection $Collection
    Register-LoomActionDict -Collection $Collection

    Register-LoomActionAs -Collection $Collection
    Register-LoomActionIs -Collection $Collection
}

function Register-LoomStatementInbuilt {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    # the order here is the order they're listed in errors
    Register-LoomStatementLoop -Collection $Collection
    Register-LoomStatementIf -Collection $Collection
    Register-LoomStatementVoid -Collection $Collection
}
