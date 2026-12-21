# New-LoomOutputType

## SYNOPSIS
Creates the rules for the output of a Loom action.

## SYNTAX

```powershell
New-LoomOutputType [[-Type] <Type[]>] [-AllowNull] [<CommonParameters>]
```

## DESCRIPTION
Creates the rules for what an action outputs, for Register-LoomAction's OutputType parameter: its types, and whether it can
be null.
Output that breaks them throws an error, and is never converted.
Use it to catch mistakes in an action, such as
one that outputs a number as a string, or an array that PowerShell has unrolled.

By default, the output can be any type, but not null.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'text' | Register-LoomAction -Name 'words' -Type Filter -OutputType (
    New-LoomOutputType -Type ([array])
) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
}
```

### EXAMPLE 2
```powershell
New-LoomOutputType -Type ([string]) -AllowNull
```

## PARAMETERS

### -Type
The types the output can be.
Output of any one of them is accepted.
When omitted, any type is accepted.
Array types
(\[array\], \[object\[\]\] or \[System.Collections.IEnumerable\]) accept any collection, but not strings or dictionaries.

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

### -AllowNull
When supplied, the output can be $null, or nothing at all.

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
