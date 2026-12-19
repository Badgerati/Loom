# Approve-LoomNamespace

## SYNOPSIS
Allows only the approved namespaces in a Loom context.

## SYNTAX

```powershell
Approve-LoomNamespace [-Context] <Hashtable> [-Collection <String>] -Namespace <String[]> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Adds namespaces to the context's approved list.
Once any namespace is approved, templates can only use approved
namespaces, or those in a collection approved with Approve-LoomCollection; any other namespace throws an error.
While
nothing is approved, all namespaces are allowed.
A namespace that's also denied, or is in a denied collection, stays
denied.
Calls add to the list, so they can be chained.

The namespace must already be registered, and an alias can be used in place of its name.
Rules apply to what
templates write: a generic "loom" action, such as "upper", still works on its value even if the namespace it
passes the work to, such as "string", isn't approved.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Approve-LoomNamespace -Namespace 'loom', 'var', 'string' -PassThru
'{{ var:name | upper }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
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
The names, or aliases, of the namespaces to approve.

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
