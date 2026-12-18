# Builds a status report from smaller, shared templates with template:include.
# The template is in files/status-report.template.txt, and includes the header, footer and service templates from
# files/partials. An included template only sees the variables passed to it, as a dictionary: either written out, such
# as <title: var:title>, or picked from the template's own variables with vars(["team", "email"]).
# A template loaded with -Path can include any template in its own folder and sub-folders; -IncludePath allows others.
# Run it from anywhere with: ./examples/Includes.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/status-report.template.txt'

$variables = @{
    title    = 'Weekly status'
    team     = 'Platform team'
    email    = 'platform@example.com'
    services = @(
        @{ name = 'orders-api'; status = 'healthy' }
        @{ name = 'billing-api'; status = 'degraded' }
        @{ name = 'search'; status = 'healthy' }
    )
}

Invoke-Loom -Path $template -Variables $variables
