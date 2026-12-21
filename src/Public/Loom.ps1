<#
.SYNOPSIS
Expands a Loom template.

.DESCRIPTION
Expands a template string or file. Text outside "{{" and "}}" is returned unchanged. Each expression inside "{{ }}"
is parsed into a pipeline of actions (for example "var:name | string:upper"), evaluated against a context, and its result
is converted to a string in the output. A block can hold several expressions separated by ";", and their results
are joined with nothing between them.

Control statements starting with "@" choose or repeat sections of the template: "@if", "@elseif" and "@else",
"@for", "@foreach" and "@while", closed by "@end", and "@do", closed by "@until". The whole template is checked before
anything is output.

With AsScript, or a path ending in ".loom", the whole template is treated as expressions, as if it were all inside
one "{{ }}" block.

.PARAMETER Template
The template string to expand. Can be piped in.

.PARAMETER Path
The path to a file containing the template to expand. A file ending in ".loom" is treated as a script, unless
AsScript is set to $false. The file is read as UTF-8, unless it starts with a byte order mark for another encoding.

.PARAMETER Variables
A hashtable of variables to expose to the template through the "var" namespace. When a Context is also supplied,
these are added to the context's variables, replacing any with the same name. The hashtable itself isn't changed by
the template. Names can only have letters, digits and "_", and any other name throws an error.

.PARAMETER OutFile
An optional path to write the expanded template to, as UTF-8 without a byte order mark. When supplied, nothing is returned to the pipeline.

.PARAMETER Context
An optional context from New-LoomContext, for example one with custom namespaces and actions registered. When not
supplied, a new default context is created.

.PARAMETER DefaultCollection
The collection to use for namespaces written without one. The default is "loom", the built-in one. With a custom
collection, "string:upper" means its "string" namespace, and "upper" means its DefaultNamespace; unless it extends
"loom", built-in actions then need their full name, such as "loom.string:upper". When a Context is supplied, the
value overrides the context's default collection for this call only; the context itself is not changed.

.PARAMETER DefaultNamespace
The namespace to use for actions called without one. The default is "core". When a Context is supplied, the
context's default namespace is used unless this parameter is supplied, in which case it applies to this call only;
the context itself is not changed.

.PARAMETER Depth
The maximum nesting depth of arguments in an expression. For example, "string:upper(var:name)" has a depth of 1, and
"string:upper(string:lower(var:name))" has a depth of 2. An expression nested deeper than this throws an error. The default is
10. When a Context is supplied, the context's depth is used unless this parameter is supplied, in which case it
applies to this call only; the context itself is not changed.

.PARAMETER RegexTimeout
The maximum time, in milliseconds, that regex actions such as "matches" can spend matching before they throw an
error. This stops a slow pattern from hanging the template. The default is 1000. When a Context is supplied, the
context's timeout is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER MaxStringLength
The maximum length, in characters, of a string built by actions such as "string:repeat", "string:indent" and
"string:random". An action that would build a longer string throws an error. The default is 500000. When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER MaxRangeSize
The maximum number of items in a range built by "int:range" or "decimal:range". A range with more items throws an
error. The default is 5000. When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER MaxIterations
The maximum number of loop passes in one call, counted across every loop: the "@for", "@foreach", "@while" and
"@do" statements, and the "foreach" and "where" actions, including in included templates. A template that runs more throws an error, so a
loop that never ends, or nested loops, can't hang the caller. The default is 100000. When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER TrimMode
How much whitespace the trim markers remove: "{{-" trims the template text before an expression, and "-}}" the
text after it. "All" removes all whitespace, including line breaks, like Jinja. "Line" removes spaces and tabs,
plus at most one line break. "Space" removes only spaces and tabs. The default is "All". When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER MissingVariable
What happens when the template reads a variable that doesn't exist, with "var:name" or "vars(['name'])". "Error"
throws an error, and "Null" uses null. The default is "Error". With either, "default" and "coalesce" accept a missing
variable, and "hasvar" checks for one. When a Context is supplied, the value overrides the
context's setting for this call only; the context itself is not changed.

