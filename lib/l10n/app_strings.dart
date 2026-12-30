import 'dart:ui' as ui;

/// Supported UI languages in pmtOpen.
enum AppLocale {
  es('es', 'ES'),
  en('en', 'EN');

  final String code;
  final String shortLabel;
  const AppLocale(this.code, this.shortLabel);

  static AppLocale fromCode(String? code) {
    if (code != null && code.toLowerCase().startsWith('en')) {
      return AppLocale.en;
    }
    return AppLocale.es;
  }

  static AppLocale fromSystem() {
    final sys = ui.PlatformDispatcher.instance.locale.languageCode;
    return sys.toLowerCase().startsWith('en') ? AppLocale.en : AppLocale.es;
  }
}

/// Centralized English and Spanish UI copy for pmtOpen.
class AppStrings {
  final AppLocale locale;
  const AppStrings(this.locale);

  bool get isEs => locale == AppLocale.es;

  String get switchLanguageTooltip =>
      isEs ? 'Cambiar idioma (ES/EN)' : 'Switch language (ES/EN)';
  String get themeTooltip =>
      isEs ? 'Tema (Claro / Oscuro)' : 'Theme (Light / Dark)';
  String get themeSectionLabel => isEs ? 'Apariencia' : 'Appearance';
  String get themeSystemLabel => isEs ? 'Sistema' : 'System';
  String get themeLightLabel => isEs ? 'Claro' : 'Light';
  String get themeDarkLabel => isEs ? 'Oscuro' : 'Dark';

  // Connect screen tabs & headers
  String get tabTeleport => 'Teleport (--tunnel)';
  String get tabDirect => isEs ? 'Conexión directa' : 'Direct connection';
  String get tabSaved => isEs ? 'Guardadas' : 'Saved';

  // Saved connections
  String savedConnectionsCount(int count) =>
      isEs ? 'Guardadas ($count)' : 'Saved ($count)';
  String get noSavedConnectionsTitle =>
      isEs ? 'No hay conexiones guardadas' : 'No saved connections yet';
  String get noSavedConnectionsBody => isEs
      ? 'Guarda una configuración desde Teleport o Conexión directa para conectarte con un toque.'
      : 'Save a configuration from Teleport or Direct connection to connect with one tap.';
  String get saveConfigBtn => isEs ? 'Guardar' : 'Save';
  String get saveConnectionTitle =>
      isEs ? 'Guardar configuración' : 'Save configuration';
  String get connectionNameLabel =>
      isEs ? 'Nombre de la conexión' : 'Connection name';
  String get connectionSavedMsg =>
      isEs ? 'Configuración guardada' : 'Configuration saved';
  String get deleteConnectionTitle =>
      isEs ? 'Eliminar configuración' : 'Delete configuration';
  String deleteConnectionBody(String name) => isEs
      ? '¿Eliminar "$name" de las conexiones guardadas?'
      : 'Remove "$name" from saved connections?';
  String get deleteBtn => isEs ? 'Eliminar' : 'Delete';
  String get loadInFormTooltip =>
      isEs ? 'Cargar en formulario' : 'Load into form';
  String get teleportSessionRequiredError => isEs
      ? 'Inicia sesión en Teleport primero para usar esta conexión guardada.'
      : 'Sign in to Teleport first to use this saved connection.';
  String get savePasswordLabel =>
      isEs ? 'Guardar contraseña en el dispositivo' : 'Save password on device';
  String get enterPasswordTitle =>
      isEs ? 'Ingresar contraseña' : 'Enter password';

  // Teleport login
  String get teleportLoginTitle =>
      isEs ? 'Login de Teleport' : 'Teleport Login';
  String get with2faTotp => isEs ? 'Con 2FA (TOTP)' : 'With 2FA (TOTP)';
  String get passwordOnly => isEs ? 'Solo contraseña' : 'Password only';
  String get proxyLabel => 'Proxy (--proxy)';
  String get teleportUserLabel =>
      isEs ? 'Usuario Teleport (--user)' : 'Teleport User (--user)';
  String get passwordLabel => isEs ? 'Contraseña' : 'Password';
  String get otpLabel => isEs
      ? 'Código 2FA (Google Authenticator)'
      : '2FA Code (Google Authenticator)';
  String get signInTeleport =>
      isEs ? 'Iniciar sesión en Teleport' : 'Sign in to Teleport';

