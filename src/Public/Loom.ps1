<#
.SYNOPSIS
Expands a Loom template.

.DESCRIPTION
Expands a template string or file. Text outside "{{" and "}}" is returned unchanged. Each expression inside "{{ }}"
is parsed into a pipeline of actions (for example "var:name | upper"), evaluated against a context, and its result
is converted to a string in the output. A block can hold several expressions separated by ";", and their results
are joined with nothing between them.

With AsScript, or a path ending in ".loom", the whole template is treated as expressions, as if it were all inside
one "{{ }}" block.

.PARAMETER Template
The template string to expand. Can be piped in.

.PARAMETER Path
The path to a file containing the template to expand. A file ending in ".loom" is treated as a script, unless
AsScript is set to $false.

.PARAMETER Variables
A hashtable of variables to expose to the template through the "var" namespace. When a Context is also supplied,
these are added to the context's variables, replacing any with the same name.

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

.PARAMETER TrimMode
How much whitespace the trim markers remove: "{{-" trims the template text before an expression, and "-}}" the
text after it. "All" removes all whitespace, including line breaks, like Jinja. "Line" removes spaces and tabs,
plus at most one line break. "Space" removes only spaces and tabs. The default is "All". When a Context is supplied, the
context's value is used unless this parameter is supplied, in which case it applies to this call only; the context
itself is not changed.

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
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode = 'All',

        [switch]
        $AsScript
    )

    # retrieve template from file if a path is provided - a ".loom" file is a script, unless -AsScript says otherwise
    if ($PSCmdlet.ParameterSetName -ieq 'File') {
        $Template = Get-Content -Path $Path -Raw -Force -ErrorAction Stop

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
        $Context = New-LoomContext -Variables $Variables -DefaultNamespace $DefaultNamespace -Depth $Depth -RegexTimeout $RegexTimeout -MaxStringLength $MaxStringLength -MaxRangeSize $MaxRangeSize -TrimMode $TrimMode
    }
    else {
        foreach ($key in $Variables.Keys) {
            $Context.Variables[$key] = $Variables[$key]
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

        if ($PSBoundParameters.ContainsKey('TrimMode')) {
            $Context.Defaults.TrimMode = $TrimMode
        }

        # a context built by hand may not have a depth or trim mode
        if ($null -eq $Context.Defaults.Depth) {
            $Context.Defaults.Depth = 10
        }

        if ([string]::IsNullOrEmpty($Context.Defaults.TrimMode)) {
            $Context.Defaults.TrimMode = 'All'
        }
    }

    # tokenise the template - a script is all expressions, so it's one block. trim markers are applied while tokenising
    if ($AsScript) {
        $tokens = @(@{ Type = 'Expression'; Value = $Template })
    }
    else {
        $tokens = @(ConvertFrom-LoomTemplate -Template $Template -TrimMode $Context.Defaults.TrimMode)
    }

    # parse and render each token
    $output = foreach ($token in $tokens) {
        # if the token is text, return value as-is
        if ($token.Type -ieq 'Text') {
            $token.Value
            continue
        }

        # otherwise, the block holds one or more expressions split by ";" - convert each to an AST and invoke it to
        # get its value. empty expressions, such as in "{{ }}" or after a trailing ";", output nothing
        foreach ($expression in @(Split-LoomExpression -Expression $token.Value -Separator ';')) {
            if ([string]::IsNullOrWhiteSpace($expression)) {
                continue
            }

            $ast = ConvertTo-LoomAst -Expression $expression -MaxDepth $Context.Defaults.Depth
            ConvertTo-LoomString -Value (Invoke-LoomAst -Ast $ast -Context $Context)
        }
    }

    $output = -join $output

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
A hashtable of variables to expose to templates through the "var" namespace.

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

.PARAMETER TrimMode
How much whitespace the trim markers remove: "{{-" trims the template text before an expression, and "-}}" the
text after it. "All" removes all whitespace, including line breaks, like Jinja. "Line" removes spaces and tabs,
plus at most one line break. "Space" removes only spaces and tabs. The default is "All".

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
        [ValidateSet('All', 'Line', 'Space')]
        [string]
        $TrimMode = 'All'
    )

    # build context
    if ($null -eq $Variables) {
        $Variables = @{}
    }

    $context = @{
        Variables = $Variables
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
            TrimMode        = $TrimMode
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
  argument becomes the value, so "upper(var:name)" is the same as "var:name | upper". The value can be
  restricted to a type with ValueType.

The ScriptBlock reads its input from a $Loom hashtable with Value, Arguments, Context, Namespace, and Metadata
keys, plus Name for wildcard actions. Arguments are not evaluated: evaluate one with
Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata.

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
The type a Filter action's value must be. A value of any other type throws an error. Only valid for Filter actions.

.PARAMETER ArgumentType
The types of the action's arguments. Only valid for Function and Filter actions. This is stored but not yet
enforced.

.PARAMETER ScriptBlock
The logic of the action. Its output is the action's result.

.PARAMETER NoPassThru
When supplied, the context is not returned.

.EXAMPLE
$context = New-LoomContext | Register-LoomNamespace -Namespace 'greet'
$context | Register-LoomAction -Namespace 'greet' -Name 'hello' -Type Filter -ValueType ([string]) -ScriptBlock {
    "Hello, $($Loom.Value)!"
} -NoPassThru
'{{ var:name | greet:hello }}' | Invoke-Loom -Context $context -Variables @{ name = 'John' }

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
        [type]
        $ValueType = $null,

        [Parameter()]
        [ValidateNotNull()]
        [type[]]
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

    # argument types are only for functions and filters
    if (($Type -eq 'Property') -and ($ArgumentType.Length -gt 0)) {
        throw 'ArgumentType can only be specified for Function and Filter type actions.'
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