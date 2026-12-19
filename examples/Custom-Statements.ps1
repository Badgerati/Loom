# Adds custom control statements: one that retries a section, with a branch for when it keeps failing, and one that
# indents a section. They're used in a template the same way as the built-in @if and @foreach.
# Run it from anywhere with: ./examples/Custom-Statements.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Custom statements live in a collection of your own, and templates write its name, such as "@acme.retry".
$context = New-LoomContext | Register-LoomCollection -Name 'acme' -PassThru
$acme = $context | Get-LoomCollection -Name 'acme'

# An action that only works on the third call, standing in for something unreliable.
$state = @{ Calls = 0 }
$acme | Register-LoomNamespace -Name 'status'
$context | Get-LoomNamespace -Collection 'acme' -Name 'status' | Register-LoomAction -Name 'read' -Type Property -ScriptBlock {
    $state.Calls++
    if ($state.Calls -lt 3) {
        throw 'The status is not ready.'
    }

    "ready after $($state.Calls) calls"
}.GetNewClosure()

# -ArgumentType sets the rules for the statement's argument, and a -Default makes it optional. -Branch adds another
# section to the block. Invoke-LoomBody returns a section as text, and whatever the script block returns is output.
$acme | Register-LoomStatement -Name 'retry' -ArgumentType (New-LoomArgumentType -Type ([int]) -Default 3) -Branch (
    New-LoomStatementBranch -Name 'failed'
) -ScriptBlock {
    for ($i = 0; $i -lt $Loom.Arguments[0]; $i++) {
        try {
            return Invoke-LoomBody -Loom $Loom -Index $i -NewScope
        }
        catch {
            Write-Verbose "Attempt $($i + 1) failed: $($_)"
        }
    }

    Invoke-LoomBody -Loom $Loom -Branch 'failed'
}

$acme | Register-LoomStatement -Name 'indent' -ArgumentType (New-LoomArgumentType -Type ([int])) -ScriptBlock {
    $padding = ' ' * $Loom.Arguments[0]
    (Invoke-LoomBody -Loom $Loom) -replace '(?m)^(?=.)', $padding
}

$template = @'
services:
{{ @acme.indent 2 }}
{{ @for name in var:services }}
- {{ var:name }}
{{ @end }}
{{ @end }}
{{ @acme.retry 2 }}
status: {{ acme.status:read }}
{{ @failed }}
status: unknown
{{ @end }}
{{ @acme.retry }}
status: {{ acme.status:read }}
{{ @end }}
'@

# The first retry gives up after 2 attempts, and the second gets the status on the next call.
$template | Invoke-Loom -Context $context -Variables @{ services = @('orders', 'billing') }
