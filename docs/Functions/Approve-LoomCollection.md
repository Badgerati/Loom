# Approve-LoomCollection

## SYNOPSIS
Allows every namespace in the approved collections of a Loom context.

## SYNTAX

```powershell
Approve-LoomCollection [-Context] <Hashtable> -Name <String[]> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Adds collections to the context's approved list, which approves every namespace in them, including any registered
later.
Once any collection or namespace is approved, templates can only use a namespace when it, or its collection, is
approved; any other throws an error.
Anything that's also denied stays denied.
Calls add to the list, so they can be
chained.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Approve-LoomCollection -Name 'loom', 'acme'
```

## PARAMETERS

### -Context
The context to update.
Can be piped in.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: True (ByValue)
Accept wildcard characters: False
```

### -Name
The names of the collections to approve: "loom" for the built-in one, or any that are registered.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -PassThru
When supplied, the context is returned, so further calls can be chained.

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
