# Register-LoomAction

## SYNOPSIS
Registers an action in a custom namespace.

## SYNTAX

### Partial (Default)
```powershell
Register-LoomAction [-Namespace] <Hashtable> -Type <String> [-ValueType <Hashtable>] [-MinArguments <Int32>]
 [-MaxArguments <Int32>] [-ArgumentType <Hashtable[]>] [-OutputType <Hashtable>] -ScriptBlock <ScriptBlock>
 [-PassThru] [<CommonParameters>]
```

### Full
```powershell
Register-LoomAction [-Namespace] <Hashtable> -Name <String> -Type <String> [-ValueType <Hashtable>]
 [-MinArguments <Int32>] [-MaxArguments <Int32>] [-ArgumentType <Hashtable[]>] [-OutputType <Hashtable>]
 -ScriptBlock <ScriptBlock> [-PassThru] [<CommonParameters>]
```

## DESCRIPTION
Registers an action that templates can call as "collection.namespace:name".
Pipe in the namespace, from
Get-LoomNamespace.
Registering an action that already exists throws an error; remove it with Unregister-LoomAction
first.
An action is one of three types:

- Property: used only at the start of a pipeline, with no arguments.
For example "var:name".
- Function: used anywhere and can take arguments.
A piped value becomes its first argument, so
  "10 | string:random" is the same as "string:random(10)".
- Filter: used anywhere and can take arguments.
It works on the piped value; when nothing is piped, its first
  argument becomes the value, so "string:upper(var:name)" is the same as "var:name | string:upper".
The value's rules can be
  set with ValueType.

Actions take no arguments by default.
Declare how many they take with MinArguments and MaxArguments, and the rules
for each one with ArgumentType.
Loom checks the count, evaluates each argument, and checks its type before the action
runs, so the action doesn't need to.
The rules for its output can be set with OutputType.

The ScriptBlock reads its input from a $Loom hashtable with Value, Arguments, Context, Namespace, Metadata and Action
("collection.namespace:name") keys, plus Name for wildcard actions, and Break and Continue for ones that loop, set by
Invoke-LoomArgument -Loop.
Arguments holds the evaluated arguments, plus the default of
any that weren't supplied.
A lazy argument isn't evaluated: evaluate it with Invoke-LoomArgument -Loom $Loom -Index 0.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'greet'
```

$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' |
    Register-LoomAction -Name 'hello' -Type Filter -ValueType (New-LoomValueType -Type (\[string\])) -ScriptBlock {
        "Hello, $($Loom.Value)!"
    }

'{{ var:name | acme.greet:hello }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

### EXAMPLE 2
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' |
    Register-LoomAction -Name 'say' -Type Filter -MinArguments 1 -MaxArguments 2 -ArgumentType @(
        New-LoomArgumentType -Type ([string])
        New-LoomArgumentType -Type ([string]) -Default '!'
    ) -ScriptBlock {
        "$($Loom.Arguments[0]), $($Loom.Value)$($Loom.Arguments[1])"
    }
```

'{{ var:name | acme.greet:say("Hi") }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

### EXAMPLE 3
```powershell
$context | Get-LoomCollection -Name 'acme' | Register-LoomNamespace -Name 'setting'
$context | Get-LoomNamespace -Collection 'acme' -Name 'setting' | Register-LoomAction -Type Property -ScriptBlock {
    @{ timeout = 30; retries = 3 }[$Loom.Name]
}
```

'{{ acme.setting:timeout }}' | Invoke-Loom -Context $context

## PARAMETERS

### -Namespace
The namespace to register the action in, from Get-LoomNamespace.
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
The name of the action.
It must start with a letter, and can only have letters, digits and "_".
When omitted, the action is a wildcard that handles any name in the namespace, and the
requested name is available as $Loom.Name.

```yaml
Type: String
Parameter Sets: Full
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Type
The type of action: Property, Function, or Filter.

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

### -ValueType
The rules for a Filter action's value, created with New-LoomValueType: its types, whether it can be null, and its
default when there's no value (nothing piped, and no arguments).
A value that breaks them throws an error before the
action runs.
When omitted, the value can be anything, including null.
Only valid for Filter actions.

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

### -MinArguments
The fewest arguments the action takes, from 0 (the default).
Fewer throws an error.
For a Function, a piped value
counts as the first argument; for a Filter, the value isn't an argument.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 0
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxArguments
The most arguments the action takes, from 0 (the default).
More throws an error.
Use \[int\]::MaxValue for no limit.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 0
Accept pipeline input: False
Accept wildcard characters: False
```

### -ArgumentType
The rules for each argument, by position, created with New-LoomArgumentType: its types, whether it can be null, its
default, and whether it's evaluated lazily.
The last entry also applies to any arguments after it.
Arguments without
an entry can be any type, but not null.
Only valid for Function and Filter actions.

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

### -OutputType
The rules for what the action outputs, created with New-LoomOutputType: its types, and whether it can be null.
Output that
breaks them throws an error, and is never converted.
When omitted, the output can be anything, including null.
Valid for
every type of action.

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
The logic of the action.
Its output is the action's result.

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
When supplied, the namespace is returned, so further actions can be chained.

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
