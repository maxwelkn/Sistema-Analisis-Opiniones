# Base analítica: modelo y carga de dimensiones

`AnalisisOpinionesDW` es independiente de `AnalisisOpinionesClientes`. El modelo contiene cinco dimensiones y una tabla de hechos. Las cargas de dimensiones y hechos toman los datos de la base transaccional.

## Requisitos y ejecución

Se comprobó SQL Server 17.0.1145.4 con `sqlcmd` y autenticación integrada. Se necesita una cuenta autorizada para crear bases y tablas. Los archivos se crean en las rutas predeterminadas de datos y log de la instancia, donde la cuenta del servicio SQL Server debe tener permiso de escritura. Revisar espacio disponible: los cuatro archivos reservan aproximadamente 256 MB iniciales, además del espacio de operación.

Desde la raíz del proyecto, ajustar el servidor y ejecutar en orden:

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/01_crear_base_analitica.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/02_crear_tablas.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/03_verificar_modelo.sql
```

Comprobar el código de salida de cada comando antes de continuar; `-b` devuelve error al proceso si falla SQL. En SSMS, ejecutar cada archivo por separado y detenerse ante errores. No requieren modo SQLCMD ni variables SQLCMD. Ejecutarlos fuera de una transacción previa.

| Archivo | Operación |
| --- | --- |
| `01_crear_base_analitica.sql` | Crea base, archivos y grupos si la base no existe; si existe, verifica su configuración sin cambiarla. |
| `02_crear_tablas.sql` | Crea tablas, índices, restricciones y miembros técnicos en una transacción; al repetirse verifica el contrato de esquema v1. |
| `03_verificar_modelo.sql` | Verifica y muestra archivos, grupos, índices, LOB, PK, FK, CHECK, conteos y miembros técnicos, sin escribir datos. |
| `04_pruebas_integridad.sql` | Ejecuta 32 escenarios válidos e inválidos con registros temporales y rollback. |
| `05_vistas_analiticas.sql` | Crea o actualiza nueve vistas de indicadores; no modifica tablas ni carga filas. |
| `06_consultas_indicadores.sql` | Consulta indicadores y rankings, identificados con las preguntas de la actividad. Solo lectura. |
| `07_pruebas_indicadores.sql` | Comprueba cálculos con datos sintéticos y rollback; requiere una base sin opiniones y claves de prueba libres. |
| `08_cargar_dimensiones.sql` | Carga de forma transaccional los miembros de las dimensiones y emite un resumen tras confirmar. |
| `09_verificar_dimensiones.sql` | Concilia los miembros esperados y muestra conteos y muestras de las dimensiones. Solo lectura. |
| `10_preparar_carga_hechos.sql` | Crea la vista de extracción, el TVP y los procedimientos de hechos. |
| `11_verificar_hechos.sql` | Concilia hechos, claves foráneas, valores y conteos. Solo lectura. |
| `12_simular_indice_extraccion.sql` | Compara planes reales y revierte el índice temporal de extracción. |

La creación de la base y sus archivos es independiente de la transacción de tablas. Si falla el segundo archivo, la base puede quedar creada sin tablas: revisar el fallo y repetir los pasos, sin eliminar o recrear automáticamente la base.

## Almacenamiento esperado

| Grupo o archivo | Uso |
| --- | --- |
| `PRIMARY` | Archivo primario `AnalisisOpinionesDW_Primary` |
| `FG_Dimensiones`, predeterminado | Archivo `AnalisisOpinionesDW_Dimensiones`; cinco dimensiones y todos sus índices |
| `FG_Hechos` | Archivo `AnalisisOpinionesDW_Hechos`; HechoOpinion, índices y texto largo de Comentario |
| Log, fuera de filegroups | Archivo `AnalisisOpinionesDW_Log` |

Todos los archivos comienzan con 64 MB y crecimiento fijo de 64 MB. El tamaño inicial es una configuración para esta práctica, ajustable antes de la creación. Se usan `.mdf`/`.ndf` para datos y `.ldf` para log; los archivos físicos y respaldos no se publican.

Autogrowth queda como contingencia local, sin reemplazar la planificación y supervisión del espacio. Esto adapta la recomendación del material de clase de desactivarlo y ampliar archivos manualmente. Varios grupos sobre un SSD no demuestran una mejora de velocidad. No se configura RAID, particionamiento, tempdb ni otras bases.

## Esquema y reejecución

Tablas: `DimProducto`, `DimCliente`, `DimFecha`, `DimFuente`, `DimClasificacion` y `HechoOpinion`. Hay seis PK y cinco FK; la FK hacia fuente también exige que su canal coincida con el de la opinión.

Las dimensiones tienen índices agrupados por clave interna. HechoOpinion tiene PK no agrupada, índice agrupado por `FechaKey, OpinionKey` e índice por `ProductoKey, FechaKey` que incluye clasificación y puntaje. Proporcionan acceso por fecha y producto, sin atribuirles una mejora medida.

Identificadores de origen y valores controlados usan `Latin1_General_100_BIN2` para distinguir códigos y exigir los valores acordados. Las inserciones requieren las opciones de sesión del índice filtrado y las columnas calculadas: ANSI_NULLS, ANSI_PADDING, ANSI_WARNINGS, ARITHABORT, CONCAT_NULL_YIELDS_NULL y QUOTED_IDENTIFIER activadas; NUMERIC_ROUNDABORT desactivada. Los scripts ya las establecen.

La primera creación registra una huella SHA-256 de columnas, cálculos, identidades, valores predeterminados, índices, grupos, CHECK y FK en `ETL_ModeloAnalitico_v1`, una propiedad de base. Las siguientes ejecuciones comparan el esquema actual con ella. Las filas y los últimos valores consumidos de IDENTITY no forman parte de esa huella. No alterar la propiedad para eludir la comprobación.

Una estructura sin marca, incompleta o diferente requiere una migración revisada: no se reparan columnas, índices ni restricciones automáticamente. Un cambio intencional futuro del esquema deberá actualizar expresamente ese contrato. El primer script verifica el almacenamiento por separado.

## Pruebas y resultados comprobados

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/04_pruebas_integridad.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/01_crear_base_analitica.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/02_crear_tablas.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/03_verificar_modelo.sql
```

