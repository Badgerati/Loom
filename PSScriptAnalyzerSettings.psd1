@{
    Severity            = @('Error', 'Warning', 'Information')
    IncludeDefaultRules = $true

    Rules               = @{
        PSReviewUnusedParameter = @{
            CommandsToTraverse = @(
                'Where-Object',
                'ForEach-Object'
            )
        }
    }

    ExcludeRules        = @(
        'PSUseShouldProcessForStateChangingFunctions',
        'PSUseProcessBlockForPipelineCommand',
        'PSReviewUnusedParameter'
    )
}