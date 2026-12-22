# Get-LoomVariable

## SYNOPSIS
Gets the value of a template variable.

## SYNTAX

```powershell
Get-LoomVariable [-Context] <Hashtable> [-Name] <String>
 [<CommonParameters>]
```

## DESCRIPTION
Gets the value of a variable, as "var:name" does in a template.
Loops such as "foreach" open a new scope for each
item, so the variable is looked for in the innermost scope first, then each outer scope, and then the context's own
variables.
Returns $null when the variable doesn't exist, unlike "var:name", which throws; use Test-LoomVariable to
check for it.
Inside an included template, only its own variables are found.

Use this in custom actions rather than reading $Loom.Context.Variables directly, which only holds the outermost
variables.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'user' -Type Property -ScriptBlock {
    return "Hello, $(Get-LoomVariable -Context $Loom.Context -Name 'name')!"
}
```

## PARAMETERS

### -Context
The context to get the variable from, for example $Loom.Context.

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

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Object
### System.Object[]