.PARAMETER IncludePath
Extra folders that "template:include" can include templates from, along with their sub-folders. Relative folders are
from the current location. A template loaded with Path can always include templates from its own folder and its
sub-folders; a template supplied as a string can only include from these folders, using absolute paths. When a
Context is supplied, the context's folders are used unless this parameter is supplied, in which case it applies to
this call only; the context itself is not changed.

.PARAMETER AsScript
Treats the whole template as expressions, as if it were all inside one "{{ }}" block, without needing "{{" and "}}".
Expressions are separated by ";", and their results are joined with nothing between them. This is set
automatically for a path ending in ".loom"; use -AsScript:$false to expand such a file as a normal template.

.EXAMPLE
'Hello, {{ var:name | default("stranger") }}!' | Invoke-Loom

.EXAMPLE
'{{ var:tags | array:join(", ") | string:upper }}' | loom -Variables @{ tags = @('a', 'b', 'c') }

.EXAMPLE
Invoke-Loom -Path './template.json' -Variables @{ name = 'John' } -OutFile './output.json'

.EXAMPLE
'{{ var:items | array:length | var("count"); "Items: "; var:count }}' | Invoke-Loom -Variables @{ items = @(1, 2, 3) }

.EXAMPLE
Invoke-Loom -Path './report.loom' -Variables @{ name = 'John' }

.EXAMPLE
'{{ @foreach var:items }}- {{ each:value }}{{ @end }}' | Invoke-Loom -Variables @{ items = @('a', 'b') }

.EXAMPLE
'{{ @for item in var:items }}- {{ var:item }}{{ @end }}' | Invoke-Loom -Variables @{ items = @('a', 'b') }