Los 32 escenarios del archivo `04` comprueban hechos individuales del mismo cliente/producto/día, identificadores por canal, cliente desconocido, puntajes NULL y extremos, año bisiesto, asignación real de LOB, duplicados, referencias ausentes, incoherencias de fuente/canal y fecha, textos vacíos y reglas de catálogos. Son pruebas del esquema, no de la carga ETL ni de las fórmulas analíticas.

Las pruebas se detienen si sus claves o fechas reservadas ya existen, sin borrarlas. Cada caso revierte su transacción. Pueden consumir valores de IDENTITY aun con rollback; no asumir continuidad ni asociación con claves de origen. Revisar las claves de prueba antes de ejecutarlas sobre una base con datos operativos.

El 30 de octubre de 2026 se comprobaron creación, reejecución y 32 pruebas con SQL real. En una prueba controlada adicional se deshabilitó `CK_DimProducto_Textos`: la reejecución devolvió 51213; se restauró con `WITH CHECK CHECK` y la reejecución volvió a aprobar. Las cinco FK y los CHECK quedaron habilitados y confiables.

Al terminar la verificación inicial del modelo se observaron cero productos, fechas, fuentes y opiniones; un cliente técnico con clave 0 y cuatro clasificaciones (Pendiente, Positiva, Negativa y Neutra). No son registros de origen ni opiniones cargadas. Los conteos y huellas SHA-256 de datos y objetos transaccionales coincidieron antes y después.

## Consultas de indicadores

