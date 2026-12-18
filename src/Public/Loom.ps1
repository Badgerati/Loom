<#
.SYNOPSIS
Expands a Loom template.

.DESCRIPTION
Expands a template string or file. Text outside "{{" and "}}" is returned unchanged. Each expression inside "{{ }}"
is parsed into a pipeline of actions (for example "var:name | upper"), evaluated against a context, and its result
is converted to a string in the output. A block can hold several expressions separated by ";", and their results
are joined with nothing between them.

Control statements starting with "@" choose or repeat sections of the template: "@if", "@elseif" and "@else",
"@foreach" and "@while", each block closed by "@end". The whole template is checked before anything is output.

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
An optional path to write the expanded template to, as UTF-8. When supplied, nothing is returned to the pipeline.

.PARAMETER Context
An optional context from New-LoomContext, for example one with custom namespaces and actions registered. When not
supplied, a new default context is created.

.PARAMETER DefaultNamespace
The namespace to use for actions called without one. The default is "loom". When a Context is supplied, the
context's default namespace is used unless this parameter is supplied, in which case it applies to this call only;
the context itself is not changed.

.PARAMETER Depth
The maximum nesting depth of arguments in an expression. For example, "upper(var:name)" has a depth of 1, and
"upper(lower(var:name))" has a depth of 2. An expression nested deeper than this throws an error. The default is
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
The maximum number of items in a range built by "int:range" or "double:range". A range with more items throws an
error. The default is 5000. When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

.PARAMETER MaxIterations
The maximum number of loop passes in one call, counted across every loop: "@foreach" and "@while" statements, and
the "foreach" and "where" actions, including in included templates. A template that runs more throws an error, so a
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
'{{ var:tags | join(", ") | upper }}' | loom -Variables @{ tags = @('a', 'b', 'c') }

.EXAMPLE
Invoke-Loom -Path './template.json' -Variables @{ name = 'John' } -OutFile './output.json'

.EXAMPLE
'{{ var:items | length | var("count"); "Items: "; var:count }}' | Invoke-Loom -Variables @{ items = @(1, 2, 3) }

.EXAMPLE
Invoke-Loom -Path './report.loom' -Variables @{ name = 'John' }

