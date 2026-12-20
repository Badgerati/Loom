<#
.SYNOPSIS
Evaluates a parsed Loom expression.

.DESCRIPTION
Evaluates a parsed expression pipeline against a context. Each stage is invoked in order, with the result of one
stage passed as the value of the next, and the result of the final stage is returned. Returns $null when there is
nothing to evaluate.

Actions get their arguments already evaluated. To evaluate an action's lazy argument, use Invoke-LoomArgument, which
also checks the argument's rules.

.PARAMETER Ast
The parsed expression pipeline to evaluate, for example a lazy argument's Ast from $Loom.Arguments.

.PARAMETER Context
The context to evaluate against, for example $Loom.Context.

.PARAMETER Value
An optional value to pass into the first stage of the pipeline.

.PARAMETER Metadata
Per-pipeline state, such as the current item's Value and Index used by "each:value" and "each:index". Pass
$Loom.Metadata from inside an action so these stay available.

.PARAMETER InPipeline
When supplied, the first stage is treated as if a value was piped into it.

.EXAMPLE
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
    $greeting = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    "$($greeting), $($Loom.Value)!"
}
#>
function Invoke-LoomAst {
    [CmdletBinding()]
    [OutputType([object], [object[]])]
    param(
        [Parameter()]
        [hashtable[]]
        $Ast,

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [object]
        $Value = $null,

        [Parameter()]
        [hashtable]
        $Metadata,

        [switch]
        $InPipeline
    )

    # if the AST is null, return null
    if (($null -eq $Ast) -or ($Ast.Count -eq 0)) {
        return $null
    }

    if ($null -eq $Metadata) {
        $Metadata = @{}
    }

    # a variable that doesn't exist can be piped straight to default or coalesce, as null - so skip reading it
    if (!$InPipeline -and ($Ast.Count -gt 1) -and (@('default', 'coalesce') -contains $Ast[1].Name) -and
        (Test-LoomMissingVariable -Ast $Ast[0] -Context $Context) -and (Test-LoomFallbackAction -Resolver $Ast[1] -Context $Context)) {
        $Ast = $Ast[1..($Ast.Count - 1)]
        $InPipeline = $true
    }

    # loop through each resolver in the AST, invoking it with the current value and context - but once the template has
    # left the loop's pass, such as with "break()", nothing more is run (src/Private/StatementDefinitions.ps1)
    foreach ($resolver in $Ast) {
        if ($null -ne $Context.LoopSignal) {
            return $null
        }

        $Value = Invoke-LoomResolver -Resolver $resolver -Value $Value -Context $Context -Metadata $Metadata -InPipeline:$InPipeline
        $InPipeline = $true
    }

    if ($null -ne $Context.LoopSignal) {
        return $null
    }

    # return the value as a single object, so a collection isn't unrolled
    return , $Value
}