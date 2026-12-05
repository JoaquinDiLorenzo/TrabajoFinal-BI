# Roadmap de implementación — Observatorio de Perfiles Territoriales

Grupo 10 · versión del 5/12/2026 · **Este archivo es la única versión del roadmap.** Antes de editarlo, `git pull`; nunca reemplazarlo con una copia guardada aparte.

El proyecto se arma en 9 fases secuenciales, del 1/12 al 8/12, y se presenta el 9/12.

> **Estado al 5/12/2026:** fases 0 a 7 cerradas y verificadas en dos máquinas. `main.kjb` carga todo desde cero en 8 segundos, se puede repetir sin cambios y los 21 controles de calidad dan OK. Próxima: Fase 8 (tableros de Grafana).

Cada fase deja algo funcionando que la siguiente necesita. No hay que saltear fases ni empezar una antes de que la anterior cumpla su criterio de "Hecho cuando".

## Cómo usar este roadmap con un agente de IA

**Qué darle al agente al empezar.** Cuatro cosas, en este orden:

1. Este roadmap.
2. La propuesta aprobada (`Propuesta_de_Trabajo_Final.pdf`), que va en `docs/` del repo.
3. El diccionario de datos (`docs/diccionario_datos.md`). Es la fuente de verdad sobre qué significa cada columna: **varios nombres de campo dicen lo contrario de lo que miden** (por ejemplo `H_AGUA_RED` cuenta hogares *sin* agua de red).
4. Acceso a la carpeta del repo, con los `.dbf` ya copiados en `data/raw/` (paso manual de la Fase 1).

**Cómo pedirle el trabajo.** Una fase por vez. Por ejemplo: *"Leé el roadmap y el diccionario. Ejecutá la Fase 2 completa. Al terminar, corré los chequeos de 'Hecho cuando' y decime qué pasos manuales me tocan"*. Cuando una fase cierra, se hace commit antes de pasar a la siguiente.

**Etiquetas que usa este documento:**

- **\[AGENTE\]**: lo puede hacer un agente con acceso a la terminal y al repo. Por ejemplo: escribir SQL, archivos de configuración, CSV de referencia, documentación, correr `docker compose` o `psql`.
- **\[MANUAL\]**: lo tiene que hacer una persona. Por ejemplo: instalar programas, armar transformaciones en Spoon (la interfaz gráfica de PDI), diseñar paneles en Grafana, grabar el video.
- **\[MANUAL + AGENTE\]**: la persona lo hace en una interfaz gráfica y el agente da la especificación o revisa el resultado.

**Sobre PDI y los agentes.** Un agente no puede manejar Spoon. Hay dos caminos:

- **A (recomendado):** la persona arma cada transformación en Spoon siguiendo la especificación paso a paso de este roadmap, y el agente revisa el `.ktr` guardado.
- **B:** el agente genera el XML del `.ktr` y la persona lo abre en Spoon para validarlo y probarlo. Es más rápido pero falla más, porque el XML de PDI es extenso y frágil.

**Regla de oro.** Ninguna fase se da por cerrada hasta que pasan sus chequeos de "Hecho cuando". Los valores esperados están en el Anexo A y salen de procesar los datos reales.

## Qué construimos y qué ya está decidido

Un Data Warehouse en PostgreSQL, cargado con PDI, que integra tres tablas del Censo 2022 con las proyecciones de población 2010-2025 del INDEC. Sobre esa base se calcula un índice de condiciones de vida para los 527 departamentos, que se muestra en Grafana con perfiles de ponderación.

**Decisiones tomadas después de la propuesta aprobada:**

| Tema | Decisión | Motivo |
| --- | --- | --- |
| API del INDEC | Se descarta. La reemplaza `ProyeccionesDepartamento_2010-2025` | El token nunca llegó |
| Formato de entrada | Shapefiles (se lee el `.dbf` con el paso XBase input de PDI), no CSV | Así vienen los datos. Las coordenadas ya están como columnas |
| Infraestructura | Todo local: Docker (PostgreSQL + Grafana) + PDI instalado | Dos Mac y una Windows; Docker iguala los entornos |
| Códigos de departamento | Tabla de equivalencias 2022 → 2010 (20 filas) | CABA, Chascomús/Lezama y Tierra del Fuego cambiaron de código |
| D1: NBI | Fuera del índice. Se usa como contexto (P3, P4 y ficha) | Ya contiene hacinamiento y asistencia escolar: se contaría dos veces |
| D2: Desocupación | Fuera del índice. Se documenta como hallazgo | Se correlaciona poco con el resto y es más alta en zonas urbanas educadas |
| D3: Sexo | Tabla de hechos de estructura poblacional (departamento × sexo × grupo de edad) | Permite pirámides por departamento |
| D4: Normalización | Puntaje z sin ponderar por población: cada departamento cuenta igual | Si no, el conurbano domina la media |
| D5: Carga de dimensiones | SCD Tipo 2 con el paso *Dimension lookup/update* (Búsqueda/Actualización en dimensión). Las dimensiones no se borran entre corridas; solo se vacían los hechos. Los hechos buscan las claves con el mismo paso en modo solo lectura, por fecha del hecho | Corrección de la cátedra en la Práctica 4: cargar dimensiones con Table output sobre una clave autoincremental las renumera en cada corrida y no permite manejar SCD |

**Las 6 preguntas, ajustadas a los datos disponibles:**

1. ¿Cómo se ordenan los 527 departamentos y cuánto cambia el ranking según el perfil de ponderación? `RANK()` sobre el índice de cada perfil.
2. ¿Qué departamentos tienen perfiles desparejos? Diferencia entre los puntajes de dos dimensiones del mismo departamento.
3. **(Reformulada)** ¿Los departamentos con más carencias crecen más rápido? Tasa de crecimiento anual 2010-2025 (proyecciones) por quintil de % de NBI 2022 con `NTILE(5)`.
4. ¿Qué provincias son más desiguales por dentro? Máximo menos mínimo del % de NBI entre los departamentos de cada provincia.
5. ¿Dónde se concentra el envejecimiento? % de 70 años y más con `RANK()`.
6. **(Recuperada)** ¿Qué departamentos ganan o pierden población? Tasa anual 2010-2025, clasificada en decrece (menor a 0%), estable (0 a 0,5%) o crece (mayor a 0,5%).

**Extensión ya validada:** comparar la población proyectada para 2022 con la que contó el Censo 2022. En 103 departamentos la diferencia supera el 10%.

## Arquitectura y estructura del repositorio

Todo corre en la máquina de cada integrante. PostgreSQL y Grafana van en Docker y PDI corre instalado. Grafana nunca calcula: solo lee vistas del esquema `mart` con un usuario de solo lectura.

```mermaid
flowchart TB
  subgraph F["Fuentes (carpeta data/)"]
    RAW["data/raw: 4 archivos .dbf<br/>Personas, Hogares, Empleo, Proyecciones"]
    REF["data/ref: 6 CSV de referencia<br/>equivalencias, regiones, indicadores, perfiles, edad, sexo"]
  end
  subgraph P["PDI: etl/main.kjb ejecuta todo en este orden"]
    direction LR
    P1["Crear tablas y vaciar hechos<br/>00 a 02b.sql"] --> P2["Staging<br/>5 .ktr"] --> P3["Dimensiones<br/>3 .ktr"] --> P4["Hechos<br/>3 .ktr"] --> P5["Vistas y control<br/>03, 04, 99.sql"]
  end
  subgraph DB["PostgreSQL 16 (contenedor Docker)"]
    direction LR
    STG["stg<br/>datos crudos por radio"] --> DW["dw<br/>6 dimensiones (SCD 2), 3 hechos"] --> MART["mart<br/>vistas del índice y las 6 preguntas"]
  end
  subgraph G["Grafana 11 (contenedor Docker)"]
    direction LR
    T1["Índice"] ~~~ T2["Desigualdad"] ~~~ T3["Demografía"] ~~~ T4["Metodología"]
  end
  F -- "XBase input y CSV file input" --> P
  P -- "Table output y entradas SQL" --> DB
  DB -- "SELECT con el usuario grafana_ro" --> G
```

El esquema `dw` (resaltado) es el Data Warehouse propiamente dicho; `stg` es la zona de trabajo del ETL y `mart` la capa de presentación.

**Bus matrix** (la herramienta de Kimball para ver qué dimensiones comparte cada proceso). `dim_departamento` y `dim_tiempo` son las dimensiones conformadas que unen las estrellas. `dim_indicador` y `dim_perfil_ponderacion` son auxiliares: las usan las vistas del índice, no las tablas de hechos.

| Tabla de hechos | Grano | Departamento | Tiempo | Sexo | Grupo de edad |
| --- | --- | --- | --- | --- | --- |
| `fact_censo_depto` | departamento × año censal (2022) | Sí | Sí | — | — |
| `fact_poblacion_depto` | departamento × año (2010 a 2025) | Sí | Sí | — | — |
| `fact_estructura_poblacion` | departamento × año censal × sexo × grupo de edad | Sí | Sí | Sí | Sí |

**Estructura del repositorio** (la crea el agente en la Fase 1):

```
tabi-observatorio/
├── README.md
├── docker-compose.yml
├── .env.example
├── docker/initdb/01_roles.sql
├── data/
│   ├── raw/              no se versiona: los 4 .dbf
│   └── ref/              6 CSV de referencia
├── sql/                  00_schemas … 02b_vaciar_hechos, 03 y 04 (mart), 90_reset_dw (manual), 99_validaciones
├── etl/
│   ├── main.kjb
│   ├── jobs/             carga_staging, carga_dimensiones, carga_hechos
│   └── transformations/
│       ├── stg/          5 .ktr
│       └── dw/           6 .ktr
├── grafana/
│   ├── provisioning/     datasources/ y dashboards/
│   └── dashboards/       4 JSON
├── scripts/              run_etl.sh y run_etl.bat
├── docs/                 propuesta, diccionario, decisiones, hallazgos, roadmap
└── logs/                 no se versiona
```

## Cronograma y dependencias

El plan entra justo en 8 días, con el código congelado el lunes 7/12 a la noche. Si una fase se atrasa más de medio día, se aplica el orden de recorte de la sección de riesgos.