  // Active Teleport session
  String get refreshDbsTooltip =>
      isEs ? 'Actualizar BDs' : 'Refresh databases';
  String get logoutTeleportTooltip =>
      isEs ? 'Cerrar sesión Teleport' : 'Sign out of Teleport';
  String get logoutDialogTitle =>
      isEs ? 'Cerrar sesión de Teleport' : 'Sign out of Teleport';
  String get logoutDialogBody => isEs
      ? 'Tendrás que volver a ingresar tu contraseña y código 2FA.'
      : 'You will need to re-enter your password and 2FA code.';
  String get cancel => isEs ? 'Cancelar' : 'Cancel';
  String get signOut => isEs ? 'Cerrar sesión' : 'Sign out';

  // Teleport tunnel modes
  String get modeDbTunnel => isEs ? 'Túnel DB (--tunnel)' : 'DB Tunnel (--tunnel)';
  String get modeSshTunnel => isEs ? 'Túnel SSH (-L)' : 'SSH Tunnel (-L)';
  String get dbTunnelTitle => isEs
      ? 'Túnel DB Teleport (--tunnel, sin contraseña)'
      : 'Teleport DB Tunnel (--tunnel, passwordless)';
  String get dbTunnelHint => isEs
      ? 'Equivale a: tsh proxy db --tunnel --db-user=... --db-name=... <db>'
      : 'Equivalent to: tsh proxy db --tunnel --db-user=... --db-name=... <db>';
  String get teleportDbResource =>
      isEs ? 'Recurso DB Teleport' : 'Teleport DB Resource';
  String get dbUserFlagLabel =>
      isEs ? 'Usuario BD (--db-user)' : 'DB User (--db-user)';
  String get dbNameFlagLabel =>
      isEs ? 'Base de datos (--db-name)' : 'Database (--db-name)';
  String get connectWithTeleport =>
      isEs ? 'Conectar con Teleport (--tunnel)' : 'Connect via Teleport (--tunnel)';

  String get sshTunnelTitle => isEs
      ? 'Túnel SSH (-L) a RDS / Host remoto'
      : 'SSH Tunnel (-L) to RDS / Remote Host';
  String get sshTunnelHint => isEs
      ? 'Equivale a: tsh ssh -N -L <local>:<host>:<puerto> <user>@<nodo>'
      : 'Equivalent to: tsh ssh -N -L <local>:<host>:<port> <user>@<node>';
  String get sshUserLabel => isEs ? 'Usuario SSH' : 'SSH User';
  String get sshNodeLabel => isEs ? 'Nodo SSH' : 'SSH Node';
  String get remoteDbHostLabel =>
      isEs ? 'Host remoto BD' : 'Remote DB Host';
  String get portLabel => isEs ? 'Puerto' : 'Port';
  String get databaseLabel => isEs ? 'Base de datos' : 'Database';
  String get dbUserLabel => isEs ? 'Usuario BD' : 'DB User';
  String get dbPasswordLabel => isEs ? 'Contraseña BD' : 'DB Password';
  String get useSslToDb =>
      isEs ? 'Usar SSL/TLS hacia BD' : 'Use SSL/TLS to DB';
  String get openSshAndConnect =>
      isEs ? 'Abrir túnel SSH y conectar' : 'Open SSH tunnel & connect';

  String teleportDbsCount(int count) => isEs
      ? 'Bases de datos disponibles ($count)'
      : 'Available databases ($count)';
  String get noTeleportDbs => isEs
      ? 'No se encontraron bases de datos en este clúster.'
      : 'No databases found in this cluster.';
  String connectToDbTitle(String name) =>
      isEs ? 'Conectar a $name' : 'Connect to $name';
  String engineTunnelSubtitle(String engine) => isEs
      ? 'Motor: $engine · Modo --tunnel local'
      : 'Engine: $engine · Local --tunnel mode';
  String get openTunnelAndConnect =>
      isEs ? 'Abrir túnel y conectar' : 'Open tunnel & connect';

