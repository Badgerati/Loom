# Invoke-LoomAst

## SYNOPSIS
Evaluates a parsed Loom expression.

## SYNTAX

```powershell
Invoke-LoomAst [[-Ast] <Hashtable[]>] [[-Context] <Hashtable>] [[-Value] <Object>] [[-Metadata] <Hashtable>]
 [-InPipeline] [<CommonParameters>]
```

## DESCRIPTION
Evaluates a parsed expression pipeline against a context.
Each stage is invoked in order, with the result of one
stage passed as the value of the next, and the result of the final stage is returned.
Returns $null when there is
nothing to evaluate.

Actions get their arguments already evaluated.
To evaluate an action's lazy argument, use Invoke-LoomArgument, which
also checks the argument's rules.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -MinArguments 1 -MaxArguments 1 -ArgumentType (New-LoomArgumentType -Lazy) -ScriptBlock {
    $greeting = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    "$($greeting), $($Loom.Value)!"
}
```

## PARAMETERS

### -Ast
The parsed expression pipeline to evaluate, for example a lazy argument's Ast from $Loom.Arguments.

```yaml
Type: Hashtable[]
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Context
The context to evaluate against, for example $Loom.Context.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Value
An optional value to pass into the first stage of the pipeline.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: False
Position: 3
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Metadata
Per-pipeline state, such as the current item's Value and Index used by "each:value" and "each:index".
Pass
$Loom.Metadata from inside an action so these stay available.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: 4
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -InPipeline
When supplied, the first stage is treated as if a value was piped into it.

```yaml
Type: SwitchParameter
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Object
### System.Object[]
