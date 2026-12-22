# Register-LoomNamespace

## SYNOPSIS
Registers a namespace in a custom collection.

## SYNTAX

```powershell
Register-LoomNamespace [-Collection] <Hashtable> -Name <String> [-Alias <String>] [-Extends <String>]
 [-PassThru] [<CommonParameters>]
```

## DESCRIPTION
Registers a namespace that actions can be added to with Register-LoomAction.
Pipe in the collection, from
Get-LoomCollection.
Templates call its actions as "collection.namespace:name", or "collection.alias:name" when an alias
is supplied.
Throws if the collection already has a namespace or alias with either name.

A namespace can extend another, to use that one's actions for anything it doesn't have itself.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'date' -Alias 'd' -PassThru |
    Register-LoomNamespace -Name 'text' -Extends 'string'
```

## PARAMETERS

### -Collection
The collection to register the namespace in, from Get-LoomCollection.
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
It must start with a letter, and can only have letters, digits and "_".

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

### -Alias
An optional short alias for the namespace, within the collection.
It follows the same rules as the name.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Extends
The namespace to extend, written as in a template: "string" for a built-in one, or "acme.text" for one in a custom
collection.
It must already exist.
An action that isn't in this namespace is looked for in that one, and then in the
collection that this namespace's collection extends, if any.
Access rules apply to the namespace that holds the action.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -PassThru
When supplied, the collection is returned, so further namespaces can be chained.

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
