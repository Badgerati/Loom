# Get-LoomCollection

## SYNOPSIS
Gets a custom collection from a Loom context.

## SYNTAX

```powershell
Get-LoomCollection [-Context] <Hashtable> -Name <String>
 [<CommonParameters>]
```

## DESCRIPTION
Gets a collection added with Register-LoomCollection, to pipe into Register-LoomNamespace or
Unregister-LoomNamespace.
It's the context's own collection rather than a copy, so changes to it apply to the context.
Throws if the collection doesn't exist, and for the built-in "loom" collection, which can't be changed.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'date' -PassThru |
    Register-LoomNamespace -Name 'text'
```

## PARAMETERS

### -Context
The context to get the collection from.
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

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Collections.Hashtable
