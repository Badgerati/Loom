# Builds an order confirmation email from a text template, using loops and conditions.
# The template is in files/order-email.template.txt - open it alongside this script.
# Run it from anywhere with: ./examples/Email.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

$template = Join-Path $PSScriptRoot 'files/order-email.template.txt'

# The template reads nested values from these hashtables with dict:get.
$customer = @{
    name    = 'John Smith'
    member  = $true
    address = "1 Loom Lane`nWeaverton`nWV1 2AB"
}

$order = @{
    id       = 1042
    total    = 42.97
    discount = 'SPRING10'
    items    = @(
        @{ name = 'Wool scarf'; quantity = 1 }
        @{ name = 'Cotton socks'; quantity = 3 }
    )
}

# The template:
# - loops over the items with foreach, building a line for each one;
# - uses ternary to say "It" or "They", and to pick a message for members;
# - only mentions the discount code, after the total, when there is one;
# - falls back to a default shop name, as $shop isn't passed in.
Invoke-Loom -Path $template -Variables @{ customer = $customer; order = $order }

"`n----- without a discount, and not a member -----`n"

$customer.member = $false
$order.Remove('discount')
$order.items = @(@{ name = 'Linen shirt'; quantity = 1 })
$order.total = 24.99

Invoke-Loom -Path $template -Variables @{ customer = $customer; order = $order; shop = 'Threads & Co' }
