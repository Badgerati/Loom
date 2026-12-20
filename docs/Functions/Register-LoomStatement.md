# Register-LoomStatement

## SYNOPSIS
Adds a custom control statement to a collection.

## SYNTAX

```powershell
Register-LoomStatement [-Collection] <Hashtable> -Name <String> [-Type <String>] [-AllowIn <String>]
 [-ArgumentType <Hashtable>] [-NamedArgument] [-Branch <Hashtable[]>] [-End <Hashtable>]
 -ScriptBlock <ScriptBlock> [-PassThru] [<CommonParameters>]
```

## DESCRIPTION
Adds a control statement to a collection, for templates to use as "@collection.name".
Like "@if" and "@foreach", it has
a section of the template under it, closed by "@end".
Pipe in the collection, from Get-LoomCollection.
Throws if the
collection already has a statement with the name.

The ScriptBlock decides what to output.
It reads its input from a $Loom hashtable, and calls Invoke-LoomBody to get the
section as text, as many times as needed.
Everything it returns is output.
$Loom has these keys:

- Arguments: the statement's argument, if it takes one, as $Loom.Arguments\[0\].
- ArgumentName: the name written before "in", with NamedArgument.
- Branches: the branches used in the template, in order.
Each has a Name, and can be passed to Invoke-LoomBody and
  Invoke-LoomArgument.
- Break: whether the template has left the loop, such as with "@break".
A Loop should check it after each pass.
- Context: the context, for functions such as Get-LoomVariable and Set-LoomVariable.
- Metadata: the Value and Index of the loop around the statement, if any.
- Statement: the statement's full name, such as "@acme.retry", for error messages.

Branches split the section into several, like "@else" does for "@if".
They're written without the collection, such as
"@failed", and so is the end.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'box' -ArgumentType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    "[$($Loom.Arguments[0])] $(Invoke-LoomBody -Loom $Loom)"
}
```

'{{ @acme.box "note" }}Hello{{ @end }}' | Invoke-Loom -Context $context

### EXAMPLE 2
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'unless' -ArgumentType (New-LoomArgumentType -Type ([bool])) -Branch (
    New-LoomStatementBranch -Name 'else'
) -ScriptBlock {
    if ($Loom.Arguments[0]) {
        return Invoke-LoomBody -Loom $Loom -Branch 'else'
    }
```

Invoke-LoomBody -Loom $Loom
}

'{{ @acme.unless var:ok }}down{{ @else }}up{{ @end }}' | Invoke-Loom -Context $context -Variables @{ ok = $true }

### EXAMPLE 3
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'for' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([array])) -NamedArgument -ScriptBlock {
    foreach ($item in $Loom.Arguments[0]) {
        Invoke-LoomBody -Loom $Loom -Variables @{ $Loom.ArgumentName = $item }
        if ($Loom.Break) {
            break
        }
    }
}
```

'{{ @acme.for user in var:users }}{{ var:user }} {{ @end }}' | Invoke-Loom -Context $context -Variables @{ users = @('Ann', 'Bob') }

## PARAMETERS

### -Collection
The collection to add the statement to, from Get-LoomCollection.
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
The name of the statement, with or without the "@".
It must start with a letter, and can only have letters, digits and
"_".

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

### -Type
What kind of statement it is:

- Block: the default.
It has a section under it, such as "@if".
"@break" and "@continue" inside it apply to the loop around it.
- Loop: it has a section, and "@break" and "@continue" inside it apply to this statement.
- Inline: it has no section, branches or end, such as "@break".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Block
Accept pipeline input: False
Accept wildcard characters: False
```

### -AllowIn
Where templates can use the statement: "Any", the default, for anywhere; "Block" for inside any block, including a
loop; or "Loop" for inside a loop, at any level.
Templates are checked before anything is output.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Any
Accept pipeline input: False
Accept wildcard characters: False
```

### -ArgumentType
The rules for the statement's argument, from New-LoomArgumentType.
When omitted, the statement takes no argument.
One
with a default is optional, and one that's lazy is evaluated with Invoke-LoomArgument.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -NamedArgument
When supplied, templates write the argument as "name in value", like "@for".
ArgumentType has the rules for the value,
and is required, without a default.
The name is in $Loom.ArgumentName, and follows the rules for variable names.
Use
it with the Variables parameter of Invoke-LoomBody.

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

### -Branch
The branches the statement can have, from New-LoomStatementBranch.
None can have the same name as another, or as the
end.
Templates must use them in this order.
They're all optional: a branch with an argument can be used any number of
times, and one without can be used once.

```yaml
Type: Hashtable[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: @()
Accept pipeline input: False
Accept wildcard characters: False
```

### -End
What closes the statement, from New-LoomStatementEnd.
The default is "@end", with no argument.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ScriptBlock
The logic of the statement.
What it returns is output.

```yaml
Type: ScriptBlock
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -PassThru
When supplied, the collection is returned, so further calls can be chained.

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
