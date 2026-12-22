# New-LoomContext

## SYNOPSIS
Creates a new Loom context.

## SYNTAX

```powershell
New-LoomContext [[-Variables] <Hashtable>] [[-DefaultCollection] <String>] [[-DefaultNamespace] <String>]
 [[-Depth] <Int32>] [[-RegexTimeout] <Int32>] [[-MaxStringLength] <Int32>] [[-MaxRangeSize] <Int32>]
 [[-MaxIterations] <Int32>] [[-TrimMode] <String>] [[-MissingVariable] <String>] [[-IncludePath] <String[]>]
 [<CommonParameters>]
```

## DESCRIPTION
Creates a new context for expanding templates, to pass to Invoke-Loom.
The context holds the template's variables,
access rules and defaults, along with any custom collections of namespaces and actions, which are added with
Register-LoomCollection, Register-LoomNamespace and Register-LoomAction.
The inbuilt actions are always available.

## EXAMPLES

### EXAMPLE 1
```powershell
$context = New-LoomContext -Variables @{ name = 'John' }
'{{ var:name | string:upper }}' | Invoke-Loom -Context $context
```

## PARAMETERS

### -Variables
A hashtable of variables to expose to templates through the "var" namespace.
It's copied, so templates don't change the
hashtable itself.
Names can only have letters, digits and "_", and any other name throws an error.

```yaml
Type: Hashtable
Parameter Sets: (All)
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -DefaultCollection
The collection to use for namespaces written without one.
The default is "loom", the built-in one.
With a custom
collection, "string:upper" means its "string" namespace, and "upper" means its DefaultNamespace; unless it extends
"loom", built-in actions then need their full name, such as "loom.string:upper".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 2
Default value: Loom
Accept pipeline input: False
Accept wildcard characters: False
```

### -DefaultNamespace
The namespace to use for actions called without one.
The default is "core".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 3
Default value: Core
Accept pipeline input: False
Accept wildcard characters: False
```

### -Depth
The maximum nesting depth of arguments in an expression.
For example, "string:upper(var:name)" has a depth of 1, and
"string:upper(string:lower(var:name))" has a depth of 2.
An expression nested deeper than this throws an error.
The default is 10.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 4
Default value: 10
Accept pipeline input: False
Accept wildcard characters: False
```

### -RegexTimeout
The maximum time, in milliseconds, that regex actions such as "matches" can spend matching before they throw an
error.
This stops a slow pattern from hanging the template.
The default is 1000.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 5
Default value: 1000
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxStringLength
The maximum length, in characters, of a string built by actions such as "string:repeat", "string:indent" and
"string:random".
An action that would build a longer string throws an error.
The default is 500000.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 6
Default value: 500000
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxRangeSize
The maximum number of items in a range built by "int:range" or "decimal:range".
A range with more items throws an
error.
The default is 5000.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 7
Default value: 5000
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxIterations
The maximum number of loop passes in one call, counted across every loop: the "@for", "@foreach", "@while" and
"@do" statements, and the "foreach" and "where" actions, including in included templates.
A template that runs more throws an error, so a
loop that never ends, or nested loops, can't hang the caller.
The default is 100000.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: 8
Default value: 100000
Accept pipeline input: False
Accept wildcard characters: False
```

### -TrimMode
How much whitespace the trim markers remove: "{{-" trims the template text before an expression, and "-}}" the
text after it.
"All" removes all whitespace, including line breaks, like Jinja.
"Line" removes spaces and tabs,
plus at most one line break.
"Space" removes only spaces and tabs.
The default is "All".

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 9
Default value: All
Accept pipeline input: False
Accept wildcard characters: False
```

### -MissingVariable
What happens when the template reads a variable that doesn't exist, with "var:name" or "vars(\['name'\])".
"Error"
throws an error, and "Null" uses null.
The default is "Error".
With either, "default" and "coalesce" accept a missing
variable, and "hasvar" checks for one.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: 10
Default value: Error
Accept pipeline input: False
Accept wildcard characters: False
```

### -IncludePath
Extra folders that "template:include" can include templates from, along with their sub-folders.
Relative folders are
from the current location.
A template loaded with Invoke-Loom's Path can always include templates from its own folder
and its sub-folders; a template supplied as a string can only include from these folders, using absolute paths.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: 11
Default value: @()
Accept pipeline input: False
Accept wildcard characters: False
```

### CommonParameters
This cmdlet supports the common parameters: -Debug, -ErrorAction, -ErrorVariable, -InformationAction, -InformationVariable, -OutVariable, -OutBuffer, -PipelineVariable, -Verbose, -WarningAction, and -WarningVariable. For more information, see [about_CommonParameters](http://go.microsoft.com/fwlink/?LinkID=113216).

## OUTPUTS

### System.Collections.Hashtable
