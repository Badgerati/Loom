# template:include - path rules, per-call state, and rendering a partial.
#
# - State is in $context.Includes (New-LoomIncludeState, set per Invoke-Loom call): the allowed roots (the -Path
#   template's folder, plus Defaults.IncludePath, as full paths), the including template's folder (relative paths
#   resolve from it; a string template has none, so relative paths throw), the stack of templates being rendered (loop
#   detection), the level (each include is one level of Defaults.Depth), and a cache of each file's parsed statement
#   tree.
# - Resolve-LoomIncludePath rejects device paths and any ':' but a drive letter's, checks the GetFullPath result is
#   inside a root (with a trailing separator), and rejects any LinkType (symlink, junction, hard link) from the file up
#   to the root. Link checks can't be unit tests (tests don't write files), so check them by hand when changing them.
# - A partial is isolated: Invoke-LoomInclude swaps $context.Variables and $context.Scopes for new ones, holding only
#   the passed values, and restores them afterwards. So it can't see or change the parent's variables, and it has new
#   metadata, so no each:value. Pass everything with vars. Files are read as UTF-8.

function Get-LoomPathComparison {
    # Windows paths are case-insensitive, others are case-sensitive
    if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        return [System.StringComparison]::OrdinalIgnoreCase
    }

    return [System.StringComparison]::Ordinal
}

function Get-LoomPathComparer {
    if ([System.IO.Path]::DirectorySeparatorChar -eq '\') {
        return [System.StringComparer]::OrdinalIgnoreCase
    }

    return [System.StringComparer]::Ordinal
}

function Resolve-LoomIncludeFolder {
    param(
        [Parameter()]
        [AllowEmptyCollection()]
        [string[]]
        $Path
    )

    # full paths for the include folders - relative ones from PowerShell's current location, not .NET's
    $folders = foreach ($folder in $Path) {
        if ([string]::IsNullOrWhiteSpace($folder)) {
            continue
        }

        $full = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($folder)
        [System.IO.Path]::GetFullPath($full)
    }

    return , @($folders)
}

function New-LoomIncludeState {
    # the cache's keys are paths, so it compares them as the platform does, rather than always ignoring case like @{}
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseLiteralInitializerForHashtable', '')]
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [string]
        $TemplatePath
    )

    # the folders templates can be included from: the template's own folder, when it was loaded from a file, and the
    # context's include folders
    $roots = [System.Collections.Generic.List[string]]::new()
    $directory = $null

    if (![string]::IsNullOrEmpty($TemplatePath)) {
        $directory = [System.IO.Path]::GetDirectoryName($TemplatePath)
        $roots.Add($directory)
    }

    foreach ($folder in (Resolve-LoomIncludeFolder -Path $Context.Defaults.IncludePath)) {
        $roots.Add($folder)
    }

    # the templates being rendered, to find include loops - starting with the template itself
    $stack = [System.Collections.Generic.List[string]]::new()
    if (![string]::IsNullOrEmpty($TemplatePath)) {
        $stack.Add($TemplatePath)
    }

    return @{
        Roots     = $roots
        Directory = $directory
        Stack     = $stack
        Level     = 0
        Cache     = [hashtable]::new((Get-LoomPathComparer))
    }
}

function Get-LoomIncludeState {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context
    )

    # Invoke-Loom sets this up for each call, but a context used directly, such as with Invoke-LoomAst, may not have it
    if ($null -eq $Context.Includes) {
        $Context.Includes = New-LoomIncludeState -Context $Context
    }

    return $Context.Includes
}

function Test-LoomPathInFolder {
    param(
        [Parameter(Mandatory = $true)]
        [string]
        $Path,

        [Parameter(Mandatory = $true)]
        [string]
        $Folder
    )

    # compare with a trailing separator, so "C:\partials-other" isn't inside "C:\partials"
    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $prefix = $Folder.TrimEnd($separators) + [System.IO.Path]::DirectorySeparatorChar

    return $Path.StartsWith($prefix, (Get-LoomPathComparison))
}

