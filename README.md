# Observatorio de Perfiles Territoriales

Trabajo final de **Tecnologías Aplicadas a Business Intelligence** (UNLP, Facultad de Informática, 2026). Grupo 10: Joaquín Di Lorenzo, Federico Kesselman y Mayerly Sinion.

**¿Dónde se vive mejor y peor en Argentina?** El observatorio calcula un índice de condiciones de vida para los 527 departamentos del país a partir del Censo 2022 y de las proyecciones de población 2010-2025 del INDEC. El índice combina tres dimensiones (vivienda, educación y trabajo) y en Grafana se puede elegir cuánto pesa cada una para ver cómo cambian el ranking y el mapa.

---

## Cómo levantar el proyecto

> **La guía completa, paso a paso, está en [`SETUP.md`](SETUP.md).** Ahí está cada comando, qué tenés que ver si salió bien (✅), qué hacer si no (❌) y las diferencias para Windows. Este resumen sirve para entender el recorrido completo antes de empezar; seguí `SETUP.md` para hacerlo.

La primera vez lleva unos 30 minutos, la mayor parte en descargas. Son cinco etapas:

```
1. Requisitos  →  2. Repo y datos  →  3. Base y Grafana  →  4. PDI  →  5. ETL  →  Tableros
                                     (Docker)              (Spoon)    (main.kjb)   (Grafana)
```

### 1. Requisitos ([`SETUP.md` § 0](SETUP.md#0-requisitos))

| Programa | Para qué |
| --- | --- |
| Docker Desktop | Corre PostgreSQL 16 y Grafana 11, iguales en todas las máquinas |
| Git | Clonar el repositorio |
| Pentaho Data Integration (PDI) 9.4 | El ETL. Su interfaz gráfica se llama Spoon |
| Java 17 | Lo necesita PDI; con versiones más nuevas no arranca |

### 2. Repositorio y datos de origen ([`SETUP.md` § 1](SETUP.md#1-clonar-el-repo-y-copiar-los-datos))

```
git clone <url-del-repo> TrabajoFinal-BI
cd TrabajoFinal-BI
```

Los cuatro archivos `.dbf` del INDEC (unos 150 MB) **no están en Git**. Hay que copiarlos a mano en `data/raw/`:

- `IndicadoresPersonas_2022.dbf`
- `IndicadoresHogares_2022.dbf`
- `Censo2022.dbf`
- `ProyeccionesDepartamento_2010-2025.dbf`

### 3. Base de datos y Grafana ([`SETUP.md` §§ 2 a 4](SETUP.md#2-configurar-los-puertos-env))

```
cp .env.example .env          # en Windows: copy .env.example .env
docker compose up -d
```

Esto levanta PostgreSQL en el puerto 5432 y Grafana en el 3000 (si alguno está ocupado, se cambia en `.env`). La primera vez también crea el usuario de solo lectura `grafana_ro`, la fuente de datos de Grafana y la carpeta de tableros. La base empieza vacía: se llena en la etapa 5.

### 4. PDI: variables y conexión ([`SETUP.md` §§ 5 a 7](SETUP.md#5-abrir-spoon-pdi))

Se hace **una sola vez por máquina**:

1. Abrir Spoon con Java 17.
2. Cargar en `kettle.properties` las seis variables de [`etl/kettle.properties.example`](etl/kettle.properties.example). La más importante es `TABI_HOME`, la ruta del repo en tu máquina. Las transformaciones no tienen rutas ni contraseñas escritas: las leen de estas variables.
3. Reiniciar Spoon y crear la conexión compartida `dw` hacia PostgreSQL.

### 5. Cargar los datos con el ETL ([`SETUP.md` § 8](SETUP.md#8-cargar-los-datos-etl))

Un solo job, [`etl/main.kjb`](etl/main.kjb), hace todo. Se puede correr sin abrir Spoon:

```
# Mac (reemplazá la ruta por la de tu carpeta data-integration)
PDI_HOME=~/Downloads/data-integration ./scripts/run_etl.sh
```
```
:: Windows (en cmd)
set PDI_HOME=C:\ruta\a\data-integration
scripts\run_etl.bat
```

El job crea las tablas que falten, carga el staging, las dimensiones y los hechos, recrea las vistas y al final corre **21 controles de calidad**. Si alguno falla, el job se detiene y no publica datos malos. Se puede correr las veces que quieras: siempre deja el mismo resultado.

### 6. Ver los tableros ([`SETUP.md` § 9](SETUP.md#9-abrir-los-tableros))

Abrí <http://localhost:3000> (usuario `admin`, contraseña `admin`) y entrá a **Dashboards → Observatorio**:

