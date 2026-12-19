# Approve-LoomAction

## SYNOPSIS
Allows only the approved actions within a namespace of a Loom context.

## SYNTAX

```powershell
Approve-LoomAction [-Context] <Hashtable> [-Collection <String>] -Namespace <String> -Name <String[]>
 [-PassThru] [<CommonParameters>]
```

## DESCRIPTION
Adds action names to a namespace's approved list.
Once any name is approved in a namespace, templates can only use
approved names in that namespace; other namespaces aren't affected.
A name that's also denied with
Deny-LoomAction stays denied.
Calls add to the list, so they can be chained.

The name is what a template writes after "namespace:".
For most namespaces that's the action, such as "random" in
"string:random".
For "env" and "var" it's the name of the environment variable or variable, such as "HOME" in
"env:HOME".
Names can use wildcards, such as "LOOM_*", and are matched without case.

The namespace must already be registered, and an alias can be used in place of its name.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Approve-LoomAction -Namespace 'env' -Name 'HOME', 'LOOM_*' -PassThru
'{{ env:HOME }}' | Invoke-Loom -Context $context
```

### EXAMPLE 2
```powershell
$context = New-LoomContext |
    Approve-LoomAction -Namespace 'int' -Name 'random' -PassThru |
    Deny-LoomAction -Namespace 'string' -Name 'random' -PassThru
'{{ int:random(10) }}' | Invoke-Loom -Context $context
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
The names of the actions to approve.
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
