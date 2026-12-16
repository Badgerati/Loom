# Builds a status report from smaller, shared templates with template:include.
# The template is in files/status-report.template.txt, and includes the header, footer and service templates from
# files/partials - passing each service to partials/service.txt as a variable.
# A template loaded with -Path can include any template in its own folder and sub-folders; -IncludePath allows others.
# Run it from anywhere with: ./examples/Includes.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/status-report.template.txt'

# Included templates see the same variables as the template that includes them.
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
