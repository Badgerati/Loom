function Register-LoomStatementVoid {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Collection
    )

    # evaluates an expression and outputs nothing. as a statement, it also removes its line when it stands alone, unlike an
    # expression that gives null
    Add-LoomStatement -Collection $Collection -Name 'void' -Type Inline -ArgumentType (New-LoomArgumentType -AllowNull) -ScriptBlock {}
}
