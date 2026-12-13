# Generates a docker-compose YAML file, with ports and environment variables built from lists.
# The template is in files/docker-compose.template.yml - open it alongside this script.
# Run it from anywhere with: ./examples/Docker-Compose.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/docker-compose.template.yml'

$variables = @{
    service = 'Orders'
    image   = 'example/orders-api'
    tag     = '1.4.2'
    ports   = @(8080, 8443)

    # An ordered dictionary keeps the environment variables in this order. The template loops over
    # its keys with dict:keys, and looks up each value with dict:get(each:value).
    env     = [ordered]@{
        ASPNETCORE_ENVIRONMENT = 'Production'
        LOG_LEVEL              = 'Warning'
        CACHE_SECONDS          = '300'
    }
}

# Each foreach in the template returns an array, which Loom writes one item per line.
Invoke-Loom -Path $template -Variables $variables