```mermaid
gantt
  title Las 9 fases entran en 8 días y el miércoles 9 se presenta
  dateFormat YYYY-MM-DD
  axisFormat %d/%m
  section Base
  Fase 0 Decisiones            :done, f0, 2026-12-01, 1d
  Fase 1 Entorno local         :done, f1, 2026-12-01, 2d
  Fase 2 Referencias y DDL     :done, f2, 2026-12-02, 1d
  section ETL con PDI
  Fase 3 Staging               :done, f3, 2026-12-02, 2d
  Fase 4 Dimensiones           :done, f4, 2026-12-03, 1d
  Fase 5 Hechos y job          :done, f5, 2026-12-04, 1d
  section Análisis y comunicación
  Fase 6 Vistas mart (SQL)     :done, f6, 2026-12-05, 1d
  Fase 7 Validaciones          :done, f7, 2026-12-05, 1d
  Fase 8 Grafana               :f8, 2026-12-06, 2d
  Fase 9 Relato y demo         :f9, 2026-12-07, 2d
  Presentación en clase        :milestone, crit, pres, 2026-12-09, 0d
```

Las dependencias que no se pueden saltear: el DDL (Fase 2) antes de cualquier transformación; las dimensiones (Fase 4) antes de los hechos, porque los hechos buscan sus claves; `fact_censo_depto` antes de `fact_poblacion_depto`, porque reparte con la población del censo; y las vistas (Fase 6) antes de Grafana. Lo que sí se puede hacer en paralelo: mientras una persona arma transformaciones en Spoon (Fases 3 a 5), el agente puede ir escribiendo y probando el SQL de la Fase 6 contra los datos de staging.

## Fase 0 — Confirmar indicadores y pesos (confirmada)

**Confirmada el 2/12/2026:** los indicadores, los perfiles y los umbrales de abajo quedan tal como están. Todo esto vive en dos CSV de referencia (Fase 2), así que cambiar de idea después solo exige editar el CSV y volver a correr el ETL.

**\[MANUAL\] Revisar y confirmar la lista de indicadores.** Es la propuesta por defecto. El signo indica si un valor alto es bueno (+1) o malo (−1).

| Código | Indicador | Dimensión | Signo | En el índice |
| --- | --- | --- | --- | --- |
| VIV\_HACINAMIENTO | % hogares con hacinamiento | Vivienda | −1 | Sí |
| VIV\_SIN\_AGUA\_RED | % hogares sin agua de red | Vivienda | −1 | Sí |
| VIV\_SIN\_CLOACA | % hogares sin cloaca | Vivienda | −1 | Sí |
| VIV\_SIN\_AGUA\_VIVIENDA | % hogares sin agua dentro de la vivienda | Vivienda | −1 | No (opcional) |
| VIV\_SIN\_DESCARGA | % hogares con inodoro sin descarga | Vivienda | −1 | No (opcional) |
| EDU\_SECUNDARIO | % de 18+ con secundario completo o más | Educación | +1 | Sí |
| EDU\_UNIVERSITARIO | % de 18+ con universitario completo | Educación | +1 | Sí |
| EDU\_SIN\_INSTRUCCION | % de 18+ sin instrucción | Educación | −1 | Sí |
| EDU\_ASISTENCIA\_13\_17 | % de 13 a 17 que asiste a la escuela | Educación | +1 | Sí |
| EDU\_COMPUTADORA | % hogares con computadora | Educación | +1 | Sí |
| TRA\_EMPLEO | Tasa de empleo (ocupados / población de 14+) | Trabajo | +1 | Sí |
| TRA\_SIN\_COBERTURA | % población sin cobertura de salud | Trabajo | −1 | Sí |
| TRA\_DESOCUPACION | Tasa de desocupación | Trabajo | −1 | No (hallazgo, D2) |
| CTX\_NBI | % hogares con NBI | Contexto | −1 | No (contexto, D1) |
| CTX\_70\_MAS | % población de 70 años y más | Contexto | — | No (P5) |

**\[MANUAL\] Confirmar los perfiles de ponderación:**

| Perfil | Vivienda | Educación | Trabajo |
| --- | --- | --- | --- |
| Equilibrado | 0,3333 | 0,3333 | 0,3334 |
| Social | 0,50 | 0,30 | 0,20 |
| Laboral | 0,20 | 0,30 | 0,50 |
| Capital humano | 0,20 | 0,50 | 0,30 |

**\[MANUAL\] Confirmar los umbrales de la pregunta 6:** decrece menos de 0% anual, estable de 0 a 0,5%, crece más de 0,5%.

**Hecho cuando:** las tres tablas están confirmadas o corregidas y anotadas en `docs/decisiones.md` (Fase 1).

## Fase 1 — Entorno local (cerrada el 2/12)

Al terminar esta fase, cualquiera de los tres puede clonar el repo, levantar PostgreSQL y Grafana con un comando y conectarse desde Spoon.

**1.1 \[MANUAL\] Instalar herramientas** en cada máquina:

- Docker Desktop (Mac y Windows). En Windows, con el backend WSL 2.
- Git.
- PDI (ya instalado). Verificar que Spoon abre. En Mac se abre con Java 17 forzado (`PENTAHO_JAVA_HOME`): ver [`SETUP.md`](../SETUP.md), paso 5.
- Opcional: DBeaver o pgAdmin para mirar la base, y VS Code.

**1.2 \[AGENTE\] Crear la estructura del repo** que figura en la sección "Arquitectura y estructura del repositorio":

- `.gitignore` que excluya `data/raw/`, `.env`, `*.log` y archivos del sistema (`.DS_Store`, `Thumbs.db`).
- `README.md` con qué es el proyecto, requisitos y cómo correrlo (se completa en la Fase 9).
- `docs/decisiones.md` con las decisiones de la Fase 0 y de la sección "Qué construimos".
- Copiar el diccionario de datos a `docs/diccionario_datos.md` y la propuesta a `docs/`.

**1.3 \[MANUAL\] Copiar los datos.** Del zip `indec`, copiar solo estos cuatro archivos `.dbf` a `data/raw/` (el XBase input de PDI no necesita los `.shp`):

- `IndicadoresPersonas_2022.dbf` (64 MB)
- `IndicadoresHogares_2022.dbf` (54 MB)
- `Censo2022.dbf` (37 MB)
- `ProyeccionesDepartamento_2010-2025.dbf` (menos de 1 MB)

No se suben a Git: pesan demasiado y son datos de origen. Cada integrante los copia en su máquina.

**1.4 \[AGENTE\] Escribir la configuración de Docker:**

- `.env.example` (se versiona) y `.env` (no se versiona) con `PG_PORT=5432`, `PG_DB=tabi`, `PG_USER=tabi`, `PG_PASSWORD=tabi`, `GF_ADMIN_PASSWORD=admin`.
- `docker-compose.yml` con dos servicios:
  - `postgres`: imagen `postgres:16`, puerto `${PG_PORT}:5432`, volumen con nombre para los datos, y `docker/initdb/` montado en `/docker-entrypoint-initdb.d`.
  - `grafana`: imagen `grafana/grafana-oss` (versión 11), puerto `3000:3000`, `grafana/provisioning/` montado en `/etc/grafana/provisioning` y `grafana/dashboards/` en `/var/lib/grafana/dashboards`.
- `docker/initdb/01_roles.sql`: crea el usuario de solo lectura `grafana_ro`, que usa Grafana. Los permisos sobre los esquemas se dan en la Fase 2.
- `grafana/provisioning/datasources/postgres.yml`: fuente de datos PostgreSQL con host `postgres:5432` (nombre del servicio dentro de la red de Docker), base `tabi`, usuario `grafana_ro`, uid fijo `tabi-dw`.
- `grafana/provisioning/dashboards/dashboards.yml`: carga todo lo que haya en `/var/lib/grafana/dashboards`, en una carpeta "Observatorio".

**1.5 \[MANUAL\] Levantar y probar:** `docker compose up -d`, después `docker compose ps` (los dos servicios en estado *running*). Entrar a `http://localhost:3000` con `admin` y la contraseña del `.env`, y comprobar en Connections → Data sources que la fuente `tabi-dw` conecta.

Si en una máquina ya hay un PostgreSQL usando el puerto 5432, poner `PG_PORT=5433` en su `.env` y en su `kettle.properties` (paso siguiente).

**1.6 \[MANUAL\] Configurar PDI con variables.** Crear o editar `kettle.properties`:

- Mac: `/Users/<usuario>/.kettle/kettle.properties`
- Windows: `C:\Users\<usuario>\.kettle\kettle.properties`

```
TABI_HOME=/ruta/absoluta/al/repo
DW_HOST=localhost
DW_PORT=5432
DW_DB=tabi
DW_USER=tabi
DW_PASSWORD=tabi
```

En Windows, la ruta de `TABI_HOME` va con barras normales (`C:/Users/.../tabi-observatorio`). Reiniciar Spoon después de editar el archivo. Con estas variables, las transformaciones no tienen rutas ni contraseñas fijas y funcionan igual en las tres máquinas.

**1.7 \[MANUAL\] Crear la conexión en Spoon.** Nueva transformación → pestaña View → Database connections → New:

- Nombre: `dw` (exactamente así; todas las transformaciones la usan con ese nombre).
- Tipo PostgreSQL, acceso Native (JDBC).
- Host `${DW_HOST}`, base `${DW_DB}`, puerto `${DW_PORT}`, usuario `${DW_USER}`, contraseña `${DW_PASSWORD}`.
- Botón Test. Después, clic derecho → Share, para que aparezca en todas las transformaciones nuevas.

**Hecho cuando:**

- [x] `docker compose ps` muestra `postgres` y `grafana` corriendo.
- [x] Grafana abre y la fuente `tabi-dw` da OK.
- [x] Spoon conecta a `dw` con el botón Test.
- [x] Los cuatro `.dbf` están en `data/raw/` y Git no los muestra en `git status`.
- [x] Commit: `fase 1: entorno local`.

**Resultado (2/12):** todas las pruebas pasaron en la Mac de Joaquín. Además de lo planeado, se agregó [`SETUP.md`](../SETUP.md) con la guía de instalación probada, incluidos los problemas encontrados y su solución.

## Fase 2 — Archivos de referencia y DDL (cerrada el 2/12, revisada el 3/12)

Al terminar esta fase existen las tablas vacías de los esquemas `stg` (staging) y `dw` (estrellas), y los CSV que alimentan las dimensiones chicas. Es todo trabajo de agente: no hace falta Spoon.

**Estrategia de carga (corregida según la devolución de la Práctica 4):**

