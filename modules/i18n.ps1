$script:I18nDict = @{}
$script:I18nFallback = @{}
$script:I18nCulture = 'es-ES'

function Read-I18nFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return @{} }
    $dir = Split-Path -Parent $Path
    $name = Split-Path -Leaf $Path
    return Import-LocalizedData -BaseDirectory $dir -FileName $name
}

function Initialize-I18n {
    param(
        [string]$BaseDir,
        [string]$PreferredLang = 'auto',
        [string]$FallbackLang = 'en-EN'
    )
    $langDir = Join-Path $BaseDir 'lang'
    $target = $PreferredLang
    if ([string]::IsNullOrWhiteSpace($target) -or $target -eq 'auto') {
        $ui = [System.Globalization.CultureInfo]::CurrentUICulture.Name
        $target = if ($ui -like 'en*') { 'en-EN' } else { 'es-ES' }
    }
    $script:I18nCulture = $target
    $script:I18nFallback = Read-I18nFile (Join-Path $langDir "$FallbackLang.psd1")
    $script:I18nDict = Read-I18nFile (Join-Path $langDir "$target.psd1")
}

function Get-I18n {
    param(
        [Parameter(Mandatory)][string]$Key,
        [object[]]$Args
    )
    $parts = $Key.Split('.')
    $curr = $script:I18nDict
    foreach ($p in $parts) {
        if ($curr -is [hashtable] -and $curr.ContainsKey($p)) { $curr = $curr[$p] } else { $curr = $null; break }
    }
    if ($null -eq $curr) {
        $curr = $script:I18nFallback
        foreach ($p in $parts) {
            if ($curr -is [hashtable] -and $curr.ContainsKey($p)) { $curr = $curr[$p] } else { $curr = $null; break }
        }
    }
    $text = if ($null -ne $curr) { [string]$curr } else { "[i18n:$Key]" }
    if ($Args -and $Args.Count -gt 0) { return ($text -f $Args) }
    return $text
}
