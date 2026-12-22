# ConvertTo-LoomString

## SYNOPSIS
Converts a value to a string for template output.

## SYNTAX

```powershell
ConvertTo-LoomString [[-Value] <Object>] [<CommonParameters>]
```

## DESCRIPTION
Converts a value to the string written into the template output.
$null becomes an empty string, strings are
returned unchanged, bools become "true" or "false", numbers always use "." for decimals, and dictionaries, such as hashtables, become compact JSON (for
example {"name":"John","age":42}).
In an array, each item is on its own line.
Any other value is formatted with
Out-String, with trailing whitespace removed.

## EXAMPLES

### EXAMPLE 1
```powershell
ConvertTo-LoomString -Value @(1, 2, 3)
```

### EXAMPLE 2
```powershell
ConvertTo-LoomString -Value ([ordered]@{ name = 'John'; tags = @('a', 'b') })
```

## PARAMETERS

### -Value
The value to convert.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.String