- **Staging (`stg`):** se borra y se recarga completo en cada corrida. Es zona de trabajo, no guarda historia.
- **Dimensiones (`dw.dim_*`):** **no se borran nunca entre corridas.** Son SCD Tipo 2 y las carga el paso *Dimension lookup/update* de PDI: si un atributo cambia, cierra la versión vigente (`fecha_hasta`) y crea una nueva (`version + 1`); si no cambió, no inserta nada. Las claves subrogadas no se renumeran. La excepción es `dim_tiempo`, que es generada y estática (Insert/Update).
- **Hechos (`dw.fact_*`):** se vacían (`02b_vaciar_hechos.sql`) y se recargan completos en cada corrida, buscando las claves de las dimensiones por la fecha del hecho.
- **Vistas (`mart`):** se recrean en cada corrida; no tienen datos propios.

Por qué Tipo 2 si el censo es estático: es lo que pide la cátedra, y además los departamentos sí cambian (Chascomús y Lezama, Río Grande y Tolhuin son divisiones reales). En la demo se puede mostrar cambiando un peso en `perfiles.csv` y viendo aparecer la versión 2 del perfil.

**2.1 \[AGENTE\] Archivos de referencia en `data/ref/`** (se versionan; el contenido exacto de los dos primeros está en el Anexo B):

| Archivo | Columnas | Filas |
| --- | --- | --- |
| `equivalencias_codigos.csv` | `cod_depto_2022, cod_depto_2010, tipo_cambio` | 20 (solo los departamentos que cambian) |
| `regiones.csv` | `cod_provincia, provincia, region` | 24 |
| `indicadores.csv` | `codigo, nombre, dimension, sentido, en_indice, numerador, denominador, descripcion` | 15 (tabla de la Fase 0) |
| `perfiles.csv` | `perfil, descripcion, peso_vivienda, peso_educacion, peso_trabajo, orden` | 4 (tabla de la Fase 0) |
| `grupos_edad.csv` | `codigo, grupo, edad_min, edad_max, gran_grupo, orden` | 8: `0A3, 4A5, 6A12, 13A17, 18A29, 30A54, 55A69, 70A` |
| `sexos.csv` | `codigo, sexo` | 2: `M` Mujer, `V` Varón |

Todos en UTF-8, separados por coma, con encabezado. En `indicadores.csv`, `en_indice` vale `Sí` o `No` y `sentido` vale `1` o `-1`.

**2.2 \[AGENTE\] `sql/00_schemas.sql`:** crea el esquema `stg` si no existe.

**2.3 \[AGENTE\] `sql/01_staging.sql`:** borra y crea las tablas de staging. Los nombres van en minúscula y en castellano; la correspondencia con los campos del `.dbf` se hace en la Fase 3.

- `stg.personas_radio`: `redcode` (PK), `cod_provincia`, `provincia`, `cod_depto`, `departamento`, `latitud`, `longitud`, `superficie_km2`, `p_total`, `m_total`, `v_total`, `p_a17`, `p_18a`, `p_13a17`, `p_70a`, los 8 grupos de edad de mujeres (`m_0a3` … `m_70a`) y los 8 de varones (`v_0a3` … `v_70a`), `p18a_sin_i`, `p18a_secun`, `p18a_unive`, `p1317_asis`, `p_cobertur`, `p_cobert_1`, `p_cobert_2`.
- `stg.hogares_radio`: `redcode` (PK), `cod_depto`, `h_total`, `h_nbi`, `h_hacinami`, `h_agua_red`, `h_agua_viv`, `h_cloaca`, `h_cadena`, `h_computad`.
- `stg.empleo_radio`: `redcode` (PK), `cod_depto`, `total_pobl`, `activos`, `ocupados`, `desocupado`, `inactivos`.
- `stg.proyeccion_depto_anio`: `cod_depto_2010`, `departamento`, `provincia`, `anio`, `poblacion` (PK `cod_depto_2010, anio`). Formato largo: una fila por departamento y año.
- `stg.ref_equivalencias` y `stg.ref_regiones`: copias de los dos CSV, para poder usarlos en joins SQL.

**2.4 \[AGENTE\] `sql/02_dw.sql`:** es idempotente y **no borra `dw`**: crea el esquema y las tablas solo si no existen (`CREATE … IF NOT EXISTS`), inserta la fila 0 de cada dimensión solo si falta (`ON CONFLICT DO NOTHING`) y acomoda las secuencias. El esquema `mart` sí se borra y se recrea (`DROP SCHEMA … CASCADE`), porque solo tiene vistas. Al final da `USAGE` y `SELECT` a `grafana_ro` sobre `dw` y `mart` (incluidos `ALTER DEFAULT PRIVILEGES` para las vistas que se crean después).

Dos scripts más:

- `sql/02b_vaciar_hechos.sql`: `TRUNCATE` de las tres tablas de hechos. Lo corre `main.kjb` en cada carga.
- `sql/90_reset_dw.sql`: borra `dw` y `mart` completos. **No** está en el job: se usa a mano solo cuando cambia el DDL o para empezar de cero (se pierde la historia de las dimensiones).

**Columnas SCD Tipo 2** en todas las dimensiones salvo `dim_tiempo`: `version` (integer, 1 por defecto), `fecha_desde` (timestamp, `1900-01-01` por defecto) y `fecha_hasta` (timestamp, `9999-12-31` por defecto = versión vigente). La clave subrogada es `serial` y la unicidad es **clave natural + `fecha_desde`** (no la clave natural sola, porque puede haber varias versiones).

Dimensiones (todas con clave subrogada entera y una fila 0 "Desconocido" insertada por el propio script; todas menos `dim_tiempo` llevan además `version`, `fecha_desde` y `fecha_hasta`):

- `dw.dim_departamento`: `departamento_key` (`serial`), `cod_depto` (natural, código 2022; único junto con `fecha_desde`), `departamento`, `cod_provincia`, `provincia`, `region`, `cod_depto_2010`, `tipo_cambio_codigo` (Sin cambio, Recodificación CABA, División, Recodificación), `crecimiento_heredado` (Sí/No), `latitud`, `longitud`, `superficie_km2`, `cantidad_radios`, `rango_poblacion` (Menos de 10 mil, 10 a 50 mil, 50 a 200 mil, Más de 200 mil).
- `dw.dim_tiempo`: `tiempo_key` (= el año, sin subrogada, como recomienda Kimball para fechas), `anio`, `es_anio_censal` (Sí/No), `quinquenio` (2010-2014, 2015-2019, 2020-2024, 2025-2029).
- `dw.dim_sexo`: `sexo_key`, `codigo`, `sexo`.
- `dw.dim_grupo_edad`: `grupo_edad_key`, `codigo`, `grupo` (texto legible: "0 a 3 años"), `edad_min`, `edad_max`, `gran_grupo`, `orden`.
- `dw.dim_indicador`: `indicador_key`, `codigo` (natural), `nombre`, `dimension`, `sentido`, `en_indice`, `numerador`, `denominador`, `descripcion`.
- `dw.dim_perfil_ponderacion`: `perfil_key`, `perfil` (natural), `descripcion`, `peso_vivienda`, `peso_educacion`, `peso_trabajo`, `orden`, con un `CHECK` de que los tres pesos suman 1 (tolerancia 0,001).

Hechos (solo conteos aditivos; ningún porcentaje se guarda, todos se calculan en `mart`):

- `dw.fact_censo_depto`, grano **departamento × año censal**, PK `(departamento_key, tiempo_key)`. Medidas: `poblacion_total`, `poblacion_mujeres`, `poblacion_varones`, `poblacion_0_17`, `poblacion_18_mas`, `poblacion_13_17`, `poblacion_70_mas`, `pob18_sin_instruccion`, `pob18_secundario_completo`, `pob18_universitario_completo`, `pob13_17_asiste`, `pob_con_obra_social`, `pob_solo_cobertura_estatal`, `pob_sin_cobertura`, `hogares_total`, `hogares_nbi`, `hogares_hacinamiento`, `hogares_sin_agua_red`, `hogares_sin_agua_vivienda`, `hogares_sin_cloaca`, `hogares_sin_descarga`, `hogares_con_computadora`, `pob_14_mas`, `activos`, `ocupados`, `desocupados`, `inactivos`.
- `dw.fact_poblacion_depto`, grano **departamento × año** (2010 a 2025), PK `(departamento_key, tiempo_key)`. Medidas: `poblacion_proyectada` (numeric, puede tener decimales por la asignación) y `factor_asignacion` (1 salvo en departamentos divididos).
- `dw.fact_estructura_poblacion`, grano **departamento × año censal × sexo × grupo de edad**, PK de las cuatro claves. Medida: `poblacion`.

**2.5 \[AGENTE\] Probar los scripts** contra el contenedor: `docker compose exec -T postgres psql -U tabi -d tabi -v ON_ERROR_STOP=1 -f -` pasándole cada archivo en orden (00, 01, 02). Más adelante los va a ejecutar el job de PDI; acá se corren a mano solo para validarlos.

**Hecho cuando:**

- [x] Los scripts 00, 01, 02 y 02b corren dos veces seguidas sin error (son idempotentes) y la segunda vez no borran nada de `dw`.
- [x] Existen 6 tablas en `stg`, 9 en `dw`, y cada dimensión tiene solo su fila 0.
- [x] `grafana_ro` puede hacer `SELECT` sobre `dw.dim_departamento` y no puede hacer `INSERT`.
- [x] Los 6 CSV están en `data/ref/` y abren bien en una planilla.
- [x] Commit: `fase 2: referencias y DDL`.

**Resultado (2/12):** los scripts se probaron en un PostgreSQL 16 de prueba y en la base de Docker de Joaquín: sin errores en dos corridas, 6 tablas en `stg`, 9 en `dw` con 8 claves foráneas, el `CHECK` de pesos rechaza un perfil que no suma 1, y `grafana_ro` lee `dw` (también desde Explore en Grafana) pero no puede escribir ni ver `stg`. `sentido` vale 0 en `CTX_70_MAS` (indicador neutro) y la fila 0 de `dim_perfil_ponderacion` tiene los pesos vacíos (el `CHECK` la exceptúa).

**Revisión (3/12):** se cambió la estrategia de carga a SCD Tipo 2 por la devolución de la Práctica 4 (decisión D5). Una base creada con la versión anterior de `02_dw.sql` **no** se actualiza sola, porque las tablas ya existen: hay que correr una vez `90_reset_dw.sql` y después la carga completa.

## Fase 3 — PDI: carga de staging (cerrada el 3/12)

Al terminar esta fase, las tablas `stg.*` tienen los datos crudos de los cuatro `.dbf` y de los dos CSV, sin transformar más que nombres y tipos. Es la primera fase con Spoon: el agente da la especificación y revisa, la persona arma.

