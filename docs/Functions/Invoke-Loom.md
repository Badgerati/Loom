# Invoke-Loom

## SYNOPSIS
Expands a Loom template.

## SYNTAX

### Template
```powershell
Invoke-Loom [[-Template] <String>] [-Variables <Hashtable>] [-OutFile <String>] [-Context <Hashtable>]
 [-DefaultCollection <String>] [-DefaultNamespace <String>] [-Depth <Int32>] [-RegexTimeout <Int32>]
 [-MaxStringLength <Int32>] [-MaxRangeSize <Int32>] [-MaxIterations <Int32>] [-TrimMode <String>]
 [-MissingVariable <String>] [-IncludePath <String[]>] [-AsScript]
 [<CommonParameters>]
```

### File
```powershell
Invoke-Loom -Path <String> [-Variables <Hashtable>] [-OutFile <String>] [-Context <Hashtable>]
 [-DefaultCollection <String>] [-DefaultNamespace <String>] [-Depth <Int32>] [-RegexTimeout <Int32>]
 [-MaxStringLength <Int32>] [-MaxRangeSize <Int32>] [-MaxIterations <Int32>] [-TrimMode <String>]
 [-MissingVariable <String>] [-IncludePath <String[]>] [-AsScript]
 [<CommonParameters>]
```

## DESCRIPTION
Expands a template string or file.
Text outside "{{" and "}}" is returned unchanged.
Each expression inside "{{ }}"
is parsed into a pipeline of actions (for example "var:name | string:upper"), evaluated against a context, and its result
is converted to a string in the output.
A block can hold several expressions separated by ";", and their results
are joined with nothing between them.

Control statements starting with "@" choose or repeat sections of the template: "@if", "@elseif" and "@else",
"@for", "@foreach" and "@while", closed by "@end", and "@do", closed by "@until".
The whole template is checked before
anything is output.

With AsScript, or a path ending in ".loom", the whole template is treated as expressions, as if it were all inside
one "{{ }}" block.

## EXAMPLES

### EXAMPLE 1
```powershell
'Hello, {{ var:name | default("stranger") }}!' | Invoke-Loom
```

### EXAMPLE 2
```powershell
'{{ var:tags | array:join(", ") | string:upper }}' | loom -Variables @{ tags = @('a', 'b', 'c') }
```

### EXAMPLE 3
```powershell
Invoke-Loom -Path './template.json' -Variables @{ name = 'John' } -OutFile './output.json'
```

### EXAMPLE 4
```powershell
'{{ var:items | array:length | var("count"); "Items: "; var:count }}' | Invoke-Loom -Variables @{ items = @(1, 2, 3) }
```

### EXAMPLE 5
```powershell
Invoke-Loom -Path './report.loom' -Variables @{ name = 'John' }
```

### EXAMPLE 6
```powershell
'{{ @foreach var:items }}- {{ each:value }}{{ @end }}' | Invoke-Loom -Variables @{ items = @('a', 'b') }
```

### EXAMPLE 7
```powershell
'{{ @for item in var:items }}- {{ var:item }}{{ @end }}' | Invoke-Loom -Variables @{ items = @('a', 'b') }
```

### EXAMPLE 8
```powershell
Invoke-Loom -Path './templates/email.txt' -IncludePath './shared' -Variables @{ name = 'John' }
```

## PARAMETERS

### -Template
The template string to expand.
Can be piped in.

```yaml
Type: String
Parameter Sets: Template
Aliases:

Required: False
Position: 1
Default value: None
Accept pipeline input: True (ByValue)
Accept wildcard characters: False
```

### -Path
The path to a file containing the template to expand.
A file ending in ".loom" is treated as a script, unless
AsScript is set to $false.
The file is read as UTF-8, unless it starts with a byte order mark for another encoding.

```yaml
Type: String
Parameter Sets: File
Aliases:

Required: True
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Variables
A hashtable of variables to expose to the template through the "var" namespace.
When a Context is also supplied,
these are added to the context's variables, replacing any with the same name.
The hashtable itself isn't changed by
the template.
Names can only have letters, digits and "_", and any other name throws an error.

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

### -OutFile
An optional path to write the expanded template to, as UTF-8 without a byte order mark.
When supplied, nothing is returned to the pipeline.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: None
Accept pipeline input: False
Accept wildcard characters: False
```

### -Context
An optional context from New-LoomContext, for example one with custom namespaces and actions registered.
When not
supplied, a new default context is created.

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

### -DefaultCollection
The collection to use for namespaces written without one.
The default is "loom", the built-in one.
With a custom
collection, "string:upper" means its "string" namespace, and "upper" means its DefaultNamespace; unless it extends
"loom", built-in actions then need their full name, such as "loom.string:upper".
When a Context is supplied, the
value overrides the context's default collection for this call only; the context itself is not changed.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Loom
Accept pipeline input: False
Accept wildcard characters: False
```

### -DefaultNamespace
The namespace to use for actions called without one.
The default is "core".
When a Context is supplied, the
context's default namespace is used unless this parameter is supplied, in which case it applies to this call only;
the context itself is not changed.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Core
Accept pipeline input: False
Accept wildcard characters: False
```

### -Depth
The maximum nesting depth of arguments in an expression.
For example, "string:upper(var:name)" has a depth of 1, and
"string:upper(string:lower(var:name))" has a depth of 2.
An expression nested deeper than this throws an error.
The default is
10.
When a Context is supplied, the context's depth is used unless this parameter is supplied, in which case it
applies to this call only; the context itself is not changed.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 10
Accept pipeline input: False
Accept wildcard characters: False
```

### -RegexTimeout
The maximum time, in milliseconds, that regex actions such as "matches" can spend matching before they throw an
error.
This stops a slow pattern from hanging the template.
The default is 1000.
When a Context is supplied, the
context's timeout is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 1000
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxStringLength
The maximum length, in characters, of a string built by actions such as "string:repeat", "string:indent" and
"string:random".
An action that would build a longer string throws an error.
The default is 500000.
When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: 500000
Accept pipeline input: False
Accept wildcard characters: False
```

### -MaxRangeSize
The maximum number of items in a range built by "int:range" or "decimal:range".
A range with more items throws an
error.
The default is 5000.
When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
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
When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

```yaml
Type: Int32
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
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
When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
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
When a Context is supplied, the value overrides the
context's setting for this call only; the context itself is not changed.

```yaml
Type: String
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: Error
Accept pipeline input: False
Accept wildcard characters: False
```

### -IncludePath
Extra folders that "template:include" can include templates from, along with their sub-folders.
Relative folders are
from the current location.
A template loaded with Path can always include templates from its own folder and its
sub-folders; a template supplied as a string can only include from these folders, using absolute paths.
When a
Context is supplied, the context's folders are used unless this parameter is supplied, in which case it applies to
this call only; the context itself is not changed.

```yaml
Type: String[]
Parameter Sets: (All)
Aliases:

Required: False
Position: Named
Default value: @()
Accept pipeline input: False
Accept wildcard characters: False
```

### -AsScript
Treats the whole template as expressions, as if it were all inside one "{{ }}" block, without needing "{{" and "}}".
Expressions are separated by ";", and their results are joined with nothing between them.
This is set
automatically for a path ending in ".loom"; use -AsScript:$false to expand such a file as a normal template.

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

### System.String
