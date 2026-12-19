# New-LoomStatementBranch

## SYNOPSIS
Defines a branch of a custom control statement.

## SYNTAX

```powershell
New-LoomStatementBranch [-Name] <String> [[-ArgumentType] <Hashtable>]
 [<CommonParameters>]
```

## DESCRIPTION
Defines a branch for the Branch parameter of Register-LoomStatement.
A branch starts another section of the statement's
block, as "@else" does for "@if".
Templates write it without a collection, such as "@failed".

The statement's script block decides when to output the branch, with Invoke-LoomBody -Branch.

## EXAMPLES

### EXAMPLE 1
```powershell
New-LoomStatementBranch -Name 'else'
```

### EXAMPLE 2
```powershell
New-LoomStatementBranch -Name 'case' -ArgumentType (New-LoomArgumentType -Type ([string]))
```

## PARAMETERS

### -Name
The name of the branch, with or without the "@".
It must start with a letter, and can only have letters, digits and
"_".
It can't be the same as the name of the statement's end.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: True
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -ArgumentType
The rules for the branch's argument, from New-LoomArgumentType.
When omitted, the branch takes no argument, and can only
be used once in a block; otherwise, it can be used any number of times.
One with a default is optional.
The argument
is only evaluated when the script block calls Invoke-LoomArgument -Branch, whether or not it's lazy.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Collections.Hashtable
