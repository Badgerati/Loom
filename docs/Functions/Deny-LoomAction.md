# Deny-LoomAction

## SYNOPSIS
Blocks actions within a namespace of a Loom context.

## SYNTAX

```powershell
Deny-LoomAction [-Context] <Hashtable> [-Collection <String>] -Namespace <String> -Name <String[]> [-PassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Adds action names to a namespace's denied list.
Templates that use a denied name throw an error, even if the name
is also approved with Approve-LoomAction.
Other namespaces aren't affected.
Calls add to the list, so they can be
chained.

The name is what a template writes after "namespace:".
For most namespaces that's the action, such as "random" in
"string:random".
For "env" and "var" it's the name of the environment variable or variable, such as "PATH" in
"env:PATH".
Names can use wildcards, such as "*TOKEN*", and are matched without case.

Rules apply to what templates write: denying "string:upper" doesn't stop the generic "loom:upper" from passing a
string to it, so deny both to block it completely.

The namespace must already be registered, and an alias can be used in place of its name.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Deny-LoomAction -Namespace 'env' -Name '*TOKEN*', '*SECRET*' -PassThru
'{{ env:GITHUB_TOKEN }}' | Invoke-Loom -Context $context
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
The collection the namespace is in.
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
The name, or alias, of the namespace the actions belong to.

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
The names of the actions to deny.
Wildcards are supported.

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
