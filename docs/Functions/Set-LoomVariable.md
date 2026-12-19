# Set-LoomVariable

## SYNOPSIS
Sets the value of a template variable.

## SYNTAX

```powershell
Set-LoomVariable [-Context] <Hashtable> [-Name] <String> [-Value] <Object>
 [<CommonParameters>]
```

## DESCRIPTION
Sets the value of a variable, as "var('name')" does in a template.
If the variable already exists in the current
scope or any outer scope, it's updated there.
Otherwise it's created in the current scope, so a variable created
inside a loop, such as "foreach", only exists until that item is finished.

Use this in custom actions rather than writing to $Loom.Context.Variables directly, which would skip the scopes.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'counter' | Register-LoomAction -Name 'next' -Type Property -ScriptBlock {
    $count = Get-LoomVariable -Context $Loom.Context -Name 'count'
    if ($null -eq $count) { $count = 0 }
```

Set-LoomVariable -Context $Loom.Context -Name 'count' -Value ($count + 1)
    return ($count + 1)
}

## PARAMETERS

### -Context
The context to set the variable in, for example $Loom.Context.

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

### -Name
The name of the variable.
It can only have letters, digits and "_".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Value
The value of the variable, which can be $null.

```yaml
Type: Object
Parameter Sets: (All)
Aliases:

Required: True
Position: 3
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).