Todas las transformaciones de staging van en `etl/transformations/stg/`. Las rutas de archivo siempre empiezan con `${TABI_HOME}`, nunca con una ruta absoluta.

**3.1 \[MANUAL + AGENTE\] `stg_personas.ktr`** — tres pasos en línea:

1. **XBase input.** Archivo `${TABI_HOME}/data/raw/IndicadoresPersonas_2022.dbf`. En "Charset name" poner `UTF-8` (sin esto los nombres con tilde y ñ salen rotos). Previsualizar: tienen que aparecer nombres como "Ciudad Autónoma de Buenos Aires" bien escritos.
2. **Select values.** En la pestaña "Select & Alter", elegir solo las columnas de `stg.personas_radio` y renombrarlas (`REDCODE` → `redcode`, `CODPROV` → `cod_provincia`, `PROV` → `provincia`, `CODDPTO` → `cod_depto`, `DPTO` → `departamento`, `RADIOS_LAT` → `latitud`, `RADIOS_LON` → `longitud`, `RADIOS_SUP` → `superficie_km2`; el resto, el mismo nombre en minúscula). En la pestaña "Meta-data", pasar todos los conteos a Integer: el `.dbf` los trae como números con decimales (244.0).
3. **Table output.** Conexión `dw`, esquema `stg`, tabla `personas_radio`, tildar "Truncate table" y "Specify database fields", y mapear los campos con "Get fields". Commit size 5000.

**3.2 \[MANUAL + AGENTE\] `stg_hogares.ktr`** — igual que 3.1 sobre `IndicadoresHogares_2022.dbf`, hacia `stg.hogares_radio`. Los campos se toman con los nombres del diccionario: `H_AGUA_RED` se guarda tal cual, aunque cuente hogares *sin* agua de red. La interpretación se aplica en la Fase 5.

**3.3 \[MANUAL + AGENTE\] `stg_empleo.ktr`** — igual sobre `Censo2022.dbf`, hacia `stg.empleo_radio`. Cuidado: en este archivo usar `CODDPTO` (texto, con ceros a la izquierda) y `REDCODE`, **no** `DPTO` ni `PROV`, que son números sin ceros. `SEXO` y `ANO` no se cargan (son constantes).

**3.4 \[MANUAL + AGENTE\] `stg_proyecciones.ktr`** — cinco pasos:

1. **XBase input** sobre `ProyeccionesDepartamento_2010-2025.dbf`, charset `UTF-8`.
2. **Select values:** `CODDPTO` → `cod_depto_2010`, `DEPARTAMEN` → `departamento`, `PROVINCIA` → `provincia`, más `A_2010` a `A_2025`.
3. **Row Normaliser** (de ancho a largo). Type field: `anio_txt`. Una fila por cada columna `A_2010` … `A_2025`, con Type igual al año (`2010` … `2025`) y New field `poblacion`. Resultado: 16 filas por departamento.
4. **Select values (Meta-data):** `anio_txt` de String a Integer, renombrado a `anio`; `poblacion` a Integer.
5. **Table output** a `stg.proyeccion_depto_anio`, con truncate.

**3.5 \[MANUAL + AGENTE\] `stg_referencias.ktr`** — dos flujos independientes en la misma transformación:

- **CSV file input** sobre `${TABI_HOME}/data/ref/equivalencias_codigos.csv` → **Table output** a `stg.ref_equivalencias`.
- **CSV file input** sobre `regiones.csv` → **Table output** a `stg.ref_regiones`.
- En los dos CSV input: separador coma, encabezado tildado, encoding UTF-8 y **todos los códigos con tipo String**. Si PDI los toma como número, `02007` se convierte en `2007` y los joins fallan sin avisar.

**3.6 \[MANUAL\] Job `etl/jobs/carga_staging.kjb`:** Start → las cinco transformaciones en serie (entrada "Transformation", archivo `${TABI_HOME}/etl/transformations/stg/<nombre>.ktr`) → Success. Desde cada transformación, un salto de error (rojo) a una entrada "Abort job" con mensaje.

**3.7 \[AGENTE\] Verificar la carga** con consultas sobre `stg` (valores esperados en el Anexo A).

**Cuidados:** en el XBase input, charset `UTF-8` (si no, las tildes salen rotas). En el mapeo del Table output, revisar a mano lo que propone "Adivinar": confunde nombres parecidos (`P_18A` / `P_18A29`, `REDCODE` / `REDCODE_1`). En los CSV input los campos se leen por posición: no reordenar la grilla.

**Hecho cuando:**

- [x] `stg.personas_radio`, `stg.hogares_radio` y `stg.empleo_radio` tienen 66.422 filas cada una.
- [x] `SUM(p_total)` en personas da 45.618.787 y `SUM(h_total)` en hogares da 15.932.302.
- [x] `COUNT(DISTINCT cod_depto)` da 527 en las tres tablas, y ningún código tiene menos de 5 caracteres.
- [x] `stg.proyeccion_depto_anio` tiene 8.400 filas (525 × 16) y la suma de 2010 da 40.788.239.
- [x] `SELECT provincia FROM stg.personas_radio WHERE cod_provincia = '02' LIMIT 1` muestra "Ciudad Autónoma de Buenos Aires" con tilde.
- [x] El job corre completo desde Spoon dos veces seguidas con los mismos totales.
- [x] Commit: `fase 3: staging`.

**Resultado:** Federico armó las 5 transformaciones y el job el 3/12. El 4/12 se repitió en la máquina de Joaquín y se verificaron todos los controles del Anexo A, con sumas que cierran fila por fila (mujeres + varones, los 16 grupos de edad, activos = ocupados + desocupados). Hallazgo de los datos de origen, sin impacto: en 2 radios el archivo de empleo usa un código de radio distinto al de los otros dos (ver el diccionario); por eso todo se agrega por departamento antes de unir.

## Fase 4 — PDI: dimensiones (cerrada el 3/12)

Al terminar esta fase las seis dimensiones están cargadas. Las tablas de hechos las necesitan porque buscan sus claves subrogadas en ellas. Las transformaciones van en `etl/transformations/dw/`.

**Regla para todas las dimensiones (corrección de la Práctica 4).** Las dimensiones **no se cargan con Table output**. Se cargan con el paso **Dimension lookup/update** (en castellano, "Búsqueda/Actualización en dimensión"; carpeta *Data Warehouse*), como en `sample_etl` y en la Práctica 4 corregida. Así las claves no se renumeran y cada dimensión guarda historia (SCD Tipo 2). La única excepción es `dim_tiempo` (4.1), que es generada y estática.

Configuración común del paso:

- Connection `dw`, Target schema `dw`, Target table: la dimensión. **Tildar "Update the dimension?"** ("¿Actualizar la dimensión?"). Commit size 1000.
- Pestaña **Keys:** la clave natural del flujo contra la misma columna de la tabla (`cod_depto`, `codigo` o `perfil`).
- **Technical key field:** la clave subrogada (`departamento_key`, `sexo_key`, `grupo_edad_key`, `indicador_key`, `perfil_key`). **Creation of technical key:** *Use auto increment field*.
- **Version field:** `version`. **Stream Datefield:** `fecha_carga`. **Date range start field:** `fecha_desde`. **Table daterange end:** `fecha_hasta`. Min year 1900, max year 9999.
- Pestaña **Fields:** todos los atributos, cada uno con *Type of dimension update* = **Insert** (Tipo 2: si cambia, cierra la versión vigente y crea otra).
- Antes del paso va un **Get System Info** que agrega `fecha_carga` con el tipo *system date (fixed)*, igual que en la Práctica 4.

Dos cuidados:

- **No truncar** ninguna dimensión. La fila 0 "Desconocido" ya la crea `02_dw.sql`; PDI la encuentra y no la duplica.
- El paso compara cada valor del flujo con el de la versión vigente. Si un número llega con otro tipo o con más decimales que la columna (por ejemplo, una latitud sin redondear), lo toma como un cambio y **crea una versión nueva en cada corrida**. Por eso el SQL de 4.3 redondea a los decimales de la columna y los pesos de 4.2 se leen como BigNumber. La prueba de "Hecho cuando" lo detecta.

**4.1 \[MANUAL + AGENTE\] `dim_tiempo.ktr`** — genera los años sin leer ningún archivo:

1. **Generate rows:** 16 filas, sin campos.
2. **Add sequence:** campo `anio`, empieza en 2010 y suma 1.
3. **Modified JavaScript value** (el paso de scripting visto en clase), con este código y los campos `tiempo_key` (Integer), `es_anio_censal` y `quinquenio` (String) en la grilla:
   ```javascript
   var tiempo_key = anio;
   var es_anio_censal = (anio == 2010 || anio == 2022) ? "Sí" : "No";
   var inicio = anio - ((anio - 2010) % 5);
   var quinquenio = inicio + "-" + (inicio + 4);
   ```
4. **Insert / Update** a `dw.dim_tiempo` (igual que `dim_fecha` en la Práctica 4). **Grilla de claves (arriba): `tiempo_key` = `tiempo_key`** — si queda vacía, PostgreSQL da "syntax error at end of input". Grilla de campos (abajo): `tiempo_key` (N), `anio`, `es_anio_censal` y `quinquenio` (Y). Así la segunda corrida no duplica ni falla.

**4.2 \[MANUAL + AGENTE\] `dim_referencia.ktr`** — cuatro flujos independientes, cada uno **CSV file input** → **Get System Info** (`fecha_carga`) → **Dimension lookup/update** (configuración común de arriba):

| CSV | Dimensión | Clave natural | Tipos en el CSV file input |
| --- | --- | --- | --- |
| `sexos.csv` | `dw.dim_sexo` | `codigo` | todo String |
| `grupos_edad.csv` | `dw.dim_grupo_edad` | `codigo` | `edad_min`, `edad_max` y `orden` Integer |
| `indicadores.csv` | `dw.dim_indicador` | `codigo` | `sentido` Integer |
| `perfiles.csv` | `dw.dim_perfil_ponderacion` | `perfil` | pesos **BigNumber** (precisión 5, 4 decimales, separador decimal punto); `orden` Integer |

**4.3 \[MANUAL + AGENTE\] `dim_departamento.ktr`** — la dimensión central, la que comparten las dos estrellas:

