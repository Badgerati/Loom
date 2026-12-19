# Register-LoomCollection

## SYNOPSIS
Registers a custom collection in a Loom context.

## SYNTAX

```powershell
Register-LoomCollection [-Context] <Hashtable> -Name <String> [-Extends <String>] [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Registers a collection, which holds your own namespaces.
Templates write its name first, such as "acme.date:now", so
custom namespaces never conflict with the built-in ones: a name without a collection means the built-in "loom" one,
unless DefaultCollection is set on Invoke-Loom or New-LoomContext.
Throws if the collection already exists.

A collection can extend another, such as "loom", to use that one's actions for anything it doesn't have itself.
With
DefaultCollection, it can then replace some of the built-in actions, and keep the rest.

Add namespaces to it by piping the collection, from Get-LoomCollection, into Register-LoomNamespace.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'date'
```

### EXAMPLE 2
```powershell
$context = New-LoomContext -DefaultCollection 'acme' | Register-LoomCollection -Name 'acme' -Extends 'loom' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'string'
$context | Get-LoomNamespace -Collection 'acme' -Name 'string' | Register-LoomAction -Name 'upper' -Type Filter -ScriptBlock {
    $Loom.Value.ToUpperInvariant()
}
```

'{{ var:name | string:upper }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

## PARAMETERS

### -Context
The context to register the collection in.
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
It must start with a letter, and can only have letters, digits and "_".
"loom" is built in, and can't
be used.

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

### -Extends
The name of a collection to extend: "loom", or one that's already registered.
An action that isn't in this collection
is looked for in the same namespace of that one.
Access rules apply to the collection that holds the action.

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
