# Unregister-LoomCollection

## SYNOPSIS
Removes a custom collection from a Loom context.

## SYNTAX

```powershell
Unregister-LoomCollection [-Context] <Hashtable> -Name <String> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Removes a collection added with Register-LoomCollection, along with its namespaces and actions.
Any access rules for
them are kept, and apply again if they're registered again.
Throws if the collection doesn't exist, or is extended by
another collection or namespace, and for the built-in "loom" collection.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Unregister-LoomCollection -Name 'acme'
```

## PARAMETERS

### -Context
The context to remove the collection from.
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
The name of the collection.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -PassThru
When supplied, the context is returned.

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