Después de crear y verificar las tablas, ejecutar:

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/05_vistas_analiticas.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/06_consultas_indicadores.sql
```

Las vistas agregan los hechos directamente por nivel. No almacenan resultados ni requieren refresco. El archivo `05` usa CREATE OR ALTER para actualizar sus definiciones; puede repetirse sin insertar datos. La huella v1 del archivo `02` sigue protegiendo las tablas, sus índices y restricciones; no incluye estas vistas.

| Vista | Uso |
| --- | --- |
| `vw_IndicadoresGenerales` | Total, puntajes, satisfacción y sentimientos del conjunto almacenado |
| `vw_IndicadoresProducto` | Métricas por producto, con suma y cantidad de puntajes para comparar promedios |
| `vw_IndicadoresFuente` | Métricas por fuente de origen y canal |
| `vw_IndicadoresCanal` | Comparación de los tres canales |
| `vw_IndicadoresCliente` | Comentarios y encuestas por cliente; desconocido identificado por separado |
| `vw_TendenciaMensual` | Año y mes |
| `vw_TendenciaTrimestral` | Año y trimestre |
| `vw_TendenciaProductoMensual` | Producto, año y mes |
| `vw_DistribucionClasificacion` | Cuatro estados, incluidos Pendiente y estados con cero comentarios |

`06_consultas_indicadores.sql` resuelve las preguntas Q01-Q10, Q13, Q15-Q16 y Q18-Q21. Estos códigos son referencias locales al orden de las 21 preguntas, no identificadores oficiales del profesor. Q01 cuenta opiniones aceptadas y almacenadas, no intentos ni rechazos de una ejecución ETL. Q11/Q12 siguen pendientes de datos de segmentación; Q14 necesita eventos/campañas y una relación verificable; Q17 es NLP opcional no implementado. El script informa esos límites sin inventar resultados.

El promedio considera exclusivamente los puntajes disponibles. El porcentaje de satisfacción es `100 × puntajes 4 o 5 / opiniones puntuadas`; este umbral es una definición adoptada para la entrega. Los porcentajes de sentimientos usan todas las opiniones del grupo como denominador y muestran cobertura y pendientes. Ninguna pendiente se convierte en Neutra ni se deduce sentimiento a partir del puntaje.

Sin opiniones, el resumen general devuelve conteos cero y porcentajes/promedios NULL. Sin puntajes, promedio y satisfacción son NULL. Las vistas agrupadas muestran grupos con opiniones; no crean periodos ni ganadores ficticios. El calendario incluye año para no mezclar meses de años diferentes. LAG compara periodos observados: si hay meses sin datos, no equivale necesariamente al mes inmediatamente anterior.

Los porcentajes se muestran con cuatro decimales y los promedios con seis. El redondeo puede hacer que porcentajes mostrados no sumen exactamente 100. Los rankings por conteo conservan empates con TOP WITH TIES. Los de promedio y proporción negativa comparan numeradores y denominadores antes de redondear, usando multiplicación decimal, para evitar falsos empates. No sumar porcentajes ni promediar promedios para calcular otro nivel: consultar la vista del nivel correspondiente o agregar los hechos.

Para comprobar los cálculos en la base de práctica sin opiniones:

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/07_pruebas_indicadores.sql
```

Se verificaron 49 comprobaciones con SQL real el 30 de octubre de 2026: base vacía, grupos sin puntaje, todo pendiente, mezcla de canales, fuentes distintas, desconocidos, empates, años diferentes, tendencias y ponderación con muestras desiguales. Un escenario de precisión usa 4001 hechos temporales para comprobar valores que se muestran iguales tras el redondeo. También se ejecutaron las consultas originales del archivo `06` dentro de escenarios temporales y se verificaron los ganadores y empates observados.

El archivo `07` se detiene si hay opiniones o claves/fechas reservadas ocupadas; no limpia datos existentes. Sus inserciones, actualizaciones y borrados actúan sobre el escenario temporal dentro de la transacción, que se revierte por completo. Puede consumir valores de IDENTITY. SQL Server puede emitir el aviso de NULL omitido por una agregación: es esperable al contar y promediar datos opcionales; ANSI_WARNINGS permanece activado.

Tras las pruebas, las huellas de datos del DW coincidieron con las previas y quedaron cero opiniones. También coincidieron conteos y huellas de datos/objetos de la base transaccional. Las tablas conservan su contrato v1, índices y restricciones verificados. Estas pruebas del 30 de octubre usaron datos sintéticos y se ejecutaron antes de la carga de dimensiones.

## Entregables de modelado

Se prepararon por separado un DER en PDF horizontal A3, con fuentes editables SVG y Mermaid, y un documento breve de cuatro páginas en DOCX/PDF. El DER se contrastó con los metadatos reales: seis tablas, 33 columnas, cinco relaciones, claves compuestas y distribución en filegroups. El documento explica estructura, normalización, relaciones, almacenamiento, indicadores y las preguntas que necesitan datos adicionales.

