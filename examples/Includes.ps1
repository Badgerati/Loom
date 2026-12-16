# Builds a status report from smaller, shared templates with template:include.
# The template is in files/status-report.template.txt, and includes files/partials/header.txt and footer.txt.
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
        @{ name = 'orders-api' }
        @{ name = 'billing-api' }
        @{ name = 'search' }
    )
}

Invoke-Loom -Path $template -Variables $variables