.EXAMPLE
'{{ @foreach var:items }}- {{ each:value }}{{ @end }}' | Invoke-Loom -Variables @{ items = @('a', 'b') }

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
        $DefaultNamespace = 'loom',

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
        $Context = New-LoomContext -Variables $Variables -DefaultNamespace $DefaultNamespace -Depth $Depth -RegexTimeout $RegexTimeout -MaxStringLength $MaxStringLength -MaxRangeSize $MaxRangeSize -MaxIterations $MaxIterations -TrimMode $TrimMode -MissingVariable $MissingVariable -IncludePath $IncludePath
    }
    else {
        # check every name first, so an invalid one leaves the context untouched
        $newVariables = ConvertTo-LoomVariableTable -Values $Variables
        foreach ($key in $newVariables.Keys) {
            $Context.Variables[$key] = $newVariables[$key]
        }

        # copy the context and its defaults, so any overrides below only apply to this call. variables, actions and
        # aliases are still shared with the supplied context
        $Context = $Context.Clone()
        $Context.Defaults = $Context.Defaults.Clone()

        # explicitly supplied parameters override the context's defaults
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
    $Context.Includes = New-LoomIncludeState -Context $Context -TemplatePath $templatePath

    # parse the whole template, then render it - trim markers are applied while tokenising
    $nodes = Get-LoomTemplateNode -Template $Template -Context $Context -AsScript:$AsScript
    $output = Invoke-LoomTemplate -Nodes $nodes -Context $Context

    # if we have an output file, write to it
    if ($OutFile) {
        $output | Out-File -FilePath $OutFile -Encoding UTF8 -Force -NoNewline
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
Creates a new context for expanding templates, with all inbuilt namespaces and actions registered. The context
holds the template's variables, registered actions, namespace aliases, and defaults. Custom namespaces and actions
can be added with Register-LoomNamespace and Register-LoomAction, and the context passed to Invoke-Loom.

.PARAMETER Variables
A hashtable of variables to expose to templates through the "var" namespace. It's copied, so templates don't change the
hashtable itself. Names can only have letters, digits and "_", and any other name throws an error.

.PARAMETER DefaultNamespace
The namespace to use for actions called without one. The default is "loom".

.PARAMETER Depth
The maximum nesting depth of arguments in an expression. For example, "upper(var:name)" has a depth of 1, and
"upper(lower(var:name))" has a depth of 2. An expression nested deeper than this throws an error. The default is 10.

.PARAMETER RegexTimeout
The maximum time, in milliseconds, that regex actions such as "matches" can spend matching before they throw an
error. This stops a slow pattern from hanging the template. The default is 1000.

.PARAMETER MaxStringLength
The maximum length, in characters, of a string built by actions such as "string:repeat", "string:indent" and
"string:random". An action that would build a longer string throws an error. The default is 500000.

.PARAMETER MaxRangeSize
The maximum number of items in a range built by "int:range" or "double:range". A range with more items throws an
error. The default is 5000.

.PARAMETER MaxIterations
The maximum number of loop passes in one call, counted across every loop: "@foreach" and "@while" statements, and
the "foreach" and "where" actions, including in included templates. A template that runs more throws an error, so a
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
'{{ var:name | upper }}' | Invoke-Loom -Context $context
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
        $DefaultNamespace = 'loom',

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
        Variables = $Variables
        Scopes    = [System.Collections.Generic.List[hashtable]]::new()
        Actions   = @{}
        Aliases   = @{}
        Access    = @{
            Namespaces = @{ Approve = @(); Deny = @() }
            Actions    = @{}
        }
        Defaults  = @{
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

    # register default actions here
    Register-LoomActionInbuilt -Context $context | Out-Null
    return $context
}

<#
.SYNOPSIS
Registers an action in a namespace of a Loom context.

.DESCRIPTION
Registers an action that templates can call as "namespace:name". The namespace must already exist; create it with
Register-LoomNamespace first. An action is one of three types:

- Property: used only at the start of a pipeline, with no arguments. For example "var:name".
- Function: used anywhere and can take arguments. A piped value becomes its first argument, so
  "10 | string:random" is the same as "string:random(10)".
- Filter: used anywhere and can take arguments. It works on the piped value; when nothing is piped, its first
  argument becomes the value, so "upper(var:name)" is the same as "var:name | upper". The value's rules can be
  set with ValueType.

Actions take no arguments by default. Declare how many they take with MinArguments and MaxArguments, and the rules
for each one with ArgumentType. Loom checks the count, evaluates each argument, and checks its type before the action
runs, so the action doesn't need to.

The ScriptBlock reads its input from a $Loom hashtable with Value, Arguments, Context, Namespace, Metadata and Action
("namespace:name") keys, plus Name for wildcard actions. Arguments holds the evaluated arguments, plus the default of
any that weren't supplied. A lazy argument isn't evaluated: evaluate it with Invoke-LoomArgument -Loom $Loom -Index 0.

.PARAMETER Context
The context to register the action in. Can be piped in.

.PARAMETER Namespace
The namespace to register the action in.

.PARAMETER Name
The name of the action. When omitted, the action is a wildcard that handles any name in the namespace, and the
requested name is available as $Loom.Name.

.PARAMETER Type
The type of action: Property, Function, or Filter.

.PARAMETER ValueType
The rules for a Filter action's value, created with New-LoomArgumentType: its types, whether it can be null, and its
default when there's no value (nothing piped, and no arguments). A value that breaks them throws an error before the
action runs. It can't be lazy, as the value is always evaluated. When omitted, the value can be anything, including
null. Only valid for Filter actions.

.PARAMETER MinArguments
The fewest arguments the action takes, from 0 (the default). Fewer throws an error. For a Function, a piped value
counts as the first argument; for a Filter, the value isn't an argument.

.PARAMETER MaxArguments
The most arguments the action takes, from 0 (the default). More throws an error. Use [int]::MaxValue for no limit.

.PARAMETER ArgumentType
The rules for each argument, by position, created with New-LoomArgumentType: its types, whether it can be null, its
default, and whether it's evaluated lazily. The last entry also applies to any arguments after it. Arguments without
an entry can be any type, but not null. Only valid for Function and Filter actions.

.PARAMETER ScriptBlock
The logic of the action. Its output is the action's result.

.PARAMETER NoPassThru
When supplied, the context is not returned.

.EXAMPLE
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet'
$context | Register-LoomAction -Namespace 'greet' -Name 'hello' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    "Hello, $($Loom.Value)!"
} -NoPassThru
'{{ var:name | greet:hello }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

.EXAMPLE
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet'
$context | Register-LoomAction -Namespace 'greet' -Name 'say' -Type Filter -MinArguments 1 -MaxArguments 2 -ArgumentType @(
    New-LoomArgumentType -Type ([string])
    New-LoomArgumentType -Type ([string]) -Default '!'
) -ScriptBlock {
    "$($Loom.Arguments[0]), $($Loom.Value)$($Loom.Arguments[1])"
} -NoPassThru
'{{ var:name | greet:say("Hi") }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

.EXAMPLE
$context = New-LoomContext | Register-LoomNamespace -Namespace 'setting'
$context | Register-LoomAction -Namespace 'setting' -Type Property -ScriptBlock {
    @{ timeout = 30; retries = 3 }[$Loom.Name]
} -NoPassThru
'{{ setting:timeout }}' | Invoke-Loom -Context $context
#>
function Register-LoomAction {
    [CmdletBinding(DefaultParameterSetName = 'Partial')]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter(Mandatory = $true, ParameterSetName = 'Full')]
        [string]
        $Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Property', 'Function', 'Filter')]
        [string]
        $Type,

        [Parameter()]
        [hashtable]
        $ValueType = $null,

        [Parameter()]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $MinArguments = 0,

        [Parameter()]
        [ValidateRange(0, [int]::MaxValue)]
        [int]
        $MaxArguments = 0,

        [Parameter()]
        [ValidateNotNull()]
        [hashtable[]]
        $ArgumentType = @(),

        [Parameter(Mandatory = $true)]
        [scriptblock]
        $ScriptBlock,

        [switch]
        $NoPassThru
    )

    # value type is only for filters
    if (($Type -ine 'Filter') -and ($null -ne $ValueType)) {
        throw 'ValueType can only be specified for Filter type actions.'
    }

    if ($null -ne $ValueType) {
        if (!(Test-LoomArgumentTypeEntry -ArgumentType $ValueType)) {
            throw 'ValueType was not created with New-LoomArgumentType.'
        }

        if ($ValueType.Lazy) {
            throw 'ValueType cannot be lazy, as the value is always evaluated.'
        }
    }

    # arguments are only for functions and filters
    if (($Type -eq 'Property') -and (($MinArguments -gt 0) -or ($MaxArguments -gt 0) -or ($ArgumentType.Length -gt 0))) {
        throw 'Property type actions cannot take arguments, so MinArguments, MaxArguments and ArgumentType cannot be specified.'
    }

    if ($MinArguments -gt $MaxArguments) {
        throw "MinArguments ($($MinArguments)) cannot be more than MaxArguments ($($MaxArguments))."
    }

    if ($ArgumentType.Length -gt $MaxArguments) {
        throw "There are more ArgumentType entries ($($ArgumentType.Length)) than MaxArguments ($($MaxArguments))."
    }

    # each entry must come from New-LoomArgumentType, and arguments with a default must come last
    $firstDefault = -1
    for ($i = 0; $i -lt $ArgumentType.Length; $i++) {
        if (!(Test-LoomArgumentTypeEntry -ArgumentType $ArgumentType[$i])) {
            throw "ArgumentType entry $($i + 1) was not created with New-LoomArgumentType."
        }

        if ($ArgumentType[$i].HasDefault) {
            if ($firstDefault -lt 0) {
                $firstDefault = $i
            }
        }
        elseif ($firstDefault -ge 0) {
            throw "ArgumentType entry $($i + 1) has no default, but comes after entry $($firstDefault + 1), which has one. Arguments with a default must come last."
        }
    }

    # a default is only used when its argument isn't supplied, which MinArguments can rule out
    if (($firstDefault -ge 0) -and ($MinArguments -gt $firstDefault)) {
        throw "MinArguments ($($MinArguments)) means argument $($firstDefault + 1) is always supplied, so its default would never be used."
    }

    # check namespace exists
    if (!$Context.Actions.ContainsKey($Namespace)) {
        throw "Namespace '$($Namespace)' does not exist. Please register it with Register-LoomNamespace before adding actions to it."
    }

    # add action to the namespace
    if ([string]::IsNullOrEmpty($Name)) {
        $Name = '*'
    }

    $Context.Actions[$Namespace][$Name] = @{
        ScriptBlock  = $ScriptBlock
        Type         = $Type
        ValueType    = $ValueType
        MinArguments = $MinArguments
        MaxArguments = $MaxArguments
        ArgumentType = $ArgumentType
    }

    # return updated context for chaining
    if (!$NoPassThru) {
        return $Context
    }
}