Se revisaron las cinco páginas finales mediante imágenes renderizadas. El documento se exportó con Word como alternativa porque el renderizador no encontró LibreOffice. Las copias de los scripts de creación incluidas con los entregables se comprobaron idénticas a los archivos `01` y `02` de esta carpeta. Estos artefactos se entregan aparte del código; no se enlazan archivos locales desde el repositorio.

Los tres tipos de entregables de la actividad están preparados, con las limitaciones de datos ya descritas. Los entregables de modelado corresponden al diseño y a su comprobación de octubre. La carga posterior de dimensiones se documenta en la siguiente sección.

## Carga de las dimensiones

La carga toma `AnalisisOpinionesClientes` como fuente y escribe en `AnalisisOpinionesDW`. Ejecutar los scripts `01` y `02` para disponer del modelo y comprobar su contrato. Se requiere lectura de Clientes, Productos, FuenteDatos y Opiniones en el origen, y lectura e inserción en las dimensiones de destino. Usar una sesión dedicada sin transacciones abiertas.

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/08_cargar_dimensiones.sql
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/09_verificar_dimensiones.sql
```

| Dimensión | Regla de carga |
| --- | --- |
| DimProducto | Copia código externo, nombre y categoría de Productos. |
| DimCliente | Copia código externo y nombre de Clientes. Conserva el cliente técnico con clave 0. Los atributos de segmentación sin datos quedan en NULL para clientes nuevos. |
| DimFecha | Crea una fila por día distinto observado en Opiniones. La clave entera usa AAAAMMDD. Año, trimestre, mes y día son columnas calculadas. |
| DimFuente | Carga pares únicos de código de fuente y canal utilizados por Opiniones, con el tipo de FuenteDatos. |
| DimClasificacion | Verifica el catálogo instalado por el esquema. Clave 0 para Pendiente, 1 para Positiva, 2 para Negativa y 3 para Neutra. |

El script 08 toma un bloqueo de aplicación y usa una transacción serializable para ejecutar una sola carga a la vez y mantener estable el conjunto leído. Conserva las filas existentes, omite coincidencias y revierte toda la carga si encuentra atributos de origen distintos para una clave existente o si se produce un error SQL. El resumen se emite después de confirmar la transacción. La carga no actualiza atributos ni borra filas. HechoOpinion y la base fuente se conservan.

El script 09 compara claves y atributos esperados por dimensión, devuelve los conteos y muestra ejemplos sin correos, nombres de clientes ni comentarios. Los totales del DW incluyen cualquier miembro preexistente. La comparación informa como faltantes o diferentes los registros esperados que no están representados y falla si el indicador supera cero.

### Resultados en SQL Server

El 25 de noviembre de 2026 se comprobaron la primera ejecución, la reejecución y la lectura posterior mediante sqlcmd en SQL Server 17.0.1155.3.

| Dimensión | Insertadas en primera ejecución | Reutilizadas en primera ejecución | Total comprobado |
| --- | ---: | ---: | ---: |
| DimProducto | 200 | 0 | 200 |
| DimCliente | 500 | 1 | 501 |
| DimFecha | 202 | 0 | 202 |
| DimFuente | 5 | 0 | 5 |
| DimClasificacion | 0 | 4 | 4 |

La reejecución insertó cero filas. La comparación arrojó cero faltantes o diferencias en las cinco dimensiones y HechoOpinion quedó con cero filas. Una copia local del script con un error inducido después de las inserciones y antes de COMMIT devolvió los conteos iniciales. SQL Server puede consumir valores de IDENTITY incluso si se revierte la transacción. Las cuatro tablas fuente conservaron sus conteos y huellas SHA-256, y el contrato del esquema estrella v1 se verificó después de la carga.

## Carga inicial e incremental de hechos

La consola ejecuta la carga de `HechoOpinion` con `Microsoft.Data.SqlClient` y la variable de proceso `ETL_SQL_CONNECTION`. Ambas bases deben estar en la misma instancia. La conexión debe poder leer el origen, ejecutar los procedimientos del DW y usar el tipo `dbo.LoteHechoOpinion`. Se requiere SQL Server 2022 o posterior para la conciliación con `IS DISTINCT FROM`.

Con la base transaccional poblada y las dimensiones cargadas mediante `08`, ejecutar desde la raíz:

```powershell
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/10_preparar_carga_hechos.sql
dotnet run --project src/ETL.Consola -c Release -- --cargar-hechos
sqlcmd -S 'lpc:.' -E -b -f 65001 -i database/analitica/11_verificar_hechos.sql
```

Si se utiliza una cuenta limitada, conceder lectura en las cuatro tablas transaccionales, `EXECUTE` en los dos procedimientos y permisos `EXECUTE` y `REFERENCES` en el tipo de tabla. Los permisos de la verificación directa y de la simulación de índices pueden asignarse a una cuenta distinta.

`ExtraerCambiosHechoOpinion` valida las claves y resuelve las cinco dimensiones a partir de una vista con JOIN. Una opinión se identifica por canal y código de origen. El cliente realmente ausente y la clasificación pendiente usan 0 en sus respectivas dimensiones. Se mantiene el puntaje NULL de origen. SQL compara los atributos del hecho y devuelve a C# únicamente las filas nuevas o modificadas, junto con el total evaluado. La comparación del texto usa longitud y bytes para distinguir también espacios finales o cambios de mayúsculas.

ETL.DAL empaqueta el resultado en un parámetro de tabla (TVP). `CargarLoteHechoOpinion` actualiza los hechos diferentes mediante `UPDATE` e inserta las claves nuevas mediante `INSERT`. La transacción serializable y un bloqueo de aplicación cubren desde la extracción hasta la confirmación. Si no hay cambios, se omite el envío de un lote. La consola muestra el resultado tras confirmar. Si la confirmación no es verificable, se debe conciliar antes de repetir. Los hechos ya almacenados que pierdan su fila de origen se señalan en la conciliación y se conservan.

### Índices y plan real

| Base | Índice y DDL |
| --- | --- |
| AnalisisOpinionesClientes | `PK_Opiniones` es el índice agrupado que se observó en el recorrido. `UX_Opiniones_Origen` garantiza unicidad por `Canal, IdExterno`. Ambos se definen en `database/01_crear_base_datos.sql`. |
| AnalisisOpinionesDW | `UQ_HechoOpinion_Origen` permite buscar por `CanalOrigen, IdOpinionOrigen`, y `CX_HechoOpinion_Fecha` accede a los atributos almacenados. Ambos se definen en `02_crear_tablas.sql`. La clave primaria del TVP se define en `10_preparar_carga_hechos.sql`. |

Para reproducir la simulación, ejecutar `12_simular_indice_extraccion.sql` en una sesión dedicada de SSMS con permisos de DDL y de SHOWPLAN en ambas bases. El script devuelve los planes de ejecución reales y estadísticas de E/S con y sin un índice de cobertura temporal. Su transacción revierte el índice. Ejecutarlo después de la carga y fuera de otras transacciones. El optimizador usó el índice temporal en la consulta principal, con las mismas 11 lecturas lógicas de Opiniones que al recorrer el índice agrupado. Por eso se conservó el índice vigente. El plan de escritura buscó las filas por `UQ_HechoOpinion_Origen` y recorrió el TVP con sus dos filas de prueba.

Sin marca de cambios en origen, SQL Server examina el historial para compararlo. La reducción verificada corresponde a filas transferidas y escritas en el DW. La simulación usa el conjunto académico y sus lecturas no representan un ensayo de alto volumen.

### Resultados comprobados

| Ejecución | Origen | Transferidas | Insertadas | Actualizadas | Sin cambios |
| --- | ---: | ---: | ---: | ---: | ---: |
| Inicial | 406 | 406 | 406 | 0 | 0 |
| Reejecución | 406 | 0 | 0 | 0 | 406 |
| Incremental controlada | 407 | 2 | 1 | 1 | 405 |

La prueba incremental invocó los mismos procedimientos por separado en una transacción de prueba y revirtió su estado. Se comprobó también la reversión tras un error inducido después de escribir. La verificación final mostró 406 hechos (200 Web, 200 RedSocial, 6 Encuesta), cero faltantes o diferentes, cero hechos sin origen y cinco claves foráneas confiables. Los datos del origen y de las dimensiones conservaron sus huellas SHA-256.
