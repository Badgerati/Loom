# Adds a custom namespace, with a filter, a function and a property, then uses them in a template.
# Run it from anywhere with: ./examples/Custom-Actions.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Custom actions are registered on a context, so create one and add a "text" namespace to it,
# with "txt" as a shorter alias.
$context = New-LoomContext | Register-LoomNamespace -Namespace 'text' -Alias 'txt'

# A filter works on the piped value, which is in $Loom.Value. -ValueType makes Loom throw an error
# for anything other than a string, before the script block runs.
$context | Register-LoomAction -Namespace 'text' -Name 'reverse' -Type Filter -ValueType ([string]) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
} -NoPassThru

# Arguments aren't evaluated for you, as each one could be a pipeline, so use Invoke-LoomAst.
$context | Register-LoomAction -Namespace 'text' -Name 'pad' -Type Filter -ValueType ([string]) -ScriptBlock {
    if ($Loom.Arguments.Count -ne 1) {
        throw "The 'text:pad' action requires exactly one argument."
    }

    $width = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    $Loom.Value.PadLeft($width)
} -NoPassThru

# A function creates a value from its arguments. When a value is piped in, it becomes the first argument.
$context | Register-LoomAction -Namespace 'text' -Name 'lorem' -Type Function -ScriptBlock {
    $words = 3
    if ($Loom.Arguments.Count -gt 0) {
        $words = Invoke-LoomAst -Ast $Loom.Arguments[0].Ast -Context $Loom.Context -Metadata $Loom.Metadata
    }

    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $words) -join ' '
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
Config:   {{ config:region }} ({{ config:tier }})
'@

$template | Invoke-Loom -Context $context -Variables @{ name = 'John' }

# The filter's -ValueType rejects anything that isn't a string.
try {
    '{{ 42 | text:reverse }}' | Invoke-Loom -Context $context
}
catch {
    "Error: $($_.Exception.Message)"
}