.EXAMPLE
Invoke-Loom -Path './templates/email.txt' -IncludePath './shared' -Variables @{ name = 'John' }
#>
function Invoke-Loom {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Position = 0, ValueFromPipeline = $true, ParameterSetName = 'Template')]
        [string]
        $Template,

        [Parameter(Mandatory = $true, ParameterSetName = 'File')]
        [string]
        $Path,

        [Parameter()]
        [hashtable]
        $Variables,

        [Parameter()]
        [string]
        $OutFile,

        [Parameter()]
        [hashtable]
        $Context,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $DefaultCollection = 'loom',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $DefaultNamespace = 'core',

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $Depth = 10,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $RegexTimeout = 1000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxStringLength = 500000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxRangeSize = 5000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxIterations = 100000,

        [Parameter()]
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode = 'All',

        [Parameter()]
        [ValidateSet('Error', 'Null')]
        [string]
        $MissingVariable = 'Error',

        [Parameter()]
        [AllowEmptyCollection()]
        [string[]]
        $IncludePath = @(),

        [switch]
        $AsScript
    )

    # retrieve template from file if a path is provided - a ".loom" file is a script, unless -AsScript says otherwise.
    # its full path is kept, so it can include templates from its own folder
    $templatePath = $null

    if ($PSCmdlet.ParameterSetName -ieq 'File') {
        $templatePath = [System.IO.Path]::GetFullPath($PSCmdlet.GetUnresolvedProviderPathFromPSPath($Path))
        if (![System.IO.File]::Exists($templatePath)) {
            throw "The template file '$($templatePath)' doesn't exist."
        }

        # read as UTF-8, like included templates - Windows PowerShell 5.1's Get-Content reads files without a BOM as ANSI
        $Template = [System.IO.File]::ReadAllText($templatePath, [System.Text.UTF8Encoding]::new($false))

        if (!$PSBoundParameters.ContainsKey('AsScript') -and ([System.IO.Path]::GetExtension($Path) -ieq '.loom')) {
            $AsScript = $true
        }
    }

    # if no template, return empty
    if ([string]::IsNullOrEmpty($Template)) {
        return ''
    }

    # initialise a context for the templating
    if ($null -eq $Context) {
        $Context = New-LoomContext -Variables $Variables -DefaultCollection $DefaultCollection -DefaultNamespace $DefaultNamespace -Depth $Depth -RegexTimeout $RegexTimeout -MaxStringLength $MaxStringLength -MaxRangeSize $MaxRangeSize -MaxIterations $MaxIterations -TrimMode $TrimMode -MissingVariable $MissingVariable -IncludePath $IncludePath
    }
    else {
        Assert-LoomTable -Value $Context -Type Context

        # check every name first, so an invalid one leaves the context untouched
        $newVariables = ConvertTo-LoomVariableTable -Values $Variables
        foreach ($key in $newVariables.Keys) {
            $Context.Variables[$key] = $newVariables[$key]
        }

        # copy the context and its defaults, so any overrides below only apply to this call. variables and
        # collections are still shared with the supplied context
        $Context = $Context.Clone()
        $Context.Defaults = $Context.Defaults.Clone()

        # explicitly supplied parameters override the context's defaults
        if ($PSBoundParameters.ContainsKey('DefaultCollection')) {
            $Context.Defaults.Collection = $DefaultCollection
        }

        if ($PSBoundParameters.ContainsKey('DefaultNamespace')) {
            $Context.Defaults.Namespace = $DefaultNamespace
        }

        if ($PSBoundParameters.ContainsKey('Depth')) {
            $Context.Defaults.Depth = $Depth
        }

        if ($PSBoundParameters.ContainsKey('RegexTimeout')) {
            $Context.Defaults.RegexTimeout = $RegexTimeout
        }

        if ($PSBoundParameters.ContainsKey('MaxStringLength')) {
            $Context.Defaults.MaxStringLength = $MaxStringLength
        }

        if ($PSBoundParameters.ContainsKey('MaxRangeSize')) {
            $Context.Defaults.MaxRangeSize = $MaxRangeSize
        }

        if ($PSBoundParameters.ContainsKey('MaxIterations')) {
            $Context.Defaults.MaxIterations = $MaxIterations
        }

        if ($PSBoundParameters.ContainsKey('TrimMode')) {
            $Context.Defaults.TrimMode = $TrimMode
        }

        if ($PSBoundParameters.ContainsKey('MissingVariable')) {
            $Context.Defaults.MissingVariable = $MissingVariable
        }

        if ($PSBoundParameters.ContainsKey('IncludePath')) {
            $Context.Defaults.IncludePath = (Resolve-LoomIncludeFolder -Path $IncludePath)
        }

        # a context built by hand may not have a depth or trim mode
        if ($null -eq $Context.Defaults.Depth) {
            $Context.Defaults.Depth = 10
        }

        if ([string]::IsNullOrEmpty($Context.Defaults.TrimMode)) {
            $Context.Defaults.TrimMode = 'All'
        }
    }

    # each call has its own variable scopes, loop budget and includes, which start from the template's folder when
    # it's a file
    $Context.Scopes = [System.Collections.Generic.List[hashtable]]::new()
    $Context.Iterations = 0
    $Context.LoopSignal = $null
    $Context.Includes = New-LoomIncludeState -Context $Context -TemplatePath $templatePath

    # parse the whole template, then render it - trim markers are applied while tokenising
    $nodes = Get-LoomTemplateNode -Template $Template -Context $Context -AsScript:$AsScript
    $output = Invoke-LoomTemplate -Nodes $nodes -Context $Context

    # if we have an output file, write to it
    if ($OutFile) {
        Write-LoomFile -Path ($PSCmdlet.GetUnresolvedProviderPathFromPSPath($OutFile)) -Value $output
        return
    }

    # otherwise, write to the pipeline
    $output
}

New-Alias -Name Loom -Value Invoke-Loom -Force

<#
.SYNOPSIS
Creates a new Loom context.

.DESCRIPTION
Creates a new context for expanding templates, to pass to Invoke-Loom. The context holds the template's variables,
access rules and defaults, along with any custom collections of namespaces and actions, which are added with
Register-LoomCollection, Register-LoomNamespace and Register-LoomAction. The inbuilt actions are always available.

.PARAMETER Variables
A hashtable of variables to expose to templates through the "var" namespace. It's copied, so templates don't change the
hashtable itself. Names can only have letters, digits and "_", and any other name throws an error.

