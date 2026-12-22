# Deny-LoomCollection

## SYNOPSIS
Blocks every namespace and statement in a collection of a Loom context.

## SYNTAX

```powershell
Deny-LoomCollection [-Context] <Hashtable> -Name <String[]> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Adds collections to the context's denied list.
Templates that use any namespace or control statement in a denied
collection throw an error.
Denying "loom" blocks the built-in statements, such as "@if", as well as the built-in actions,
even if the collection or the namespace is also approved.
Calls add to the list, so they can be chained.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Deny-LoomCollection -Name 'acme'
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

### -Name
The names of the collections to deny: "loom" for the built-in one, or any that are registered.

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
