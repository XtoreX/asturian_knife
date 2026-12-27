# lang/en-EN.psd1
@{
    App = @{
        NeedPs51        = 'Windows PowerShell 5.1 or later is required.'
        BadConfig       = "config.json is not valid. Using default values.`r`n{0}"
        MissingCatalog  = 'Catalog not found: {0}'
        AdminMode       = 'Administrator'
        UserMode        = 'Standard user'
        TitleFormat     = '{0} - {1} [{2}]'
        OpenedLog       = 'Navaja opened ({0})'
        FatalError      = "Navaja error:`r`n{0}`r`n`r`n{1}"
    }
    UI = @{
        ColName         = 'Name'
        ColDesc         = 'Description'
        ColAdmin        = 'Admin'
        ColCategory     = 'Category'
        AllCategories   = '(All)'
        SearchLabel     = 'Search (Ctrl+F):'
        GroupByCat      = 'Group by category'
        FichaGroup      = 'Machine summary'
        FichaLoading    = 'Collecting data...'
        Yes             = 'Yes'
        StatusCount     = '{0} shortcuts shown of {1} available - {2}'
        Launched        = 'Launched: {0}'
        OpenedAccessLog = 'Opened shortcut: {0}'
        OpenError       = "Could not open '{0}'.`r`n{1}"
        CopiedCmd       = 'Command copied'
        CopiedFicha     = 'Summary copied'
        ElevateFailed   = 'Elevation cancelled or not allowed'
        BtnOpen         = 'Open'
        BtnOpenAdmin    = 'Open as administrator'
        BtnCopyCmd      = 'Copy command'
        BtnCopyFicha    = 'Copy summary'
        BtnRefreshFicha = 'Refresh summary'
        BtnElevate      = 'Restart as administrator'
        NavReportsEq    = 'System report'
        NavReportsNet   = 'Network report'
        NavEvents       = 'Events'
        NavTweaks       = 'Tweaks'
        NavCleanup      = 'Cleanup'
        NavActions      = 'Quick actions'
        NavDrivers      = 'Drivers'
        NavExtTools     = 'External tools'
    }
    Ficha = @{
        Unavailable     = 'unavailable'
        UptimeFormat    = '{0} d {1} h {2} min'
        DiskFormat      = 'Drive {0}  : {1:N1} GB free of {2:N1} GB ({3:P0} free)'
    }
}
