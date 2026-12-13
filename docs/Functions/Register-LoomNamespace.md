# Register-LoomNamespace

## SYNOPSIS
Registers a new namespace in a Loom context.

## SYNTAX

```powershell
Register-LoomNamespace [-Context] <Hashtable> -Namespace <String> [-Alias <String>] [-NoPassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Registers a new namespace that actions can be added to with Register-LoomAction.
Templates call those actions as
"namespace:name", or "alias:name" when an alias is supplied.
Throws if the namespace or alias already exists.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet' -Alias 'g'
```

## PARAMETERS

### -Context
The context to register the namespace in.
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

### -Namespace
The name of the namespace.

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
An optional short alias for the namespace.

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

### -NoPassThru
When supplied, the context is not returned.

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