1. **Table input** (conexión `dw`). Agrega los 66.422 radios a 527 departamentos y cruza con las referencias. Las coordenadas se ponderan por población (el punto cae donde vive la gente, no en el centro geográfico) y los números se redondean a los decimales de la columna para que *Dimension lookup/update* no vea cambios falsos. La región sin dato se resuelve con `COALESCE` (no hace falta el paso *If field value is null*):

   ```sql
   WITH _radios AS (
       SELECT
           cod_depto,
           MAX(departamento)                                           AS departamento,
           MAX(cod_provincia)                                          AS cod_provincia,
           MAX(provincia)                                              AS provincia,
           COUNT(*)                                                    AS cantidad_radios,
           SUM(p_total)                                                AS pob,
           ROUND(SUM(latitud  * p_total) / NULLIF(SUM(p_total), 0), 7) AS latitud,
           ROUND(SUM(longitud * p_total) / NULLIF(SUM(p_total), 0), 7) AS longitud,
           ROUND(SUM(superficie_km2), 6)                               AS superficie_km2
       FROM stg.personas_radio
       GROUP BY cod_depto
   )
   SELECT
       r.cod_depto,
       r.departamento,
       r.cod_provincia,
       r.provincia,
       COALESCE(g.region, 'Desconocido')        AS region,
       COALESCE(e.cod_depto_2010, r.cod_depto)  AS cod_depto_2010,
       COALESCE(e.tipo_cambio, 'Sin cambio')    AS tipo_cambio_codigo,
       r.latitud,
       r.longitud,
       r.superficie_km2,
       r.cantidad_radios,
       r.pob
   FROM _radios r
   LEFT JOIN stg.ref_equivalencias e ON e.cod_depto_2022 = r.cod_depto
   LEFT JOIN stg.ref_regiones      g ON g.cod_provincia  = r.cod_provincia
   ORDER BY r.cod_depto
   ```

2. **Mapeo de valores** (*Value mapper*): campo `tipo_cambio_codigo`, destino `crecimiento_heredado`, por defecto `No`; `División` → `Sí`.
3. **Rango de números** (*Number range*): entrada `pob`, salida `rango_poblacion`, por defecto `Desconocido`. Rangos (inferior incluido, superior excluido): hasta 10000 → `Menos de 10 mil`; 10000 a 50000 → `10 a 50 mil`; 50000 a 200000 → `50 a 200 mil`; desde 200000 → `Más de 200 mil`.
4. **Selecciona/Renombra valores**, pestaña *Eliminar*: `pob`.
5. **Información de sistema:** `fecha_carga`, tipo *fecha del sistema (fija)*.
6. **Búsqueda/actualización en dimensión** a `dw.dim_departamento`: clave `cod_depto`, clave técnica `departamento_key` (auto-incremental). En *Campos*, con **Insertar**, los 12 atributos: `departamento`, `cod_provincia`, `provincia`, `region`, `cod_depto_2010`, `tipo_cambio_codigo`, `crecimiento_heredado`, `latitud`, `longitud`, `superficie_km2`, `cantidad_radios`, `rango_poblacion`.

**4.4 \[MANUAL\] Job `etl/jobs/carga_dimensiones.kjb`:** Start → `dim_tiempo` → `dim_referencia` → `dim_departamento` → Success, con saltos de error a "Abort job".

**Hecho cuando:**

- [x] Después de la primera carga, `dw.dim_departamento` tiene 528 filas (527 más la fila 0), todas con `version` = 1, y ningún `cod_depto` tiene más de una versión vigente (`fecha_hasta` >= 9999-12-31).
- [x] **Prueba de estabilidad:** al correr `carga_dimensiones.kjb` una segunda vez, ninguna dimensión cambia su cantidad de filas, no aparece ninguna `version` 2 y las claves siguen siendo las mismas.
- [ ] *(Opcional, para la demo)* **Prueba de SCD Tipo 2:** cambiar un peso en `perfiles.csv` (por ejemplo, Social a 0.45 / 0.35 / 0.20) y correr `dim_referencia.ktr`. El perfil Social tiene que quedar con la versión 1 cerrada (`fecha_hasta` = fecha de la corrida) y una versión 2 vigente con los pesos nuevos. Después se vuelve el CSV a como estaba y, para dejar la base limpia, se corre `90_reset_dw.sql` y la carga completa.
- [x] 20 departamentos tienen `tipo_cambio_codigo` distinto de "Sin cambio" y 4 tienen `crecimiento_heredado` = "Sí" (Chascomús, Lezama, Río Grande, Tolhuin).
- [x] Ningún departamento real tiene región "Desconocido" ni latitud nula, y todas las latitudes están entre −56 y −21.
- [x] `dw.dim_tiempo` tiene 16 años y solo 2010 y 2022 tienen `es_anio_censal` = "Sí".
- [x] `dw.dim_perfil_ponderacion` tiene 4 perfiles vigentes más la fila 0 y el `CHECK` de pesos no falló.
- [x] Commit: `fase 4: dimensiones`.

**Resultado:** Federico armó las 3 transformaciones y el job el 3/12, con SCD Tipo 2. El 4/12 se repitió en la máquina de Joaquín (después de `90_reset_dw.sql`): 528 departamentos en versión 1, 20 con cambio de código, los 4 con crecimiento heredado, la Comuna 2 (`02014`) vinculada a `02002` y ninguna coordenada fuera de Argentina. La prueba de estabilidad pasó: una segunda corrida no sumó filas ni versiones y las claves no cambiaron.

## Fase 5 — PDI: hechos y job principal (cerrada el 5/12)

Al terminar esta fase, un solo comando carga el Data Warehouse completo desde cero: `main.kjb`. Las tres tablas de hechos se cargan **en este orden obligatorio**, porque la de proyecciones usa la población del censo para repartir los departamentos divididos.

**Búsqueda de claves (corrección de la Práctica 4).** Las claves de departamento, sexo y grupo de edad se buscan con **Dimension lookup/update en modo solo lectura**: la misma configuración de la Fase 4, pero **sin tildar "Update the dimension?"**. Se le da la clave natural y, como **Stream Datefield**, la **fecha del hecho**, así devuelve la versión que estaba vigente en esa fecha. Si no encuentra ninguna, devuelve 0 ("Desconocido") en vez de dejar la clave nula (regla de Kimball), y la Fase 7 lo detecta.

Fechas del hecho: para el Censo 2022, `DATE '2022-05-18'` (día del censo); para las proyecciones, `make_date(anio, 7, 1)` (el INDEC proyecta la población al 1° de julio de cada año). `dim_tiempo` no tiene versiones: se busca con **Database lookup** y valor por defecto 0.

**5.1 \[MANUAL + AGENTE\] `fact_censo_depto.ktr`:**

1. **Table input.** El agente escribe el SQL: tres CTE que agregan por `cod_depto` cada tabla de staging (personas, hogares, empleo) y después se unen por `cod_depto`. **Agregar primero y unir después**, no unir radio por radio. Acá se aplica el diccionario. Por ejemplo, `SUM(h_agua_red) AS hogares_sin_agua_red`, `SUM(h_cadena) AS hogares_sin_descarga`, `SUM(p_cobert_2) AS pob_sin_cobertura`, `SUM(total_pobl) AS pob_14_mas`. Agregar `2022 AS anio` y `DATE '2022-05-18' AS fecha_hecho`.
2. **Dimension lookup/update (solo lectura)** en `dw.dim_departamento`: clave `cod_depto`, Stream Datefield `fecha_hecho`, devuelve `departamento_key`.
3. **Database lookup** en `dw.dim_tiempo`: `anio` → `tiempo_key`, valor por defecto 0.
4. **Select values:** quitar `cod_depto`, `anio` y `fecha_hecho`.
5. **Table output** a `dw.fact_censo_depto`.

**5.2 \[MANUAL + AGENTE\] `fact_estructura_poblacion.ktr`:**

1. **Table input:** suma por `cod_depto` de las 16 columnas `m_0a3` … `m_70a` y `v_0a3` … `v_70a` desde `stg.personas_radio`, más `DATE '2022-05-18' AS fecha_hecho`.
2. **Row Normaliser:** Type field `clave`. Cada columna pasa a una fila: `m_0a3` con type `M|0A3`, …, `v_70a` con type `V|70A`. New field: `poblacion`.
3. **Split fields:** `clave` por `|` en `sexo_cod` y `grupo_cod`.
4. **Dimension lookup/update (solo lectura)** × 3, todos con Stream Datefield `fecha_hecho`: departamento (`cod_depto`), sexo (`codigo` = `sexo_cod`) y grupo de edad (`codigo` = `grupo_cod`).
5. **Add constants:** `tiempo_key` = 2022.
6. **Select values:** quitar `cod_depto`, `sexo_cod`, `grupo_cod`, `clave` y `fecha_hecho`.
7. **Table output** a `dw.fact_estructura_poblacion`.

**5.3 \[MANUAL + AGENTE\] `fact_poblacion_depto.ktr`** — hechos asignados (*allocated facts*, capítulo 2 de Kimball):

1. **Table input.** El SQL reparte la proyección de cada departamento 2010 entre sus "hijos" 2022, en proporción a la población que contó el Censo 2022:
   - `factor_asignacion = poblacion_total / SUM(poblacion_total) OVER (PARTITION BY cod_depto_2010)`, tomando `poblacion_total` de `dw.fact_censo_depto` unida a `dw.dim_departamento` **por `departamento_key`** (es la versión vigente en el censo, que trae `cod_depto` y `cod_depto_2010`).
   - Unir con `stg.proyeccion_depto_anio` por `cod_depto_2010` y calcular `poblacion_proyectada = poblacion * factor_asignacion`.
   - Devolver `cod_depto`, `anio`, `make_date(anio, 7, 1) AS fecha_hecho`, `poblacion_proyectada` y `factor_asignacion`.
   - En los departamentos sin división el factor da 1. En Chascomús y Lezama, y en Río Grande y Tolhuin, suma 1 entre los dos.
2. **Dimension lookup/update (solo lectura)** en `dw.dim_departamento`: clave `cod_depto`, Stream Datefield `fecha_hecho`, devuelve `departamento_key`.
3. **Database lookup** en `dw.dim_tiempo`: `anio` → `tiempo_key`, valor por defecto 0.
4. **Select values:** quitar `cod_depto`, `anio` y `fecha_hecho`.
5. **Table output** a `dw.fact_poblacion_depto`.

Por qué se reparte en vez de copiar la proyección del padre a cada hijo: si se copia, el total del país cuenta dos veces a Chascomús y a Río Grande. Con el reparto, la tasa de crecimiento de cada hijo es igual a la del padre (lo que marca `crecimiento_heredado`) y los totales cierran.

**5.4 \[MANUAL\] Job `etl/jobs/carga_hechos.kjb`:** `fact_censo_depto` → `fact_estructura_poblacion` → `fact_poblacion_depto`, en serie y con saltos de error.