<#
.SYNOPSIS
Registers a new namespace in a Loom context.

.DESCRIPTION
Registers a new namespace that actions can be added to with Register-LoomAction. Templates call those actions as
"namespace:name", or "alias:name" when an alias is supplied. Throws if the namespace or alias already exists.

.PARAMETER Context
The context to register the namespace in. Can be piped in.

.PARAMETER Namespace
The name of the namespace.

.PARAMETER Alias
An optional short alias for the namespace.

.PARAMETER NoPassThru
When supplied, the context is not returned.

.EXAMPLE
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet' -Alias 'g'
#>
function Register-LoomNamespace {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true)]
        [hashtable]
        $Context,

        [Parameter(Mandatory = $true)]
        [string]
        $Namespace,

        [Parameter()]
        [string]
        $Alias,

        [switch]
        $NoPassThru
    )

    # validate the namespace and alias before changing the context, so a failure leaves it untouched
    if ($Context.Actions.ContainsKey($Namespace)) {
        throw "Namespace '$($Namespace)' already exists."
    }

    $hasAlias = ![string]::IsNullOrEmpty($Alias)
    if ($hasAlias -and $Context.Aliases.ContainsKey($Alias)) {
        throw "Alias '$($Alias)' already exists."
    }

    # add the namespace, and its alias if provided
    $Context.Actions[$Namespace] = @{}

    if ($hasAlias) {
        $Context.Aliases[$Alias] = $Namespace
    }

    # return updated context for chaining
    if (!$NoPassThru) {
        return $Context
    }
}