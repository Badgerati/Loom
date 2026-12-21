# FizzBuzz, written entirely in a Loom template - a tour of ranges, loops and logic.
# Run it from anywhere with: ./examples/Fizz-Buzz.ps1

Import-Module (Join-Path $PSScriptRoot '../src/Loom.psd1') -Force

# Expressions can span several lines, which helps with longer ones like this:
# - int:range(n) creates the numbers 1 to n;
# - foreach runs the expression for each number, available as each:value;
# - int:mod(3) | eq(0) checks whether the number divides by 3;
# - and(...) checks both conditions, and ternary(a, b) picks a value - nesting them gives the four outcomes.
$template = @'
{{ int:range(var:count) |
    foreach(
        and(each:value | int:mod(3) | eq(0), each:value | int:mod(5) | eq(0)) | ternary('FizzBuzz',
            each:value | int:mod(3) | eq(0) | ternary('Fizz',
                each:value | int:mod(5) | eq(0) | ternary('Buzz', each:value)
            )
        )
    ) |
    array:join(', ')
}}
'@

$template | Invoke-Loom -Variables @{ count = 20 }