**5.5 \[MANUAL + AGENTE\] Job principal `etl/main.kjb`.** Es el único punto de entrada del ETL:

1. Start.
2. Cuatro entradas **SQL** (conexión `dw`, opción "SQL from file"): `${TABI_HOME}/sql/00_schemas.sql`, `01_staging.sql`, `02_dw.sql` (crea solo lo que falta) y `02b_vaciar_hechos.sql` (vacía **solo** los hechos; las dimensiones conservan su historia, como en la Práctica 4 corregida). **Tildar "Send SQL as single statement"** en las cuatro: `00_schemas.sql` tiene un bloque `DO $$ … $$` con `;` adentro y PDI lo cortaría mal.
3. Entrada **Job** → `carga_staging.kjb`.
4. Entrada **Job** → `carga_dimensiones.kjb`.
5. Entrada **Job** → `carga_hechos.kjb`.
6. Entradas **SQL** → `03_mart_indice.sql` y `04_mart_preguntas.sql`. Se agregan cuando exista la Fase 6; hasta entonces quedan deshabilitadas.
7. Validaciones (Fase 7).
8. **Write to log** con un mensaje de fin, y después Success.

Cada entrada tiene un salto de error a un único "Abort job". Opcional: en las propiedades del job → Log, guardar el log en una tabla `stg.etl_log_job`. Es el equivalente práctico de la dimensión de auditoría de Kimball y suma en la defensa.

**5.6 \[AGENTE\] Scripts para correr sin Spoon:** `scripts/run_etl.sh` (Mac) y `scripts/run_etl.bat` (Windows), que llaman a Kitchen con `-file=$TABI_HOME/etl/main.kjb -level=Basic` y guardan la salida en `logs/` (ignorado por Git). La ruta de instalación de PDI se toma de una variable `PDI_HOME`.

**Hecho cuando:**

- [x] `dw.fact_censo_depto` tiene 527 filas y `SUM(poblacion_total)` da 45.618.787; `SUM(activos)` da 23.051.957.
- [x] `dw.fact_estructura_poblacion` tiene 8.432 filas (527 × 2 × 8) y su suma da 45.618.787.
- [x] `dw.fact_poblacion_depto` tiene 8.432 filas (527 × 16) y las sumas por año coinciden con el `.dbf` original: 2010 = 40.788.239, 2022 = 46.234.532, 2025 = 47.473.440 (diferencia menor a 1 por redondeo).
- [x] Ninguna tabla de hechos tiene filas con clave 0.
- [x] `scripts/run_etl` corre `main.kjb` de punta a punta desde una base vacía, dos veces seguidas, con los mismos resultados: los hechos dan los mismos totales y las dimensiones no suman filas ni versiones.
- [x] Commit: `fase 5: hechos y job principal`.

**Resultado (5/12):** Federico implementó las 3 transformaciones de hechos, `carga_hechos.kjb`, `main.kjb` y los scripts `run_etl`. En la máquina de Joaquín, `run_etl.sh` cargó todo en 8 segundos dos veces seguidas con resultados idénticos. El reparto de proyecciones da Chascomús 0,8724 / Lezama 0,1276 y Río Grande 0,9426 / Tolhuin 0,0574, y conserva los totales del país. **Corrección aplicada el 5/12:** en `fact_censo_depto.ktr` y `fact_poblacion_depto.ktr` el *Dimension lookup/update* estaba en modo actualización; se pasó a **solo lectura** (sin tildar "Update the dimension?"), como en `fact_estructura_poblacion.ktr`. Funcionaba igual porque no tenía campos que comparar, pero una carga de hechos no debe poder modificar una dimensión: si faltara un código, PDI intentaría crear un departamento vacío en vez de devolver 0.

## Fase 6 — Capa mart: índice y preguntas en SQL (cerrada el 5/12)

Al terminar esta fase, cada pregunta y cada panel de Grafana tiene una vista en el esquema `mart` que lo responde. Grafana solo lee vistas: no hay cálculos en los paneles. Es todo trabajo de agente, probado contra la base ya cargada.

**Convenciones SQL** (las mismas de las clases de SQL avanzado): CTE con `WITH` y prefijo `_` (`_censo`, `_nbi`), funciones de ventana con `OVER (PARTITION BY … ORDER BY …)`, y un comentario al inicio de cada vista con la pregunta que responde. Todas las vistas excluyen la fila 0 (`departamento_key <> 0`) y empiezan con `CREATE OR REPLACE VIEW`.

**Versiones de las dimensiones (SCD Tipo 2).** Cuando una vista llega a un departamento, sexo o grupo de edad **a través de la clave de un hecho**, ya obtiene la versión correcta (la vigente a la fecha del hecho), sin filtrar nada. Cuando lee una dimensión sola —`dim_indicador`, `dim_perfil_ponderacion` o la lista de departamentos— filtra la versión vigente con `fecha_hasta >= '9999-12-31'`; si no, un perfil con dos versiones aparecería dos veces. Se compara con `>=` y no con `=`, porque PDI guarda el fin de la versión vigente como `9999-12-31 23:59:59.999`, mientras que la fila 0 creada por el DDL tiene `9999-12-31 00:00:00`.

**Cómo se calcula el índice.** Para el departamento *d*, el indicador *i* con signo *s* y la dimensión *D*:

```latex
z_{d,i} = s_i \cdot \frac{x_{d,i} - \bar{x}_i}{\sigma_i}
\qquad
P_{d,D} = \operatorname{estandarizar}\Big(\operatorname{promedio}_{i \in D}\, z_{d,i}\Big)
\qquad
\text{Índice}_{d,p} = w_{p,V} P_{d,V} + w_{p,E} P_{d,E} + w_{p,T} P_{d,T}
```

El puntaje de cada dimensión se **vuelve a estandarizar** después de promediar. Sin ese paso, educación (que tiene más dispersión) pesaría más de lo que dice su peso. Con él, un peso de 0,5 significa de verdad la mitad.

**6.1 \[AGENTE\] `sql/03_mart_indice.sql`:**

| Vista | Qué devuelve | Técnica |
| --- | --- | --- |
| `mart.v_indicador_depto` | Una fila por departamento × indicador: `valor` (proporción 0 a 1), dimensión, sentido, `en_indice` | `CROSS JOIN LATERAL (VALUES …)` para pasar de ancho a largo; numerador / `NULLIF(denominador, 0)` |
| `mart.v_puntaje_indicador` | Puntaje z con signo por departamento × indicador | `AVG()` y `STDDEV_SAMP()` `OVER (PARTITION BY codigo)` |
| `mart.v_puntaje_dimension` | Puntaje de vivienda, educación y trabajo por departamento (una columna cada uno) | Promedio de z con `en_indice = 'Sí'` y nueva estandarización con ventana; pivote con `AVG(…) FILTER (WHERE dimension = …)` |
| `mart.v_indice_perfil` | Departamento × perfil: índice, `ranking` nacional, `ranking_provincial`, `quintil` (5 = mejor), nombre, provincia, región, latitud y longitud | `CROSS JOIN` con perfiles; `RANK()` y `NTILE(5)` con `PARTITION BY perfil` |
| `mart.v_cambio_ranking` | Por departamento: su ranking en cada perfil y la diferencia entre el mejor y el peor | Pivote con `FILTER` y `GREATEST`/`LEAST` |

**6.2 \[AGENTE\] `sql/04_mart_preguntas.sql`:**

| Vista | Pregunta | Qué devuelve |
| --- | --- | --- |
| `mart.v_q2_perfiles_desparejos` | P2 | Las tres brechas entre dimensiones (educación − trabajo, vivienda − educación, vivienda − trabajo), la mayor en valor absoluto y una marca "Desparejo" si supera 1,5 |
| `mart.v_q3_crecimiento_por_quintil_nbi` | P3 | Por quintil de % NBI: cantidad de departamentos, % NBI promedio, tasa anual 2010-2025 promedio. **Drill-across**: un CTE sobre `fact_censo_depto` y otro sobre `fact_poblacion_depto`, unidos por `departamento_key` *después* de agregar cada uno. Nunca un join directo entre dos tablas de hechos |
| `mart.v_q4_desigualdad_provincial` | P4 | Por provincia: % NBI máximo y mínimo, brecha en puntos, departamento más y menos carenciado (`FIRST_VALUE`), `RANK()` |
| `mart.v_q5_envejecimiento` | P5 | Por departamento: % de 70 y más, ranking nacional y provincial, latitud y longitud para el mapa |
| `mart.v_q6_tendencia_poblacional` | P6 | Por departamento: población 2010 y 2025, variación %, tasa anual, clasificación (Decrece, Estable, Crece) y `crecimiento_heredado` |
| `mart.v_ext_proyeccion_vs_censo` | Extensión | Población proyectada 2022 contra la del Censo 2022 y la diferencia en % |
| `mart.v_hallazgo_desocupacion` | Hallazgo D2 | `CORR()` entre la tasa de desocupación y cada puntaje de dimensión, más el ranking de desocupación |
| `mart.v_serie_poblacion` | Panel | Población por departamento y año 2010-2025, para el gráfico de línea de la ficha |
| `mart.v_piramide` | Panel | Departamento × sexo × grupo de edad, con los varones en negativo para dibujar la pirámide |
| `mart.v_ficha_departamento` | Panel | Una fila por departamento con todo lo de su ficha: indicadores clave, puntajes por dimensión, % NBI, ranking en cada perfil, tendencia |

**6.3 \[MANUAL\] Habilitar las dos entradas SQL de la Fase 6 en `main.kjb`** y correr el job completo.

**Hecho cuando** (valores esperados, calculados con los datos reales; ver Anexo A):

- [x] `mart.v_indice_perfil` tiene 527 × 4 = 2.108 filas y en cada perfil el ranking va de 1 a 527.
- [x] Entre los perfiles Social y Laboral, la mediana del cambio de puesto da 26 y 120 departamentos se mueven más de 50 puestos (máximo 184). Con el perfil Equilibrado, los primeros son las comunas 14, 13 y 2 de CABA y los últimos, Ramón Lista (Formosa), Rivadavia (Salta) y Salavina (Santiago del Estero).
- [x] P2: 42 departamentos marcados como "Desparejo" (alguna de las tres brechas supera 1,5 en valor absoluto): 18 por educación − trabajo, 17 por vivienda − educación y 26 por vivienda − trabajo, con superposiciones.
- [x] P3: el quintil de menor NBI crece cerca de 0,46% anual y los otros cuatro entre 0,9% y 1,1%.
- [x] P4: las provincias más desiguales son Salta (30,8 puntos), Formosa (30,6) y Corrientes (20,3).
- [x] P5: los primeros tres son las comunas 2, 13 y 6 de CABA (15,4%, 15,1% y 14,5%).
- [x] P6: 42 departamentos decrecen, 106 están estables y 379 crecen.
- [x] Extensión: 103 departamentos con diferencia mayor al 10%.
- [x] `grafana_ro` puede leer todas las vistas.
- [x] Commit: `fase 6: capa mart`.

