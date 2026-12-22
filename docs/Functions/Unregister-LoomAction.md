# Unregister-LoomAction

## SYNOPSIS
Removes an action from a custom namespace.

## SYNTAX

```powershell
Unregister-LoomAction [-Namespace] <Hashtable> [-Name <String>] [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Removes an action added with Register-LoomAction.
Pipe in the namespace, from Get-LoomNamespace.
Any access rules for
the action are kept, and apply again if it's registered again.
Throws if the action doesn't exist.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'date' | Unregister-LoomAction -Name 'year'
```

## PARAMETERS

### -Namespace
The namespace to remove the action from, from Get-LoomNamespace.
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
The name of the action.
When omitted, the action registered without a name is removed.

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
When supplied, the namespace is returned, so further calls can be chained.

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
