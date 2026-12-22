# Deny-LoomNamespace

## SYNOPSIS
Blocks namespaces in a Loom context.

## SYNTAX

```powershell
Deny-LoomNamespace [-Context] <Hashtable> [-Collection <String>] -Namespace <String[]> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Adds namespaces to the context's denied list.
Templates that use a denied namespace throw an error, even if the
namespace is also approved with Approve-LoomNamespace.
Calls add to the list, so they can be chained.

The namespace must already be registered, and an alias can be used in place of its name.
Templates can't get
around a denied namespace through its alias.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Deny-LoomNamespace -Namespace 'env' -PassThru
'{{ env:PATH }}' | Invoke-Loom -Context $context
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

### -Collection
The collection the namespaces are in.
The default is "loom", the built-in one.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Loom
Accept pipeline input: False
Accept wildcard characters: False
```

### -Namespace
The names, or aliases, of the namespaces to deny.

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