**Resultado (5/12):** Federico implementó `03_mart_indice.sql` y `04_mart_preguntas.sql` (16 vistas). En la base de Joaquín todos los valores coinciden con el cálculo independiente del Anexo A, hecho en Python desde los `.dbf`: el índice, los rankings, las correlaciones entre dimensiones (0,77 / 0,71 / 0,79) y las respuestas de P2 a P6. `grafana_ro` lee las 16 vistas.

Si un valor no coincide por poco (por ejemplo, 17 en vez de 18), revisar primero los signos de los indicadores y que se use `STDDEV_SAMP` y no `STDDEV_POP`.

## Fase 7 — Validaciones de calidad (cerrada el 5/12)

Al terminar esta fase, el ETL se controla solo: si algún total no cierra, `main.kjb` se detiene en vez de publicar datos malos en Grafana. Los controles también quedan visibles en un panel del dashboard.

**7.1 \[AGENTE\] `sql/99_validaciones.sql`:** crea la vista `mart.v_control_calidad` con columnas `control`, `esperado`, `obtenido` y `ok` (verdadero o falso). Una fila por control:

| Control | Esperado |
| --- | --- |
| Radios en cada tabla de staging del censo | 66.422 |
| Departamentos reales vigentes en `dim_departamento` | 527 |
| Claves naturales con más de una versión vigente (en cualquier dimensión) | 0 |
| Población total en `fact_censo_depto` | 45.618.787 |
| Hogares totales en `fact_censo_depto` | 15.932.302 |
| Departamentos donde `activos = ocupados + desocupados` | 527 |
| Filas con clave 0 en cualquier tabla de hechos | 0 |
| Suma de `factor_asignacion` por departamento 2010 (cada uno da 1) | 525 grupos que suman 1 |
| Población proyectada 2010 / 2022 / 2025 | 40.788.239 / 46.234.532 / 47.473.440 (± 1) |
| Suma de `fact_estructura_poblacion` igual a la población total | 45.618.787 |
| Indicadores con valor fuera de \[0, 1\] | 0 |
| Perfiles cuyos pesos no suman 1 | 0 |
| Promedio de cada puntaje de dimensión | 0 (± 0,001) |
| Rankings por perfil que no van de 1 a 527 | 0 |
| Departamentos sin latitud o con latitud fuera de \[−56, −21\] | 0 |

**7.2 \[MANUAL\] Agregar el control al job.** En `main.kjb`, después de las entradas SQL de la Fase 6:

1. Entrada **SQL** que ejecuta `99_validaciones.sql`.
2. Entrada **Evaluate rows number in a table** con SQL personalizado `SELECT * FROM mart.v_control_calidad WHERE NOT ok` y condición de éxito "igual a 0".
3. Si falla: salto de error a "Abort job" con el mensaje "Falló el control de calidad: revisar mart.v\_control\_calidad".

**7.3 \[MANUAL\] Control a ojo.** Elegir tres departamentos conocidos por el grupo (por ejemplo, La Plata, una comuna de CABA y uno del interior) y comparar su población y su % NBI con los cuadros publicados por el INDEC. Anotar el resultado en `docs/decisiones.md`.

**Hecho cuando:**

- [x] `SELECT * FROM mart.v_control_calidad WHERE NOT ok` no devuelve filas.
- [ ] *(Pendiente, opcional)* Al cambiar a propósito un peso en `perfiles.csv` para que no sume 1, el job se detiene con error. Después se vuelve a dejar bien.
- [x] El control a ojo de 7.3 está anotado (en `docs/decisiones.md`).
- [x] Commit: `fase 7: validaciones`.

**Resultado (5/12):** `99_validaciones.sql` crea `mart.v_control_calidad` con 21 controles y `main.kjb` aborta si alguno falla. Los 21 dan OK en la máquina de Joaquín. Federico contrastó La Plata, la Comuna 13 y General Pueyrredón con los cuadros del INDEC. **Corrección aplicada el 5/12:** `mart.fn_count_rows` pasó a `SECURITY DEFINER`, porque Grafana (`grafana_ro`) no tiene acceso a `stg` y no hubiera podido mostrar los controles en el tablero de metodología.

## Fase 8 — Dashboard en Grafana (domingo 6/12 y lunes 7/12, 6 a 8 horas)

Al terminar esta fase hay cuatro tableros en la carpeta "Observatorio": los tres de la propuesta más uno breve de metodología. Están guardados como JSON en el repo, así que aparecen solos en cualquier máquina que levante Docker. Es la fase más manual: los paneles se diseñan en la interfaz y el agente escribe las consultas.

**8.1 \[MANUAL\] Flujo de trabajo con los JSON.** Editar en la interfaz de Grafana → Save → Share → Export (sin la opción "Export for sharing externally") → guardar el JSON en `grafana/dashboards/<nombre>.json` → commit. Sin el export, los cambios se pierden al recrear el contenedor. Para que esto funcione, el archivo `dashboards.yml` de la Fase 1 lleva `allowUiUpdates: true`.

**8.2 \[AGENTE\] Variables de tablero** (Settings → Variables), iguales en los cuatro:

| Variable | Tipo | Consulta o valores |
| --- | --- | --- |
| `perfil` | Query, selección única | `SELECT perfil FROM dw.dim_perfil_ponderacion WHERE perfil_key <> 0 AND fecha_hasta >= '9999-12-31' ORDER BY orden` |
| `provincia` | Query, múltiple, con "All" | `SELECT DISTINCT provincia FROM dw.dim_departamento WHERE departamento_key <> 0 AND fecha_hasta >= '9999-12-31' ORDER BY 1`. En los paneles: `provincia IN (${provincia:sqlstring})` |
| `departamento` | Query, selección única, depende de `provincia` | `SELECT departamento AS __text, cod_depto AS __value FROM dw.dim_departamento WHERE provincia IN (${provincia:sqlstring}) AND fecha_hasta >= '9999-12-31' ORDER BY 1` |

**8.3 \[MANUAL + AGENTE\] Tablero 1: Índice de condiciones de vida.**

- **Mapa (Geomap):** desde `mart.v_indice_perfil` filtrado por `$perfil` y `$provincia`. Capa Markers con ubicación por coordenadas (`latitud`, `longitud`), color por `quintil` (5 colores de una escala divergente) y tooltip con departamento, provincia, ranking e índice.
- **Ranking (Table):** ranking, departamento, provincia, índice y los tres puntajes por dimensión, con fondo de color en los puntajes. Ordenado por ranking.
- **Cuánto cambia el ranking (Stat + Table):** desde `mart.v_cambio_ranking`, la cantidad de departamentos que se mueven más de 50 puestos entre perfiles y los diez que más se mueven.
- **Perfiles desparejos (Table):** desde `mart.v_q2_perfiles_desparejos`, los marcados como "Desparejo".
- **Ficha del departamento** (una fila del tablero que usa `$departamento`): stats con el ranking en cada perfil, bar gauge con los tres puntajes, pirámide de población (Bar chart horizontal desde `mart.v_piramide`) y serie 2010-2025 (Time series desde `mart.v_serie_poblacion`, con `make_date(anio, 7, 1) AS time`).

**8.4 \[MANUAL + AGENTE\] Tablero 2: Desigualdad territorial.**

- **Brecha de NBI por provincia (Bar chart horizontal):** desde `mart.v_q4_desigualdad_provincial`, ordenado de mayor a menor.
- **Tabla de provincias:** brecha, departamento más carenciado y menos carenciado.
- **Mapa de % NBI por departamento:** color continuo.

**8.5 \[MANUAL + AGENTE\] Tablero 3: Demografía y futuro.**

- **Mapa de envejecimiento:** desde `mart.v_q5_envejecimiento`, color por % de 70 y más.
- **Mapa de tendencia poblacional:** desde `mart.v_q6_tendencia_poblacional`, color por clasificación (Decrece, Estable, Crece).
- **Crecimiento según carencias (Bar chart):** desde `mart.v_q3_crecimiento_por_quintil_nbi`, tasa anual por quintil de NBI.
- **Proyección contra censo (Table):** desde `mart.v_ext_proyeccion_vs_censo`, los departamentos con diferencia mayor al 10%.

**8.6 \[MANUAL + AGENTE\] Tablero 4: Metodología y calidad.** Un panel Text con cómo se calcula el índice y las fuentes, otro con el hallazgo de la desocupación (desde `mart.v_hallazgo_desocupacion`) y la tabla `mart.v_control_calidad`. Le da credibilidad al relato.

**8.7 \[MANUAL\] Criterios de diseño** para los cuatro tableros:

- El título de cada panel dice el hallazgo, no el tema. Por ejemplo, "Salta y Formosa son las provincias más desiguales por dentro" en vez de "Brecha de NBI".
- Un color fijo por dimensión (vivienda, educación, trabajo) en todos los paneles.
- Escalas divergentes azul–naranja en lugar de rojo–verde, para que se lean con daltonismo.
- Ocultar el selector de tiempo: no aplica a estos datos.
- Links entre los cuatro tableros (Settings → Links, por etiqueta `observatorio`).

**Hecho cuando:**

- [ ] Los cuatro JSON están en `grafana/dashboards/` y aparecen en la carpeta "Observatorio".
- [ ] Al cambiar `$perfil`, cambian el mapa, el ranking y la ficha.
- [ ] **Prueba de reproducibilidad en la máquina Windows:** clonar el repo, copiar los `.dbf`, `docker compose up -d`, correr `scripts/run_etl.bat` y abrir Grafana. Todo tiene que aparecer con datos sin tocar nada más.
- [ ] Commit: `fase 8: dashboards`.

## Fase 9 — Relato, presentación y demo (lunes 7/12 y martes 8/12)

Al terminar esta fase está la presentación de 20 a 25 minutos, un video demo de respaldo y todo subido a Moodle. **El lunes 7/12 a la noche se congela el código:** desde ese momento solo se corrigen errores, no se agregan funciones.