  // Direct connection
  String get userLabel => isEs ? 'Usuario' : 'Username';
  String get useSslLabel => isEs ? 'Usar SSL/TLS' : 'Use SSL/TLS';
  String get sslModeLabel => isEs ? 'Modo SSL/TLS' : 'SSL/TLS Mode';
  String get sslDisableLabel => isEs ? 'Sin SSL' : 'Off';
  String get sslRequireLabel => 'SSL';
  String get sslVerifyFullLabel => isEs ? 'Verificar CA' : 'Verify CA';
  String get sslRequireHint => isEs
      ? 'Cifra el tráfico sin validar la CA (útil para certificados autofirmados).'
      : 'Encrypts traffic without CA validation (useful for self-signed certs).';
  String get sslVerifyFullHint => isEs
      ? 'Cifra y valida certificado y hostname contra las CAs del sistema.'
      : 'Encrypts and verifies server certificate & hostname against system CAs.';
  String get mysqlSslNotice => isEs
      ? 'El driver MySQL cifra el tráfico pero no verifica la CA del servidor. Usa Teleport en redes no confiables.'
      : 'The MySQL driver encrypts traffic but does not verify the server CA. Use Teleport on untrusted networks.';
  String get connectBtn => isEs ? 'Conectar' : 'Connect';
  String get viewMockDemoBtn =>
      isEs ? 'Ver datos Mock (Demo)' : 'View Mock Data (Demo)';

  // Explorer screen
  String get switchToTableTooltip =>
      isEs ? 'Cambiar a vista tabla' : 'Switch to table view';
  String get switchToCardsTooltip =>
      isEs ? 'Cambiar a vista tarjetas' : 'Switch to card view';
  String get disconnectTooltip => isEs ? 'Desconectar' : 'Disconnect';
  String get reconnectTooltip =>
      isEs ? 'Reconectar sesión' : 'Reconnect session';
  String get reconnectedMsg =>
      isEs ? 'Conexión restablecida' : 'Connection restored';
  String get noConnectionToReconnect => isEs
      ? 'No hay una conexión previa para reconectar.'
      : 'No previous connection to reconnect.';
  String get insertBtn => isEs ? 'Insertar' : 'Insert';
  String get navTables => isEs ? 'Tablas' : 'Tables';
  String get navSql => 'SQL';

  String get tableLabel => isEs ? 'Tabla' : 'Table';
  String get selectTablePlaceholder =>
      isEs ? 'Seleccionar tabla...' : 'Select table...';
  String selectTableTitle(int count) =>
      isEs ? 'Seleccionar tabla ($count)' : 'Select table ($count)';
  String get searchTableHint =>
      isEs ? 'Buscar tabla...' : 'Search table...';
  String get noMatchingTables => isEs
      ? 'No hay tablas que coincidan.'
      : 'No matching tables found.';

  String get filterRecordsHint =>
      isEs ? 'Filtrar registros...' : 'Filter records...';
  String get sortTooltip =>
      isEs ? 'Ordenar (ORDER BY)' : 'Sort (ORDER BY)';
  String sortActiveTooltip(String col, bool asc) => isEs
      ? 'Orden: $col (${asc ? "ASC" : "DESC"})'
      : 'Order: $col (${asc ? "ASC" : "DESC"})';
  String get sortSheetTitle =>
      isEs ? 'Ordenar registros (ORDER BY)' : 'Sort records (ORDER BY)';
  String get clearSort => isEs ? 'Quitar orden' : 'Clear sort';
  String get ascLabel => isEs ? 'Ascendente (ASC)' : 'Ascending (ASC)';
  String get descLabel => isEs ? 'Descendente (DESC)' : 'Descending (DESC)';

  String visibleColsTooltip(int visible, int total) => isEs
      ? 'Columnas visibles ($visible/$total)'
      : 'Visible columns ($visible/$total)';
  String visibleColsTitle(int visible, int total) => isEs
      ? 'Columnas visibles ($visible/$total)'
      : 'Visible columns ($visible/$total)';
  String get allLabel => isEs ? 'Todas' : 'All';
  String get applyLabel => isEs ? 'Aplicar' : 'Apply';
  String get reloadTableTooltip =>
      isEs ? 'Recargar tabla' : 'Reload table';

