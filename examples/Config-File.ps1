# Generates a JSON config file for each environment, from one template.
# The template is in files/appsettings.template.json - open it alongside this script.
# Run it from anywhere with: ./examples/Config-File.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/appsettings.template.json'

# One set of variables per environment. Anything left out falls back to the template's defaults,
# for example dev doesn't set a database name or timeout.
$environments = [ordered]@{
    dev  = @{
        name        = 'Orders-API'
        environment = 'Development'
        debug       = $true
        hosts       = @('localhost')
        database    = @{ server = 'localhost' }
    }

    prod = @{
        name        = 'Orders-API'
        environment = 'Production'
        replicas    = 5
        hosts       = @('orders.example.com', 'api.example.com')
        database    = @{ server = 'sql.example.com'; name = 'orders_prod'; timeout = 60 }
    }
}

foreach ($environment in $environments.Keys) {
    "----- $($environment) -----"

    # -Path reads the template from a file.
    Invoke-Loom -Path $template -Variables $environments[$environment]

    # To write the result to a file instead, add -OutFile:
    # Invoke-Loom -Path $template -Variables $environments[$environment] -OutFile "./appsettings.$($environment).json"
}
