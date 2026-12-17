# Builds an nginx-style config with control statements: @foreach repeats a server block for each site, and @if adds
# lines only for some sites or environments. The template is in files/servers.template.conf.
# A statement alone on its line removes that whole line, so the output has no blank lines where the statements were.
# Run it from anywhere with: ./examples/Statements.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/servers.template.conf'

$variables = @{
    env   = 'prod'
    sites = @(
        @{ host = 'shop.example.com'; port = 443; tls = $true }
        @{ host = 'status.example.com'; port = 80; tls = $false }
    )
}

Invoke-Loom -Path $template -Variables $variables
