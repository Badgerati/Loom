# New-LoomStatementEnd

## SYNOPSIS
Defines what closes a custom control statement.

## SYNTAX

```powershell
New-LoomStatementEnd [[-Name] <String>] [[-ArgumentType] <Hashtable>]
 [<CommonParameters>]
```

## DESCRIPTION
Defines the end of a statement's block, for the End parameter of Register-LoomStatement, when it should be something
other than "@end" with no argument.
For example, "@until" closes the built-in "@do".
Templates write it without a
collection.

## EXAMPLES

### EXAMPLE 1
```powershell
New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]))
```

## PARAMETERS

### -Name
The name of the end, with or without the "@".
It must start with a letter, and can only have letters, digits and "_".
The default is "end".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: End
Accept pipeline input: False
Accept wildcard characters: False
```

### -ArgumentType
The rules for the end's argument, from New-LoomArgumentType.
When omitted, it takes no argument.
One with a default is
optional.
The argument is only evaluated when the script block calls Invoke-LoomArgument -End, whether or not it's lazy.
It can read the variables of the last section that was rendered, even those in a new scope.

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

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Collections.Hashtable
