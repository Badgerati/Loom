# Register-LoomAction

## SYNOPSIS
Registers an action in a namespace of a Loom context.

## SYNTAX

### Partial (Default)
```powershell
Register-LoomAction [-Context] <Hashtable> -Namespace <String> -Type <String> [-ValueType <Type>]
 [-ArgumentType <Type[]>] -ScriptBlock <ScriptBlock> [-NoPassThru]
 [<CommonParameters>]
```

### Full
```powershell
Register-LoomAction [-Context] <Hashtable> -Namespace <String> -Name <String> -Type <String>
 [-ValueType <Type>] [-ArgumentType <Type[]>] -ScriptBlock <ScriptBlock> [-NoPassThru]
 [<CommonParameters>]
```

## DESCRIPTION
Registers an action that templates can call as "namespace:name".
The namespace must already exist; create it with
Register-LoomNamespace first.
An action is one of three types:

- Property: used only at the start of a pipeline, with no arguments.
For example "var:name".
- Function: used anywhere and can take arguments.
A piped value becomes its first argument, so
  "10 | string:random" is the same as "string:random(10)".
- Filter: used anywhere and can take arguments.
It works on the piped value; when nothing is piped, its first
  argument becomes the value, so "upper(var:name)" is the same as "var:name | upper".
The value can be
  restricted to a type with ValueType.

The ScriptBlock reads its input from a $Loom hashtable with Value, Arguments, Context, Namespace, and Metadata
keys, plus Name for wildcard actions.
Arguments are not evaluated: evaluate one with
Invoke-LoomAst -Ast $Loom.Arguments\[0\].Ast -Context $Loom.Context -Metadata $Loom.Metadata.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet'
$context | Register-LoomAction -Namespace 'greet' -Name 'hello' -Type Filter -ValueType ([string]) -ScriptBlock {
    "Hello, $($Loom.Value)!"
} -NoPassThru
'{{ var:name | greet:hello }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }
```

### EXAMPLE 2
```powershell
$context = New-LoomContext | Register-LoomNamespace -Namespace 'setting'
$context | Register-LoomAction -Namespace 'setting' -Type Property -ScriptBlock {
    @{ timeout = 30; retries = 3 }[$Loom.Name]
} -NoPassThru
'{{ setting:timeout }}' | Invoke-Loom -Context $context
```

## PARAMETERS

### -Context
The context to register the action in.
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

### -Namespace
The namespace to register the action in.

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
The name of the action.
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
The type a Filter action's value must be.
A value of any other type throws an error.
Only valid for Filter actions.

```yaml
Type: Type
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ArgumentType
The types of the action's arguments.
Only valid for Function and Filter actions.
This is stored but not yet
enforced.

```yaml
Type: Type[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: @()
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

### -NoPassThru
When supplied, the context is not returned.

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