function Resolve-LoomIncludePath {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $State,

        [Parameter()]
        [string]
        $Path
    )

    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "The 'template:include' action needs a path."
    }

    # device paths ("\\?\", "\\.\") skip the usual path rules, and a ":" anywhere but after a drive letter is an
    # alternate data stream ("header.txt:secret") or a drive-relative path ("C:header.txt")
    if ($Path -match '^[\\/]{2}[?.][\\/]') {
        throw "The include path '$($Path)' isn't allowed: device paths can't be included."
    }

    $colon = $Path.IndexOf(':')
    if (($colon -ge 0) -and (($colon -ne 1) -or ($Path -notmatch '^[a-zA-Z]:[\\/]') -or ($Path.IndexOf(':', 2) -ge 0))) {
        throw "The include path '$($Path)' isn't allowed: it can only have a ':' after a drive letter, such as 'C:\'."
    }

    # relative paths are from the folder of the template doing the including
    if (![System.IO.Path]::IsPathRooted($Path)) {
        if ([string]::IsNullOrEmpty($State.Directory)) {
            throw "The include path '$($Path)' is relative, but the template wasn't loaded from a file. Use Invoke-Loom -Path, or an absolute path inside -IncludePath."
        }

        $Path = [System.IO.Path]::Combine($State.Directory, $Path)
    }

    try {
        $fullPath = [System.IO.Path]::GetFullPath($Path)
    }
    catch {
        throw "The include path '$($Path)' isn't valid: $($_.Exception.Message)"
    }

    # the path must be inside an allowed folder - after ".." is resolved, so it can't climb out. the innermost folder
    # is used for the link check below
    $root = $null
    foreach ($folder in $State.Roots) {
        if ((Test-LoomPathInFolder -Path $fullPath -Folder $folder) -and (($null -eq $root) -or ($folder.Length -gt $root.Length))) {
            $root = $folder
        }
    }

    if ($null -eq $root) {
        if ($State.Roots.Count -eq 0) {
            throw "The template '$($fullPath)' can't be included: there are no include folders. Use Invoke-Loom -Path, or -IncludePath."
        }

        throw "The template '$($fullPath)' can't be included: it's outside the include folders."
    }

    # already checked during this call
    if ($State.Cache.ContainsKey($fullPath)) {
        return $fullPath
    }

    if (![System.IO.File]::Exists($fullPath)) {
        throw "The template '$($fullPath)' can't be included: it doesn't exist."
    }

    # no symbolic links, junctions or hard links between the folder and the file, as they could point anywhere
    $separators = [char[]]@([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $rootPath = $root.TrimEnd($separators)
    $current = $fullPath

    while (![string]::IsNullOrEmpty($current) -and !$current.TrimEnd($separators).Equals($rootPath, (Get-LoomPathComparison))) {
        $item = Get-Item -LiteralPath $current -Force -ErrorAction Stop
        if (![string]::IsNullOrEmpty($item.LinkType)) {
            throw "The template '$($fullPath)' can't be included: '$($current)' is a link ($($item.LinkType))."
        }

        $current = [System.IO.Path]::GetDirectoryName($current)
    }

    return $fullPath
}

function Invoke-LoomInclude {
    param(
        [Parameter(Mandatory = $true)]
        [hashtable]
        $Context,

        [Parameter()]
        [string]
        $Path,

        # the included template's variables - it can't see any others
        [Parameter()]
        [System.Collections.IDictionary]
        $Variables
    )

    $state = Get-LoomIncludeState -Context $Context
    $fullPath = Resolve-LoomIncludePath -State $state -Path $Path

    # a template that's already being rendered would include itself forever
    foreach ($rendering in $state.Stack) {
        if ($rendering.Equals($fullPath, (Get-LoomPathComparison))) {
            $loop = @($state.Stack) + $fullPath
            throw "The template '$($fullPath)' can't be included, as it would loop: $($loop -join ' -> ')"
        }
    }

    # each include is a level of nesting
    if (($state.Level + 1) -gt $Context.Defaults.Depth) {
        throw "The template '$($fullPath)' can't be included: includes are nested deeper than the maximum depth of $($Context.Defaults.Depth)."
    }

    # read and parse each template once per call - as UTF-8, as Windows PowerShell 5.1 reads files without a BOM as
    # ANSI. a ".loom" file is a script
    if (!$state.Cache.ContainsKey($fullPath)) {
        $template = [System.IO.File]::ReadAllText($fullPath, [System.Text.UTF8Encoding]::new($false))
        $asScript = ([System.IO.Path]::GetExtension($fullPath) -ieq '.loom')
        $state.Cache[$fullPath] = Get-LoomTemplateNode -Template $template -Context $Context -AsScript:$asScript
    }

    # the variables passed to it, copied so it can't change the dictionary
    $passed = ConvertTo-LoomVariableTable -Values $Variables

    # render it with only those variables, relative includes from its own folder, and no loop values (rendering starts
    # with new metadata)
    $parentVariables = $Context.Variables
    $parentScopes = $Context.Scopes
    $directory = $state.Directory

    $state.Stack.Add($fullPath)
    $state.Level++
    $state.Directory = [System.IO.Path]::GetDirectoryName($fullPath)
    $Context.Variables = $passed
    $Context.Scopes = [System.Collections.Generic.List[hashtable]]::new()

    try {
        return Invoke-LoomTemplate -Nodes $state.Cache[$fullPath] -Context $Context
    }
    finally {
        $Context.Variables = $parentVariables
        $Context.Scopes = $parentScopes
        $state.Directory = $directory
        $state.Level--
        $state.Stack.RemoveAt($state.Stack.Count - 1)
    }
}
