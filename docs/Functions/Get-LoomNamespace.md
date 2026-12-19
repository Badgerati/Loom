# Get-LoomNamespace

## SYNOPSIS
Gets a custom namespace from a Loom context.

## SYNTAX

```powershell
Get-LoomNamespace [-Context] <Hashtable> -Collection <String> -Name <String>
 [<CommonParameters>]
```

## DESCRIPTION
Gets a namespace added with Register-LoomNamespace, to pipe into Register-LoomAction or Unregister-LoomAction.
It's the
context's own namespace rather than a copy, so changes to it apply to the context.
Throws if the collection or
namespace doesn't exist, and for the built-in "loom" collection, which can't be changed.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'date' |
    Register-LoomAction -Name 'year' -Type Property -ScriptBlock { (Get-Date).Year }
```

## PARAMETERS

### -Context
The context to get the namespace from.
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
The name of the collection the namespace is in.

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

### -Name
The name of the namespace, or its alias.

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

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Collections.Hashtable
