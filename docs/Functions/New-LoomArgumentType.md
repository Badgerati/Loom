# New-LoomArgumentType

## SYNOPSIS
Creates the rules for one argument of a Loom action or statement.

## SYNTAX

```powershell
New-LoomArgumentType [[-Type] <Type[]>] [[-Default] <Object>] [-AllowNull] [-Lazy]
 [<CommonParameters>]
```

## DESCRIPTION
Creates the rules for one argument of an action, for Register-LoomAction's ArgumentType parameter, which takes one
entry per argument position.
The last entry also applies to any arguments after it.
It's also used for the argument of
a statement, and of its branches and end, with Register-LoomStatement, New-LoomStatementBranch and New-LoomStatementEnd.

By default, an argument can be any type, can't be null, must be supplied (within the action's MinArguments), and is
evaluated before the action runs, so $Loom.Arguments holds its value.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Default 'Hello'
) -ScriptBlock {
    "$($Loom.Arguments[0]), $($Loom.Value)!"
}
```

### EXAMPLE 2
```powershell
New-LoomArgumentType -Type ([string]), ([int]) -AllowNull
```

## PARAMETERS

### -Type
The types the argument can be.
A value of any one of them is accepted.
When omitted, any type is accepted.
Array
types (\[array\], \[object\[\]\] or \[System.Collections.IEnumerable\]) accept any collection, but not strings or
dictionaries.

A number of another type is converted to the type given: \[int\] also accepts a \[long\] that fits, \[long\] an \[int\], and
\[decimal\] either of them.
Decimals in a template are a \[decimal\], and one can also be asked for as a \[double\].
The
action always gets the type it asked for.

```yaml
Type: Type[]
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: @()
Accept pipeline input: False
Accept wildcard characters: False
```

### -Default
The value used when the argument isn't supplied.
It must match Type, and can be $null only with AllowNull.
Arguments
with a default must come after any without one.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -AllowNull
When supplied, the argument can be $null.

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

### -Lazy
When supplied, the argument isn't evaluated before the action runs.
Evaluate it in the action with
Invoke-LoomArgument, which applies the same checks.
Use this for arguments that are evaluated more than once (such as
for each item in a loop), or only sometimes.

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

### System.Collections.Hashtable
