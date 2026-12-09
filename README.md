# Observatorio de Perfiles Territoriales

Trabajo final de **Tecnologías Aplicadas a Business Intelligence** (UNLP, Facultad de Informática, 2026). Grupo 10: Joaquín Di Lorenzo, Federico Kesselman y Mayerly Sinion.

**¿Dónde se vive mejor y peor en Argentina?** El observatorio calcula un índice de condiciones de vida para los 527 departamentos del país, a partir del Censo 2022 y de las proyecciones de población 2010-2025 del INDEC. El índice combina tres dimensiones (vivienda, educación y trabajo). En Grafana se puede elegir cuánto pesa cada una y ver cómo cambian el ranking y el mapa.

---

## Cómo funciona

```mermaid
flowchart LR
    RAW["data/raw<br/>.dbf del INDEC"] --> STG
    REF["data/ref<br/>CSV de referencia"] --> STG
    STG["stg<br/>datos crudos por radio"] --> DW["dw<br/>6 dimensiones<br/>3 tablas de hechos"]
    DW --> MART["mart<br/>16 vistas: índice,<br/>preguntas y controles"]
    MART --> GF["Grafana<br/>6 tableros"]
```

Un solo job de Pentaho (`etl/main.kjb`) hace todo el recorrido:

- **Staging (`stg`):** copia de los archivos del INDEC, por radio censal.
- **Data warehouse (`dw`):** modelo de Kimball con tres tablas de hechos que comparten las dimensiones conformadas departamento y tiempo. Las dimensiones usan claves subrogadas, SCD Tipo 2 (salvo tiempo) y una fila 0 «Desconocido».
- **Data mart (`mart`):** vistas SQL que calculan el índice, los rankings y las seis preguntas, más 21 controles de calidad. Si un control falla, el job termina con error.
- **Grafana:** lee las vistas del data mart con un usuario de solo lectura.

---

## Puesta en marcha

Funciona en Windows, macOS y Linux. La guía paso a paso, con la solución a los problemas frecuentes, está en [`SETUP.md`](SETUP.md).

**Requisitos:** Docker, Java 17 y Pentaho Data Integration 9.4 CE.

**Datos:** los cuatro `.dbf` del INDEC (unos 150 MB) no están en el repositorio. Se descargan desde **ENLACE_DRIVE_A_COMPLETAR** y se copian en `data/raw/`.

En resumen:

1. Levantar la base y Grafana: `cp .env.example .env` (Windows: `copy`) y `docker compose up -d`.
2. Cargar las seis variables de [`etl/kettle.properties.example`](etl/kettle.properties.example) en `kettle.properties` ([`SETUP.md`, paso 4](SETUP.md#4-configurar-pentaho-una-sola-vez)).
3. Correr el ETL:
   - macOS y Linux: `PDI_HOME=/ruta/a/data-integration ./scripts/run_etl.sh`
   - Windows: `set PDI_HOME=C:\ruta\a\data-integration` y después `scripts\run_etl.bat`
4. Abrir <http://localhost:3000> (usuario `admin`, contraseña `admin`) → **Dashboards → Observatorio**.

---

## Tableros

| Tablero | Qué muestra |
| --- | --- |
| 1 · Panorama | El índice en el mapa, por región y los 10 mejores y peores. Selector de perfil de ponderación |
| 2 · ¿Importa cómo se pondera? | Preguntas 1 y 2: cuánto cambia el ranking según el perfil y los perfiles desparejos |
| 3 · Desigualdad y crecimiento | Preguntas 3 y 4: NBI por departamento y desigualdad dentro de cada provincia |
| 4 · Demografía | Preguntas 5 y 6: envejecimiento, crecimiento y proyección contra censo |
| 5 · Ficha del departamento | Un departamento en detalle, con buscador |
| 6 · Metodología y calidad | Indicadores, pesos y los 21 controles de calidad |

Si todo quedó bien, en el tablero 1 la Comuna 14 (CABA) es la primera y Ramón Lista (Formosa) la última, y en el tablero 6 dice «21 de 21».

---

## Estructura del repositorio

```
├── README.md                 este archivo
├── SETUP.md                  guía paso a paso
├── docker-compose.yml        PostgreSQL 16 + Grafana 11
├── .env.example              puertos y contraseñas locales (copiar como .env)
├── docker/initdb/            crea el usuario de solo lectura grafana_ro
├── data/
│   ├── raw/                  los 4 .dbf del INDEC (no se versionan)
│   └── ref/                  CSV de referencia: indicadores, perfiles, regiones, equivalencias de códigos
├── sql/                      esquemas, staging, DW, vistas del índice y de las preguntas, validaciones
├── etl/
│   ├── main.kjb              job principal
│   ├── jobs/                 carga_staging, carga_dimensiones, carga_hechos
│   ├── transformations/      stg/ y dw/
│   └── kettle.properties.example
├── grafana/
│   ├── provisioning/         fuente de datos y carga automática de tableros
│   ├── dashboards/           los 6 tableros en JSON
│   └── generar_tableros.py   script que genera esos JSON
├── scripts/                  run_etl.sh (macOS y Linux) y run_etl.bat (Windows)
└── docs/                     documentación
```

## Documentación

- [`docs/hallazgos.md`](docs/hallazgos.md): los resultados, con la vista de la que sale cada uno y el tablero donde se ve.
- [`docs/decisiones.md`](docs/decisiones.md): las decisiones tomadas después de la propuesta y sus motivos.
- [`docs/diccionario_datos.md`](docs/diccionario_datos.md): qué mide cada columna de origen. Varios nombres dicen lo contrario de lo que miden: por ejemplo, `H_AGUA_RED` cuenta hogares *sin* agua de red.
- [`docs/roadmap.md`](docs/roadmap.md): el plan de implementación por fases.
- [`docs/presentacion/`](docs/presentacion/): la presentación final.
- [`docs/propuesta_trabajo_final.pdf`](docs/propuesta_trabajo_final.pdf): la propuesta aprobada.

## Fuentes

Instituto Nacional de Estadística y Censos (INDEC): Censo Nacional de Población, Hogares y Viviendas 2022 (indicadores por radio censal) y proyecciones de población por departamento 2010-2025.
