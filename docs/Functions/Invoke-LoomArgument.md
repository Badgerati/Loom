# Invoke-LoomArgument

## SYNOPSIS
Evaluates a lazy argument inside a Loom action.

## SYNTAX

```powershell
Invoke-LoomArgument [-Loom] <Hashtable> [-Index] <Int32> [-NewScope]
 [<CommonParameters>]
```

## DESCRIPTION
Evaluates an argument of the action that's running, by its position in $Loom.Arguments.
Arguments marked with
New-LoomArgumentType -Lazy aren't evaluated before the action runs: call this to evaluate one, as many times as
needed.
It uses the action's context and the current metadata (such as each:value in a loop), and checks the result
against the argument's rules, throwing the same errors as for other arguments.

An argument that isn't lazy has already been evaluated, so its value is returned as it is.
An argument that wasn't
supplied, and has no default, returns $null.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'when' -Type Filter -ValueType (New-LoomArgumentType -Type ([bool])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    if ($Loom.Value) {
        return Invoke-LoomArgument -Loom $Loom -Index 0
    }
}
```

## PARAMETERS

### -Loom
The $Loom hashtable of the running action.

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

### -Index
The position of the argument, from 0.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: True
Position: 2
Default value: 0
Accept pipeline input: False
Accept wildcard characters: False
```

### -NewScope
When supplied, the argument is evaluated in a new variable scope, like each item of "foreach".
Variables it creates
are removed once it's evaluated, while variables that already exist are still updated.
Use this when evaluating an
argument once per item.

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