**9.1 \[AGENTE\] Extraer los hallazgos con números** desde las vistas `mart` y escribirlos en `docs/hallazgos.md`. Los que ya se ven en los datos:

- La distancia entre extremos: con el perfil Equilibrado, las comunas 14, 13 y 2 de CABA encabezan el ranking y Ramón Lista (Formosa) lo cierra.
- El perfil cambia la foto: entre Social y Laboral, 120 departamentos se mueven más de 50 puestos.
- Los departamentos con menos carencias crecen a la mitad de velocidad (0,46% anual contra cerca de 1%).
- Salta y Formosa tienen más de 30 puntos de NBI de diferencia entre sus departamentos.
- La desocupación no sigue a las carencias: se correlaciona poco con las dimensiones del índice y es más alta en zonas urbanas.
- Las proyecciones hechas con el Censo 2010 erraron por más de 10% en 103 departamentos.

**9.2 \[AGENTE + MANUAL\] Armar la presentación** siguiendo este guion. Las diapositivas se pueden pedir a Claude a partir de este roadmap y de `docs/hallazgos.md`.

| Bloque | Minutos | Contenido |
| --- | --- | --- |
| Gancho | 2 | Dos departamentos del mismo país en los extremos del ranking |
| Pregunta y datos | 3 | Objetivo, las 6 preguntas, fuentes INDEC, y por qué se reemplazó la API |
| Modelo dimensional | 4 | Las dos estrellas, sus granos, la dimensión conformada, una bus matrix chica y las decisiones de Kimball usadas (claves subrogadas, SCD Tipo 2 con Dimension lookup/update, fila Desconocido, búsqueda de claves por vigencia, hechos asignados, drill-across) |
| ETL con PDI | 4 | El job `main.kjb`, staging, la tabla de equivalencias de códigos, la demo de SCD (cambiar un peso y ver la versión 2) y los controles de calidad |
| Demo en vivo | 7 | Tablero 1 cambiando de perfil, la ficha de un departamento, tableros 2 y 3 |
| Hallazgos | 3 | Los de 9.1, cada uno con su número |
| Cierre | 2 | Limitaciones (datos de un solo censo, proyecciones viejas) y extensiones posibles |

**9.3 \[MANUAL\] Grabar el video demo** de 3 a 5 minutos (QuickTime en Mac u OBS) recorriendo los cuatro tableros. Se usa si la demo en vivo falla, y la consigna lo permite.

**9.4 \[AGENTE\] Completar el `README.md`:** qué es, requisitos, los pasos para correrlo desde cero (resumen de la Fase 1 y de `scripts/run_etl`), estructura del repo y enlaces a la documentación de `docs/`.

**9.5 \[MANUAL\] Ensayar con cronómetro** al menos una vez completo, con la demo corriendo en la máquina que se va a usar en clase.

**9.6 \[MANUAL\] Subir a Moodle** la presentación y el link al video antes del miércoles 9/12.

**Hecho cuando:**

- [ ] El ensayo completo dura entre 20 y 25 minutos.
- [ ] El video está grabado y accesible por link.
- [ ] El `README.md` permite levantar el proyecto a alguien que no lo conoce.
- [ ] La presentación está subida a Moodle.
- [ ] Tag de Git `v1.0-presentacion`.

## Riesgos y planes B

El mayor riesgo es el tiempo, no la técnica. Si el lunes 7/12 al mediodía el proyecto viene atrasado, se recorta en este orden, sin tocar el alcance mínimo aprobado: tablero 4 → extensión proyección contra censo → pirámide y `fact_estructura_poblacion` → perfil Capital humano.

| Riesgo | Cómo se detecta | Plan B |
| --- | --- | --- |
| XBase input lee mal tildes o tipos | Nombres con caracteres raros o conteos con decimales en la Fase 3 | \[AGENTE\] Script que convierte los cuatro `.dbf` a CSV UTF-8 (Python con `dbfread`) y se usa CSV file input, como decía la propuesta original |
| Spoon falla o se cuelga en una Mac | No abre, o se cierra al guardar | Armar las transformaciones en la máquina Windows y usar Kitchen (`scripts/run_etl.sh`) en las Mac |
| Row Normaliser resulta confuso | La Fase 3 o la 5 se traban más de una hora en ese paso | Hacer el paso de ancho a largo en el SQL del Table input (`CROSS JOIN LATERAL (VALUES …)`); sigue siendo PDI |
| Un indicador interpretado al revés | Un departamento conocido aparece donde no corresponde, o falla un control de \[0, 1\] | Revisar contra `docs/diccionario_datos.md`; corregir el signo en `indicadores.csv` y volver a correr |
| Puerto 5432 o 3000 ocupado | `docker compose up` da error de puerto | Cambiar `PG_PORT` en `.env` y `kettle.properties`; Grafana a `3001:3000` |
| Sin internet en el aula | El mapa de Grafana muestra puntos sin el mapa de fondo (las teselas vienen de internet) | Video demo de la Fase 9, o compartir internet desde un celular |
| La demo en vivo falla | Cualquier error en clase | Pasar al video sin perder tiempo; tenerlo abierto en otra pestaña |
| Las máquinas dan resultados distintos | Totales distintos en `mart.v_control_calidad` | Docker + `kettle.properties` lo evitan; la prueba de reproducibilidad de la Fase 8 lo confirma |
| *Dimension lookup/update* crea versiones nuevas en cada corrida | Después de la segunda carga aparecen filas con `version` 2 sin que haya cambiado ningún dato | Algún número llega con otro tipo o con más decimales que la columna: redondear en el SQL (`ROUND`) o convertir el tipo en el CSV file input. Después, `90_reset_dw.sql` y recargar |
| La fuente de datos de Grafana no se crea sola | Los paneles dicen "datasource not found" | Crearla a mano con el mismo uid `tabi-dw` y revisar `postgres.yml` |

## Anexo A — Valores de control

Salen de procesar los `.dbf` reales con Python, de forma independiente del ETL. Si el Data Warehouse da otra cosa, el error está en el ETL o en las vistas.

| Control | Valor esperado | Fase |
| --- | --- | --- |
| Radios por tabla del Censo 2022 | 66.422 | 3 |
| Departamentos (2022) / provincias | 527 / 24 | 3, 4 |
| Departamentos en proyecciones (2010) | 525 | 3 |
| Población total | 45.618.787 | 3, 5 |
| Mujeres | 23.607.906 | 5 |
| Población de 70 años y más | 3.640.869 | 5 |
| Hogares | 15.932.302 | 3, 5 |
| Población de 14 años y más | 36.259.376 | 5 |
| Activos / ocupados / desocupados | 23.051.957 / 21.094.987 / 1.956.970 | 5 |
| Tasa de desocupación nacional | 8,5% | 6 |
| Proyección 2010 / 2022 / 2025 | 40.788.239 / 46.234.532 / 47.473.440 | 3, 5 |
| Filas de `fact_poblacion_depto` y `fact_estructura_poblacion` | 8.432 cada una | 5 |
| Correlación entre puntajes: vivienda–educación / vivienda–trabajo / educación–trabajo | 0,77 / 0,71 / 0,79 | 6 |
| Primeros con perfil Equilibrado | Comunas 14, 13 y 2 (CABA) | 6 |
| Últimos con perfil Equilibrado | Ramón Lista (Formosa), Rivadavia (Salta), Salavina (Santiago del Estero) | 6 |
| Social contra Laboral: mediana del cambio de puesto / más de 50 puestos / máximo | 26 / 120 / 184 | 6 |
| P2: departamentos "Desparejo" (alguna de las tres brechas mayor a 1,5) | 42 (18 por educación − trabajo, 17 por vivienda − educación, 26 por vivienda − trabajo) | 6 |
| P3: tasa anual del quintil de menor NBI / resto | 0,46% / 0,94% a 1,06% | 6 |
| P4: brecha de NBI más alta | Salta 30,8 pp, Formosa 30,6 pp, Corrientes 20,3 pp | 6 |
| P5: mayor % de 70 y más | Comuna 2 (15,4%), Comuna 13 (15,1%), Comuna 6 (14,5%) | 6 |
| P6: decrece / estable / crece | 42 / 106 / 379 | 6 |
| Extensión: diferencia mayor a 10% entre proyección y censo 2022 | 103 departamentos | 6 |
| Correlación de la desocupación con vivienda / educación / trabajo | 0,06 / 0,18 / −0,23 | 6 |

Los valores de la Fase 6 suponen los indicadores y pesos de la Fase 0. Si el grupo los cambia, el agente tiene que recalcularlos antes de usarlos como control.

## Anexo B — Contenido de los CSV de referencia

`data/ref/equivalencias_codigos.csv` (20 filas). En CABA el código 2022 es 7 veces el número de comuna:

```csv
cod_depto_2022,cod_depto_2010,tipo_cambio
02007,02001,Recodificación CABA
02014,02002,Recodificación CABA
02021,02003,Recodificación CABA
02028,02004,Recodificación CABA
02035,02005,Recodificación CABA
02042,02006,Recodificación CABA
02049,02007,Recodificación CABA
02056,02008,Recodificación CABA
02063,02009,Recodificación CABA
02070,02010,Recodificación CABA
02077,02011,Recodificación CABA
02084,02012,Recodificación CABA
02091,02013,Recodificación CABA
02098,02014,Recodificación CABA
02105,02015,Recodificación CABA
06218,06217,División
06466,06217,División
94008,94007,División
94011,94007,División
94015,94014,Recodificación
```

`data/ref/regiones.csv` (24 filas). Son regiones geográficas definidas por el grupo; CABA va aparte como "Metropolitana". La unión se hace por `cod_provincia`, así que los nombres son solo de referencia:

```csv
cod_provincia,provincia,region
02,Ciudad Autónoma de Buenos Aires,Metropolitana
06,Buenos Aires,Pampeana
10,Catamarca,Noroeste
14,Córdoba,Pampeana
18,Corrientes,Noreste
22,Chaco,Noreste
26,Chubut,Patagonia
30,Entre Ríos,Pampeana
34,Formosa,Noreste
38,Jujuy,Noroeste
42,La Pampa,Pampeana
46,La Rioja,Noroeste
50,Mendoza,Cuyo
54,Misiones,Noreste
58,Neuquén,Patagonia
62,Río Negro,Patagonia
66,Salta,Noroeste
70,San Juan,Cuyo
74,San Luis,Cuyo
78,Santa Cruz,Patagonia
82,Santa Fe,Pampeana
86,Santiago del Estero,Noroeste
90,Tucumán,Noroeste
94,Tierra del Fuego,Patagonia
```
