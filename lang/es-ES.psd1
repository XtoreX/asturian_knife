# lang/es-ES.psd1
@{
    App = @{
        NeedPs51        = 'Se necesita Windows PowerShell 5.1 o superior.'
        BadConfig       = "config.json no es válido. Se usan los valores por defecto.`r`n{0}"
        MissingCatalog  = 'No se encuentra el catálogo: {0}'
        AdminMode       = 'Administrador'
        UserMode        = 'Usuario estándar'
        TitleFormat     = '{0} - {1} [{2}]'
        OpenedLog       = 'Navaja abierta ({0})'
        FatalError      = "Error en Navaja:`r`n{0}`r`n`r`n{1}"
    }
    UI = @{
        ColName         = 'Nombre'
        ColDesc         = 'Descripción'
        ColAdmin        = 'Admin'
        ColCategory     = 'Categoría'
        AllCategories   = '(Todas)'
        SearchLabel     = 'Buscar (Ctrl+F):'
        GroupByCat      = 'Separar por categorías'
        FichaGroup      = 'Ficha del equipo'
        FichaLoading    = 'Recopilando datos...'
        Yes             = 'Sí'
        StatusCount     = '{0} accesos mostrados de {1} disponibles - {2}'
        Launched        = 'Lanzado: {0}'
        OpenedAccessLog = 'Acceso abierto: {0}'
        OpenError       = "No se ha podido abrir '{0}'.`r`n{1}"
        CopiedCmd       = 'Comando copiado'
        CopiedFicha     = 'Ficha copiada'
        ElevateFailed   = 'Elevación cancelada o no permitida'
        BtnOpen         = 'Abrir'
        BtnOpenAdmin    = 'Abrir como administrador'
        BtnCopyCmd      = 'Copiar comando'
        BtnCopyFicha    = 'Copiar ficha'
        BtnRefreshFicha = 'Actualizar ficha'
        BtnElevate      = 'Reiniciar como administrador'
        NavReportsEq    = 'Informe del equipo'
        NavReportsNet   = 'Informe de red'
        NavEvents       = 'Eventos'
        NavTweaks       = 'Tweaks'
        NavCleanup      = 'Limpieza'
        NavActions      = 'Acciones rápidas'
        NavDrivers      = 'Drivers'
        NavExtTools     = 'Herramientas externas'
    }
    Ficha = @{
        Unavailable     = 'no disponible'
        UptimeFormat    = '{0} d {1} h {2} min'
        DiskFormat      = 'Disco {0}  : {1:N1} GB libres de {2:N1} GB ({3:P0} libre)'
    }
}
