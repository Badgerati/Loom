# New-LoomValueType

## SYNOPSIS
Creates the rules for the value of a Loom filter.

## SYNTAX

```powershell
New-LoomValueType [[-Type] <Type[]>] [[-Default] <Object>] [-AllowNull]
 [<CommonParameters>]
```

## DESCRIPTION
Creates the rules for the value a Filter action works on, for Register-LoomAction's ValueType parameter: its types, whether
it can be null, and its default.
A value that breaks them throws an error before the action runs.

By default, the value can be any type, but not null.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'hello' -Type Filter -ValueType (
    New-LoomValueType -Type ([string]) -Default 'World'
) -ScriptBlock {
    "Hello, $($Loom.Value)!"
}
```

### EXAMPLE 2
```powershell
New-LoomValueType -Type ([string]), ([int]) -AllowNull
```

## PARAMETERS

### -Type
The types the value can be.
A value of any one of them is accepted.
When omitted, any type is accepted.
Array types
(\[array\], \[object\[\]\] or \[System.Collections.IEnumerable\]) accept any collection, but not strings or dictionaries.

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
The value used when there's no value at all: nothing is piped in, and there are no arguments.
It must match Type, and
can be $null only with AllowNull.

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
When supplied, the value can be $null.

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
