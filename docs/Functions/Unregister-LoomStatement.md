# Unregister-LoomStatement

## SYNOPSIS
Removes a custom control statement from a collection.

## SYNTAX

```powershell
Unregister-LoomStatement [-Collection] <Hashtable> -Name <String> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Removes a statement added with Register-LoomStatement.
Pipe in the collection, from Get-LoomCollection.
Throws if the
statement doesn't exist.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomCollection -Name 'acme' | Unregister-LoomStatement -Name 'retry'
```

## PARAMETERS

### -Collection
The collection to remove the statement from, from Get-LoomCollection.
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
The name of the statement, with or without the "@".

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
