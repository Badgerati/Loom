# Adds a custom namespace, with a filter, a function and a property, then uses them in a template.
# Run it from anywhere with: ./examples/Custom-Actions.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Custom actions are registered on a context, so create one and add a "text" namespace to it,
# with "txt" as a shorter alias.
$context = New-LoomContext | Register-LoomNamespace -Namespace 'text' -Alias 'txt'

# A filter works on the piped value, which is in $Loom.Value. -ValueType sets its rules with
# New-LoomArgumentType, so Loom throws an error for anything other than a string (or null), before the
# script block runs.
$context | Register-LoomAction -Namespace 'text' -Name 'reverse' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
} -NoPassThru

# Actions take no arguments unless you say so. -MinArguments and -MaxArguments set how many, and
# -ArgumentType sets the rules for each one with New-LoomArgumentType. Loom checks the count, evaluates
# each argument, and checks its type before the script block runs, so $Loom.Arguments holds the values.
$context | Register-LoomAction -Namespace 'text' -Name 'pad' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int])
) -ScriptBlock {
    $Loom.Value.PadLeft($Loom.Arguments[0])
} -NoPassThru

# A function creates a value from its arguments. When a value is piped in, it becomes the first argument.
# An argument with a -Default is optional, and its default is in $Loom.Arguments when it's left out.
$context | Register-LoomAction -Namespace 'text' -Name 'lorem' -Type Function -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int]) -Default 3
) -ScriptBlock {
    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $Loom.Arguments[0]) -join ' '
} -NoPassThru

# A -Lazy argument isn't evaluated until the action asks for it with Invoke-LoomArgument, so it can be
# skipped, or evaluated more than once. Here the fallback is only evaluated when the value is empty.
$context | Register-LoomAction -Namespace 'text' -Name 'orelse' -Type Filter -ValueType (New-LoomArgumentType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Lazy
) -ScriptBlock {
    if ($Loom.Value.Length -gt 0) {
        return $Loom.Value
    }

    Invoke-LoomArgument -Loom $Loom -Index 0
} -NoPassThru

# A property reads a value. Leaving out -Name handles every name in the namespace, and the name used
# is in $Loom.Name. GetNewClosure() captures $settings, so it's still available when the action runs.
$settings = @{ region = 'uk-south'; tier = 'standard' }

$context | Register-LoomNamespace -Namespace 'config' -NoPassThru
$context | Register-LoomAction -Namespace 'config' -Type Property -ScriptBlock {
    $settings[$Loom.Name]
}.GetNewClosure() -NoPassThru

# Pass the context to Invoke-Loom to use the new actions, alongside all the built-in ones.
$template = @'
Reversed: {{ var:name | txt:reverse }}
Padded:   [{{ var:name | text:pad(10) }}]
Lorem:    {{ text:lorem }} / {{ text:lorem(2) }} / {{ 5 | text:lorem | upper }}
Or else:  {{ var:title | text:orelse("(no title)") }}
Config:   {{ config:region }} ({{ config:tier }})
'@

$template | Invoke-Loom -Context $context -Variables @{ name = 'John'; title = '' }

# The filter's -ValueType rejects anything that isn't a string, and -ArgumentType rejects an
# argument that isn't an int.
foreach ($bad in @('{{ 42 | text:reverse }}', '{{ "a" | text:pad("10") }}')) {
    try {
        $bad | Invoke-Loom -Context $context
    }
    catch {
        "Error: $($_.Exception.Message)"
    }
}
