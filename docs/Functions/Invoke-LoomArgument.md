# Invoke-LoomArgument

## SYNOPSIS
Evaluates an argument inside a Loom action or statement.

## SYNTAX

### Index (Default)
```powershell
Invoke-LoomArgument -Loom <Hashtable> -Index <Int32> [-Loop] [-NewScope] [-Variables <IDictionary>]
 [<CommonParameters>]
```

### Branch
```powershell
Invoke-LoomArgument -Loom <Hashtable> -Branch <Object> [-NewScope] [-Variables <IDictionary>]
 [<CommonParameters>]
```

### End
```powershell
Invoke-LoomArgument -Loom <Hashtable> [-End] [-NewScope] [-Variables <IDictionary>]
 [<CommonParameters>]
```

## DESCRIPTION
Evaluates an argument of the action that's running, by its position in $Loom.Arguments.
Arguments marked with
New-LoomArgumentType -Lazy aren't evaluated before the action runs: call this to evaluate one, as many times as
needed.
It uses the action's context and the current metadata (such as each:value in a loop), and checks the result
against the argument's rules, throwing the same errors as for other arguments.

An argument that isn't lazy has already been evaluated, so its value is returned as it is.
An argument that wasn't
supplied, and has no default, returns $null.

If the template leaves a loop in the argument, such as with "break()", the action ends there, without a result.
An action
that is itself a loop uses Loop, so it's that loop that ends.

In a statement, from Register-LoomStatement, it also evaluates the argument of a branch or of the statement's end.
These are never evaluated before the script block runs.
If the template leaves the loop around the statement in one, it
returns $null, and $Loom.Break is $true.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'when' -Type Filter -ValueType (New-LoomValueType -Type ([bool])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    if ($Loom.Value) {
        return Invoke-LoomArgument -Loom $Loom -Index 0
    }
}
```

### EXAMPLE 2
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'logic' | Register-LoomAction -Name 'times' -Type Filter -ValueType (New-LoomValueType -Type ([int])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Lazy -AllowNull
) -ScriptBlock {
    $Loom.Metadata = $Loom.Metadata.Clone()
```

$results = for ($i = 0; $i -lt $Loom.Value; $i++) {
        $Loom.Metadata.Index = $i
        $result = Invoke-LoomArgument -Loom $Loom -Index 0 -NewScope -Loop
        if ($Loom.Break) { break }
        if ($Loom.Continue) { continue }
        $result
    }

    return , @($results)
}

### EXAMPLE 3
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomStatement -Name 'loop' -End (
    New-LoomStatementEnd -Name 'until' -ArgumentType (New-LoomArgumentType -Type ([bool]))
) -ScriptBlock {
    do {
        Invoke-LoomBody -Loom $Loom -NewScope
    } until (Invoke-LoomArgument -Loom $Loom -End)
}
```

## PARAMETERS

### -Loom
The $Loom hashtable of the running action or statement.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Index
The position of the argument, from 0.
A statement only has one.

```yaml
Type: Int32
Parameter Sets: Index
Aliases:

Required: True
Position: Named
Default value: 0
Accept pipeline input: False
Accept wildcard characters: False
```

### -Branch
In a statement, the branch whose argument to evaluate: an entry of $Loom.Branches, or a branch's name for the first one
with that name.
Returns $null if the template doesn't have the branch, or the branch takes no argument.

```yaml
Type: Object
Parameter Sets: Branch
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -End
In a statement, evaluates the argument of its end.
It can read the variables of the last section that was rendered with
Invoke-LoomBody, even those in a new scope.

```yaml
Type: SwitchParameter
Parameter Sets: End
Aliases:

Required: True
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -Loop
In an action, evaluates the argument as one pass of a loop, so "break()" and "continue()" in it apply to this action.
After
either, $null is returned, and $Loom.Break or $Loom.Continue is $true: check both before using the result.
Each call counts
towards MaxIterations.

```yaml
Type: SwitchParameter
Parameter Sets: Index
Aliases:

Required: False
Position: Named
Default value: False
Accept pipeline input: False
Accept wildcard characters: False
```

### -NewScope
When supplied, the argument is evaluated in a new variable scope, like each item of "foreach".
Variables it creates
are removed once it's evaluated, while variables that already exist are still updated.
Use this when evaluating an
argument once per item.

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
A hashtable of variables for this evaluation only, such as the item of a loop.
They're always in a new scope, so one
with the same name as a variable outside hides it, without changing it.
Names can only have letters, digits and "_".

```yaml
Type: IDictionary
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Object
### System.Object[]