| Tablero | Qué muestra |
| --- | --- |
| 1 · Panorama | Cómo se arma el índice, el mapa por quintos, las regiones y los 10 mejores y peores. Selector de perfil de ponderación |
| 2 · ¿Importa cómo se pondera? | Preguntas 1 y 2: cuánto cambia el ranking según el perfil y los perfiles desparejos |
| 3 · Desigualdad y crecimiento | Preguntas 3 y 4: NBI por departamento y desigualdad dentro de cada provincia |
| 4 · Demografía | Preguntas 5 y 6: envejecimiento, crecimiento y proyección contra censo |
| 5 · Ficha del departamento | Un departamento en detalle, con buscador |
| 6 · Metodología y calidad | Cálculo del índice, indicadores, pesos y los 21 controles |

**Comprobación rápida de que todo quedó bien:** en el tablero 1, Comuna 14 (CABA) es la primera y Ramón Lista (Formosa) la última; en el tablero 6 dice "21 de 21".

### Uso diario

| Para… | Comando |
| --- | --- |
| Levantar la base y Grafana | `docker compose up -d` |
| Apagarlos sin perder datos | `docker compose stop` |
| Volver a cargar los datos | `PDI_HOME=… ./scripts/run_etl.sh` (Windows: `scripts\run_etl.bat`) |
| Ver qué controles fallan | `docker compose exec postgres psql -U tabi -d tabi -c "SELECT * FROM mart.v_control_calidad WHERE NOT ok"` |
| Borrar todo y empezar de cero | `docker compose down -v`, `docker compose up -d` y correr el ETL de nuevo |
| Regenerar los tableros después de cambiar el script | `python3 grafana/generar_tableros.py grafana/dashboards` |

Si algo falla, la tabla de [problemas conocidos de `SETUP.md`](SETUP.md#problemas-conocidos) cubre los casos que ya nos pasaron.

---

## Cómo está armado

```mermaid
flowchart LR
    RAW["data/raw<br/>.dbf del INDEC"] --> STG
    REF["data/ref<br/>CSV de referencia"] --> STG
    STG["stg<br/>datos crudos por radio"] --> DW["dw<br/>6 dimensiones (SCD Tipo 2)<br/>3 tablas de hechos"]
    DW --> MART["mart<br/>16 vistas: índice,<br/>preguntas y controles"]
    MART --> GF["Grafana<br/>6 tableros"]
```

- **Staging (`stg`):** copia de los datos de origen por radio censal; se vacía y recarga en cada corrida.
- **Data Warehouse (`dw`):** modelo de Kimball con tres tablas de hechos que comparten las dimensiones conformadas departamento y tiempo. Las dimensiones son SCD Tipo 2 (paso *Dimension lookup/update* de PDI), con claves subrogadas y una fila 0 "Desconocido".
- **Presentación (`mart`):** vistas SQL que calculan el índice, los rankings y las seis preguntas. Grafana solo lee estas vistas, con un usuario de solo lectura.

## Estructura del repositorio

```
├── README.md                 este archivo
├── SETUP.md                  guía paso a paso para levantar el proyecto
├── docker-compose.yml        PostgreSQL 16 + Grafana 11
├── .env.example              puertos y contraseñas locales (copiar como .env)
├── docker/initdb/            crea el usuario de solo lectura grafana_ro
├── data/
│   ├── raw/                  los 4 .dbf del INDEC (no se versionan)
│   └── ref/                  CSV de referencia: indicadores, perfiles, regiones, equivalencias de códigos
├── sql/                      esquemas, staging, DW, vistas del índice y de las preguntas, validaciones
├── etl/
│   ├── main.kjb              job principal: corre todo en orden
│   ├── jobs/                 carga_staging, carga_dimensiones, carga_hechos
│   ├── transformations/      stg/ y dw/
│   └── kettle.properties.example
├── grafana/
│   ├── provisioning/         fuente de datos y carga automática de tableros
│   ├── dashboards/           los 6 tableros en JSON
│   └── generar_tableros.py   script que genera esos JSON
├── scripts/                  run_etl.sh (Mac) y run_etl.bat (Windows)
└── docs/                     documentación (ver abajo)
```

## Documentación

- [`SETUP.md`](SETUP.md): puesta en marcha paso a paso.
- [`docs/hallazgos.md`](docs/hallazgos.md): los resultados con sus números, la vista de la que sale cada uno y el tablero donde se ve.
- [`docs/presentacion/`](docs/presentacion/): la presentación del 9/12.
- [`docs/roadmap.md`](docs/roadmap.md): el plan de implementación por fases, con lo que se hizo en cada una.
- [`docs/decisiones.md`](docs/decisiones.md): decisiones tomadas después de la propuesta y sus motivos.
- [`docs/diccionario_datos.md`](docs/diccionario_datos.md): significado verificado de cada columna de origen. **Varios nombres dicen lo contrario de lo que miden** (por ejemplo, `H_AGUA_RED` cuenta hogares *sin* agua de red).
- [`docs/propuesta_trabajo_final.pdf`](docs/propuesta_trabajo_final.pdf): propuesta aprobada.

## Fuentes

Instituto Nacional de Estadística y Censos (INDEC): Censo Nacional de Población, Hogares y Viviendas 2022 (indicadores por radio censal) y proyecciones de población por departamento 2010-2025.