.PARAMETER DefaultCollection
The collection to use for namespaces written without one. The default is "loom", the built-in one. With a custom
collection, "string:upper" means its "string" namespace, and "upper" means its DefaultNamespace; unless it extends
"loom", built-in actions then need their full name, such as "loom.string:upper".

.PARAMETER DefaultNamespace
The namespace to use for actions called without one. The default is "core".

.PARAMETER Depth
The maximum nesting depth of arguments in an expression. For example, "string:upper(var:name)" has a depth of 1, and
"string:upper(string:lower(var:name))" has a depth of 2. An expression nested deeper than this throws an error. The default is 10.

.PARAMETER RegexTimeout
The maximum time, in milliseconds, that regex actions such as "matches" can spend matching before they throw an
error. This stops a slow pattern from hanging the template. The default is 1000.

.PARAMETER MaxStringLength
The maximum length, in characters, of a string built by actions such as "string:repeat", "string:indent" and
"string:random". An action that would build a longer string throws an error. The default is 500000.

.PARAMETER MaxRangeSize
The maximum number of items in a range built by "int:range" or "decimal:range". A range with more items throws an
error. The default is 5000.

.PARAMETER MaxIterations
The maximum number of loop passes in one call, counted across every loop: the "@for", "@foreach", "@while" and
"@do" statements, and the "foreach" and "where" actions, including in included templates. A template that runs more throws an error, so a
loop that never ends, or nested loops, can't hang the caller. The default is 100000.

.PARAMETER TrimMode
How much whitespace the trim markers remove: "{{-" trims the template text before an expression, and "-}}" the
text after it. "All" removes all whitespace, including line breaks, like Jinja. "Line" removes spaces and tabs,
plus at most one line break. "Space" removes only spaces and tabs. The default is "All".

.PARAMETER MissingVariable
What happens when the template reads a variable that doesn't exist, with "var:name" or "vars(['name'])". "Error"
throws an error, and "Null" uses null. The default is "Error". With either, "default" and "coalesce" accept a missing
variable, and "hasvar" checks for one.

.PARAMETER IncludePath
Extra folders that "template:include" can include templates from, along with their sub-folders. Relative folders are
from the current location. A template loaded with Invoke-Loom's Path can always include templates from its own folder
and its sub-folders; a template supplied as a string can only include from these folders, using absolute paths.

.EXAMPLE
$context = New-LoomContext -Variables @{ name = 'John' }
'{{ var:name | string:upper }}' | Invoke-Loom -Context $context
#>
function New-LoomContext {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter()]
        [hashtable]
        $Variables,

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $DefaultCollection = 'loom',

        [Parameter()]
        [ValidateNotNullOrEmpty()]
        [string]
        $DefaultNamespace = 'core',

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $Depth = 10,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $RegexTimeout = 1000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxStringLength = 500000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxRangeSize = 5000,

        [Parameter()]
        [ValidateRange(1, [int]::MaxValue)]
        [int]
        $MaxIterations = 100000,

        [Parameter()]
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode = 'All',

        [Parameter()]
        [ValidateSet('Error', 'Null')]
        [string]
        $MissingVariable = 'Error',

        [Parameter()]
        [AllowEmptyCollection()]
        [string[]]
        $IncludePath = @()
    )

    # build context - with a copy of the variables, so a template setting one doesn't change the caller's hashtable
    $Variables = ConvertTo-LoomVariableTable -Values $Variables

    $context = @{
        Variables   = $Variables
        Scopes      = [System.Collections.Generic.List[hashtable]]::new()
        Collections = @{}
        Defaults    = @{
            Collection      = $DefaultCollection
            Namespace       = $DefaultNamespace
            Depth           = $Depth
            RegexTimeout    = $RegexTimeout
            MaxStringLength = $MaxStringLength
            MaxRangeSize    = $MaxRangeSize
            MaxIterations   = $MaxIterations
            TrimMode        = $TrimMode
            MissingVariable = $MissingVariable
            IncludePath     = (Resolve-LoomIncludeFolder -Path $IncludePath)
        }
    }

    # with empty access rules. the built-in actions aren't in the context, so it can't change them (see
    # src/Private/Builtin.ps1)
    $null = Initialize-LoomAccess -Context $context
    return $context
}
