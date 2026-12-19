# Unregister-LoomNamespace

## SYNOPSIS
Removes a namespace from a custom collection.

## SYNTAX

```powershell
Unregister-LoomNamespace [-Collection] <Hashtable> -Name <String> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Removes a namespace added with Register-LoomNamespace, along with its actions and alias.
Pipe in the collection, from
Get-LoomCollection.
Any access rules for the namespace are kept, and apply again if it's registered again.
Throws if
the namespace doesn't exist, or is extended by another.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomCollection -Name 'acme' | Unregister-LoomNamespace -Name 'date'
```

## PARAMETERS

### -Collection
The collection to remove the namespace from, from Get-LoomCollection.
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
The name of the namespace.
An alias can't be used.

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
When supplied, the collection is returned, so further calls can be chained.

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
