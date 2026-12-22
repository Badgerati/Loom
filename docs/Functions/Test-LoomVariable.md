# Test-LoomVariable

## SYNOPSIS
Checks whether a template variable exists.

## SYNTAX

```powershell
Test-LoomVariable [-Context] <Hashtable> [-Name] <String>
 [<CommonParameters>]
```

## DESCRIPTION
Returns $true when a variable exists in any visible scope, as "hasvar('name')" does in a template, and $false when it
doesn't.
A variable set to $null exists.
Inside an included template, only its own variables are found.

Use this in custom actions to tell a missing variable from a $null one, as Get-LoomVariable returns $null for both.

## EXAMPLES

### EXAMPLE 1
```powershell
$context | Get-LoomNamespace -Collection 'acme' -Name 'greet' | Register-LoomAction -Name 'user' -Type Property -ScriptBlock {
    if (!(Test-LoomVariable -Context $Loom.Context -Name 'name')) {
        throw "Set the 'name' variable first."
    }
```

return "Hello, $(Get-LoomVariable -Context $Loom.Context -Name 'name')!"
}

## PARAMETERS

### -Context
The context to look for the variable in, for example $Loom.Context.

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

### System.Boolean
