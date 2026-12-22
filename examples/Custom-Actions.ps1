# Adds a custom collection and namespace, with a filter, a function and a property, then uses them in a template.
# Run it from anywhere with: ./examples/Custom-Actions.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Custom actions live in a namespace, inside a collection of your own, so they never conflict with the
# built-in ones. Create a context with an "acme" collection, then add a "text" namespace to it, with "txt"
# as a shorter alias, and a "config" namespace. -PassThru returns what was piped in, so calls can be chained.
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru

$context | Get-LoomCollection -Name 'acme' |
    Register-LoomNamespace -Name 'text' -Alias 'txt' -PassThru |
    Register-LoomNamespace -Name 'config'

# Actions are added to a namespace.
$text = $context | Get-LoomNamespace -Collection 'acme' -Name 'text'
$config = $context | Get-LoomNamespace -Collection 'acme' -Name 'config'

# A filter works on the piped value, which is in $Loom.Value. -ValueType sets its rules with
# New-LoomValueType, so Loom throws an error for anything other than a string (or null), before the
# script block runs.
$text | Register-LoomAction -Name 'reverse' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -ScriptBlock {
    $chars = $Loom.Value.ToCharArray()
    [array]::Reverse($chars)
    -join $chars
}

# Actions take no arguments unless you say so. -MinArguments and -MaxArguments set how many, and
# -ArgumentType sets the rules for each one with New-LoomArgumentType. Loom checks the count, evaluates
# each argument, and checks its type before the script block runs, so $Loom.Arguments holds the values.
$text | Register-LoomAction -Name 'pad' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int])
) -ScriptBlock {
    $Loom.Value.PadLeft($Loom.Arguments[0])
}

# A function creates a value from its arguments. When a value is piped in, it becomes the first argument.
# An argument with a -Default is optional, and its default is in $Loom.Arguments when it's left out.
$text | Register-LoomAction -Name 'lorem' -Type Function -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([int]) -Default 3
) -ScriptBlock {
    (@('lorem', 'ipsum', 'dolor', 'sit', 'amet') | Select-Object -First $Loom.Arguments[0]) -join ' '
}

# A -Lazy argument isn't evaluated until the action asks for it with Invoke-LoomArgument, so it can be
# skipped, or evaluated more than once. Here the fallback is only evaluated when the value is empty.
$text | Register-LoomAction -Name 'orelse' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -MinArguments 1 -MaxArguments 1 -ArgumentType @(
    New-LoomArgumentType -Type ([string]) -Lazy
) -ScriptBlock {
    if ($Loom.Value.Length -gt 0) {
        return $Loom.Value
    }

    Invoke-LoomArgument -Loom $Loom -Index 0
}

# -OutputType sets the rules for what an action outputs with New-LoomOutputType, so a mistake in the script
# block throws an error. The comma stops PowerShell unrolling the array, so a single word is still an array.
$text | Register-LoomAction -Name 'words' -Type Filter -ValueType (New-LoomValueType -Type ([string])) -OutputType (New-LoomOutputType -Type ([array])) -ScriptBlock {
    return , @($Loom.Value -split '\s+')
}

# A property reads a value. Leaving out -Name handles every name in the namespace, and the name used
# is in $Loom.Name. GetNewClosure() captures $settings, so it's still available when the action runs.
$settings = @{ region = 'uk-south'; tier = 'standard' }

$config | Register-LoomAction -Type Property -ScriptBlock {
    $settings[$Loom.Name]
}.GetNewClosure()

# Pass the context to Invoke-Loom to use the new actions, alongside all the built-in ones. Templates write
# the collection first.
$template = @'
Reversed: {{ var:name | acme.txt:reverse }}
Padded:   [{{ var:name | acme.text:pad(10) }}]
Lorem:    {{ acme.text:lorem }} / {{ acme.text:lorem(2) }} / {{ 5 | acme.text:lorem | string:upper }}
Or else:  {{ var:title | acme.text:orelse("(no title)") }}
Words:    {{ var:quote | acme.text:words | array:length }} in "{{ var:quote }}"
Config:   {{ acme.config:region }} ({{ acme.config:tier }})
'@

$template | Invoke-Loom -Context $context -Variables @{ name = 'John'; title = ''; quote = 'the quick brown fox' }

# The filter's -ValueType rejects anything that isn't a string, and -ArgumentType rejects an
# argument that isn't an int.
foreach ($bad in @('{{ 42 | acme.text:reverse }}', '{{ "a" | acme.text:pad("10") }}')) {
    try {
        $bad | Invoke-Loom -Context $context
    }
    catch {
        "Error: $($_.Exception.Message)"
    }
}
