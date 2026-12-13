# Generates an XML web.config from environment variables, with defaults for any that aren't set.
# The template is in files/web.template.config - open it alongside this script.
# Run it from anywhere with: ./examples/Web-Config.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/web.template.config'

# With no environment variables set, every value comes from the template's defaults.
'----- defaults -----'
Invoke-Loom -Path $template

# Environment variables are read with env:<name>. They're always strings, so the template uses
# as:int to turn LOOM_EXAMPLE_CACHE_MINUTES into a number, before multiplying it into seconds.
$env:LOOM_EXAMPLE_ENV = 'Production'
$env:LOOM_EXAMPLE_API_URL = 'https://api.example.com'
$env:LOOM_EXAMPLE_CACHE_MINUTES = '30'

try {
    "`n----- production -----"
    Invoke-Loom -Path $template
}
finally {
    # tidy up the environment variables set above
    Remove-Item -Path 'Env:LOOM_EXAMPLE_ENV', 'Env:LOOM_EXAMPLE_API_URL', 'Env:LOOM_EXAMPLE_CACHE_MINUTES' -ErrorAction Ignore
}