  String get selectTablePrompt => isEs
      ? 'Selecciona una tabla para ver sus datos.'
      : 'Select a table to view its data.';
  String get noRowsToShow =>
      isEs ? 'Sin registros para mostrar.' : 'No records to display.';
  String rowNumberLabel(int n) => isEs ? 'Fila #$n' : 'Row #$n';
  String rowsFooter(int count, int offset, String? orderBy, bool asc, int ms) {
    final orderPart = orderBy != null ? ' · $orderBy ${asc ? "↑" : "↓"}' : '';
    return isEs
        ? '$count filas · offset $offset$orderPart ($ms ms)'
        : '$count rows · offset $offset$orderPart ($ms ms)';
  }

  String get noPkMessage => isEs
      ? 'Esta tabla no tiene Primary Key; usa la Consola SQL para actualizar.'
      : 'This table has no Primary Key; use the SQL Console to update.';
  String insertCompleted(int affected) => isEs
      ? 'INSERT completado ($affected fila/s)'
      : 'INSERT completed ($affected row/s)';
  String updateCompleted(int affected) => isEs
      ? 'UPDATE completado ($affected fila/s)'
      : 'UPDATE completed ($affected row/s)';
  String queryExecutedRows(int affected) => isEs
      ? 'Consulta ejecutada. Filas afectadas: $affected'
      : 'Query executed. Affected rows: $affected';

  // SQL Console
  String get sqlInputLabel => isEs
      ? 'Editor SQL'
      : 'SQL Editor';
  String get sqlHintComplex => isEs
      ? 'Escribe tu consulta SQL aquí...\nEj: SELECT u.id, COUNT(*) FROM users u GROUP BY u.id;'
      : 'Write your SQL query here...\nEx: SELECT u.id, COUNT(*) FROM users u GROUP BY u.id;';
  String get runSqlBtn => isEs ? 'Ejecutar SQL' : 'Run SQL';
  String get clearSqlTooltip => isEs ? 'Limpiar SQL' : 'Clear SQL';
  String get sqlSuggestionsLabel =>
      isEs ? 'Sugerencias' : 'Suggestions';
  String get sqlResultsPlaceholder => isEs
      ? 'Los resultados aparecerán aquí.'
      : 'Results will appear here.';
  String get formatSqlTooltip => isEs ? 'Formatear SQL' : 'Format SQL';
  String get sqlHistoryTooltip =>
      isEs ? 'Historial y favoritas' : 'History & favorites';
  String get sqlHistoryTitle =>
      isEs ? 'Historial de SQL' : 'SQL History';
  String get favoritesOnlyLabel =>
      isEs ? 'Solo favoritas' : 'Favorites only';
  String get noSqlHistory => isEs
      ? 'Aún no hay consultas en el historial.'
      : 'No queries in history yet.';
  String get clearHistoryBtn =>
      isEs ? 'Limpiar historial' : 'Clear history';
  String get favoriteTooltip => isEs ? 'Favorita' : 'Favorite';
  String get dangerousSqlTitle =>
      isEs ? 'Confirmar consulta SQL' : 'Confirm SQL query';
  String get dangerousSqlBody => isEs
      ? 'Esta consulta puede modificar o eliminar datos/estructura de forma irreversible. ¿Deseas ejecutarla?'
      : 'This query may irreversibly modify or delete data/schema. Do you want to run it?';
  String get runAnywayBtn => isEs ? 'Ejecutar' : 'Run anyway';

