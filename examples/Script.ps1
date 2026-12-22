# Loom scripts: a ".loom" file holds only expressions, separated by ";" - no "{{" and "}}" needed.
# Run it from anywhere with: ./examples/Script.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$variables = @{
    order  = 1042
    member = $true
    items  = @(
        @{ name = 'Wool scarf'; qty = 1 }
        @{ name = 'Cotton socks'; qty = 3 }
    )
}

# A path ending in ".loom" runs as a script. In files/order-summary.loom:
# - each expression ends with ";", and their results are joined with nothing between them;
# - expressions that only set a variable, like var("count"), return nothing, so they add nothing to the output;
# - string:newline adds a line break, as a script has no text of its own between expressions.
Invoke-Loom -Path (Join-Path $PSScriptRoot 'files/order-summary.loom') -Variables $variables

# Several expressions can also share one block in a normal template.
''
'----- in a template -----'
'{{ var:items | array:length | var("count"); "Items: "; var:count }}' | Invoke-Loom -Variables $variables

# And -AsScript runs any string or file as a script.
''
'----- with -AsScript -----'
'"Order #"; var:order' | Invoke-Loom -Variables $variables -AsScript
