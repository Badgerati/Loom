# Exit-LoomLoop

## SYNOPSIS
Leaves the loop around a custom control statement or action.

## SYNTAX

```powershell
Exit-LoomLoop [-Loom] <Hashtable> [<CommonParameters>]
```

## DESCRIPTION
Leaves the innermost loop around the statement or action that's running, as "@break" and "break()" do.
Nothing after it is
rendered in this pass, but text that's already been output is kept.
Call it in the script block of Register-LoomStatement
or Register-LoomAction.
Anything a statement returns is still output, but an action's result is ignored, along with the rest
of its expression.

Throws if it isn't inside a loop.
For a statement, use AllowIn on Register-LoomStatement to check for that before the template
outputs anything.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'limit' -Type Inline -AllowIn Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    if ($Loom.Metadata.Index -ge $Loom.Arguments[0]) {
        Exit-LoomLoop -Loom $Loom
    }
}
```

'{{ @foreach int:range(10) }}{{ @acme.limit 3 }}{{ each:value }}{{ @end }}' | Invoke-Loom -Context $context

## PARAMETERS

### -Loom
The $Loom hashtable of the running statement or action.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).
