# Invoke-LoomBody

## SYNOPSIS
Renders a section of a custom control statement.

## SYNTAX

```powershell
Invoke-LoomBody [-Loom] <Hashtable> [[-Branch] <Object>] [[-Value] <Object>] [[-Index] <Int32>] [-NewScope]
 [[-Variables] <IDictionary>] [<CommonParameters>]
```

## DESCRIPTION
Renders the section under a statement that's running, or under one of its branches, and returns it as text.
Call it in
the script block of Register-LoomStatement, once for each time the section should be output.

Calls count as loop passes towards MaxIterations, so a statement that never stops still ends with an error.
Only the first
call without Value, Index, Variables or NewScope is free, for statements that render one section, like "@if".

After "@break" or "@continue", the rest of the section isn't rendered.
Once the loop has been left, $Loom.Break is $true in
a statement with the Loop type, and any further calls return nothing.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'repeat' -Type Loop -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    for ($i = 0; $i -lt $Loom.Arguments[0]; $i++) {
        Invoke-LoomBody -Loom $Loom -Index $i -NewScope
        if ($Loom.Break) {
            break
        }
    }
}
```

'{{ @acme.repeat 3 }}{{ each:index }}{{ @end }}' | Invoke-Loom -Context $context

## PARAMETERS

### -Loom
The $Loom hashtable of the running statement.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Branch
The branch to render, instead of the statement's own section: an entry of $Loom.Branches, or a branch's name for the
first one with that name.
Nothing is returned if the template doesn't have the branch.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Value
The value of "each:value" in the section.
When neither Value nor Index is supplied, "each:value" and "each:index" are
those of the loop around the statement, if any.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: False
Position: 3
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Index
The value of "each:index" in the section.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 4
Default value: 0
Accept pipeline input: False
Accept wildcard characters: False
```

### -NewScope
When supplied, the section is rendered in a new variable scope, like each pass of "@foreach".
Variables it creates are
removed once it's rendered, while variables that already exist are still updated.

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

### -Variables
A hashtable of variables for this section only, such as the item of a loop.
They're always in a new scope, so one with the
same name as a variable outside hides it, without changing it.
Names can only have letters, digits and "_".

```yaml
Type: IDictionary
Parameter Sets: (All)
Aliases:

Required: False
Position: 5
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.String