  // Schema, Cell viewer, Export, Delete row
  String get schemaTooltip =>
      isEs ? 'Estructura de tabla' : 'Table schema';
  String schemaTitle(String tableName) =>
      isEs ? 'Estructura · $tableName' : 'Schema · $tableName';
  String get exportTooltip => isEs ? 'Exportar datos' : 'Export data';
  String get exportCsvLabel => isEs ? 'Exportar CSV' : 'Export CSV';
  String get exportJsonLabel => isEs ? 'Exportar JSON' : 'Export JSON';
  String get copiedToClipboardMsg =>
      isEs ? 'Copiado al portapapeles' : 'Copied to clipboard';
  String get copyBtn => isEs ? 'Copiar' : 'Copy';
  String get cellDetailTitle => isEs ? 'Detalle de celda' : 'Cell detail';
  String get deleteRowBtn => isEs ? 'Eliminar fila' : 'Delete row';
  String get deleteRowConfirmTitle =>
      isEs ? 'Eliminar registro' : 'Delete record';
  String get deleteRowConfirmBody => isEs
      ? '¿Estás seguro de eliminar este registro de la tabla?'
      : 'Are you sure you want to delete this record from the table?';
  String deleteCompleted(int affected) => isEs
      ? 'DELETE completado ($affected fila/s)'
      : 'DELETE completed ($affected row/s)';

  // Full DB Schema & Relations visualizer
  String get fullSchemaTooltip =>
      isEs ? 'Esquema completo de BD' : 'Full DB schema';
  String get fullSchemaTitle =>
      isEs ? 'Esquema y Relaciones' : 'Schema & Relations';
  String get schemaTabTables => isEs ? 'Tablas' : 'Tables';
  String get schemaTabRelations => isEs ? 'Relaciones' : 'Relations';
  String get schemaTabDiagram => isEs ? 'Diagrama' : 'Diagram';
  String get noForeignKeysFound => isEs
      ? 'No se encontraron llaves foráneas (FK) en esta base de datos.'
      : 'No foreign keys (FK) found in this database.';
  String tablesAndRelationsSummary(int tables, int relations) => isEs
      ? '$tables tablas · $relations relaciones'
      : '$tables tables · $relations relations';

  // Row editor
  String get valuePlaceholder => isEs ? 'Valor' : 'Value';
  String get requiredFieldError =>
      isEs ? 'Campo obligatorio' : 'Required field';
  String get saveUpdateBtn =>
      isEs ? 'Guardar UPDATE' : 'Save UPDATE';
  String get executeInsertBtn =>
      isEs ? 'Ejecutar INSERT' : 'Run INSERT';

  // Responsive Explorer UI & Inspector
  String get connectedStatus => isEs ? 'Conectado' : 'Connected';
  String get insertRowBtn => isEs ? 'Insertar fila' : 'Insert row';
  String filtersBtn(int count) => isEs
      ? (count > 0 ? 'Filtros ($count)' : 'Filtros')
      : (count > 0 ? 'Filters ($count)' : 'Filters');
  String get columnsShort => isEs ? 'Columnas' : 'Columns';
  String get erShort => 'ER';
  String get exportShort => isEs ? 'Exportar' : 'Export';
  String get refreshShort => isEs ? 'Refrescar' : 'Refresh';
  String rowsCountBadge(int count) =>
      isEs ? '$count filas' : '$count rows';
  String get recordDetailsTitle =>
      isEs ? 'Detalles del Registro' : 'Record Details';
  String get copyJsonBtn => isEs ? 'Copiar JSON' : 'Copy JSON';
  String get jsonSectionLabel => 'JSON';
  String get metadataSectionLabel => 'Metadata';
  String get timestampSectionLabel => 'Timestamp';
  String get auditActorSectionLabel => 'Audit actor';
  String get fieldsSectionLabel => isEs ? 'Campos' : 'Fields';
  String get editRowBtn => isEs ? 'Editar fila' : 'Edit row';
  String get closeTooltip => isEs ? 'Cerrar' : 'Close';
  String get sessionOptionsTooltip =>
      isEs ? 'Opciones de sesión' : 'Session options';
  String get tableOptionsTooltip =>
      isEs ? 'Opciones de tabla' : 'Table options';
  String get sqlOptionsTooltip => isEs ? 'Opciones SQL' : 'SQL options';
  String languageOptionLabel(String nextCode) =>
      isEs ? 'Cambiar idioma ($nextCode)' : 'Switch language ($nextCode)';
  String showingRowsFooter(int count, int offset, int ms) => isEs
      ? 'Mostrando $count filas · Offset $offset · Consulta: $ms ms'
      : 'Showing $count rows · Offset $offset · Query: $ms ms';
}
