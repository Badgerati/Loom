# A tour of the basics: expressions, variables, pipelines, defaults and types.
# Run it from anywhere with: ./examples/Basics.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Anything between {{ and }} is an expression; everything else is left as it is.
'Hello, {{ "World" }}!' | Invoke-Loom

# Pass values in with -Variables, and read them with var:<name>.
'Hello, {{ var:name }}!' | Invoke-Loom -Variables @{ name = 'John' }

# "loom" is an alias for Invoke-Loom.
'Hello again, {{ var:name }}!' | loom -Variables @{ name = 'John' }

# Use | to pipe a value through actions. Each one receives the result of the one before.
'{{ var:name | string:trim | string:upper }}' | loom -Variables @{ name = '  john  ' }

# A filter's first argument becomes its value when nothing is piped in, so these are the same.
'{{ var:name | string:upper }} = {{ string:upper(var:name) }}' | loom -Variables @{ name = 'john' }

# Arguments can be pipelines too.
'{{ var:first | string:append(" ") | string:append(var:last | string:upper) }}' | loom -Variables @{ first = 'John'; last = 'Smith' }

# Missing variables output nothing, so use default for a fallback.
'Hello, {{ var:missing | default("stranger") }}!' | loom

# Arrays and hashtables work too.
$variables = @{
    tags = @('web', 'api', 'prod')
    user = @{ name = 'John'; email = 'john@example.com' }
}

'Tags: {{ var:tags | array:join(", ") }} ({{ var:tags | array:length }} in total)' | loom -Variables $variables
'Email: {{ var:user | dict:get("email") }}' | loom -Variables $variables

# Loom is type-strict: int:add needs an [int], so a string like '8080' is converted with as:int first.
'Next port: {{ var:port | as:int | int:add(1) }}' | loom -Variables @{ port = '8080' }

# A variable can be set in one expression, and used in later ones.
'{{ var:name | string:split | array:get(0) | var("first") }}Hi {{ var:first }}!' | loom -Variables @{ name = 'John Smith' }

# Errors are thrown with a clear message.
try {
    '{{ var:port | int:add(1) }}' | loom -Variables @{ port = '8080' }
}
catch {
    "Error: $($_.Exception.Message)"
}
